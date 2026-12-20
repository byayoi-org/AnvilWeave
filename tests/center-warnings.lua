-- Real registration, live warning producers and manager routes. Only the host
-- and its existing key bindings are simulated. Queries may not rebind keys.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,loaded,scans,calls={},false,0,0
local function ready() return loaded end
local function forbidden()
    calls=calls+1
    error('UI summary executed a callback or a write')
end
local function bindings()
    scans=scans+1
    return {{spec='Ctrl-J',command='gui/launcher --private-args'}}
end
dfhack={isMapLoaded=ready,isSiteLoaded=ready,onStateChange={},printerr=error,
    world={isFortressMode=ready},
    persistent={getSiteData=function(_,default) return default end,
        saveSiteData=forbidden,deleteSiteData=forbidden},
    hotkey={listAllKeybinds=bindings,listActiveKeybinds=forbidden,
        addKeybind=forbidden,removeKeybind=forbidden}}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local model=reqscript('internal/anvilweave/center-index')
local catalog=reqscript('internal/anvilweave/catalog')
local function clients(count,warnings)
    local before=scans
    local home=model.snapshot()
    assert(scans-before<=1,'hotkeys must be inspected once for all owners')
    assert(home.registered==count and home.warnings==warnings)
    local filters=home.groups[1].filters
    assert(#filters[2].rows==count)
    local sum=0
    for _,r in ipairs(filters[4].rows) do
        assert(r.page=='diagnostics' and r.state=='WARNING')
        sum=sum+r.warnings
    end
    assert(sum==warnings)
    local mods,label=catalog.content{id='mods'}
    assert(#mods==count+1 and label==('%d registered     0 blocked     %d warnings'):format(count,warnings))
    assert(mods[1].summary.registered==count and mods[1].summary.warnings==warnings)
    local _,heading=catalog.content{id='diagnostics'}
    assert(heading:find(('%d warnings   %d registered'):format(warnings,count),1,true))
    local report=aw.diagnostics()
    assert(report.registered==count+1 and report.warnings==warnings,'API still includes AW')
    assert(calls==0)
    return home,mods
end

clients(0,0)
aw.register('alpha',{version='1.0.0'})
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local alpha=aw.mod('alpha')
alpha:option('enabled',{default=true},forbidden,forbidden)
for _,key in ipairs{'first','second','third'} do
    assert(alpha:hotkey(key,'Ctrl+J',forbidden).state=='conflict')
end
local home,mods=clients(1,3)
local warning=home.groups[1].filters[4].rows[1]
assert(warning.owner=='alpha' and warning.warnings==3)
assert(home.groups[1].filters[2].rows[1].state=='WARNING')
local scoped,heading=catalog.content({id=warning.page},warning.owner)
assert(#scoped==3 and heading:find('1 registered',1,true))
for _,item in ipairs(scoped) do
    assert(item.owner=='alpha' and item.issue.code=='hotkey_conflict' and item.action=='Hotkeys')
end
assert(mods[1].id=='alpha' and mods[1].state=='WARNING' and #mods[1].report.warnings==3)
assert(not mods[1].detail:find('private-args',1,true))
assert(#aw.diagnose()[1].warnings==0,'UI summaries must not change the registry')
mods[1].report.warnings[1]='foreign'
alpha:removeHotkey('first')
local _,fresh=clients(1,2)
assert(fresh[1].report.warnings[1]~='foreign')

-- A legacy client can report a real conflict without declaring itself.
local legacy=aw.mod('legacy')
assert(legacy:hotkey('old','Ctrl+J',forbidden).state=='conflict')
local legacy_home=clients(1,3)
local other=legacy_home.groups[1].filters[4].rows[2]
assert(other.owner=='legacy' and other.warnings==1)
assert(catalog.content({id=other.page},other.owner)[1].hotkey_id=='legacy/old')
aw.register('reader',{version='1.0.0',optional={alpha='^2.0.0'},
    compatibility={features={extra={lua={'dfhack.absent'}}}}})
clients(2,5)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
clients(2,2)
print('PASS unified client counts, grouped runtime warnings, passive queries, legacy owners and map unload')
