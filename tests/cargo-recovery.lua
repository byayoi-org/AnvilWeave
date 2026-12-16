-- AWX2 recovery across independently restored save records, delayed clock
-- ticks and reordered service replies. Only exact fixture signatures verify.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local body='2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
local digest='6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da'
local iron,copper='INORGANIC:IRON','INORGANIC:COPPER'
local tiles={}
for i=1,5 do tiles[i]={x=10+i,y=1,z=2} end
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
local function reject(reason,value,why)
    assert(value==nil and why==reason,('expected %s, got %s'):format(reason,tostring(why or value)))
end
local seq,signed=0,{}
local function random()
    seq=seq+1
    return ('%064x'):format(seq)
end
local cache,endpoint,records,stock,disk,now,effects,stall,busy,queue,box
local function active() return true end
df={global={world={frame_counter=0}}}
dfhack={isMapLoaded=active,isSiteLoaded=active,world={isFortressMode=active},printerr=function() end,
    persistent={getSiteData=function(k) return clone(records[k]) end,
        saveSiteData=function(k,v) records[k]=clone(v) end},
    timeout=function(_,_,cb) queue[#queue+1]=cb;return #queue end}
local items={
    supported=active,material=active,destination=active,
    identity=function() return {world=endpoint,site=7} end,
    bars=function(token)
        local ids={}
        for id,t in pairs(stock) do
            if t.token==(token or iron) then ids[#ids+1]=id end
        end
        return ids
    end,
    inspect=function(id,_,token)
        local t=stock[id]
        if not t or t.token~=(token or iron) then return nil,'missing' end
        return {id=id,pos=clone(t.pos),fingerprint='bar'..id}
    end,
    remove=function(id)
        effects=effects+1
        if stall=='uncertain' then return nil,'uncertain' end
        stock[id]=nil
        return true
    end,
    create=function(pos,token)
        effects=effects+1
        stock[90+effects]={token=token,pos=clone(pos)}
        return 90+effects
    end}
local mailbox={
    put=function(_,_,slot,data) box[slot]=data;return true end,
    read=function(_,_,slot) return box[slot] or false end,
    remove=function(_,_,slot) box[slot]=nil;return true end}
local host={active=function() return false end,clock=function() return now end}
local function journal(name)
    return {base=endpoint..'/'..name,
        read=function()
            if busy==name then return nil,'ledger_busy' end
            return disk[name]
        end,
        append=function(prev,line)
            assert(disk[name]==prev)
            disk[name]=prev..line
            if stall and line:find('|'..stall..'|',1,true) then now,stall=now+1,nil end
            return true
        end}
end
function host.connect(id,fortress)
    local v1=journal('remote')
    return {base=endpoint,endpoint=endpoint,service='test.local',kid='fixture',mode='test',delivery=true,
        public=('a'):rep(64),fortress=fortress,stamp=id..'/'..fortress,online=true,random=random,
        verify=function(_,text,sig) return signed[sig]==text end,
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
local function restart()
    dfhack.onStateChange,queue={},{}
    cache={['internal/anvilweave/host-delivery']=items,['internal/anvilweave/host-relay']=host,
        ['internal/anvilweave/host-ledger']={available=active,read=function() return '' end},
        ['internal/anvilweave/host-mailbox']=mailbox}
    local aw=reqscript('anvilweave')
    for _,id in ipairs{'depot','quest'} do aw.register(id,{version='1.0.0'}) end
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    return aw.mod('depot'),aw.mod('quest')
end
local delivery
local function fresh(who)
    delivery,endpoint,now,effects,stall,busy=random(),who,1800000000,0,nil,nil
    disk,records,stock,box={remote='',batch=''},{},{},{}
    if who=='A' then
        for i=1,5 do stock[i]={token=i<=3 and iron or copper,pos={x=i,y=1,z=2}} end
    end
    return restart()
end
local source=fresh('A'):relayStatus().fortress
local target=fresh('B'):relayStatus().fortress
local states={order='reserved',grant='released',permit='claimed',frozen='frozen'}
local function issue(m,kind,id,nonce)
    local text=table.concat({'AWX2',kind,'test.local','fixture','depot',id or delivery,'forward','A',
        source,'B',target,digest,states[kind],now,now+(kind=='permit' and 15 or 300),
        m:relayStatus().session,nonce or random()},'|')
    local sig=random()..random()
    signed[sig]=text
    return text..'|'..sig
end
local function reserved()
    local m=fresh('A')
    assert(m:bindRemoteCargo(issue(m,'order'),body,{4,5,1,2,3}).state=='reserved')
    assert(m:cargoStock().available==0)
    return m
end
local function grant(m,id)
    local bytes=issue(m,'grant',id)
    assert(m:importRemoteCargo(bytes,body).state=='granted')
    return bytes
end
local function claim(m)
    local h=assert(m:approveRemote(delivery,tiles))
    local wire=assert(m:remoteRequest(delivery,'claim'))
    return h,issue(m,'permit',delivery,assert(wire:match('|([^|]+)|%-$')))
end

-- A cancelled installation record survives a rollback to a pre-cancel save.
local m=reserved()
local old=clone(records)
assert(m:cancelRemote(delivery).state=='cancelled' and m:cargoStock().available==5)
records=old
local q
m,q=restart()
assert(m:cancelRemote(delivery).state=='cancelled' and m:cargoStock().available==5)
assert(q:reserveItem('local',3,target).soft and effects==0)
for _,remote in ipairs{false,true} do
    m=reserved()
    local row
    if remote then row=assert(m:importRemoteCargo(issue(m,'frozen'),body))
    else row=assert(m:freezeRemote(delivery)) end
    assert(row.state=='frozen' and effects==0)
    m=restart()
    assert(m:remoteStatus(delivery).state=='frozen' and m:cargoStock().available==5)
end
-- A failed first removal can be ambiguous even with zero confirmed items.
-- An untouched batch can release its hold. An unknown one must retain it.
m=reserved()
stall='uncertain'
reject('uncertain',m:dispatchRemote(delivery))
m=restart()
local partial=assert(m:remoteStatus(delivery))
assert(partial.state=='frozen' and partial.processed==0 and partial.unknown==1)
assert(m:cargoStock().available==0 and effects==1)
print('PASS AWX2 recovery: cancelled and untouched holds released, uncertain first item stays held')

-- The durable intent may itself take the last second of validity.
for _,side in ipairs{'A','B'} do
    local h,permit
    if side=='A' then m=reserved();now,stall=now+299,'debit_pending'
    else
        m=fresh('B')
        grant(m)
        h,permit=claim(m)
        now,stall=now+14,'credit_pending'
    end
    if h then reject('expired',m:receiveRemote(h,permit))
    else reject('expired',m:dispatchRemote(delivery)) end
    assert(not stall and effects==0)
    local row=assert(restart():remoteStatus(delivery))
    assert(row.state=='frozen' and row.reason=='expired' and row.failed_index==1)
    assert(row.processed==0 and row.unknown==0 and row.remaining==5)
end
print('PASS AWX2 recovery: order and permit expire during intent, no physical call or unknown item')

-- The first notification tick encounters a transient read failure. Recovery
-- must not require another visit to the status screen or re-entering the map.
local function tick()
    now=now+1
    assert(table.remove(queue,1),'missing notification retry')()
end
-- A durable freeze must reach the other side even while the local site
-- refuses to release its untouched cargo hold. Retry cleanup on a later audit.
m=reserved()
local save=dfhack.persistent.saveSiteData
dfhack.persistent.saveSiteData=function(k,v)
    if k=='anvilweave.cargo/v1/holds' then error('hold write failed') end
    return save(k,v)
end
local frozen=m:freezeRemote(delivery)
tick()
assert(box.freeze and box.freeze:find(delivery,1,true),'cargo cleanup blocked the freeze notice')
assert(frozen and frozen.notice and m:cargoStock().available==0)
box.frozen=issue(m,'frozen')
tick()
assert(not box.freeze and not box.frozen and not m:remoteStatus(delivery).notice)
assert(m:cargoStock().available==0 and effects==0)
dfhack.persistent.saveSiteData=save
m=restart()
assert(m:remoteStatus(delivery).state=='frozen')
assert(m:cargoStock().available==5 and effects==0)
print('PASS AWX2 recovery: site cleanup failure does not block freeze or ACK, later audit releases hold')

for _,name in ipairs{'remote','batch'} do
    m=reserved()
    assert(m:freezeRemote(delivery).notice)
    busy=name
    tick()
    busy=nil
    for _=1,4 do if not box.freeze then tick() end end
    assert(box.freeze:match('^AWX2|freeze|') and box.freeze:find(delivery,1,true))
    box.frozen=issue(m,'frozen')
    tick()
    assert(not box.freeze and not box.frozen and not m:remoteStatus(delivery).notice)
    assert(not restart():remoteStatus(delivery).notice and effects==0)
end
print('PASS AWX2 recovery: transient AWX1/AWX2 ledger contention, automatic freeze and durable ACK')

m=fresh('B')
local sibling=random()
grant(m)
grant(m,sibling)
assert(m:approveRemote(sibling,tiles))
assert(m:freezeRemote(delivery).state=='frozen')
reject('frozen',m:remoteRequest(sibling,'claim'))
assert(effects==0)
print('PASS AWX2 recovery: sibling freezes after approval, before the exclusive claim')

m=fresh('B')
local first=grant(m)
now=now+290
grant(m)
now=now+7
assert(m:importRemoteCargo(first,body).state=='granted')
local h,permit=claim(m)
now=now+4
assert(m:receiveRemote(h,permit).state=='credited' and effects==5)
reject('approval_required',m:receiveRemote(h,permit))
assert(restart():verifyRemote(delivery).state=='complete' and effects==5)
print('PASS AWX2 recovery: delayed grant cannot shorten renewal or duplicate receipt')
