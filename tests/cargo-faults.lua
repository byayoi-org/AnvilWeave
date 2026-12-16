-- AWX2 client boundaries. Two independent save images and installation logs.
-- Exact fixture frames stand in for signatures. The publisher tests cover
-- Ed25519, competing transactions and issuance, not simulated here.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local iron,copper='INORGANIC:IRON','INORGANIC:COPPER'
local lines={{type='BAR',material=iron,objects=3},{type='BAR',material=copper,objects=2}}
local body='2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
local digest='6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da'
local ids={4,5,1,2,3}
local tiles={}
for i=1,5 do tiles[i]={x=10+i,y=1,z=2} end
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
local function world(name)
    local w={name=name,stock={},records={}}
    if name=='A' then
        for i=1,5 do w.stock[i]={x=i,mark='bar'..i,token=i<=3 and iron or copper} end
    end
    return w
end
local function inventory(w,niron,ncopper)
    local n={[iron]=0,[copper]=0}
    for _,v in pairs(w.stock) do n[v.token]=n[v.token]+1 end
    assert(n[iron]==niron and n[copper]==ncopper)
end
local function reject(expected,result,code,message,detail)
    assert(result==nil and code and (not expected or expected==code) and type(message)=='string',
        ('expected %s, got %s (%s)'):format(expected or 'failure',tostring(code),tostring(result)))
    return detail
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
        stop='dead'
        error('simulated power loss before further writes')
    end
end
df={global={world={frame_counter=0}}}
dfhack={isMapLoaded=active,isSiteLoaded=active,onStateChange={},world={isFortressMode=active},
    printerr=function() end,persistent={
        getSiteData=function(k) return clone(map.records[k]) end,
        saveSiteData=function(k,v)
            if stop=='dead' or stop=='write' or stop=='save5' and disk().effects==5 then return false end
            map.records[k]=clone(v)
        end}}
local function mutate(effect)
    local d=disk()
    d.attempts=d.attempts+1
    if d.attempts==2 then interrupt('before2') end
    local result=effect()
    d.effects=d.effects+1
    if d.effects==2 then
        interrupt('after2')
        if stop=='unsure2' then return nil,'uncertain' end
    end
    return result
end
local items={
    supported=function() return not unsupported end,
    identity=function() return {world=map.name,site=7} end,
    material=function(token)
        if map.missing and token==map.missing then return nil,'material_unavailable' end
        return true
    end,
    bars=function(token)
        local out={}
        for id,item in pairs(map.stock) do
            if item.token==(token or iron) then out[#out+1]=id end
        end
        return out
    end,
    inspect=function(id,export,token)
        local b=map.stock[id]
        if not b then return nil,'missing' end
        if b.token~=(token or iron) then return nil,'unsupported_item' end
        if b.reason then return nil,b.reason end
        if export and b.embargo then return nil,'embargo' end
        return {id=id,pos={x=b.x,y=1,z=2},fingerprint=b.mark}
    end,
    absent=function(id)
        if map.stock[id] then return nil,'unverified' end
        return true
    end,
    destination=function(pos)
        if pos.x<11 or pos.x>15 or pos.x==map.blocked then return nil,'invalid_destination' end
        return true
    end,
    remove=function(id,export,token)
        return mutate(function()
            assert(export and map.stock[id].token==token)
            map.stock[id]=nil
            return true
        end)
    end,
    create=function(pos,token)
        return mutate(function()
            local id=90+disk().attempts
            map.stock[id]={x=pos.x,mark='new'..id,token=token}
            return id
        end)
    end}
local local_witness={available=function() return true end,
    read=function() return disk().legacy end,
    append=function(line)
        if stop=='dead' then return false end
        local d=disk()
        d.legacy=d.legacy..line
        return true
    end}
local public=('a'):rep(64)
local host={clock=function() return now end,active=function() return false end}
function host.connect(id,fortress)
    local d=disk()
    local function journal(key)
        return {base=map.name..'/dfhack-config',
            read=function() return d[key] end,
            append=function(prev,block)
                if d[key]~=prev then return nil,'ledger_changed' end
                if stop=='dead' or stop=='io' or stop=='log2' and d.effects==2 then return nil,'ledger_io' end
                if stop=='full' then return nil,'ledger_full' end
                d[key]=prev..block
                return true
            end}
    end
    local v1=journal('remote')
    return {base=map.name,endpoint=map.name,service='test.local',kid='fixture',mode='test',delivery=true,
        public=public,fortress=fortress,stamp=id..'/'..fortress,online=online,random=random,
        verify=function(key,text,sig) return signed[sig]==key..text end,
        read=v1.read,append=v1.append,cargo=function() return journal('batch') end}
end
function reqscript(key)
    if not cache[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        cache[key]=env
    end
    return cache[key]
end
local function switch(image)
    if map then dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED) end
    map=image
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    return aw.mod('depot'),aw.mod('quest')
end
local function restart(image)
    map,stop,unsupported=nil,nil,false
    dfhack.onStateChange={}
    cache={['internal/anvilweave/host-delivery']=items,['internal/anvilweave/host-ledger']=local_witness,
        ['internal/anvilweave/host-relay']=host,['internal/anvilweave/host-mailbox']={}}
    aw=reqscript('anvilweave')
    assert(aw.CARGO_API==1 and aw.REMOTE_API==1 and aw.DELIVERY_API==1)
    for _,id in ipairs{'depot','quest'} do aw.register(id,{version='1.0.0'}) end
    return switch(image)
end
local A,B,source,target,delivery
local function fresh()
    local function media() return {remote='',batch='',legacy='',effects=0,attempts=0} end
    disks,online,delivery={A=media(),B=media()},true,random()
    A,B=world('A'),world('B')
    restart(B)
    target=assert(aw.fortressIdentity()).id
    local m,q=restart(A)
    source=assert(aw.fortressIdentity()).id
    assert(source~=target)
    return m,q
end
local states={offer='offered',order='reserved',grant='released',permit='claimed',confirmed='complete',
    status='frozen',frozen='frozen'}
local function issue(m,kind,opt)
    local o=opt or {}
    local text=table.concat({o.legacy and 'AWX1' or 'AWX2',kind,'test.local','fixture',o.mod or 'depot',
        o.id or delivery,'forward','A',source,'B',o.target or target,o.digest or digest,states[kind],now,
        now+(o.ttl or (kind=='permit' and 15 or 300)),m:relayStatus().session,o.nonce or random()},'|')
    local sig=random()..random()
    signed[sig]=public..text
    return text..'|'..sig
end
local function proof(m,kind,id)
    local req=assert(m:remoteRequest(id or delivery,kind))
    assert(req:match('^AWX2|'..kind..'|') and req:find(id or delivery,1,true) and req:find(digest,1,true))
    return assert(req:match('|([^|]+)|%-$'))
end
local function reserved()
    fresh()
    local b=restart(B)
    local nonce=random()
    local ready=assert(b:preflightCargo(issue(b,'offer',{nonce=nonce}),body,tiles))
    assert(ready:match('^AWX2|ready|') and ready:find('|'..nonce..'|-',1,true))
    local m=restart(A)
    local plan=assert(m:planCargo(lines))
    assert(plan.ok and plan.manifest.body==body and plan.manifest.digest==digest)
    assert(table.concat(plan.selection,',')==table.concat(ids,','))
    local order=issue(m,'order')
    assert(m:bindRemoteCargo(order,body,plan.selection).state=='reserved')
    assert(assert(m:cargoStock()).available==0 and assert(m:deliveryStock()).available==0)
    return m,order
end
local function approve(b,id)
    local handle=assert(b:approveRemote(id or delivery,tiles))
    return handle,issue(b,'permit',{id=id,nonce=proof(b,'claim',id)})
end
local function claimed()
    local m=reserved()
    assert(m:dispatchRemote(delivery).state=='debited')
    reject('save_required',m:verifyRemote(delivery))
    reject('wrong_state',m:remoteRequest(delivery,'debit'))
    m=restart(A)
    assert(m:verifyRemote(delivery).state=='released')
    proof(m,'debit')
    proof(m,'debit')
    inventory(A,0,0)
    assert(disks.A.attempts==5)
    local b=restart(B)
    local grant=issue(b,'grant')
    assert(b:checkRemoteCargo(grant,body,tiles))
    assert(b:importRemoteCargo(grant,body).state=='granted')
    assert(b:importRemoteCargo(grant,body).state=='granted')
    local handle,permit=approve(b)
    return b,handle,permit,grant
end

-- T03. A conflict at the last object must not reserve the first four.
local m,q=fresh()
local order=issue(m,'order')
local saved=A.stock[5]
A.stock[5]=nil
local short=assert(m:planCargo(lines))
assert(not short.ok and short.lines[1].missing==1 and short.lines[2].missing==0)
reject('missing',m:bindRemoteCargo(order,body,ids))
A.stock[5]=saved
assert(reject('duplicate_item',m:bindRemoteCargo(order,body,{4,5,1,2,1})).index==5)
assert(q:reserveItem('local',3,target).soft)
reject('reserved',m:bindRemoteCargo(order,body,ids))
assert(m:cargoStock().available==4)
assert(q:cancelDelivery('local'))
local legacy={legacy=true,id=random(),digest=reqscript('internal/anvilweave/wire').MANIFEST}
assert(m:bindRemote(issue(m,'order',legacy),3).state=='reserved')
reject('reserved',m:bindRemoteCargo(order,body,ids))
assert(m:cargoStock().available==4)
assert(m:cancelRemote(legacy.id).state=='cancelled')
assert(m:bindRemoteCargo(order,body,ids).state=='reserved')
reject('reserved',q:reserveItem('other',3,target))
reject('reserved',m:bindRemoteCargo(issue(m,'order',{id=random()}),body,ids))
assert(m:cargoStock().available==0 and disk().attempts==0)
A.stock[3].x=9
local detail=reject('moved',m:dispatchRemote(delivery))
assert(detail.index==5 and detail.line==2)
assert(m:remoteStatus(delivery).state=='cancelled')
assert(m:cargoStock().available==5 and disk().attempts==0)
inventory(A,3,2)
print('PASS AWX2 T03 shortage, duplicate, local/AWX1/AWX2 holds, late movement and batch release')

do
    local owner,first=reserved()
    local other=aw.mod('quest')
    local unrelated=issue(other,'order',{mod='quest'})
    local initial=disk().batch
    reject('operation_conflict',other:bindRemoteCargo(unrelated,body,ids))
    reject('operation_conflict',owner:bindRemoteCargo(unrelated,body,ids))
    assert(disk().batch==initial and not owner:remoteStatus(delivery).conflict)
    -- A different destination on the same local binding is a real conflict.
    reject('operation_conflict',owner:bindRemoteCargo(issue(owner,'order',{target=random()}),body,ids))
    assert(owner:remoteStatus(delivery).conflict=='operation_conflict' and disk().attempts==0)

    owner,first=reserved()
    now=now+290
    assert(owner:bindRemoteCargo(issue(owner,'order'),body,ids).state=='reserved')
    now=now+7
    assert(owner:bindRemoteCargo(first,body,ids).state=='reserved')
    now=now+4
    assert(owner:dispatchRemote(delivery).state=='debited' and disk().attempts==5)

    for _,change in ipairs{'session','trust'} do
        owner,first=reserved()
        local key=public
        -- Vary just one input to the authorization, even if a real adapter
        -- would also rotate the session when changing the trust key.
        if change=='session' then owner=restart(A) else public=('b'):rep(64) end
        reject('wrong_binding',owner:dispatchRemote(delivery))
        reject(change=='session' and 'wrong_binding' or 'invalid_signature',owner:bindRemoteCargo(first,body,ids))
        assert(owner:bindRemoteCargo(issue(owner,'order',{ttl=5}),body,ids).state=='reserved')
        now=now+5
        reject('expired',owner:dispatchRemote(delivery))
        assert(disk().attempts==0)
        public=key
    end
end
print('PASS AWX2 collision isolation, renewed orders and session/trust deadlines')

-- T04. RAW equality is tested against the host in host-cargo.lua.
-- Here each possible failed material resolution must stop the entire offer.
fresh()
local b=restart(B)
do
    online=false
    local check=assert(b:checkCargo(body,tiles))
    assert(check.ok and check.manifest.digest==digest and #check.positions==5)
    assert(#check.lines==2 and check.lines[1].ok and check.lines[2].ok)
    check.positions[5].x=0
    assert(tiles[5].x==15)
    local duplicate=clone(tiles)
    duplicate[5]=duplicate[1]
    local bad=reject('invalid_destination',b:checkCargo(body,duplicate))
    assert(bad.line==2 and bad.index==5 and bad.missing==1)
    reject('invalid_manifest',b:checkCargo('',tiles))
    assert(not next(B.records) and not next(B.stock) and disk().attempts==0)
    assert(disk().legacy=='' and disk().remote=='' and disk().batch=='')
    online=true
end
print('PASS AWX2 offline checkCargo, invalid manifest and duplicate tile without writes')
local offer=issue(b,'offer')
for i,token in ipairs{copper,iron} do
    B.missing=token
    detail=reject('material_unavailable',b:preflightCargo(offer,body,tiles))
    assert(detail.line==i and detail.lines[i].missing==lines[3-i].objects)
end
B.missing=nil
reject('unsupported_item',b:preflightCargo(offer,body:gsub('BAR','BLOCKS',1),tiles))
unsupported=true
reject('unsupported_host',b:preflightCargo(offer,body,tiles))
unsupported=false
assert(disks.A.attempts==0 and disks.B.attempts==0 and disk().batch=='')
print('PASS AWX2 T04 unsupported host/type and unavailable RAW on either row before dispatch')

-- T05. Include frames the test issuer actually signed for a different route.
reject('invalid_manifest',b:preflightCargo(offer,body:gsub('COPPER/2','COPPER/1'),tiles))
reject(nil,b:preflightCargo(offer,body:gsub('IRON','GOLD'),tiles))
reject('invalid_manifest',b:preflightCargo(offer,nil,tiles))
reject(nil,b:preflightCargo(offer,body:gsub('IRON/3','IRON/7'),tiles))
reject('wrong_binding',b:preflightCargo(issue(b,'offer',{target=random()}),body,tiles))
reject('wrong_binding',b:preflightCargo(issue(b,'offer',{mod='quest'}),body,tiles))
reject('invalid_signature',b:preflightCargo(offer:sub(1,-129)..random()..random(),body,tiles))
reject('protocol_version',b:checkRemote(offer,tiles))
reject('protocol_version',b:importRemoteCargo(issue(b,'grant',legacy),body))
now=now+300
reject('expired',b:preflightCargo(offer,body,tiles))
assert(disks.A.attempts==0 and disks.B.attempts==0 and disk().batch=='')
print('PASS AWX2 T05 tampered/missing/oversized manifest, route, client, signature, expiry and downgrade')

-- T06. Recheck all five tiles, including the last one, before first creation.
offer=issue(b,'offer')
local few=clone(tiles)
few[5]=nil
detail=reject('invalid_destination',b:preflightCargo(offer,body,few))
assert(detail.line==2 and detail.index==5 and detail.missing==1)
few[5]=tiles[1]
reject('invalid_destination',b:preflightCargo(offer,body,few))
local handle,permit,grant
b,handle,permit=claimed()
B.blocked=tiles[5].x
detail=reject('invalid_destination',b:receiveRemote(handle,permit))
assert(detail.line==2 and detail.index==5)
B.blocked=nil
reject('approval_required',b:receiveRemote(handle,permit))
reject('wrong_state',b:remoteRequest(delivery,'receipt'))
assert(disk().attempts==0)
inventory(B,0,0)
print('PASS AWX2 T06 missing/duplicate/changed tile, consumed approval, zero creation')

-- T07. A second decision replaces the first. A disconnected session, a map
-- switch or a timed-out permit cannot create an object.
b,handle,permit=claimed()
local newer=assert(b:approveRemote(delivery,tiles))
reject('approval_required',b:receiveRemote(handle,permit))
proof(b,'claim')
reject('claim_required',b:receiveRemote(newer,permit))
online=false
reject('offline',b:receiveRemote(newer,permit))
online=true
reject('approval_required',b:receiveRemote(newer,permit))
assert(disk().attempts==0)
b,handle,permit=claimed()
now=now+15
reject('expired',b:receiveRemote(handle,permit))
assert(disk().attempts==0)
b,handle,permit=claimed()
local third=world('C')
disks.C={remote='',batch='',legacy='',effects=0,attempts=0}
local c=switch(third)
reject('approval_required',c:receiveRemote(handle,permit))
assert(disks.C.attempts==0 and disks.C.batch=='')
b=switch(B)
reject('approval_required',b:receiveRemote(handle,permit))
assert(disks.B.attempts==0)
b,handle,permit,grant=claimed()
assert(b:receiveRemote(handle,permit).state=='credited')
reject('approval_required',b:receiveRemote(handle,permit))
reject('save_required',b:verifyRemote(delivery))
reject('wrong_state',b:remoteRequest(delivery,'receipt'))
b=restart(B)
assert(b:verifyRemote(delivery).state=='complete')
proof(b,'receipt')
proof(b,'receipt')
assert(b:importRemoteCargo(grant,body).state=='complete')
inventory(B,3,2)
for i=1,5 do
    assert(B.stock[90+i].x==tiles[i].x and B.stock[90+i].token==(i<=2 and copper or iron))
end
m=restart(A)
local confirmed=issue(m,'confirmed')
assert(m:importRemoteCargo(confirmed,body).state=='confirmed')
assert(m:importRemoteCargo(confirmed,body).state=='confirmed')
assert(m:dispatchRemote(delivery).state=='confirmed')
for _,d in pairs(disks) do assert(d.attempts==5 and d.legacy=='' and d.remote=='' and d.batch~='') end
print('PASS AWX2 T07 duplicate proofs, competing handles, offline, expiry, map switch, replay and material totals')

-- T08. Refuse an unrecorded reservation or intent before any item call.
for _,mode in ipairs{'full','io','write'} do
    m,q=fresh()
    order=issue(m,'order')
    stop=mode
    reject(({full='ledger_full',io='ledger_io',write='write_failed'})[mode],m:bindRemoteCargo(order,body,ids))
    stop=nil
    assert(m:cargoStock().available==5 and disk().attempts==0)
    assert(q:reserveItem('collision',3,target).soft)
    assert(q:cancelDelivery('collision'))
    inventory(A,3,2)
end
m=reserved()
stop='io'
reject('ledger_io',m:dispatchRemote(delivery))
stop=nil
assert(m:cancelRemote(delivery).state=='cancelled' and disk().attempts==0)
assert(m:cargoStock().available==5)
b,handle,permit=claimed()
stop='io'
reject('ledger_io',b:receiveRemote(handle,permit))
stop=nil
reject('approval_required',b:receiveRemote(handle,permit))
assert(disk().attempts==0 and b:remoteStatus(delivery).state=='granted')
print('PASS AWX2 T08 reservation and intent failures on both endpoints before effects')

-- A damaged sidecar cannot be silently reset, overwritten or downgraded.
m=reserved()
local intact=disks.A.batch
for _,bad in ipairs{intact:sub(1,-3),(intact:gsub('COPPER','CAPPER',1))} do
    assert(bad~=intact)
    disks.A.batch=bad
    m=restart(A)
    reject('ledger_corrupt',m:dispatchRemote(delivery))
    reject('ledger_corrupt',m:remoteStatus(delivery))
    assert(disks.A.batch==bad and disks.A.attempts==0 and disks.A.remote=='')
end
print('PASS AWX2 T08 truncated or tampered log refused without repair, downgrade or debit')

local function progress(s,done,unknown,index,cu_diff,fe_diff)
    assert(s.protocol=='AWX2' and s.manifest.body==body and s.manifest.digest==digest)
    assert(s.processed==done and s.unknown==unknown and s.remaining==5-done-unknown)
    if index then assert(s.failed_index==index,'missing failed_index '..index) end
    assert(#s.lines==2)
    local cu,fe=s.lines[1],s.lines[2]
    assert(cu.material==copper and cu.processed==math.min(done,2) and cu.unknown==(done<2 and unknown or 0))
    assert(fe.material==iron and fe.processed==math.max(0,done-2) and fe.unknown==(done>=2 and unknown or 0))
    assert(cu.remaining==2-cu.processed-cu.unknown and fe.remaining==3-fe.processed-fe.unknown)
    if cu_diff then
        assert(s.mismatch==cu_diff+fe_diff)
        assert(cu.mismatch==cu_diff and fe.mismatch==fe_diff,
            ('mismatch expected %d/%d got %s/%s'):format(cu_diff,fe_diff,tostring(cu.mismatch),tostring(fe.mismatch)))
    end
end
local function frozen(image,done,unknown,index,cu_diff,fe_diff)
    local client=restart(image)
    local d=disk()
    local effects,attempts=d.effects,d.attempts
    local s=assert(client:remoteStatus(delivery))
    assert(s.state=='frozen' and s.reason and s.notice and s.next)
    progress(s,done,unknown,index,cu_diff,fe_diff)
    proof(client,'freeze')
    reject('frozen',client:verifyRemote(delivery))
    reject('frozen',client:cancelRemote(delivery))
    reject('wrong_state',client:remoteRequest(delivery,'debit'))
    reject('wrong_state',client:remoteRequest(delivery,'receipt'))
    if image.name=='A' then
        reject('frozen',client:dispatchRemote(delivery))
        reject('frozen',client:bindRemoteCargo(issue(client,'order',{id=random()}),body,ids))
    else
        reject('frozen',client:approveRemote(delivery,tiles))
        reject('frozen',client:preflightCargo(issue(client,'offer',{id=random()}),body,tiles))
        local id=random()
        local grant=issue(client,'grant',{id=id})
        local state,why=client:importRemoteCargo(grant,body)
        if state then
            reject('frozen',client:approveRemote(id,tiles))
        else assert(why=='frozen') end
    end
    -- A lost freeze notification must not clear the fork on restart.
    client=restart(image)
    local again=assert(client:remoteStatus(delivery))
    assert(again.state=='frozen' and again.notice)
    progress(again,done,unknown,index,cu_diff,fe_diff)
    proof(client,'freeze')
    assert(d.attempts==attempts and d.effects==effects)
    return client
end
for _,debit in ipairs{true,false} do
    for _,mode in ipairs{'before2','after2','unsure2','log2','save5'} do
        if debit then m=reserved() else b,handle,permit=claimed() end
        local old=clone(map)
        local code=({log2='ledger_io',save5='write_failed'})[mode] or 'uncertain'
        stop=mode
        if debit then reject(code,m:dispatchRemote(delivery))
        else reject(code,b:receiveRemote(handle,permit)) end
        local n=mode=='save5' and 5 or 2
        assert(disk().attempts==n and disk().effects==(mode=='before2' and 1 or n))
        if mode=='before2' or mode=='after2' then assert(stop=='dead') end
        -- Simulate either of the possible persisted world images with
        -- the same original installation witness, not the repaired one.
        local witness=disk().batch
        local live=clone(map)
        for _,image in ipairs{old,live} do
            disk().batch=witness
            if mode=='save5' then frozen(image,5,0,nil,image==old and 2 or 0,image==old and 3 or 0)
            else frozen(image,1,1,2,image==old and 1 or 0,0) end
        end
    end
end
print('PASS AWX2 T08 second-object interruptions, ambiguous effects, log/site failures x both roles x both saves')

-- T09. Restoring saves cannot undo the installation witness, even after a
-- completed settlement. A signed status overrides an outstanding decision.
b,handle,permit=claimed()
local oldA=world('A')
local loss=frozen(oldA,5,0,nil,2,3)
inventory(oldA,3,2)
b=restart(B)
handle,permit=approve(b)
assert(b:importRemoteCargo(issue(b,'status'),body).state=='frozen')
reject('frozen',b:receiveRemote(handle,permit))
progress(b:remoteStatus(delivery),0,0)
assert(disks.B.attempts==0)
inventory(B,0,0)
loss=restart(oldA)
local ack=assert(loss:importRemoteCargo(issue(loss,'frozen'),body))
assert(ack.state=='frozen' and not ack.notice)
assert(not restart(oldA):remoteStatus(delivery).notice)
b,handle,permit=claimed()
local oldB=clone(B)
assert(b:receiveRemote(handle,permit).state=='credited')
b=restart(B)
assert(b:verifyRemote(delivery).state=='complete')
proof(b,'receipt')
m=restart(A)
assert(m:importRemoteCargo(issue(m,'confirmed'),body).state=='confirmed')
frozen(oldB,5,0,nil,2,3)
inventory(oldB,0,0)
m=restart(A)
assert(m:importRemoteCargo(issue(m,'frozen'),body).state=='frozen')
reject('frozen',m:dispatchRemote(delivery))
assert(disks.A.attempts==5 and disks.B.attempts==5)

-- With an intact save stamp, physically reappearing or changed objects must
-- still be detected and localized during verification, including the last one.
m=reserved()
saved=clone(A.stock[3])
assert(m:dispatchRemote(delivery).state=='debited')
A.stock[3]=saved
m=restart(A)
detail=reject('unverified',m:verifyRemote(delivery))
assert(detail.line==2 and detail.index==5)
frozen(A,5,0,5,0,1)
b,handle,permit=claimed()
assert(b:receiveRemote(handle,permit).state=='credited')
B.stock[95].token=copper
b=restart(B)
detail=reject('unverified',b:verifyRemote(delivery))
assert(detail.line==2 and detail.index==5)
frozen(B,5,0,5,0,1)
print('PASS AWX2 T09 rollback on each side, signed freeze propagation, restart, physical mismatch and no ID escape')

-- Exercise real byte encoding, versioned reread and identity admission.
do
    fresh()
    local m=restart(B)
    local first
    for i=1,128 do
        local id=random()
        first=first or id
        assert(m:importRemoteCargo(issue(m,'grant',{id=id}),body).state=='granted')
    end
    local bytes=disks.B.batch
    assert(#bytes>0 and disks.B.remote=='')
    m=restart(B)
    assert(#assert(m:remoteStatus())==128 and m:cargoCapabilities().reason=='ledger_full')
    reject('ledger_full',m:importRemoteCargo(issue(m,'grant',{id=random()}),body))
    assert(bytes==disks.B.batch and disks.B.attempts==0)
    assert(m:freezeRemote(first).state=='frozen')
    local ledger=reqscript('internal/anvilweave/remote-ledger')
    local limit=8388608-2097152-20*4096
    local log={batch={count=127,bytes=string.rep('x',limit)}}
    assert(ledger.room(log,true,true))
    log.batch.bytes=log.batch.bytes..'x'
    assert(select(2,ledger.room(log,true,true))=='ledger_full')
end
print('PASS AWX2 T10 128 durable IDs, #129 blocked, recovery allowed, byte budget boundary and overflow')

-- Replay the expanded catalog at each durable boundary with a fresh runtime.
fresh()
local sha=reqscript('internal/anvilweave/sha256').digest
copper='INORGANIC:GALENA'
lines={{type='BAR',material=iron,objects=3},{type='BOULDER',material=copper,objects=2}}
body='2;BAR/INORGANIC:IRON/3/1/150/0/0;BOULDER/INORGANIC:GALENA/2/1/1/0/0'
digest=sha(body)
ids={1,2,3,4,5}
local function replace_marker(bytes,prefix)
    local tip='AWX2'
    return (bytes:gsub('[^\n]+\n',function(line)
        local raw=line:match('^%x+ (.+)\n$'):gsub('|C2:2;','|'..prefix..'2;')
        tip=sha(tip..'\n'..raw)
        return tip..' '..raw..'\n'
    end))
end
local function reload(image,state)
    local d=disks[image.name]
    local orig,attempts=d.batch,d.attempts
    assert(orig:find('|C2:2;',1,true))
    local before=state=='reserved' or state=='granted'
    -- Before the effect there is no site stamp. After it the log and site
    -- formats must agree, so generate a genuine preview pair below.
    for _,marker in ipairs(before and {'','C3:','C2:'} or {'C3:','C2:'}) do
        local snapshot=replace_marker(orig,marker)
        d.batch=snapshot
        local client=restart(image)
        if marker=='C3:' then
            reject('ledger_catalog_newer',client:remoteStatus(delivery))
            reject('ledger_catalog_newer',client:dispatchRemote(delivery))
        else
            image.missing=copper
            assert(client:remoteStatus(delivery).state==state)
            image.missing=nil
        end
        assert(d.batch==snapshot and d.attempts==attempts)
    end
    return restart(image)
end
reserved()
m=reload(A,'reserved')
reject('wrong_binding',m:dispatchRemote(delivery))
assert(assert(m:bindRemoteCargo(issue(m,'order'),body,ids)).state=='reserved')
assert(m:dispatchRemote(delivery).state=='debited')
m=reload(A,'debited')
assert(m:verifyRemote(delivery).state=='released')
m=reload(A,'released')
proof(m,'debit')
b=restart(B)
grant=issue(b,'grant')
assert(b:importRemoteCargo(grant,body).state=='granted')
b=reload(B,'granted')
handle,permit=approve(b)
assert(b:receiveRemote(handle,permit).state=='credited')
b=reload(B,'credited')
assert(b:verifyRemote(delivery).state=='complete')
b=reload(B,'complete')
proof(b,'receipt')
assert(b:importRemoteCargo(grant,body).state=='complete')
m=restart(A)
assert(m:importRemoteCargo(issue(m,'confirmed'),body).state=='confirmed')
m=reload(A,'confirmed')
assert(m:dispatchRemote(delivery).state=='confirmed')
assert(disks.A.attempts==5 and disks.B.attempts==5)
inventory(A,0,0)
inventory(B,3,2)
-- Changing only the log on an already stamped C2 delivery is not an
-- upgrade. Repeated status reads must leave the first freeze in place.
disks.B.batch=replace_marker(disks.B.batch,'')
b=restart(B)
local mismatch=assert(b:remoteStatus(delivery))
assert(mismatch.state=='frozen' and mismatch.reason=='corrupt_record')
local locked=disks.B.batch
assert(restart(B):remoteStatus(delivery).state=='frozen')
assert(disks.B.batch==locked and disks.B.attempts==5)
print('PASS AWX2 catalog generation, preview replay and newer reader refusal through both confirmations')

-- Simulate the preview writer on both installations, including the site
-- proof. A fresh runtime always restores the real writer and audit path.
local function preview_writer()
    local book=reqscript('internal/anvilweave/cargo-ledger')
    local encode=book.encode
    book.encode=function(r) return encode(r,true) end
end
local function upgrade(image,state)
    local d=disks[image.name]
    local orig=d.batch
    assert(not orig:find('|C2:',1,true))
    local client=restart(image)
    image.missing=copper
    local status=assert(client:remoteStatus(delivery))
    image.missing=nil
    assert(status.state==state and status.previewProof==nil and d.batch==orig)
    local held=image.records['anvilweave.cargo/v1/'..status.operation]
    local receipt=held.proof
    local after=assert(client:verifyRemote(delivery))
    assert(after.state==(image==A and 'released' or 'complete'))
    assert(d.batch:sub(1,#orig)==orig and d.batch:sub(#orig+1):find('|C2:',1,true))
    assert(restart(image):remoteStatus(delivery).state==after.state)
    assert(image.records['anvilweave.cargo/v1/'..status.operation].proof==receipt)
    return aw.mod('depot')
end
fresh()
m=restart(A)
preview_writer()
assert(m:bindRemoteCargo(issue(m,'order'),body,ids).state=='reserved')
assert(m:dispatchRemote(delivery).state=='debited')
m=upgrade(A,'debited')
proof(m,'debit')
b=restart(B)
preview_writer()
grant=issue(b,'grant')
assert(b:importRemoteCargo(grant,body).state=='granted')
handle,permit=approve(b)
assert(b:receiveRemote(handle,permit).state=='credited')
b=upgrade(B,'credited')
proof(b,'receipt')
assert(b:importRemoteCargo(grant,body).state=='complete')
m=restart(A)
assert(m:importRemoteCargo(issue(m,'confirmed'),body).state=='confirmed')
assert(restart(A):dispatchRemote(delivery).state=='confirmed')
-- Losing only the recipient log must not make the signed grant usable again.
local settled=disks.B.batch
disks.B.batch=''
b=restart(B)
reject('rollback',b:importRemoteCargo(issue(b,'grant'),body))
assert(disks.B.batch=='')
disks.B.batch=settled
assert(restart(B):remoteStatus(delivery).state=='complete')
assert(disks.A.attempts==5 and disks.B.attempts==5)
inventory(A,0,0)
inventory(B,3,2)
print('PASS AWX2 preview debit/credit upgrade, mixed C2 replay, both confirmations and lost log')
