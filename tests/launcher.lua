-- Exercise the real registry and button against simulated DFHack overlay slots.
local modules,site,reads,writes,refuse={},nil,0,0,false
local amber
local inputs,opened,quick,paints,binds,drawn,red=true,0,0,0,0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED=1,2,3,4
local function loaded() return site~=nil end
dfhack={onStateChange={},isMapLoaded=loaded,isSiteLoaded=loaded,world={isFortressMode=loaded},
    persistent={
        getSiteData=function(k) reads=reads+1;return site[k] end,
        saveSiteData=function(k,v)
            if refuse then return false end
            writes=writes+1;site[k]=v
        end,
    }}
local state={config={},db={}}
local gui={}
function gui.compute_frame_rect(w,h,f,xgap,ygap)
    assert(xgap==0 and ygap==0)
    local x,y=f.l or w-f.r-f.w,f.t or h-f.b-f.h
    return {x1=x,y1=y,x2=x+f.w-1,y2=y+f.h-1}
end
local host={
    gui=function() return gui end, input_allowed=function() return inputs end,
    overlay=function() return {get_state=function() return state end} end,
}
local prefix='internal/anvilweave/'
modules[prefix..'host-ui']=host
modules[prefix..'launcher-art']={
    resolve=function() binds=binds+1;return binds end,
    paint=function(_,atlas,hot,blocked,changed)
        amber=changed
        assert(atlas==binds)
        paints=paints+1;drawn=hot;red=blocked
    end,
}
modules[prefix..'manager']={show=function(page) assert(page=='home');opened=opened+1 end}
modules[prefix..'launcher-menu']={show=function() quick=quick+1 end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end

local l,registry=reqscript(prefix..'launcher'),reqscript(prefix..'registry')
registry.init('1.54.1')
local function change(s)
    site=s
    reqscript(prefix..'compat-watch').reset() -- runtime session boundary
    dfhack.onStateChange.anvilweave_launcher(s and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local layouts=0
local function peer(name,x,y,focus)
    local w={name=name,frame={l=x,t=y,w=4,h=3},viewscreens=focus or 'dwarfmode',
        frame_parent_rect={width=120,height=60}}
    function w:updateLayout() layouts=layouts+1 end
    state.db[name]={widget=w}
    state.config[name]={pos={x=x+1,y=y+1},enabled=true}
    return w
end
local w=peer('anvilweave-render.launcher',9,0,'dwarfmode/Default')
w.default_pos={x=10,y=1}
local mouse=0
function w:getMousePos() return mouse end
local function click(right) return l.input(w,right and {_MOUSE_R=true} or {_MOUSE_L=true}) end
local function paint()
    l.update(w)
    l.draw(w,{})
end
local a,b={},{}
paint()
assert(not click() and paints==0 and not l.set('shown',true))
change(a)
peer('dfhack',4,0)
peer('other',9,0,'dwarfmode/ViewSheets')
peer('full',9,0).fullscreen=true
local banner=peer('anvilweave-text.translations',4,5)
banner.frame.w=48
local message=false
banner.visible=function() return message end
paint()
assert(w.frame.l==9 and w.frame.t==0 and drawn and not red)
assert(click() and opened==1 and click(true) and quick==1)
inputs=false
assert(not click())
inputs=true
mouse=nil
assert(not click(true) and not l.input(w,{SELECT=true}))
local button=peer('any-mod',9,0,{'title','dwarfmode'})
local old=button.frame
button.visible=function() error('never execute foreign visibility functions') end
paint()
assert(w.frame.l==9 and w.frame.t==0 and layouts==1 and not drawn)
assert(button.frame.l==9 and button.frame.t==4)
paint()
assert(layouts==1)
assert(state.config[w.name].pos.x==10 and state.config[w.name].pos.y==1)
assert(state.config['any-mod'].pos.x==10 and state.config['any-mod'].pos.y==1)
mouse=1
message=true
paint()
assert(w.frame.l==9 and w.frame.t==0 and button.frame.t>=8 and click())
message=false
local low=peer('low',9,4)
paint()
assert(button.frame.l==4 and button.frame.t==4 and low.frame.l==9 and low.frame.t==4)
local second=peer('another',10,0)
paint()
assert(second.frame.l==4 and second.frame.t==4 and button.frame.l==9 and button.frame.t==8)
assert(w.frame.l==9 and w.frame.t==0)
l.release()
assert(button.frame==old and second.frame.l==10 and second.frame.t==0)
paint()
second.frame={l=20,t=20,w=4,h=3}
state.config['any-mod'].enabled=false
paint()
assert(w.frame.l==9 and w.frame.t==0 and button.frame==old and second.frame.t==20)
state.config[w.name].pos={x=-5,y=2}
w.frame={r=4,t=1,w=4,h=3}
paint()
assert(w.frame.r==4 and w.frame.t==1 and not w.frame.l)
w.frame={l=9,t=0,w=4,h=3}
state.config['any-mod'].enabled=true
paint()
assert(button.frame~=old)
assert(binds==1 and reads==2 and writes==0)
assert(registry.declare('option',{version='1.0.0',optional={missing='*'}},'test'))
paint()
assert(not red and not amber)
paint()
assert(amber and not red)
assert(registry.declare('blocked',{version='1.0.0',requires={missing='*'}},'test'))
paint()
paint()
assert(red and not amber)
assert(l.set('badge',false))
paint()
assert(not red and not amber)
assert(l.set('shown',false) and l.set('shown',false))
local before=paints
paint()
assert(paints==before and not click() and not click(true) and writes==2 and button.frame==old)
change(nil)
paint()
change(b)
paint()
assert(l.settings().shown and l.settings().badge and binds==2 and red)
registry.forget('blocked','test')
paint()
assert(not red)
refuse=true
assert(not l.set('shown',false) and l.settings().shown and writes==2)
refuse=false
change(a)
assert(button.frame==old)
paint()
assert(not l.settings().shown and not l.settings().badge)
assert(l.set('shown',true))
paint()
assert(binds==3 and click())
change({['anvilweave.ui/launcher']={value={shown='bad'}}})
assert(not l.set('shown',false))
assert(writes==3 and not l.set('bogus',true))
print('PASS AW launcher focus, overlap, preferences, blocked state and map isolation')
