--@ module=true
-- DFHack timers are one-shot. IDs may be recycled across maps. Only the
-- handle that scheduled a callback may fire it or ask the host to cancel it.
function after(amount,unit,callback)
    -- One shared upvalue. Attach the callback only after registration
    -- succeeds, and drop it even if the host retains a stale trampoline.
    local handle={false,false}
    local id=dfhack.timeout(amount,unit,function()
        local fn=handle[2]
        if not fn then return end
        handle[1],handle[2]=nil,nil
        fn()
    end)
    if not id then return nil end
    handle[1],handle[2]=id,callback
    return handle
end

function cancel(handle)
    -- A module reload may still have a handle from the previous adapter.
    local id=handle and (handle[1] or handle.id)
    if not id then return false end
    if handle[1] then handle[1],handle[2]=nil,nil else handle.id=nil end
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
