-- The service messages and public key are fixed vectors. Only the game host,
-- clock and session entropy are simulated. Use actual Ed25519 and file commits.
local root=assert(os.getenv('AW_VECTOR_ROOT')):gsub('\\','/')
assert(root:match('/dist/remote%-1450/awx%-vectors%-%x+$'))
local scripts=assert(os.getenv('AW_VECTOR_CORE')):gsub('\\','/')..'/scripts_modinstalled/'
local api=assert(package.loadlib(assert(os.getenv('AW_VECTOR_DLL')),'luaopen_awrelay'))()
assert(api.api==1)
local file=assert(io.open(root..'/vectors.txt','r'))
local service,kid,public,seconds,manifest=file:read('l'):match('^(%S+) (%S+) (%x+) (%d+) (%x+)$')
local now=assert(tonumber(seconds))
local fixtures={request={},service={},mismatch={},reject={}}
for line in file:lines() do
    local group,label,hex=line:match('^(%a+) ([%a_]+) (%x+)$')
    local raw=hex:gsub('%x%x',function(s) return string.char(tonumber(s,16)) end)
    if group=='reject' then table.insert(fixtures.reject,{raw,label})
    else fixtures[group][label]=raw end
end
file:close()
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(scripts..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local wire=reqscript('internal/anvilweave/wire')
assert(wire.MANIFEST==manifest)
local trust={service=service,kid=kid,public=public,verify=api.verify}
local signed=fixtures.service
local parsed={}
local replies,requests,badRoutes=0,0,0
for kind,text in pairs(signed) do
    local m=assert(wire.verify(trust,text,now))
    assert(m.kind==kind)
    parsed[kind]=m
    replies=replies+1
end
for kind,text in pairs(fixtures.request) do
    local session,mid=text:match('|(%x+)|(%x+)|%-$')
    assert(wire.request({kid=kid,session=session},parsed.order,kind,now,mid)==text)
    assert(not wire.verify(trust,text,now))
    requests=requests+1
end
for field,text in pairs(fixtures.mismatch) do
    local m=assert(wire.verify(trust,text,now))
    assert(m[field]~=parsed.grant[field] and wire.route(m)~=wire.route(parsed.grant))
    badRoutes=badRoutes+1
end
local wire_codes={
    protocol_version='protocol_version',invalid_message='invalid_wire',wrong_service='untrusted',
    untrusted_key='untrusted',invalid_manifest='invalid_manifest',expired='expired',
    not_yet_valid='expired',invalid_id='invalid_wire',invalid_direction='invalid_wire',
    wrong_endpoint='invalid_wire',invalid_state='wrong_state',wrong_kind='wrong_state'}
local rejection={}
for i,pair in ipairs(fixtures.reject) do
    local m,reason=wire.verify(trust,pair[1],now)
    local expected=wire_codes[pair[2]]
    if pair[2]=='bad_signature' then
        expected=pair[1]:find('[^!-~]') and 'invalid_wire' or 'invalid_signature'
    elseif pair[2]=='invalid_time' then
        local issued=pair[1]:match('|(%d+)|%d+|%x+|%x+|%x+$')
        expected=issued and issued:sub(1,1)=='0' and 'invalid_wire' or 'expired'
    end
    assert(not m and expected and reason==expected,'unexpected result for negative vector '..i)
    rejection[i]=reason
end
assert(replies==6 and requests==5 and #rejection==19 and badRoutes==4)
local elapsed,reason=wire.verify(trust,signed.permit,parsed.permit.expires)
assert(not elapsed and reason=='expired')
local revoked=copy(trust)
revoked.kid='superseded'
local old,why=wire.verify(revoked,signed.grant,now)
assert(not old and why=='untrusted')
print('PASS AWX1 vectors: 6 signed, 5 authenticated requests, 19 rejected, 4 valid signatures on mismatched routes')

local id,owner=parsed.grant.delivery,parsed.grant.mod
local function installation(slot,endpoint,fortress)
    local base=root..'/'..slot
    assert(api.lock(base))
    return {base=base,endpoint=endpoint,fortress=fortress,records={},items={},localLog='',
            removes=0,creates=0,online=true,supported=true}
end
local A=installation('source',parsed.order.sender,parsed.order.source)
local B=installation('target',parsed.order.recipient,parsed.order.target)
local C=installation('copy',B.endpoint,B.fortress)
local D=installation('elsewhere','other',('9'):rep(64))
local pos={x=4,y=2,z=1}
for i=1,10 do A.items[i]={x=i,y=2,z=1} end
local map
local function ready() return map~=nil end
local function read_log(base)
    local f=io.open(base..'/anvilweave-remote-v1.log','rb')
    local text=f and assert(f:read('a')) or ''
    if f then f:close() end
    assert(api.check(base,text))
    return text
end
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
df={global={world={frame_counter=0}}}
local errors={}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,
    world={isFortressMode=ready},printerr=function(msg) errors[#errors+1]=msg end,
    persistent={
        getSiteData=function(k) return copy(map.records[k]) end,
        saveSiteData=function(k,v) map.records[k]=copy(v) end,
    }}
modules['internal/anvilweave/host-relay']={
    active=function() return false end,clock=function() return now end,
    connect=function(mod,fortress)
        local w=map
        -- Substitute the local fortress address with the static vector address.
        -- Ordinary local inventory still uses the actual AW identity routine.
        assert(#fortress==64)
        return {service=service,kid=kid,public=public,verify=api.verify,mode='test',
            base=w.base,endpoint=w.endpoint,fortress=w.fortress,online=w.online,
            stamp=w.base,delivery=mod~='messenger',
            read=function() return read_log(w.base) end,
            append=function(old,line) return api.commit(w.base,old,line) end,
            random=function()
                local token=table.remove(w.entropy,1)
                return token or api.random()
            end}
    end}
modules['internal/anvilweave/host-ledger']={
    available=function() return true end,
    read=function() return map.localLog end,
    append=function(line) map.localLog=map.localLog..line;return true end}
modules['internal/anvilweave/host-delivery']={
    supported=function() return map.supported end,
    identity=function() return {world=map.fortress,site=7} end,
    material=function() return true end,
    bars=function()
        local ids={}
        for n in pairs(map.items) do ids[#ids+1]=n end
        return ids
    end,
    inspect=function(n,export)
        local item=map.items[n]
        if not item then return nil,'missing' end
        if item.busy then return nil,'busy' end
        if export and item.embargo then return nil,'embargo' end
        return {id=n,fingerprint='bar-'..n,pos={x=item.x,y=item.y,z=item.z}}
    end,
    destination=function(tile)
        if map.obstructed or tile.x<1 then return nil,'invalid_destination' end
        return true
    end,
    remove=function(n,export)
        assert(export and map.items[n])
        map.removes=map.removes+1
        map.items[n]=nil
        return true
    end,
    create=function(tile)
        map.creates=map.creates+1
        map.items[80+map.creates]=copy(tile)
        return 80+map.creates
    end}
local aw=reqscript('anvilweave')
assert(aw.API==1 and aw.DELIVERY_API==1 and aw.REMOTE_API==1)
aw.register(owner,{version='1.0.0',lifecycle={start=function() end}})
aw.register('other_mod',{version='1.0.0'})
aw.register('messenger',{version='1.0.0'})
local function enter(w,...)
    if map then
        map=nil
        dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
    end
    map=w
    w.entropy={...}
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    local m=aw.mod(owner)
    assert(m:relayStatus().remote)
    return m
end
local function refuse(code,value,reason)
    assert(value==nil and reason==code,('expected %s, got %s %s'):format(code,tostring(value),tostring(reason)))
end
local a=enter(A,parsed.order.session)
assert(a:deliveryStock().total==10)
refuse('wrong_binding',a:importRemote(signed.grant))
refuse('permission_denied',aw.mod('messenger'):bindRemote(signed.order,4))
A.supported=false
refuse('unsupported_host',a:bindRemote(signed.order,4))
assert(A.removes==0 and read_log(A.base)=='')
A.supported=true
local bound=assert(a:bindRemote(signed.order,4))
assert(bound.state=='reserved' and #bound.operation<=96)
assert(a:bindRemote(signed.order,4).operation==bound.operation)
refuse('operation_conflict',a:bindRemote(signed.order,5))
refuse('operation_conflict',a:dispatchItem(bound.operation))
refuse('operation_conflict',a:cancelDelivery(bound.operation))
A.items[4].x=10
refuse('moved',a:dispatchRemote(id))
A.items[4].x,A.items[4].busy=4,true
refuse('busy',a:dispatchRemote(id))
A.items[4].busy,A.items[4].embargo=nil,true
refuse('embargo',a:dispatchRemote(id))
A.items[4].embargo=nil
assert(A.removes==0 and a:deliveryStock().total==10)
assert(a:dispatchRemote(id).state=='debited')
assert(a:dispatchRemote(id).state=='debited')
refuse('save_required',a:verifyRemote(id))
refuse('wrong_state',a:remoteRequest(id,'debit'))
a=enter(A)
assert(a:verifyRemote(id).state=='released')
assert(a:remoteRequest(id,'debit'):match('^AWX1|debit|'))
assert(A.removes==1 and a:deliveryStock().total==9)
local d=enter(D)
refuse('wrong_binding',d:importRemote(signed.grant))
assert(read_log(D.base)=='' and D.creates==0)

local b=enter(B)
refuse('wrong_binding',aw.mod('other_mod'):importRemote(signed.grant))
refuse('wrong_state',b:importRemote(fixtures.request.debit))
refuse('approval_required',b:receiveRemote({},signed.permit))
for i,pair in ipairs(fixtures.reject) do refuse(rejection[i],b:importRemote(pair[1])) end
assert(b:checkRemote(signed.grant,pos).kind=='grant')
assert(read_log(B.base)=='' and B.creates==0 and not next(B.records))
local initially=assert(b:importRemote(signed.grant))
assert(initially.state=='granted' and initially.operation==bound.operation)
assert(b:importRemote(signed.grant).state=='granted')
local before_collision=read_log(B.base)
for _,field in ipairs{'mod','recipient','target'} do
    refuse('operation_conflict',b:importRemote(fixtures.mismatch[field]))
    assert(read_log(B.base)==before_collision and not b:remoteStatus(id).conflict)
end
refuse('operation_conflict',b:importRemote(fixtures.mismatch.direction))
for i,pair in ipairs(fixtures.reject) do refuse(rejection[i],b:importRemote(pair[1])) end
local valid=assert(b:remoteStatus(id))
assert(valid.state=='granted' and valid.conflict=='operation_conflict' and valid.operation==bound.operation)
refuse('wrong_binding',aw.mod('other_mod'):approveRemote(id,pos))
refuse('invalid_destination',b:approveRemote(id,{x=0,y=1,z=2}))
assert(B.creates==0 and not next(B.records))
print('PASS independent ledgers, sender guards, wrong endpoint/mod, operation and direction collisions, preserved authorization')

local old=assert(b:approveRemote(id,pos))
assert(b:remoteRequest(id,'claim'))
aw.stop(owner)
aw.restart(owner)
b=aw.mod(owner)
refuse('approval_required',b:receiveRemote(old,signed.permit))
old=assert(b:approveRemote(id,pos))
assert(b:remoteRequest(id,'claim'))
local c=enter(C,api.random(),parsed.permit.message)
assert(c:importRemote(signed.grant))
local competing=assert(c:approveRemote(id,pos))
assert(c:remoteRequest(id,'claim'))
refuse('claim_required',c:receiveRemote(competing,signed.permit))
assert(C.creates==0 and c:deliveryStock().total==0)
assert(not pcall(b.receiveRemote,b,old,signed.permit))
b=enter(B,parsed.permit.session,parsed.permit.message)
refuse('approval_required',b:receiveRemote(old,signed.permit))
local handle=assert(b:approveRemote(id,pos))
refuse('claim_required',b:receiveRemote(handle,signed.permit))
assert(b:remoteRequest(id,'claim')==fixtures.request.claim)
refuse('approval_required',aw.mod('other_mod'):receiveRemote(handle,signed.permit))
B.online=false
refuse('offline',b:receiveRemote(handle,signed.permit))
B.online=true
refuse('approval_required',b:receiveRemote(handle,signed.permit))
-- Restore the signed test vector's deterministic session/nonce in a fresh test.
b=enter(B,parsed.permit.session,parsed.permit.message)
handle=assert(b:approveRemote(id,pos))
assert(b:remoteRequest(id,'claim')==fixtures.request.claim)
B.obstructed=true
refuse('invalid_destination',b:receiveRemote(handle,signed.permit))
B.obstructed=false
assert(B.creates==0 and b:deliveryStock().total==0)
assert(b:receiveRemote(handle,signed.permit).state=='credited')
assert(not b:receiveRemote(handle,signed.permit))
refuse('save_required',b:verifyRemote(id))
refuse('wrong_state',b:remoteRequest(id,'receipt'))
assert(B.creates==1 and b:deliveryStock().total==1)
b=enter(B)
assert(b:verifyRemote(id).state=='complete')
assert(b:remoteRequest(id,'receipt'):match('^AWX1|receipt|'))
assert(b:importRemote(signed.grant).state=='complete' and B.creates==1)
assert(B.localLog=='' and A.localLog~='')
a=enter(A)
assert(a:importRemote(signed.confirmed).state=='confirmed')
assert(a:importRemote(signed.confirmed).state=='confirmed')
assert(a:importRemote(signed.status).server=='complete')
assert(a:deliveryStock().total==9 and A.removes==1)
assert(a:importRemote(signed.frozen).state=='frozen')
refuse('frozen',a:dispatchRemote(id))
assert(a:deliveryStock().total==9 and A.removes==1 and B.creates==1)
assert(#errors==0,table.concat(errors,'\n'))
print('PASS copied session, stale handles, offline/blocked destination, single debit and credit, signed confirmation and freeze')
print('PASS AWX1 signed state machine')
