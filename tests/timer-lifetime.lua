-- The native scheduler can retain its trampoline after a failed cancel.
-- It must not keep closures, mod state, or later registrations alive.
local pending,mode,cancels,calls=nil,'ok',0,0
local env=setmetatable({dfhack={
    timeout=function(_,_,cb)
        pending=cb
        cb() -- registration has not returned yet
        if mode=='throw' then error('cannot register') end
        if mode=='reject' then return end
        return 11
    end,
    timeout_active=function(id)
        assert(id==11)
        cancels=cancels+1
        pending()
        error('already unloaded')
    end,
    printerr=function() end,
}},{__index=_G})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-time.lua','t',env))()
local weak=setmetatable({},{__mode='v'})
local function schedule()
    local data={active=true}
    weak[1]=data
    return env.after(1,'frames',function()
        assert(data.active)
        calls=calls+1
        pending() -- a reentrant native notification must be inert
    end)
end
local function released()
    collectgarbage('collect')
    assert(not weak[1],'stale scheduler retained the callback payload')
    pending()
end
local h=assert(schedule())
local stale=pending
assert(calls==0 and not env.cancel(h))
released()
assert(calls==0 and cancels==1)
local h2=assert(schedule())
stale()
assert(not env.cancel(h) and calls==0)
pending()
released()
assert(not env.cancel(h2) and calls==1 and cancels==1)
mode='reject'
assert(not schedule())
released()
mode='throw'
assert(not pcall(schedule))
released()
assert(calls==1)
local old={id=11}
assert(not env.cancel(old) and not old.id and cancels==2)
print('PASS retired, failed and reentrant timer callbacks release payloads and reject stale IDs')
