-- In a disposable paused fortress, run with "test-copy start [reaction_code]".
-- Let a workshop make something and a RAW reaction finish, then use "test-copy check".
local confirm, action, code = ...
assert(confirm=='test-copy' and df.global.pause_state and dfhack.isSiteLoaded(), 'Use a paused test copy')
local aw = reqscript('anvilweave')
assert(aw.INDUSTRY_API==1)
local a, b = aw.mod('aw_industry_probe_a'), aw.mod('aw_industry_probe_b')
local function cleanup()
    a:clear()
    b:clear()
    for _, key in ipairs({'probe','events','products','last','output','filtered','created','changed','matched','holder','duplicate'}) do
        a:delete(key)
        b:delete(key)
    end
end

if action=='check' then
    local probe = assert(a:get('probe'), 'Run start first')
    local jobs, events = a:get('events',0), a:get('products',0)
    assert(jobs>0 and b:get('events',0)==jobs, 'Wait for a manufacturing job')
    assert(events>0 and b:get('products',0)==events, 'Wait for a RAW reaction product')
    assert(not b:get('duplicate'), 'Output ID counted twice')
    assert(a:get('holder') and b:get('last').job_id>=0, 'No workshop job observed')
    assert(a:get('created',0)>0, 'Wait for an item creation')
    if probe.code then
        assert(a:get('filtered',0)>0 and a:get('matched',0)>0, 'Wait for '..probe.code)
    end
    local output = b:get('output')
    print(('PASS: %d production jobs, %d product events, %d item events, %d building changes'):format(
        jobs, events, a:get('created',0), a:get('changed',0)))
    print(('Last reaction %s, %d inputs, output IDs %s'):format(
        output.reaction, #output.input_ids, table.concat(output.output_ids,',')))
    cleanup()
    return
end
assert(action=='start', 'Specify start or check')
assert(not a:get('probe'), 'Probe already started')
local drinks = a:items{type='DRINK'}
local quantity, stacks = a:countItems{type='drink'}
local sum = 0
for _, obj in ipairs(drinks) do sum = sum + obj:getStackSize() end
assert(quantity==sum and stacks==#drinks and stacks>0, 'Need at least one drink')
local info = a:itemInfo(drinks[1])
local mat = a:material(info.id)
assert(mat.token==info.material and a:material(mat.token).type==mat.type)
assert(info.type=='DRINK' and a:item(info).id==info.id and info.pos.x)
assert(a:items{type='DRINK',material=mat.token,minQuality=info.quality,limit=1}[1].id==info.id)
assert(not a:item(2147483647) and not a:material('UNKNOWN_TEST_MATERIAL'))
local workshops = a:buildings{type='Workshop',complete=true}
local shop = a:buildingInfo(assert(workshops[1], 'Need a completed workshop'))
assert(shop.complete and shop.type=='Workshop' and a:building(shop.id).id==shop.id)
assert(a:buildingAt(shop.pos).id==shop.id and #a:buildings{type=shop.type,subtype=shop.subtype,limit=1}==1)
assert(not a:buildingAt{x=-1,y=0,z=0})
print(('PASS: %d drinks in %d stacks, first material %s, %d workshops'):format(
    quantity,stacks,mat.token,#workshops))

local function inc(client, key)
    client:set(key, client:get(key,0)+1)
end
a:set('probe',{code=code or false})
a:onProduction('same',function(e)
    inc(a,'events')
    e.job_id = -1
end)
b:onProduction('same',function(e)
    assert(e.job_id>=0 and e.job)
    inc(b,'events')
    b:set('last',e)
end)
a:on('reaction.product','same',function(e)
    inc(a,'products')
    e.output_ids[1] = -1
end)
local seen = {}
b:on('reaction.product','same',function(e)
    assert(e.output_ids[1]>=0 and e.reaction)
    for _, id in ipairs(e.output_ids) do
        if seen[id] then b:set('duplicate',id) end
        seen[id] = true
    end
    inc(b,'products')
    b:set('output',e)
end)
if code then
    a:onReaction('specific',code,function(e)
        assert(e.reaction==code)
        inc(a,'filtered')
    end)
    a:onProduction('specific',{job='CustomReaction',reaction=code},function(e)
        assert(e.reaction==code and e.job=='CustomReaction')
        inc(a,'matched')
    end)
end
a:on('job.completed','raw',function(job)
    local holder = a:jobBuilding(job)
    if holder and holder:getType()==df.building_type.Workshop then a:set('holder',holder.id) end
end)
for event, key in pairs({['item.created']='created',['building.changed']='changed'}) do
    a:on(event,'same',function(id)
        assert(math.type(id)=='integer' and id>=0)
        inc(a,key)
    end)
end
print('Unpause until production finishes, then pause and rerun with test-copy check.')
