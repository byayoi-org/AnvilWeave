-- DFHack test copies only. Set up while paused, then call the returned
-- sampler from the fixture's frame callback. The driver owns all file I/O.
-- Roles: '-' no AW, '+' normal AW, '0' AW with its launcher hidden.
local test,role=...
assert(test=='test-copy' and (role=='-' or role=='+' or role=='0'))
local g=df.global
local function default_map()
    return dfhack.isMapLoaded() and dfhack.world.isFortressMode()
       and not dfhack.screen.inGraphicsMode()
       and dfhack.gui.getCurFocus()[1]=='dwarfmode/Default'
end
assert(default_map() and g.pause_state)
local w=g.world
local overlay=require('plugins.overlay')
local key='anvilweave-render.launcher'
local present=not not dfhack.findScript('anvilweave')
assert(present==(role~='-'))
local lib=present and reqscript('anvilweave')
local icon=present and reqscript('internal/anvilweave/launcher')
local ascii=present and reqscript('anvilweave-ascii')
local initial=icon and icon.settings()
local x,y,z=g.window_x,g.window_y,g.window_z
local function verify()
    assert(default_map() and #w.status.popups==0,'map changed or native popup')
    assert(g.window_x==x and g.window_y==y and g.window_z==z,'camera changed')
    assert(g.enabler.fps==100 and g.enabler.gfps==50,'rate cap changed')
    if not icon then return end
    local b=lib.behavior()
    assert(not b.active and b.samples==0 and b.events==0 and not ascii.stats(),'unexpected work')
    assert(overlay.isOverlayEnabled(key) and overlay.isOverlayEnabled('anvilweave-render.layers')
        and overlay.isOverlayEnabled('anvilweave-text.translations'))
    local widget=assert(overlay.get_state().db[key]).widget
    assert(icon.settings().badge==initial.badge and icon.visible()==(role=='+')
        and require('utils').getval(widget.visible)==(role=='+'),'wrong launcher state')
end
local function set(next_role)
    if icon then
        assert(next_role=='+' or next_role=='0')
        assert(icon.set('shown',next_role=='+'))
    else assert(next_role=='-') end
    role=next_role
end
-- Run between rendered frames from the fixture's client, never from another
-- widget's onRenderBody. Widget render order is unspecified.
local function screen()
    verify()
    if not icon then return end
    local rect=overlay.get_state().db[key].widget.frame_body
    assert(rect and rect.width==4 and rect.height==3)
    local text=''
    for col=0,3 do
        local t=dfhack.screen.readTile(rect.x1+col,rect.y1+1,false)
        text=text..string.char(t and t.ch and t.ch%256 or 0)
    end
    assert((text=='|AW|')==(role=='+'),'unexpected pixels')
end
local function sample(t,frames,previous)
    verify()
    local perf,_,_,_,_,_,costs=dfhack.internal.getPerfCounters()
    local n=w.frame_counter
    assert(not previous or n>previous,'world stopped')
    return {t,n,frames,perf.total_update_ms,perf.update_lua_ms,perf.total_overlay_ms,
        costs[key] or 0,math.floor(collectgarbage('count')),#w.units.active,x,y,z,role}
end
local function restore()
    if initial then set(initial.shown and '+' or '0') end
end
return {set=set,screen=screen,sample=sample,restore=restore}
