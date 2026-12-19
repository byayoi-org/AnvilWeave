-- Offline only. Pass the unpacked core directory and the sample helper.
local core,reader=...
assert(core and reader,'usage: lua repair-replay.lua <anvilweave directory> <repair-reader.lua>')
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function unloaded() return false end
dfhack={onStateChange={},isMapLoaded=unloaded,isSiteLoaded=unloaded,world={isFortressMode=unloaded},
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() return '53.18-r1' end,
    getOSType=function() return 'windows' end,printerr=error}
local modules={}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(core..'/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
assert(aw.API==1)
local example=setmetatable({dfhack_flags={module=true}},{__index=_G})
assert(loadfile(reader,'t',example))()
aw.register('orchard',{version='3.0.0'})
aw.register('press',{version='1.0.0',requires={orchard='^2.0.0'}})
aw.register('shop',{version='1.0.0',requires={press='*'}})
local r=assert(example.inspect({orchard='2.0.0'}))
assert(r.blocked==2 and not aw.check('shop','*') and aw.check('orchard','3.0.0'))
if aw.REPAIR_API==1 then
    local item=r.items[1]
    assert(r.mode=='advice' and #r.items==1 and item.target=='orchard')
    assert(item.direction=='downgrade' and #item.previews[1].restored==2)
else
    assert(r.mode=='basic' and #r.items==0)
end
aw.register('orchard',{version='2.0.0'})
assert(example.inspect().blocked==0 and aw.check('shop','*'))
print(('PASS independent reader  AW %s  %s  current blocks 2 -> 0 after test declaration replacement'):format(
    aw.VERSION,r.mode))

aw.register('orchard',{version='3.0.0'})
aw.register('mill',{version='3.0.0'})
aw.register('bakery',{version='1.0.0',requires={orchard='^2.0.0',mill='^2.0.0'}})
local joint=assert(example.compare({orchard='2.0.0',mill='2.0.0'}))
assert(joint.blocked==3 and not aw.check('bakery','*'))
if aw.REPAIR_PLANS_API==1 then
    local first=joint.plans[1]
    assert(joint.mode=='plans' and not joint.truncated and first.status=='recommended')
    assert(#first.steps==2 and #first.restored==3 and first.remaining==0)
    assert(aw.updateImpact(first.changes).counts.restored==3)
elseif aw.REPAIR_API==1 then
    assert(joint.mode=='advice' and #joint.items==2)
else
    assert(joint.mode=='basic')
end
print(('PASS independent combination reader  AW %s  %s'):format(aw.VERSION,joint.mode))
