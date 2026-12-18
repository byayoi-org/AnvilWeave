-- Scoped plugin views should keep other owners and never execute a plugin.
local modules, lines, calls = {}, {}, 0
local inventory = 'Name State Cmds Enabled\nstock loaded 0 n/a\nsleep loaded 1 disabled\nspare unloaded 0 n/a\n'
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
dfhack={isMapLoaded=function() return false end,onStateChange={},
    getDFHackVersion=function() return '53.17-r1' end,
    getHackPath=function() return 'QA/hack' end,
    run_command_silent=function(command,...)
        assert(command=='plug' and select('#',...)==0)
        calls=calls+1
        return inventory,0
    end}
local function script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) lines[#lines+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or script(name)
    return modules[name]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local function page(id) return catalog.content({id='plugins'},id) end
local function register(id,checks)
    aw.register(id,{version='1.0.0',plugin_checks=checks})
end
assert(aw.PLUGIN_CENTER_API==1 and aw.check('anvilweave','^1.14.0'))
assert(not pcall(aw.plugins,'../x') and not pcall(script,'anvilweave','plugins','mod','more'))
assert(catalog.pages()[13].id=='plugins' and calls==0)
local all=aw.plugins()
assert(all.registered and all.available and all.complete and all.declared==0 and #all.plugins==3)
assert(all.plugins[1].name=='sleep' and all.plugins[1].level=='other' and calls==1)
assert(not aw.plugins('absent').registered and page('absent')[1].detail:find('not registered'))
assert(page('anvilweave')[1].detail:find('no declared'))
register('brew',{stock={dfhack='53.17-r1'},sleep={optional=true,enabled=true}})
register('meal',{stock={dfhack='53.17-r2'}})
register('cook',{unavailable={}})
calls=0
all=aw.plugins()
assert(calls==1 and #all.plugins==4 and all.declared==3 and all.errors==2 and all.warnings==1)
assert(all.plugins[1].name=='stock' and all.plugins[1].required_conflict and all.conflicts==1)
local r=aw.plugins('meal')
assert(#r.plugins==1 and #r.plugins[1].checks==2 and r.errors==1)
assert(r.plugins[1].checks[1].owner=='brew' and r.plugins[1].checks[2].code=='plugin_version')
r.plugins[1].checks[1].expected='edited'
assert(aw.plugins('meal').plugins[1].checks[1].expected=='53.17-r1')
local items=page('brew')
assert(#items==2 and items[1].state=='BLOCKED' and items[1].detail:find('meal'))
assert(items[2].state=='WARNING' and items[2].detail:find('plugin_disabled'))
assert(aw.check('meal') and aw.audit('brew').ok and not aw.audit('meal').ok)
register('meal',{stock={dfhack='53.17-r2',optional=true}})
r=aw.plugins('meal')
assert(r.conflicts==1 and not r.plugins[1].required_conflict and r.warnings==1 and r.errors==0)
script('anvilweave','plugins','meal')
local text=table.concat(lines,'\n')
assert(text:find('QA/hack') and text:find('brew') and text:find('optional') and not text:find('sleep'))
assert(aw.unregister('meal'))
inventory=inventory:gsub('disabled','enabled')
r=aw.plugins('brew')
assert(r.conflicts==0 and r.errors==0 and r.warnings==0 and r.plugins[1].enabled)
-- Duplicates must never make the last row win or poison unaffected plugins.
local original=inventory
local on,off,absent='brewery loaded 1 enabled\n','brewery loaded 1 disabled\n','brewery unloaded 0 n/a\n'
local rule={plugins={brewery={enabled=true}}}
aw.register('checker',{version='1.0.0',plugin_checks=rule.plugins,compatibility={features={brew=rule}}})
for _,extra in ipairs{on..absent,absent..on,off..on,on..off..on} do
    inventory=original..extra
    local p=aw.pluginStatus('brewery')
    assert(not p.ok and p.code=='plugin_unknown' and p.enabled==nil and not p.loaded)
    local result=aw.plugins('checker')
    assert(not result.complete and result.errors==1 and result.plugins[1].state=='unknown')
    assert(aw.pluginStatus('stock').ok and not aw.probe(rule).ok)
    assert(aw.compatibility('checker').degraded==1 and not aw.audit('checker').ok)
end
inventory=original..on..on
assert(aw.plugins('checker').complete and aw.audit('checker').ok and aw.unregister('checker'))
inventory=original
inventory=inventory..'malformed entry\n'
assert(not aw.plugins().complete and page()[1].detail:find('Incomplete'))
inventory=nil
assert(not aw.plugins().available and page()[1].detail:find('unavailable'))
assert(not modules['internal/anvilweave/manager'])
print('AnvilWeave plugin inventory, shared host constraints, scope and read-only refresh passed')
