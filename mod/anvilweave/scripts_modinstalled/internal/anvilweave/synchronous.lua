--@ module=true
-- A lifecycle, handoff or storage callback holds a shared guard. A yield
-- must fail at that boundary so its caller can immediately unwind the guard.
function call(fn,...)
    if not coroutine.isyieldable() then return fn(...) end
    local thread=coroutine.create(fn)
    local ok,value,reason=coroutine.resume(thread,...)
    if not ok then
        local readable,message=pcall(tostring,value)
        error(debug.traceback(thread,readable and message or 'unprintable error'),0)
    end
    assert(coroutine.status(thread)=='dead',
        'lifecycle, handoff, migration and validation callbacks must complete synchronously')
    return value,reason
end
