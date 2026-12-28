-- Graphical translations for announcements outside the DF character set.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local overlay=host_ui.overlay()
local glyphs=reqscript('internal/anvilweave/glyphs')
local Banner=defclass(Banner,overlay.OverlayWidget)
Banner.ATTRS{
    desc='Displays translated AW notifications that need Unicode text.',
    default_enabled=true,default_pos={x=5,y=6},viewscreens='dwarfmode',
    frame={w=48,h=5},visible=function() return glyphs.visible() and host_ui.default_focus() end,
}
function Banner:onRenderBody(dc)
    glyphs.paint_banner(dc)
end
OVERLAY_WIDGETS={translations=Banner}
