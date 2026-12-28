--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local overlay=host_ui.overlay()
local render=reqscript('internal/anvilweave/render')
local Layers=defclass(Layers,overlay.OverlayWidget)
Layers.ATTRS{
    desc='Shared AnvilWeave UI and map layers.',
    default_enabled=true,default_pos={x=1,y=1},viewscreens='dwarfmode',
    frame={w=1,h=1},fullscreen=true,active=render.input_active,visible=function() return render.visible() and host_ui.default_focus() end,
    hotspot=true,overlay_onupdate_max_freq_seconds=0,
}
function Layers:onInput(keys)
    return render.feed(keys)
end
function Layers:overlay_onupdate()
    render.check_input()
end
function Layers.overlay_ondisable()
    render.disable_input()
end
function Layers:onRenderBody()
    render.draw()
end
-- Keep the shortcut independent of both the shared layer and client input.
local launcher=reqscript('internal/anvilweave/launcher')
local Button=defclass(Button,overlay.OverlayWidget)
-- DFHack matches viewscreen suffixes before throttling updates. Check focus
-- only at the update cadence and when a shown button needs drawing/input.
local focus=host_ui.default_focus
local function button_visible()
    return launcher.visible() and (not focus or focus())
end
Button.ATTRS{
    desc='AnvilWeave manager. Left-click to open, right-click for icon settings.',
    default_enabled=true,default_pos={x=10,y=1},frame={w=4,h=3},
    viewscreens=focus and 'dwarfmode' or 'dwarfmode/Default',
    visible=button_visible,overlay_onupdate_max_freq_seconds=0.5,
}
function Button.overlay_ondisable()
    launcher.release()
end
function Button:overlay_onupdate()
    if not focus or focus() then launcher.update(self) end
end
function Button:onInput(keys)
    return launcher.input(self,keys)
end
function Button:onRenderBody(dc)
    launcher.draw(self,dc)
end
-- DFHack passes a new parent Painter for each overlay. For this leaf the
-- 4x3 body can use it directly when fully visible. Read current coordinates
-- on every draw and retain normal clipping/layout for all other cases.
function Button:render(dc)
    local f=self.frame_body
    if not f or f.width~=4 or f.height~=3 or self.frame_style or self.frame_background
            or #self.subviews>0 or dc.to_map
            or not f:inClipGlobalXY(f.x1,f.y1) or not f:inClipGlobalXY(f.x2,f.y2)
            or not dc:inClipGlobalXY(f.x1,f.y1) or not dc:inClipGlobalXY(f.x2,f.y2) then
        return Button.super.render(self,dc)
    end
    local x,y=dc.x,dc.y
    launcher.draw(self,dc,f.x1-dc.x1,f.y1-dc.y1)
    dc.x,dc.y=x,y
end
OVERLAY_WIDGETS={layers=Layers,launcher=Button}
