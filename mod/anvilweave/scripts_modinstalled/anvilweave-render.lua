--@ module=true
local overlay=reqscript('internal/anvilweave/host-ui').overlay()
local render=reqscript('internal/anvilweave/render')
local Layers=defclass(Layers,overlay.OverlayWidget)
Layers.ATTRS{
    desc='Shared AnvilWeave UI and map layers.',
    default_enabled=true,default_pos={x=1,y=1},viewscreens='dwarfmode/Default',
    frame={w=1,h=1},fullscreen=true,active=render.input_active,visible=render.visible,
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
Button.ATTRS{
    desc='AnvilWeave manager. Left-click to open, right-click for icon settings.',
    default_enabled=true,default_pos={x=10,y=1},frame={w=4,h=3},
    viewscreens='dwarfmode/Default',overlay_onupdate_max_freq_seconds=0.5,
}
function Button.overlay_ondisable()
    launcher.release()
end
function Button:overlay_onupdate()
    launcher.update(self)
end
function Button:onInput(keys)
    return launcher.input(self,keys)
end
function Button:onRenderBody(dc)
    launcher.draw(self,dc)
end
OVERLAY_WIDGETS={layers=Layers,launcher=Button}
