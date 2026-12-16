-- AWX1 crash boundaries. In-memory saves and two independent installation
-- logs. The test issuer accepts only its exact original messages; real
-- Ed25519 and filesystem errors are exercised in tests/relay-native.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
local function count(world)
    local n=0
    for _ in pairs(world.stock) do n=n+1 end
    return n
end
local function world(name,n)
    local w={name=name,stock={},records={}}
    for i=1,n do w.stock[i]={x=i,mark='bar'..i} end
    return w
end
local function reject(why,result,code,explanation)
    assert(result==nil and code==why and type(explanation)=='string',
        ('expected %s, got %s (%s)'):format(why,tostring(code),tostring(result)))
end
local map,disks,cache,aw,stop,online,unsupported
local signed,seq,now={},0,1800000000
local function random()
    seq=seq+1
    return ('%064x'):format(seq)
end
local function active() return map~=nil end
local function disk() return disks[map.name] end
local function interrupt(point)
    if stop==point then
        -- No cleanup write makes it to disk once the process is gone.
        stop='dead'
        error('simulated abrupt process exit')
    end
end
df={global={world={frame_counter=0}}}
dfhack={isMapLoaded=active,isSiteLoaded=active,onStateChange={},world={isFortressMode=active},
    printerr=function() end,persistent={
        getSiteData=function(k) return clone(map.records[k]) end,
        saveSiteData=function(k,v)
            if stop=='dead' or stop=='write' then return false end
            map.records[k]=clone(v)
        end}}
local items={
    supported=function() return not unsupported end,
    identity=function() return {world=map.name,site=7} end,
    material=function() return true end,
    bars=function() local ids={} for id in pairs(map.stock) do ids[#ids+1]=id end return ids end,
    inspect=function(id,export)
        local b=map.stock[id]
        if not b then return nil,'missing' end
        if b.reason then return nil,b.reason end
        if export and b.embargo then return nil,'embargo' end
        return {id=id,pos={x=b.x,y=1,z=2},fingerprint=b.mark}
    end,
    destination=function(pos)
        if pos.x~=7 or stop=='tile' then return nil,'invalid_destination' end
        return true
    end,
    remove=function(id,export)
        local d=disk()
        d.attempts=d.attempts+1
        assert(export and map.stock[id])
        interrupt('before-remove')
        map.stock[id]=nil
        d.effects=d.effects+1
        interrupt('after-remove')
        if stop=='debit-write' then stop='write' end
        return true
    end,
    create=function(pos)
        local d=disk()
        d.attempts=d.attempts+1
        interrupt('before-create')
        local id=90+d.attempts
        map.stock[id]={x=pos.x,mark='new'..id}
        d.effects=d.effects+1
        interrupt('after-create')
        if stop=='credit-write' then stop='write' end
        return id
    end}
local local_witness={available=function() return true end,
    read=function() return disk().legacy end,
    append=function(line)
        if stop=='dead' then return false end
        if stop=='slow-local' then now=now+300 end
        local d=disk()
        d.legacy=d.legacy..line
        return true
    end}
local host={clock=function() return now end,active=function() return false end}
function host.connect(id,fortress)
    local d=disk()
    return {base=map.name,endpoint=map.name,service='test.local',kid='fixture',mode='test',delivery=true,
        public=('a'):rep(64),fortress=fortress,stamp=id..'/'..fortress,online=online,random=random,
        verify=function(_,body,sig) return signed[sig]==body end,
        read=function() return d.remote end,
        append=function(prev,line)
            if d.remote~=prev then return nil,'ledger_changed' end
            if stop=='slow-order' then now=now+300 end
            if stop=='slow-permit' then now=now+15 end
            if stop=='dead' or stop=='io' then return nil,'ledger_io' end
            if stop=='full' then return nil,'ledger_full' end
            if stop=='result' and (line:find('|debited|',1,true) or line:find('|credited|',1,true)) then
                return nil,'ledger_io'
            end
            d.remote=prev..line
            return true
        end}
end
function reqscript(key)
    if not cache[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        cache[key]=env
    end
    return cache[key]
end
local box,timers={},{}
local mailbox={
    put=function(_,_,slot,bytes) box[slot]=bytes;return true end,
    read=function(_,_,slot) return box[slot] or false end,
    remove=function(_,_,slot) box[slot]=nil;return true end}
local function restart(image)
    timers={}
    -- Throw away every registry, approval, cache, client and session.
    map,stop,unsupported=nil,nil,false
    dfhack.onStateChange={}
    cache={['internal/anvilweave/host-delivery']=items,['internal/anvilweave/host-ledger']=local_witness,
        ['internal/anvilweave/host-relay']=host,['internal/anvilweave/host-mailbox']=mailbox}
    aw=reqscript('anvilweave')
    assert(aw.REMOTE_API==1 and aw.DELIVERY_API==1)
    for _,id in ipairs{'depot','quest'} do aw.register(id,{version='1.0.0'}) end
    map=image
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    return aw.mod('depot'),aw.mod('quest')
end
local A,B,source,target,delivery
local function fresh()
    local function media() return {remote='',legacy='',effects=0,attempts=0} end
    disks,online,delivery={A=media(),B=media()},true,random()
    A,B=world('A',10),world('B',0)
    restart(B)
    target=assert(aw.fortressIdentity()).id
    local m,q=restart(A)
    source=assert(aw.fortressIdentity()).id
    assert(source~=target)
    return m,q
end
local manifest='252d828f7711d507f684245a69fe96c4c21f10760e5f4096cd7f0f1288858b82'
local states={order='reserved',grant='released',permit='claimed',confirmed='complete',status='frozen',frozen='frozen'}
local function issue(m,kind,id,nonce)
    local body=table.concat({'AWX1',kind,'test.local','fixture','depot',id or delivery,'forward','A',
        source,'B',target,manifest,states[kind],now,now+(kind=='permit' and 15 or 300),
        m:relayStatus().session,nonce or random()},'|')
    local sig=random()..random()
    signed[sig]=body
    return body..'|'..sig
end
local pos={x=7,y=1,z=2}
local function reserved()
    local m=fresh()
    assert(m:bindRemote(issue(m,'order'),1).state=='reserved')
    return m
end
local function claimed()
    local m=reserved()
    assert(m:dispatchRemote(delivery).state=='debited')
    reject('save_required',m:verifyRemote(delivery))
    reject('wrong_state',m:remoteRequest(delivery,'debit'))
    m=restart(A)
    assert(m:verifyRemote(delivery).state=='released')
    assert(m:remoteRequest(delivery,'debit'):match('^AWX1|debit|'))
    assert(count(A)==9 and disks.A.effects==1)
    local b=restart(B)
    local grant=issue(b,'grant')
    assert(b:checkRemote(grant,pos))
    assert(b:importRemote(grant).state=='granted')
    local handle=assert(b:approveRemote(delivery,pos))
    local req=assert(b:remoteRequest(delivery,'claim'))
    local nonce=assert(req:match('|([^|]+)|%-$'))
    assert(count(B)==0 and disks.B.legacy=='')
    return b,handle,issue(b,'permit',delivery,nonce)
end

-- A refused first write must never leave an orphan inventory hold. The
-- same order can retry, even if only its external mapping was persisted.
for _,mode in ipairs{'full','io','write'} do
    local owner,other=fresh()
    local order=issue(owner,'order')
    stop=mode
    reject(({full='ledger_full',io='ledger_io',write='write_failed'})[mode],owner:bindRemote(order,1))
    stop=nil
    assert(owner:deliveryStock(true).available==10 and disks.A.attempts==0)
    if mode~='write' then reject('not_found',owner:remoteStatus(delivery)) end
    assert(other:reserveItem('collision',1,target).soft)
    reject('reserved',owner:bindRemote(order,1))
    assert(other:cancelDelivery('collision'))
    assert(owner:bindRemote(order,1).state=='reserved')
    assert(owner:deliveryStock().available==9)
    assert(owner:cancelRemote(delivery).state=='cancelled')
    assert(owner:deliveryStock().available==10 and disks.A.attempts==0)
end
print('PASS AWX1 first-write failure, no orphan inventory hold, retry and cancellation')

for _,mode in ipairs{'cancel','freeze','signed'} do
    local owner=reserved()
    local saved=clone(A)
    if mode=='cancel' then assert(owner:cancelRemote(delivery))
    elseif mode=='freeze' then assert(owner:freezeRemote(delivery))
    else assert(owner:importRemote(issue(owner,'frozen'))) end
    assert(owner:deliveryStock().available==10)
    local again,other=restart(saved)
    assert(again:remoteStatus(delivery).state==(mode=='cancel' and 'cancelled' or 'frozen'))
    if mode=='cancel' then assert(again:cancelRemote(delivery)) end
    assert(again:deliveryStock().available==10 and disks.A.attempts==0)
    assert(other:reserveItem('reuse',1,target))
    assert(again:remoteStatus(delivery) and again:deliveryStock().available==9)
end
print('PASS AWX1 cancelled and untouched frozen reservations released after save restore')

for _,mode in ipairs{'slow-order','slow-local'} do
    local owner=reserved()
    local saved=clone(A)
    stop=mode
    reject('expired',owner:dispatchRemote(delivery))
    assert(disks.A.attempts==0 and count(A)==10)
    owner=restart(saved)
    assert(owner:remoteStatus(delivery).state=='frozen')
    if mode=='slow-local' then assert(owner:deliveryStock().available==9) end
end
do
    local client,h,p=claimed()
    stop='slow-permit'
    reject('expired',client:receiveRemote(h,p))
    assert(disks.B.attempts==0 and count(B)==0)
    assert(restart(B):remoteStatus(delivery).state=='frozen')
end
print('PASS AWX1 order and permit deadlines checked at physical boundaries, pending intent preserved')

do
    local sender=fresh()
    local first=issue(sender,'order')
    assert(sender:bindRemote(first,1))
    now=now+290
    assert(sender:bindRemote(issue(sender,'order'),1))
    now=now+7
    assert(sender:bindRemote(first,1))
    now=now+4
    assert(sender:dispatchRemote(delivery).state=='debited' and disks.A.attempts==1)

    local client=claimed()
    local sibling=random()
    assert(client:importRemote(issue(client,'grant',sibling)))
    assert(client:freezeRemote(sibling))
    reject('frozen',client:remoteRequest(delivery,'claim'))
    reject('frozen',client:approveRemote(delivery,pos))
    assert(disks.B.attempts==0)
    fresh()
    client=restart(B)
    local old=issue(client,'grant')
    assert(client:importRemote(old))
    now=now+290
    assert(client:importRemote(issue(client,'grant')))
    now=now+7
    assert(client:importRemote(old))
    local h=assert(client:approveRemote(delivery,pos))
    local nonce=assert(client:remoteRequest(delivery,'claim'):match('|([^|]+)|%-$'))
    local p=issue(client,'permit',nil,nonce)
    now=now+4
    assert(client:receiveRemote(h,p).state=='credited' and disks.B.attempts==1)
end
print('PASS AWX1 sibling freeze before approval/claim and delayed order/grant after renewal')

-- Retain the reservation on every failed preflight. No host effect began.
local m=reserved()
local bar=A.stock[1]
local function preflight(code)
    reject(code,m:dispatchRemote(delivery))
    assert(m:remoteStatus(delivery).state=='reserved' and disks.A.attempts==0 and count(A)==10)
end
bar.x=8;preflight('moved');bar.x=1
bar.reason='busy';preflight('busy');bar.reason='owned';preflight('owned');bar.reason=nil
bar.embargo=true;preflight('embargo');bar.embargo=nil
bar.mark='different';preflight('changed');bar.mark='bar1'
online=false;preflight('offline');online=true
assert(m:bindRemote(issue(m,'order'),1).state=='reserved')
stop='full';preflight('ledger_full');stop='io';preflight('ledger_io');stop=nil
assert(m:cancelRemote(delivery).state=='cancelled')
assert(m:bindRemote(issue(m,'order'),1).state=='cancelled')
assert(count(A)==10 and disks.A.attempts==0)

local b,handle,permit=claimed()
stop='tile'
reject('invalid_destination',b:receiveRemote(handle,permit))
stop=nil
assert(b:remoteStatus(delivery).state=='granted' and disks.B.attempts==0 and count(B)==0)
online=false
reject('offline',b:receiveRemote(handle,permit))
online=true
reject('approval_required',b:receiveRemote(handle,permit))
reject('approval_required',b:receiveRemote({},permit))
assert(disks.B.attempts==0 and count(B)==0)
print('PASS AWX1 preflight movement, occupation, ownership, embargo, identity, transport, media and tile')

-- A crash may leave the old save or an image with unconfirmed changes.
-- Neither case authorizes a second host call, even with a new delivery ID.
local function frozen(image)
    local client=restart(image)
    local d=disk()
    local attempts=d.attempts
    local result=assert(client:remoteStatus(delivery))
    assert(result.state=='frozen' and result.reason and result.notice and result.next)
    local notice=assert(client:remoteRequest(delivery,'freeze'))
    assert(notice:match('^AWX1|freeze|'))
    reject('frozen',client:verifyRemote(delivery))
    reject('frozen',client:cancelRemote(delivery))
    if image.name=='A' then
        reject('frozen',client:dispatchRemote(delivery))
        reject('frozen',client:bindRemote(issue(client,'order',random()),2))
    else
        reject('frozen',client:approveRemote(delivery,pos))
        local id=random()
        local grant=issue(client,'grant',id)
        local granted,why=client:importRemote(grant)
        if granted then
            local candidate,blocked=client:approveRemote(id,pos)
            if candidate then
                local req=assert(client:remoteRequest(id,'claim'))
                local msg=issue(client,'permit',id,assert(req:match('|([^|]+)|%-$')))
                reject('frozen',client:receiveRemote(candidate,msg))
            else assert(blocked=='frozen') end
        else assert(why=='frozen') end
    end
    -- Simulate loss of the first freeze notice. The next process can resend.
    client=restart(image)
    assert(client:remoteStatus(delivery).state=='frozen')
    local retry=assert(client:remoteRequest(delivery,'freeze'))
    assert(retry:match('^AWX1|freeze|') and retry:find(delivery,1,true) and d.attempts==attempts)
end
for _,point in ipairs{'before-remove','after-remove','before-create','after-create'} do
    for _,use_old in ipairs{true,false} do
        local debit=point:find('remove',1,true)
        if debit then m=reserved() else b,handle,permit=claimed() end
        local previous=clone(map)
        stop=point
        if debit then assert(not m:dispatchRemote(delivery))
        else assert(not b:receiveRemote(handle,permit)) end
        assert(stop=='dead' and disk().attempts==1 and disk().effects==(point:match('^before') and 0 or 1))
        frozen(use_old and previous or clone(map))
        assert(disks.A.attempts==1 and disks.B.attempts==(debit and 0 or 1))
    end
end
print('PASS AWX1 4 abrupt interruption boundaries x 2 save images, persistent freeze, resend and no ID escape')

for _,mode in ipairs{'debit-write','credit-write'} do
    if mode=='debit-write' then
        m=reserved()
        stop=mode
        reject('write_failed',m:dispatchRemote(delivery))
    else
        b,handle,permit=claimed()
        stop=mode
        reject('write_failed',b:receiveRemote(handle,permit))
    end
    assert(disk().effects==1)
    frozen(map)
end

-- A failed final witness append is recoverable only with the matching
-- durable local result and verified physical state. Never repeat the effect.
m=reserved()
stop='result'
reject('ledger_io',m:dispatchRemote(delivery))
m=restart(A)
assert(m:verifyRemote(delivery).state=='released' and count(A)==9 and disks.A.attempts==1)
b,handle,permit=claimed()
stop='result'
reject('ledger_io',b:receiveRemote(handle,permit))
b=restart(B)
assert(b:verifyRemote(delivery).state=='complete' and count(B)==1 and disks.B.attempts==1)
assert(disks.B.legacy=='')
assert(b:remoteRequest(delivery,'receipt'):match('^AWX1|receipt|'))
print('PASS AWX1 save failures freeze, matching durable results recover once on both sides')

-- A rollback seen at either end freezes that operation permanently.
-- The receiving side already holds a valid permit when a signed query
-- reports a source freeze; a dropped first notification cannot cause credit.
b,handle,permit=claimed()
local oldA=world('A',10)
local loss=restart(oldA)
assert(loss:remoteStatus(delivery).state=='frozen')
assert(loss:remoteRequest(delivery,'freeze'))
loss=restart(oldA)
assert(loss:remoteRequest(delivery,'freeze'))
b=restart(B)
local stale=handle
handle=assert(b:approveRemote(delivery,pos))
local nonce=assert(b:remoteRequest(delivery,'claim'):match('|([^|]+)|%-$'))
permit=issue(b,'permit',nil,nonce)
reject('approval_required',b:receiveRemote(stale,permit))
assert(b:importRemote(issue(b,'status')).state=='frozen')
reject('frozen',b:receiveRemote(handle,permit))
assert(count(B)==0 and disks.B.attempts==0 and disks.A.attempts==1)
b,handle,permit=claimed()
local oldB=clone(B)
assert(b:receiveRemote(handle,permit).state=='credited')
reject('save_required',b:verifyRemote(delivery))
reject('wrong_state',b:remoteRequest(delivery,'receipt'))
b=restart(B)
assert(b:verifyRemote(delivery).state=='complete')
frozen(oldB)
assert(disks.B.attempts==1 and disks.B.legacy=='')
print('PASS AWX1 rollback both directions, stale handles, signed frozen status before receipt')

m=reserved()
local d=disks.A
d.remote=d.remote:sub(1,-3)
local bytes=d.remote
m=restart(A)
reject('ledger_corrupt',m:dispatchRemote(delivery))
assert(d.remote==bytes and d.attempts==0 and count(A)==10)
print('PASS AWX1 truncated witness refused without repair or debit')

-- Capacity limits block new IDs but not retransmission or renewal of an
-- existing grant. No creation is authorized by a renewal alone.
fresh()
b=restart(B)
local grant=issue(b,'grant')
assert(b:importRemote(grant).state=='granted')
for i=2,256 do assert(b:importRemote(issue(b,'grant',random()))) end
reject('ledger_full',b:importRemote(issue(b,'grant',random())))
assert(b:importRemote(grant).state=='granted')
now=now+300
reject('expired',b:approveRemote(delivery,pos))
assert(b:importRemote(issue(b,'grant')).state=='granted')
assert(b:approveRemote(delivery,pos))
assert(count(B)==0 and disks.B.attempts==0)
print('PASS AWX1 at capacity, new ID blocked, original retried and renewed')

-- A fresh runtime must rediscover a frozen operation independently of the
-- original mod. Only a signed acknowledgement for this route clears it.
function dfhack.timeout(_,_,fn)
    local t={}
    timers[t]=fn
    return t
end
function dfhack.timeout_active(t,fn) timers[t]=fn end
local function pump()
    local due=timers
    timers={}
    for _,fn in pairs(due) do fn() end
end
host.active=function() return true end
m=reserved()
stop='write'
assert(m:freezeRemote(delivery).notice)
pump()
local first=assert(box.freeze)
assert(first:match('^AWX1|freeze|') and first:find(delivery,1,true))
assert(m:deliveryStock().available==9)
stop=nil
assert(m:remoteStatus(delivery).notice and m:deliveryStock().available==10)
box.freeze=nil
online=false
m=restart(A)
pump()
assert(not box.freeze and m:remoteStatus(delivery).notice)
online=true
pump()
local second=assert(box.freeze)
assert(second~=first and second:find(delivery,1,true))
box.frozen='bogus'
pump()
assert(not box.frozen and m:remoteStatus(delivery).notice)
box.frozen=issue(m,'frozen',random())
pump()
assert(not box.frozen and m:remoteStatus(delivery).notice)
box.frozen=issue(m,'frozen')
pump()
assert(not box.frozen and not box.freeze and not m:remoteStatus(delivery).notice)
m=restart(A)
pump()
assert(not box.freeze and m:remoteStatus(delivery).state=='frozen' and not m:remoteStatus(delivery).notice)
assert(disks.A.attempts==0 and count(A)==10)
print('PASS AWX1 lost automatic freeze notice, offline restart, resend and signed acknowledgement only')
