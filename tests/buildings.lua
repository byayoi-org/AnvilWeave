-- From the project root: lua tests/buildings.lua (Lua 5.3).
local function enum(...)
    local values = {_last_item=select('#', ...)-1}
    for i, name in ipairs({...}) do values[i-1], values[name] = name, i-1 end
    return values
end

local all, selected = {}, nil
local df = {
    global={world={buildings={all=all}}},
    building_type=enum('Workshop', 'Furnace', 'Civzone', 'Construction', 'Chair'),
    workshop_type=enum('Carpenters', 'Still', 'Custom'),
    furnace_type=enum('Smelter', 'Custom'),
    civzone_type=enum('MeetingHall'), construction_type=enum('Floor'),
    building={
        is_instance=function() return false end,
        find=function(id)
            for _, b in ipairs(all) do if b.id==id then return b end end
        end,
    },
    job={is_instance=function(_, obj) return type(obj)=='table' and obj.job_type ~= nil end},
    coord={is_instance=function() return false end},
}

local function add(kind, subtype, stage, custom)
    local b = {
        id=#all, centerx=10+#all, centery=5, z=1, jobs={},
        getType=function() return df.building_type[kind] end,
        getSubtype=function() return subtype end,
        getCustomType=function() return custom or -1 end,
        getBuildStage=function() return stage end,
        getMaxBuildStage=function() return 3 end,
    }
    all[#all+1] = b
    return b
end
local shop = add('Workshop', 0, 3)
local still = add('Workshop', 1, 1)
local furnace = add('Furnace', 0, 3)
local kiln = add('Furnace', 1, 2, 10)
local custom = add('Workshop', 2, 3, 20)
local zone = add('Civzone', 0, 3)
local floor = add('Construction', 0, 3)
local chair = add('Chair', -1, 3)
shop.jobs[1] = {job_type=1, holder=shop}
local lookups = 0
local env = setmetatable({df=df, dfhack_flags={module=true}, dfhack={
    gui={getSelectedBuilding=function(quiet) assert(quiet) return selected end},
    maps={isValidTilePos=function(x,y,z) return x<100 and y<100 and z<10 end},
    buildings={
        getName=function(b) return 'Building '..b.id end,
        findAtTile=function(x,y,z)
            lookups = lookups+1
            if x==10 and y==5 and z==1 then return shop end
        end,
    },
    job={getHolder=function(job) return job.holder end},
}}, {__index=_G})
function env.reqscript(key)
    local module=setmetatable({},{__index=env})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',module))()
    return module
end
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/buildings.lua', 't', env))()
local function rejects(fn, ...)
    assert(type(fn)=='function' and not pcall(fn, ...), 'expected rejection')
end

assert(env.building(0)==shop and env.building(100)==nil and env.buildingInfo(100)==nil)
assert(env.selectedBuilding()==nil)
selected = still
assert(env.selectedBuilding()==still)
assert(env.jobBuilding(shop.jobs[1])==shop and env.jobBuilding({job_type=1})==nil and env.jobBuilding(nil)==nil)
rejects(env.jobBuilding, {id=0})
for _, id in ipairs({-1, 0.5, 2147483648, '0', false, math.huge, 0/0}) do
    rejects(env.building, id)
    rejects(env.buildingInfo, id)
end
rejects(env.buildingInfo, {})

local info = env.buildingInfo(shop)
assert(env.building(info)==shop and env.building(shop)==shop)
assert(info.id==0 and info.type=='Workshop' and info.type_id==0 and info.name=='Building 0')
assert(info.subtype=='Carpenters' and info.subtype_id==0 and info.custom_id==-1)
assert(info.complete and info.stage==3 and info.max_stage==3 and info.job_count==1)
assert(info.pos.x==10 and info.pos.y==5 and info.pos.z==1 and env.buildingAt(info.pos)==shop)
assert(env.buildingAt({x=15,y=5,z=1})==nil)
for _, x in ipairs({-1, 100, 65546}) do assert(env.buildingAt({x=x,y=5,z=1})==nil) end
assert(lookups==2)
rejects(env.buildingAt, nil)
rejects(env.buildingAt, {x=1,y=2})
rejects(env.buildingAt, {x=1.5,y=2,z=1})
info.pos.x, info.name = 90, 'changed'
assert(shop.centerx==10 and env.buildingInfo(info).pos.x==10 and env.buildingInfo(0).name=='Building 0')
assert(not env.buildingInfo(still).complete and env.buildingInfo(kiln).custom_id==10)
assert(env.buildingInfo(zone).subtype=='MeetingHall' and env.buildingInfo(floor).subtype=='Floor')
assert(env.buildingInfo(chair).subtype==nil)

local function expect(filter, ...)
    local matches, expected = env.buildings(filter), {...}
    assert(#matches==#expected and matches~=all)
    for i, b in ipairs(expected) do assert(matches[i]==b) end
end
expect(nil, table.unpack(all))
expect({type='workSHOP', limit=2}, shop, still)
expect({subtype='carpenters'}, shop)
expect({subtype='Custom'}, kiln, custom)
expect({type='Furnace', complete=true}, furnace)
expect({type='Workshop', subtype='Still', complete=true})
expect({complete=false, limit=1}, still)
expect({complete=false}, still, kiln)
all = {}
df.global.world.buildings.all = all
expect({})
assert(env.buildingInfo(info)==nil)
for _, bad in ipairs({
    false, {typo=true}, {type=0}, {type='Nobody'}, {subtype=''}, {subtype=false},
    {type='Furnace', subtype='Still'}, {complete=1}, {limit=0}, {limit=0.5},
    {limit=2147483648}, {limit=math.huge},
}) do rejects(env.buildings, bad) end
print('AnvilWeave building tests passed')
