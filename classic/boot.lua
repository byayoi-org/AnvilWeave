--@ module=true
-- Wait until all map-load callbacks have had a chance to attach overlays.
-- Empty preferences do not trigger a directory scan or native initialization.
local root='internal/anvilweave/'
local epoch=0
local initialized=false
local clear
function track(fn) clear=fn end
local function schedule()
    epoch=epoch+1
    local ticket=epoch
    if not dfhack.timeout or not dfhack.isMapLoaded() then return end
    dfhack.timeout(3,'frames',function()
        if ticket~=epoch or not dfhack.isMapLoaded() or dfhack.screen.inGraphicsMode() then return end
        if not reqscript(root..'host-site').loaded() then return end
        local ok,p=pcall(reqscript(root..'data').read,'anvilweave.ascii/preferences')
        if ok and type(p)=='table' and type(p.enabled)=='table' and next(p.enabled) then
            reqscript('anvilweave-ascii').packs().change('reload')
        end
    end)
end

function start()
    if initialized or not dfhack or not dfhack.onStateChange then return end
    initialized=true
    reqscript(root..'host-events').on_state('anvilweave.ascii.packs',function(event)
        if event=='map_loaded' then schedule()
        elseif event=='map_unloaded' or event=='world_unloaded' then
            epoch=epoch+1
            -- Don't start a renderer just to clean up an unused component.
            if clear then clear() end
        end
    end)
    schedule()
end
