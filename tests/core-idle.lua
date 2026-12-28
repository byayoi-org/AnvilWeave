-- Exercise the same guards DFHack consults before drawing, updating, or forwarding input.
local scripts='mod/anvilweave/scripts_modinstalled/'
local modules={}
local function load_module(key)
    local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
    assert(loadfile(scripts..key..'.lua','t',env))()
    return env
end
function reqscript(key)
    if not modules[key] then modules[key]=load_module(key) end
    return modules[key]
end

local focus,count='dwarfmode/Default',0
local function match(expected)
    assert(expected=='dwarfmode/Default')
    count=count+1
    if not focus then error('no native screen') end
    return focus==expected
end
dfhack={gui={matchFocusString=match}}
package.loaded['plugins.overlay']={OverlayWidget={}}
function defclass()
    local class={}
    function class.ATTRS(t) for k,v in pairs(t) do class[k]=v end end
    return class
end
local drawing,translating=false,false
local prefix='internal/anvilweave/'
modules[prefix..'launcher']={}
modules[prefix..'render']={visible=function() return drawing end,input_active=function() return false end}
modules[prefix..'glyphs']={visible=function() return translating end}
local layers=load_module('anvilweave-render').OVERLAY_WIDGETS.layers
local banner=load_module('anvilweave-text').OVERLAY_WIDGETS.translations
assert(layers.viewscreens=='dwarfmode' and banner.viewscreens=='dwarfmode')
for _=1,10000 do assert(not layers.active() and not layers.visible() and not banner.visible()) end
assert(count==0)
drawing=true
assert(layers.visible() and not banner.visible() and count==1)
translating=true
focus='dwarfmode/Options'
assert(not layers.visible() and not banner.visible() and count==3)
focus='dwarfmode/Default'
assert(layers.visible() and banner.visible() and count==5)
focus=nil
assert(not layers.visible() and not banner.visible() and count==7)
dfhack.gui.matchFocusString=nil
assert(not layers.visible() and not banner.visible())

local host=reqscript(prefix..'host-units')
local reads={status=0,job=0}
local state={status={current_soul={}},job={current_job={id=3}}}
local unit=setmetatable({},{__index=function(_,k) reads[k]=reads[k]+1;return state[k] end})
assert(host.soul(unit)==state.status.current_soul and host.assigned(unit,{id=3}))
state.job,state.status=nil,nil
assert(not host.current_job(unit) and not host.soul(unit))
assert(reads.job==2 and reads.status==2)

modules={}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return true end
df={unit_action_type={Move=0,Job=6,JobRecover=15},global={world={frame_counter=0}}}
dfhack={units={getCitizens=function() return {} end},onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end}}
local pending
dfhack.timeout=function(_,_,f) assert(not pending);pending=f;return 1 end
dfhack.timeout_active=function(id) assert(id==1);pending=nil end
local aw=reqscript('anvilweave')
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local event='unit.move.step'
assert(not a:isListening(event,'mark'))
assert(not a:isListening('unit.job.change','mark') and not b:isListening(event,'mark'))
assert(not pcall(a.isListening,a,event,'bad key') and not pcall(a.isListening,a,'bad','mark'))
assert(not pcall(a.isListening,a,event,nil))
assert(not aw.behavior().active)
a:on(event,'mark',function() end)
assert(a:isListening(event,'mark') and not a:isListening('unit.move.start','mark'))
assert(not b:isListening(event,'mark') and a:isListening(event,'mark'))
a:off(event,'mark')
assert(not a:isListening(event,'mark') and not pending)
a:on(event,'mark',function() end)
assert(a:isListening(event,'mark') and pending)
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(a.isListening,a,event,'mark'))
assert(not aw.mod('alpha'):isListening(event,'mark') and not pending)
print('core-idle: passed')
