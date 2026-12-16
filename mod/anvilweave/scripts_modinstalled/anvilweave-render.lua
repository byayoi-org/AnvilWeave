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
OVERLAY_WIDGETS={layers=Layers}
