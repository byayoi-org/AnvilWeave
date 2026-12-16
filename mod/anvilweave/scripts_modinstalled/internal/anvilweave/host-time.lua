--@ module=true
-- DFHack timers are one-shot. IDs may be recycled across maps. Only the
-- handle that scheduled a callback may fire it or ask the host to cancel it.
function after(amount,unit,callback)
    local handle={}
    local id=dfhack.timeout(amount,unit,function()
        if not handle.id then return end
        handle.id=nil
        callback()
    end)
    if not id then return nil end
    handle.id=id
    return handle
end

function cancel(handle)
    local id=handle and handle.id
    if not id then return false end
    handle.id=nil
    -- A lost host timer cannot prevent other clients from shutting down.
    local ok,err=pcall(dfhack.timeout_active,id,nil)
    if not ok then
        local readable,detail=pcall(tostring,err)
        pcall(dfhack.printerr,'[AnvilWeave] timer cancellation failed: '..(readable and detail or '?'))
    end
    return ok
end

-- Simulation time, calendar time and wall time have different pause behavior.
function tick() return df.global.world.frame_counter end
function calendar() return df.global.cur_year,df.global.cur_year_tick end
function year_tick() return df.global.cur_year_tick end
function milliseconds() return dfhack.getTickCount() end
