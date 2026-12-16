-- One offline transfer across two unrelated disposable worlds. The relay
-- transports only JSON, never a client, game object, command or Lua source.
local guard,phase,side=...
local function norm(p) return (p:gsub('\\','/'):gsub('/+$','')) end
local root=norm(dfhack.getDFPath())
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root:lower():match('^d:/appdataaa/temp/aw%-deliver%-1430%-f83b%-r[12]$'))
assert(root==norm(dfhack.filesystem.getBaseDir()) and df.global.init.media.flag.SOUND_OFF)
assert((side=='A' or side=='B') and norm(dfhack.getSavePath())==root..'/save/QA_'..side)
local aw=reqscript('anvilweave')
assert(aw.VERSION=='1.43.0' and aw.DELIVERY_API==1)
assert(aw.check('aw_depot') and aw.check('aw_quest'))
local m,q=aw.mod('aw_depot'),aw.mod('aw_quest')
local who=assert(aw.fortressIdentity())
assert(who.writable and who.site==(side=='A' and 1538 or 1598))
local op='qa-one-v1'
local json=require('json')
local function relay(key,value)
    local path=root..'/qa/aw-relay-'..key..'.json'
    if value then json.encode_file(value,path) end
    return assert(json.decode_file(path))
end
local function stock(n)
    local inventory=assert(m:deliveryStock())
    assert(inventory.total==n,'expected '..n..', got '..inventory.total)
    return inventory
end
local function rejected(expected,value,reason)
    assert(value==nil and expected==reason,'expected '..expected..', got '..tostring(reason))
end
local function current()
    return dfhack.persistent.getSiteDataString('anvilweave.delivery/v1')
end
local function floor()
    local file=debug.getinfo(1,'S').source:sub(2):gsub('fortress%-delivery.lua$','fortress-delivery-seed.lua')
    return assert(loadfile(file))('test-copy','pos',side)
end
local function command(cmd,match)
    local text,rc=dfhack.run_command_silent(cmd)
    assert(rc==0 and text:find(match,1,true),tostring(text))
end
if phase=='offer' then
    assert(side=='A')
    local before=current()
    local id=stock(10).items[1].id
    local item=assert(m:inspectDelivery(id,true))
    relay('offer',{source=who.id,world=who.world,manifest=item.manifest})
    assert(current()==before and stock(10).available==10)
elseif phase=='preview' then
    assert(side=='B')
    local before=current()
    local from=relay('offer')
    assert(from.world~=who.world and from.source~=who.id)
    local pos=floor()
    assert(m:checkReceipt(from.manifest,pos))
    for k,v in pairs{format=0,material='UNKNOWN',units=-1,dimension=149,id=1} do
        local manifest=relay('offer').manifest
        manifest[k]=v
        assert(not m:checkReceipt(manifest,pos))
    end
    local fake={owner='aw_depot',source=from.source,target=who.id,operation=op,manifest=from.manifest}
    rejected('not_released',m:approveDelivery(fake,pos))
    rejected('approval_required',m:receiveDelivery(fake))
    relay('destination',{target=who.id,world=who.world})
    assert(current()==before and stock(0).total==0)
elseif phase=='reserve' then
    assert(side=='A' and who.id==relay('offer').source)
    local target=relay('destination').target
    local id=stock(10).items[1].id
    local arg=' test '..id..' '..target
    command('aw-quest reserve'..arg,'aw_quest test reserved')
    command('aw-depot reserve'..arg,'refused reserved')
    command('aw-quest cancel test','aw_quest test cancelled')
    command('aw-depot reserve'..arg,'aw_depot test reserved')
    command('aw-quest reserve test2 '..id..' '..target,'refused reserved')
    command('aw-depot cancel test','aw_depot test cancelled')
    assert(m:reserveItem(op,id,target,true).soft and stock(10).available==9)
    rejected('reserved',q:reserveItem('conflict',id,target))
    rejected('operation_conflict',m:reserveItem(op,id,string.rep('a',64),true))
elseif phase=='debit' then
    assert(side=='A' and stock(10).available==9)
    assert(m:deliveryStatus(op).state=='reserved')
    local outcome,why= m:dispatchItem(op)
    assert(outcome,why)
    assert(outcome.state=='debited' and not outcome.ticket and m:dispatchItem(op).state=='debited')
    rejected('save_required',m:verifyDelivery(op))
    rejected('committed',m:cancelDelivery(op))
    stock(9)
elseif phase=='release' then
    assert(side=='A' and who.id==relay('offer').source)
    local result,why=m:verifyDelivery(op)
    assert(result,why)
    assert(result.state=='released' and result.ticket and m:dispatchItem(op).state=='released')
    assert(m:verifyDelivery(op).state=='released')
    relay('ticket',result.ticket)
    assert(stock(9).total==9)
elseif phase=='credit' then
    assert(side=='B' and who.id==relay('destination').target)
    stock(0)
    local pos=floor()
    local t=relay('ticket')
    local fake=relay('ticket')
    fake.manifest.units=2
    rejected('invalid_quantity',m:approveDelivery(fake,pos))
    rejected('invalid_ticket',q:approveDelivery(t,pos))
    rejected('approval_required',m:receiveDelivery(t))
    local handle=assert(m:approveDelivery(t,pos))
    local res,why=m:receiveDelivery(handle)
    assert(res,why)
    assert(res.state=='credited' and m:receiveDelivery(handle).item_id==res.item_id)
    rejected('save_required',m:verifyDelivery(op))
    assert(stock(1).items[1].id==res.item_id)
    -- Store the local tile separately from the portable ticket.
    relay('local-tile',pos)
elseif phase=='complete' then
    assert(side=='B')
    local result,why=m:verifyDelivery(op)
    assert(result,why)
    assert(result.state=='complete')
    local handle=assert(m:approveDelivery(relay('ticket'),relay('local-tile')))
    assert(m:receiveDelivery(handle).state=='complete')
    assert(stock(1).items[1].id==result.item_id)
    print('PASS durable receipt, one object, local id',result.item_id)
elseif phase=='audit' then
    local expected=side=='A' and 'released' or 'complete'
    assert(m:deliveryStatus(op).state==expected)
    if side=='A' then assert(m:dispatchItem(op).state=='released') end
    stock(side=='A' and 9 or 1)
elseif phase=='second-debit' then
    -- Independent crash branch, after archiving the verified 9 + 1 pair.
    assert(side=='A')
    local id=stock(9).items[1].id
    assert(m:reserveItem('credit-gap',id,relay('destination').target))
    assert(m:dispatchItem('credit-gap').state=='debited')
    stock(8)
elseif phase=='second-release' then
    assert(side=='A')
    relay('second',assert(m:verifyDelivery('credit-gap')).ticket)
    stock(8)
elseif phase=='credit-gap' then
    assert(side=='B')
    stock(1)
    local handle=assert(m:approveDelivery(relay('second'),floor()))
    local adapter=reqscript('internal/anvilweave/host-delivery')
    local create=adapter.create
    adapter.create=function(pos)
        local id,reason=create(pos)
        if id then error('QA interrupted after real creation, before result record') end
        return nil,reason
    end
    local result,reason=m:receiveDelivery(handle)
    adapter.create=create
    assert(not result and reason=='host_error')
    stock(2)
elseif phase=='credit-gap-check' then
    assert(side=='B')
    rejected('uncertain',m:approveDelivery(relay('second'),floor()))
    rejected('uncertain',m:verifyDelivery('credit-gap'))
    stock(1)
elseif phase=='interrupt' then
    -- QA only. Suspend the caller just after the real removal. The harness
    -- terminates this disposable process without saving its in-flight change.
    assert(side=='A')
    local row=stock(9).items[1]
    assert(m:reserveItem('interrupted',row.id,relay('destination').target))
    local adapter=reqscript('internal/anvilweave/host-delivery')
    local remove=adapter.remove
    adapter.remove=function(id,export)
        local ok,reason=remove(id,export)
        if ok then error('QA interrupted after real removal, before result record') end
        return nil,reason
    end
    local result,reason=m:dispatchItem('interrupted')
    adapter.remove=remove
    assert(not result and reason=='host_error')
    stock(8)
elseif phase=='interrupted' then
    assert(side=='A')
    rejected('uncertain',m:dispatchItem('interrupted'))
    rejected('uncertain',m:verifyDelivery('interrupted'))
    stock(9)
elseif phase=='rollback' then
    if side=='B' then
        rejected('frozen',m:approveDelivery(relay('ticket'),floor()))
        stock(0)
    else
        rejected('frozen',m:dispatchItem(op))
        stock(10)
    end
else
    error('Unknown delivery test phase')
end
print('PASS delivery',phase,side,who.world,who.site,m:deliveryStock().total,dfhack.getDFHackVersion())
