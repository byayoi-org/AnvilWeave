--@ module=true
-- Only this adapter knows native slot names, enum IDs and polling periods.
-- The runtime owns subscription counts and payload conversion.
local hooks={
    ['unit.death']={'onUnitDeath','UNIT_DEATH',1},
    ['item.created']={'onItemCreated','ITEM_CREATED',1},
    ['building.changed']={'onBuildingCreatedDestroyed','BUILDING',1},
    ['job.completed']={'onJobCompleted','JOB_COMPLETED',0},
    ['job.initiated']={'onJobInitiated','JOB_INITIATED',1},
    ['reaction.product']={'onReactionComplete'},
}

function on_state(tag,callback)
    dfhack.onStateChange[tag]=function(code)
        if code==SC_MAP_UNLOADED then callback('map_unloaded')
        elseif code==SC_WORLD_UNLOADED then callback('world_unloaded')
        elseif code==SC_MAP_LOADED then callback('map_loaded')
        elseif code==SC_PAUSED then callback('map.paused')
        elseif code==SC_UNPAUSED then callback('map.unpaused') end
    end
end

-- One detachable registration per shared source. A stale dispatch snapshot
-- cannot call into a new session, even if Eventful fails to remove a slot.
function subscribe(source,tag,callback)
    local spec=assert(hooks[source],'unknown native source')
    local plugin=require('plugins.eventful')
    local slot=assert(plugin[spec[1]],'missing Eventful hook '..spec[1])
    local before
    if source=='reaction.product' then
        before=assert(plugin.onReactionCompleting,'missing Eventful reaction pre-hook')
    end
    if spec[2] then
        local kind=assert(plugin.eventType[spec[2]],'missing Eventful type '..spec[2])
        assert(plugin.enableEvent(kind,spec[3])~=false,'unable to enable '..spec[2])
    end
    local active,previous=false,0
    local function remove(bucket)
        local ok=pcall(function() bucket[tag]=nil end)
        if not ok then pcall(dfhack.printerr,'[AnvilWeave] failed to detach '..source) end
    end
    local function detach()
        if not active then return end
        active=false
        remove(slot)
        if before then remove(before) end
    end
    if before then
        -- Eventful reuses an output vector across a reaction's products.
        -- Retain only its length, including for skipped products.
        before[tag]=function(_,_,_,_,_,outputs)
            if active then previous=#outputs end
        end
    end
    local function fire(...)
        if not active then return end
        if before then
            local count=previous
            previous=0
            callback(count,...)
        else
            callback(...)
        end
    end
    local ok,err=pcall(function() slot[tag]=fire end)
    if not ok then
        if before then remove(before) end
        error(err,0)
    end
    active=true
    return detach
end
