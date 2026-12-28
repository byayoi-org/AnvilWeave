--@ module=true
-- One read-only job per installation. Transfer ownership to the editor
-- instead of keeping a second reader or a background thread in DFHack.
local root='internal/anvilweave/ascii-v1/'
local canvas=reqscript(root..'canvas')
local rebind=reqscript(root..'rebind')
local queued,watching
local function sitePath()
    if not dfhack.isMapLoaded() or dfhack.screen.inGraphicsMode() or not dfhack.world.isFortressMode() then return end
    local ward=reqscript(root..'ward')
    local salt=ward.tag_source()
    local id=salt and ward.pin(0,0,0,salt)
    if id then return dfhack.getDFPath()..'/dfhack-config/aw-studio-'..id..'.json' end
end
function clear()
    if queued then queued:cancel();queued=nil end
    rebind.forget_stage()
end
function current() return queued end
local function create(path)
    local task
    task=canvas.job(function(check) return rebind.prefetch(path,task,check) end,'read')
    task.path=path
    return task
end
function take()
    local path=sitePath()
    if queued and queued.path==path then
        local j=queued
        queued=nil
        return j
    end
    clear()
    if path then return create(path) end
end
function start()
    if reqscript(root..'studio').active() then return nil,'studio_active' end
    local path=sitePath()
    if not path then return nil,'no_site_anchor' end
    if not watching then
        reqscript('internal/anvilweave/host-events').on_state('anvilweave.ascii.prefetch',function(event)
            if event=='map_unloaded' or event=='world_unloaded' then
                clear()
                rebind.forget_cache()
            end
        end)
        watching=true
    end
    if queued and queued.path==path and queued.co then return true end
    clear()
    local j=create(path)
    j.background=true
    queued=j
    local function frame()
        if queued~=j then return end
        if sitePath()~=j.path then clear();return end
        if not j:step(2) then dfhack.timeout(1,'frames',frame) end
    end
    dfhack.timeout(1,'frames',frame)
    return true
end

