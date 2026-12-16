-- Compatibility audit including the DFHack 53.17-r1 plug table, no native loads.
local loaded,ms,scans = false,0,0
local modules,output = {},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local header = 'Name                           State      Cmds Enabled \r\n'
local rows = 'eventful                       loaded        0 n/a     \r\n'..
             'autobutcher                    loaded        1 disabled\r\n'..
             'my-plugin                      unloaded      0 n/a     \r\n'
local listing,rc = header..rows,0
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={getSiteData=function(_,d) return d end},
    getDFHackVersion=function() return '53.17-r1' end,
    run_command_silent=function(command,...)
        assert(command=='plug' and select('#',...)==0)
        scans=scans+1
        return listing,rc
    end}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        os={clock=function() return ms/1000 end},
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local function code(id,expected)
    local r=aw.audit(id)
    assert(#r.issues==1 and r.issues[1].code==expected,expected)
    return r
end
assert(aw.AUDIT_API==1 and aw.PLUGIN_API==1 and aw.check('anvilweave','^1.13.0'))
assert(aw.audit().status=='partial' and aw.audit().coverage.timing=='outside_fortress')
assert(code('absent','unregistered').status=='fail' and not pcall(aw.audit,'bad/id'))
for _,name in ipairs({'../x','--all','x.dll','a b','a\n',';foo','x\\y',''}) do
    assert(not pcall(aw.pluginStatus,name))
end
assert(not pcall(aw.pluginStatus,'foo','*') and scans==0)
local r=aw.pluginStatus('eventful','53.17-r1')
assert(r.ok and r.loaded and r.enabled==nil and r.version_match)
r=aw.pluginStatus('autobutcher')
assert(r.ok and r.enabled==false)
assert(aw.pluginStatus('eventful','53.17-r2').code=='plugin_version')
assert(aw.pluginStatus('event').code=='plugin_missing')
assert(aw.pluginStatus('my-plugin').code=='plugin_unloaded')
listing=rows
assert(aw.pluginStatus('eventful').code=='plugin_unknown')
listing=header..'eventful ???'
assert(aw.pluginStatus('eventful').code=='plugin_unknown')
listing,rc=header..rows,1
assert(aw.pluginStatus('eventful').code=='plugin_unknown')
rc=0
local cmd=dfhack.run_command_silent
dfhack.run_command_silent=nil
assert(aw.pluginStatus('eventful').code=='plugin_unknown')
dfhack.run_command_silent=cmd
local function register(id,checks)
    aw.register(id,{version='1.0.0',plugin_checks=checks})
end
scans=0
for _,bad in ipairs({false,{['x.dll']={}},{x=true},{x={enable=true}},{x={enabled='yes'}},
    {x={optional=1}},{x={dfhack='latest'}}}) do
    assert(not pcall(register,'invalid',bad))
    code('invalid','invalid_declaration')
end
register('invalid')
local config={autobutcher={enabled=true},eventful={dfhack='53.17-r1'}}
register('one',config)
register('two',{eventful={},absent={optional=true}})
config.autobutcher.enabled=false
assert(aw.check('one') and #aw.diagnostics().issues==0 and scans==0)
r=aw.audit()
assert(scans==1 and #r.plugins==4 and r.errors==1 and r.warnings==1 and not r.ok)
assert(r.issues[1].code=='plugin_disabled' and r.issues[2].code=='plugin_missing')
r.plugins[1].require_enabled=false
assert(code('one','plugin_disabled').plugins[1].require_enabled)
r=code('two','plugin_missing')
assert(r.status=='warn' and r.ok and r.warnings==1)
listing=listing:gsub('disabled','enabled')
assert(aw.audit('one').ok and aw.audit('one').plugins[1].enabled)
register('two',{eventful={enabled=true}})
code('two','plugin_no_switch')
register('two')
aw.register('consumer',{version='1.0.0',requires={missing='*'}})
code('consumer','missing')
aw.register('consumer',{version='1.0.0',exclusive={'display'}})
aw.register('viewer',{version='1.0.0',exclusive={'display'}})
assert(code('consumer','exclusive').blocked==1)
register('viewer')
assert(load("aw.register('viewer',{version='1.0.0'})",'@other.lua','t',{aw=aw}))()
code('viewer','duplicate_id')
script('anvilweave','plugin','eventful','53.17-r1')
assert(output[#output]:match('loaded.*n/a.*OK'))
assert(not pcall(script,'anvilweave','plugin') and not pcall(script,'anvilweave','audit','one','extra'))

loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('one'),aw.mod('two')
assert(a:claim('draw',5) and not b:claim('draw',1))
r=aw.audit('one')
assert(r.status=='partial' and r.coverage.timing=='no_samples' and r.claims[1].waiting==1)
r.claims[1].owner='edited'
assert(aw.claims()[1].owner=='one' and not aw.profile())
local function fail()
    b:provide('bad',function() error('private details') end)
    assert(not a:call('two','bad'))
end
fail()
assert(code('two','callback_error').coverage.calls==0)
aw.profile('start')
fail()
r=code('two','callback_error')
assert(r.errors==1 and r.coverage.calls==1 and r.issues[1].message:match('2$'))
script('anvilweave','audit','two')
assert(not table.concat(output):find('private details') and table.concat(output):find('%[QUEUE%]'))
a:on('map.paused','slow',function() ms=ms+12 end)
dfhack.onStateChange.anvilweave(SC_PAUSED)
r=code('one','slow_callback')
assert(r.status=='warn' and r.ok and r.coverage.active and aw.profile())
aw.profile('stop')
assert(not code('one','slow_callback').coverage.active)
aw.profile('reset')
assert(aw.audit('two').status=='partial')
aw.profile('start')
b:provide('fast',function() ms=ms+1 end)
assert(a:call('two','fast') and aw.audit('two').status=='pass')
assert(#aw.audit('two').coverage.untimed==0 and aw.audit('one').coverage.untimed[1]=='one')
assert(load("aw.unregister('viewer')",'@other.lua','t',{aw=aw}))()
r=aw.audit()
assert(r.ok and r.status=='partial' and #r.coverage.untimed==r.registered-1)
script('anvilweave','audit')
assert(output[#output]:find('No timed callbacks for anvilweave,') and not output[#output]:find('two'))
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(aw.audit('two').status=='partial' and #aw.audit('one').claims==0)
print('AnvilWeave audit, plugin checks, timing coverage and failure deduplication passed')
