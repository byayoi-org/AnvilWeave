-- Simulate DFHack's per-frame visibility gate and its independent update hook.
local scripts='mod/anvilweave/scripts_modinstalled/'
local state={config={},db={}}
local probes,reads,layout,measured=0,0,0,0
local onstate
local gui={}
function gui.compute_frame_rect(w,h,f)
    measured=measured+1
    local x,y=f.l or w-f.r-f.w,f.t or h-f.b-f.h
    return {x1=x,x2=x+f.w-1,y1=y,y2=y+f.h-1}
end
local overlay={get_state=function() return state end}
local modules={
    ['host-ui']={overlay=function() return overlay end,gui=function() return gui end},
    ['host-site']={loaded=function() return true end},
    ['host-events']={on_state=function(_,cb) onstate=cb end},
    hosts={in_fortress=function() return true end},
    data={read=function() reads=reads+1;return {} end,write=function() end},
    ['compat-watch']={pending=function(auto) assert(auto);probes=probes+1 end},
    registry={has_blocked=function() return false end},
    render={},['launcher-art']={},
}
local function reqscript(name)
    return assert(modules[name:match('[^/]+$')],name)
end
local function defclass()
    local c={}
    function c.ATTRS(attrs) for k,v in pairs(attrs) do c[k]=v end end
    return c
end
local function load(name)
    local env=setmetatable({reqscript=reqscript,defclass=defclass},{__index=_G})
    assert(loadfile(scripts..name..'.lua','t',env))()
    return env
end
local launcher=load('internal/anvilweave/launcher')
modules.launcher=launcher
local button=load('anvilweave-render').OVERLAY_WIDGETS.launcher
local parent={width=100,height=60}
button.frame_parent_rect=parent
button.frame.l,button.frame.t=button.default_pos.x-1,button.default_pos.y-1
assert(button.overlay_onupdate_max_freq_seconds==0.5 and button.visible())
for i=1,48 do
    state.config[i]={enabled=true}
    state.db[i]={widget={frame={w=4,h=3,l=20+i,t=0},viewscreens='dwarfmode',
        frame_parent_rect=parent,updateLayout=function() layout=layout+1 end}}
end
for i=1,100 do button:overlay_onupdate() end
assert(probes==100 and reads==1 and measured==49 and layout==0)
local peer=state.db[1].widget
local original=peer.frame
original.l=9
button:overlay_onupdate()
assert(measured==50 and layout==1 and peer.frame.t==4)
button:overlay_onupdate()
assert(measured==50 and layout==1)
-- Detect changes to the live anchor, retained frame, alignment and parent.
original.xalign=0.5
button:overlay_onupdate()
assert(measured==51)
button.frame.l=4
button:overlay_onupdate()
assert(layout==2 and peer.frame==original)
button.frame.l=9
button:overlay_onupdate()
assert(layout==3 and peer.frame.t==4)
local before=measured
parent.width=110
button:overlay_onupdate()
assert(measured==before+49)
assert(launcher.set('shown',false) and not button.visible() and peer.frame==original)
local prev=probes
before=measured
for i=1,10 do button:overlay_onupdate() end
assert(probes==prev+10 and measured==before and reads==1)
onstate('map_unloaded')
onstate('map_loaded')
assert(button.visible() and reads==2)
button:overlay_onupdate()
assert(measured==before+49 and peer.frame.t==4)
print('PASS idle launcher, geometry reuse and invalidation, hidden watch and map reload')
