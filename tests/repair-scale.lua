-- Offline scale and preview-budget regression. No wall-clock assumptions.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,touches={},0
local function unloaded() return false end
local function forbidden()
    touches=touches+1
    error('unexpected game or storage operation during repair advice')
end
dfhack={onStateChange={},isMapLoaded=unloaded,isSiteLoaded=unloaded,
    world={isFortressMode=unloaded},getDFVersion=function() return '53.18' end,
    getDFHackVersion=function() return '53.18-r1' end,getOSType=function() return 'windows' end,
    printerr=error,run_command=forbidden,run_command_silent=forbidden,timeout=forbidden,
    persistent={getSiteData=forbidden,saveSiteData=forbidden,deleteSiteData=forbidden}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end

local function unchanged(before,after)
    assert(#before==#after,'preview altered the number of registrations')
    for i,row in ipairs(before) do
        local other=after[i]
        assert(row.id==other.id and row.version==other.version and row.ok==other.ok,row.id)
        assert(table.concat(row.errors,'\n')==table.concat(other.errors,'\n'),row.id)
    end
    assert(touches==0)
end

local aw=reqscript('anvilweave')
-- Batch the declarations before registering the provider. This exercises the
-- real matcher without running a full lifecycle sync for each synthetic client.
local registry=reqscript('internal/anvilweave/registry')
local function client(i) return ('client_%04d'):format(i) end
for i=1,1000 do
    local id=client(i)
    assert(registry.declare(id,{version='1.0.0',requires={library='^2.0.0'}},'@'..id..'.lua'))
end
aw.register('library',{version='3.0.0'})
local before=aw.diagnose()
assert(#before==1002 and aw.check('library','3.0.0'))
local r=assert(aw.repairAdvice({library='2.0.0'}))
assert(not r.truncated and r.blocked==1000 and #r.items==1)
local item=r.items[1]
assert(item.code=='version' and item.target=='library')
assert(#item.affected==1000 and #item.rules==1000)
assert(#item.previews==1 and #item.previews[1].restored==1000)
for i=1,1000 do
    local id=client(i)
    assert(item.affected[i]==id and item.rules[i].id==id and item.previews[1].restored[i]==id,id)
    assert(not aw.check(id),'preview activated '..id)
end
unchanged(before,aw.diagnose())

-- Start with a clean registry. Each of the independent conflicts has two
-- possible isolation trials. Count the actual simulations as well as the rows.
modules={}
aw=reqscript('anvilweave')
local groups={}
for i=1,32 do
    local resource=('slot_%02d'):format(i)
    groups[resource]=true
    for _,suffix in ipairs{'_a','_b'} do
        aw.register(resource..suffix,{version='1.0.0',exclusive={resource}})
    end
end
before=aw.diagnose()
local impact=reqscript('internal/anvilweave/impact')
local effects,calls=impact.effects,0
impact.effects=function(...)
    calls=calls+1
    return effects(...)
end
r=assert(aw.repairAdvice())
impact.effects=effects
assert(r.truncated==true and #r.items==32 and r.blocked==64)
local previews=0
for _,group in ipairs(r.items) do
    assert(group.code=='exclusive' and groups[group.resource],'missing or repeated resource')
    groups[group.resource]=nil
    assert(#group.affected==2)
    previews=previews+#group.previews
end
assert(not next(groups))
assert(calls>0 and calls<=24 and previews==calls,'unexpected preview count: '..calls)
unchanged(before,aw.diagnose())
print('PASS 1000 dependent clients, 32 independent conflicts, bounded previews and registration isolation')
