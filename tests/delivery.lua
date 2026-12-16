-- Separate save images, site records, and a persistent installation witness.
-- The fake item host can interrupt a mutation before the result reaches AW.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED=1,2,3
SC_PAUSED,SC_UNPAUSED=4,5
local cache,errors={},{}
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
local function world(name,n)
    local w={name=name,site=7,stock={},records={}}
    for i=1,n do w.stock[i]={x=i,mark='birth-'..i} end
    return w
end
local function count(w)
    local n=0
    for _ in pairs(w.stock) do n=n+1 end
    return n
end
local map,witness,writes,removes,creates=nil,'',0,0,0
local fault,unsupported
local function loaded() return map~=nil end
dfhack={isMapLoaded=loaded,isSiteLoaded=loaded,onStateChange={},world={isFortressMode=loaded},
    printerr=function(s) errors[#errors+1]=s end,persistent={
    getSiteData=function(k) return clone(map.records[k]) end,
    saveSiteData=function(k,v)
        writes=writes+1
        if fault=='write' then return false end
        map.records[k]=clone(v)
    end}}
df={global={world={frame_counter=0}}}
local adapter={
    supported=function() return not unsupported end,
    identity=function() return {world=map.name,site=map.site} end,
    material=function() if fault=='raw' then return nil,'material_unavailable' end return true end,
    bars=function() local ids={} for i in pairs(map.stock) do ids[#ids+1]=i end return ids end,
    inspect=function(id,export)
        local item=map.stock[id]
        if not item then return nil,'missing' end
        if item.reason then return nil,item.reason end
        if item.embargo and export then return nil,'embargo' end
        return {id=id,pos={x=item.x,y=1,z=2},fingerprint=item.mark}
    end,
    destination=function(pos)
        if pos.x<1 or pos.x>30 or fault=='tile' then return nil,'invalid_destination' end
        return true
    end,
    remove=function(id)
        removes=removes+1
        if fault=='before-remove' then error('interrupt') end
        map.stock[id]=nil
        if fault=='after-remove' then error('interrupt') end
        if fault=='debit-write' then fault='write' end
        return true
    end,
    create=function(pos)
        creates=creates+1
        if fault=='create' then return nil,'create_failed' end
        map.stock[92]={x=pos.x,mark='new'}
        if fault=='after-create' then error('interrupt') end
        if fault=='bad-product' then map.stock[92].reason='unsupported_item' end
        return 92
    end}
cache['internal/anvilweave/host-delivery']=adapter
cache['internal/anvilweave/host-ledger']={available=function() return true end,
    read=function() return witness end,
    append=function(line)
        if fault=='disk' or fault=='log-result' and line:find(' debited ',1,true) then return false end
        witness=witness..line
        return true
    end}
function reqscript(key)
    if not cache[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        cache[key]=env
    end
    return cache[key]
end
local aw=reqscript('anvilweave')
local function refused(why,result,reason,message)
    assert(result==nil and reason==why and type(message)=='string',('expected %s got %s %s'):format(
        why,tostring(result),tostring(reason)))
end
assert(aw.DELIVERY_API==1)
refused('no_fortress',aw.fortressIdentity())
for _,id in ipairs{'depot','quest'} do aw.register(id,{version='1.0.0'}) end
local function load(save)
    if map then map=nil;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED) end
    map=save
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    return aw.mod('depot'),aw.mod('quest')
end
local A,B=world('alpha',10),world('beta',0)
local b=load(B)
local target=assert(aw.fortressIdentity())
local m,q=load(A)
local source=assert(aw.fortressIdentity())
assert(source.id~=target.id and source.world~=target.world and source.site==target.site)
local pos={x=7,y=1,z=2}
local op='one'
A.stock[1].reason,A.stock[2].reason,A.stock[3].reason='busy','busy','forbidden'
A.stock[4].embargo=true
local inventory=assert(m:deliveryStock())
assert(inventory.total==10 and inventory.available==7 and m:deliveryStock(true).available==6)
assert(inventory.items[1].reason=='busy' and inventory.items[3].reason=='forbidden')
refused('embargo',m:inspectDelivery(4,true))
local form=assert(m:inspectDelivery(4)).manifest
assert(form.dimension==150 and form.objects==1 and form.units==1)
b=load(B)
assert(b:checkReceipt(form,pos))
local function bad(key,value,reason)
    local invalid=clone(form)
    invalid[key]=value
    refused(reason,b:checkReceipt(invalid,pos))
end
bad('format',2,'invalid_format')
bad('material','UNKNOWN','material_unavailable')
bad('units',0,'invalid_quantity')
bad('dimension',149,'invalid_quantity')
bad('objects',1/0,'invalid_quantity')
bad('objects',0/0,'invalid_quantity')
bad('wear',1,'invalid_manifest')
for _,key in ipairs{'script','pos','id','mat_index','decoration'} do bad(key,function() end,'invalid_manifest') end
refused('invalid_format',b:checkReceipt(setmetatable(form,{}),pos))
setmetatable(form,nil)
refused('invalid_destination',b:checkReceipt(form,{x=0,y=1,z=2}))
fault='raw'
refused('material_unavailable',b:checkReceipt(form,pos))
fault=nil
local ticket={owner='depot',operation=op,source=source.id,target=target.id,manifest=form}
refused('not_released',b:approveDelivery(ticket,pos))
refused('approval_required',b:receiveDelivery(ticket))
assert(not next(A.records) and not next(B.records) and writes==0 and #witness==0)
assert(not pcall(m.deliveryStock,m))
m,q=load(A)
unsupported=true
assert(not aw.fortressIdentity().writable)
refused('unsupported_host',m:reserveItem(op,4,target.id))
unsupported=false
refused('invalid_target',m:reserveItem(op,4,source.id))
refused('invalid_operation',m:reserveItem('../path',4,target.id))
refused('forbidden',m:reserveItem(op,3,target.id))
assert(q:reserveItem('tmp',4,target.id).soft)
refused('reserved',m:reserveItem(op,4,target.id))
assert(q:cancelDelivery('tmp').state=='cancelled' and q:cancelDelivery('tmp').state=='cancelled')
refused('cancelled',q:dispatchItem('tmp'))
assert(m:reserveItem(op,4,target.id).state=='reserved')
assert(m:reserveItem(op,4,target.id).state=='reserved')
refused('operation_conflict',m:reserveItem(op,5,target.id))
refused('operation_conflict',m:reserveItem(op,4,string.rep('c',64)))
refused('operation_conflict',m:reserveItem(op,4,target.id,true))
m:clear()
refused('reserved',q:reserveItem('lost',4,target.id))
local item=A.stock[4]
item.x=22;refused('moved',m:dispatchItem(op));item.x=4
item.mark='reused';refused('changed',m:dispatchItem(op));item.mark='birth-4'
item.reason='busy';refused('busy',m:dispatchItem(op));item.reason=nil
A.stock[4]=nil;refused('missing',m:dispatchItem(op));A.stock[4]=item
fault='disk'
refused('ledger_io',m:dispatchItem(op))
fault=nil
assert(removes==0 and count(A)==10)
local originalA,originalB=clone(A),clone(B)
local debit=assert(m:dispatchItem(op))
assert(not debit.ticket and debit.state=='debited' and m:dispatchItem(op).state=='debited')
refused('committed',m:cancelDelivery(op))
refused('save_required',m:verifyDelivery(op))
b=load(B)
refused('not_released',b:approveDelivery(ticket,pos))
m=load(A)
local verified=assert(m:verifyDelivery(op))
assert(verified.state=='released' and verified.ticket and m:dispatchItem(op).ticket)
assert(count(A)==9 and removes==1 and creates==0)
b,q=load(B)
refused('invalid_ticket',q:approveDelivery(ticket,pos))
local tampered=clone(ticket)
tampered.source=string.rep('a',64)
refused('operation_conflict',b:approveDelivery(tampered,pos))
local handle=assert(b:approveDelivery(verified.ticket,pos))
refused('approval_required',q:receiveDelivery(handle))
refused('approval_required',b:receiveDelivery(clone(handle)))
b:clear()
refused('approval_required',b:receiveDelivery(handle))
handle=assert(b:approveDelivery(verified.ticket,pos))
b=load(B)
refused('approval_required',b:receiveDelivery(handle))
handle=assert(b:approveDelivery(verified.ticket,pos))
fault='tile';refused('invalid_destination',b:receiveDelivery(handle));fault=nil
verified.ticket.operation='changed'
assert(b:receiveDelivery(handle).state=='credited')
assert(b:receiveDelivery(handle).state=='credited')
refused('save_required',b:verifyDelivery(op))
refused('operation_conflict',b:approveDelivery(ticket,{x=8,y=1,z=2}))
b=load(B)
assert(b:verifyDelivery(op).state=='complete')
assert(b:receiveDelivery(assert(b:approveDelivery(ticket,pos))).state=='complete')
assert(count(B)==1 and creates==1 and count(A)==9 and removes==1)
local completed=witness
witness=witness:sub(1,-3)
refused('ledger_corrupt',b:deliveryStatus(op))
witness=completed
b=load(clone(originalB))
refused('frozen',b:approveDelivery(ticket,pos))
assert(count(map)==0)
witness=completed
m=load(clone(originalA))
refused('frozen',m:dispatchItem(op))
b=load(B)
refused('frozen',b:deliveryStatus(op))
assert(removes==1 and creates==1)

-- Fault injection before and after physical mutation and site/log writes.
local function fresh()
    witness,fault='',nil
    A,B=world('alpha',10),world('beta',0)
    local origin=load(A)
    assert(origin:reserveItem(op,4,target.id))
    return origin
end
for _,mode in ipairs{'before-remove','after-remove','debit-write','write'} do
    m=fresh()
    local first=removes
    fault=mode
    assert(not m:dispatchItem(op))
    fault=nil
    local attempts=removes
    m=load(A)
    refused('uncertain',m:dispatchItem(op))
    refused('uncertain',m:verifyDelivery(op))
    assert(removes==attempts and removes-first<=1)
    b=load(B)
    refused('not_released',b:approveDelivery(ticket,pos))
end
m=fresh()
fault='log-result'
refused('ledger_io',m:dispatchItem(op))
fault=nil
m=load(A)
assert(m:verifyDelivery(op).ticket and count(A)==9)
for _,mode in ipairs{'after-create','bad-product','create'} do
    m=fresh()
    assert(m:dispatchItem(op))
    local t=assert(load(A):verifyDelivery(op)).ticket
    b=load(B)
    handle=assert(b:approveDelivery(t,pos))
    fault=mode
    assert(not b:receiveDelivery(handle))
    fault=nil
    local attempts=creates
    b=load(B)
    refused('uncertain',b:verifyDelivery(op))
    refused('uncertain',b:approveDelivery(t,pos))
    assert(creates==attempts and count(B)<=1)
end
m=fresh()
local fork=clone(A)
assert(m:dispatchItem(op))
local released=assert(load(A):verifyDelivery(op)).ticket
fork.records['anvilweave.delivery/v1']={corrupt=true}
load(fork)
b=load(B)
refused('frozen',b:approveDelivery(released,pos))
assert(count(B)==0)
m=fresh()
A.records['anvilweave.delivery/v1'].version=9
local old=writes
refused('corrupt_record',m:cancelDelivery(op))
assert(writes==old)
-- Managed stop invalidates the handle without stealing its persistent hold.
m=fresh()
local managed
aw.register('chain',{version='1.0.0',lifecycle={start=function(c) managed=c end}})
local original=managed
assert(original:reserveItem('managed',5,target.id).soft)
assert(aw.stop('chain').status=='stopped')
assert(not pcall(original.dispatchItem,original,'managed'))
refused('reserved',m:reserveItem('take',5,target.id))
assert(aw.restart('chain').status=='running')
assert(managed~=original and managed:deliveryStatus('managed').state=='reserved')
assert(managed:cancelDelivery('managed').state=='cancelled')
assert(aw.unregister('chain'))
assert(m:reserveItem('take',5,target.id).state=='reserved')

-- A local storage callback may inspect a shipment but cannot mutate the world.
local beforeCalls=removes
reqscript('internal/anvilweave/storage').callback('qa.record',function()
    refused('reentrant',m:dispatchItem(op))
end,{})
assert(removes==beforeCalls)
print('PASS delivery 10/7 and 9+1, replay, rollbacks, isolation, write/creation failures, crash windows')
