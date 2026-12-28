-- Finished callback state may be recycled. Suspended calls and exported
-- journal snapshots must remain independent of later dispatches.
local dir='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
local tick=0
local function load_module(name)
    local env=setmetatable({reqscript=function(key)
        assert(key=='internal/anvilweave/host-time')
        return {tick=function() return tick end}
    end},{__index=_G})
    assert(loadfile(dir..name..'.lua','t',env))()
    return env
end
local journal=load_module('journal').new()
local bus=load_module('bus').new(function(id)return id end,function(entry,...)
    return pcall(entry.fn,...)
end,journal)
local a,b={id='a'},{id='b'}
local child
bus:provide(a,'ok',function() return true end)
bus:provide(b,'worker',function()
    coroutine.yield()
    -- The original parent used the entire budget before returning.
    local ok,reason=bus:call(b,'a','ok')
    assert(not ok and reason:find('callback limit'))
    return 'completed'
end)
bus:listen(b,'a','spawn','start',function()
    child=coroutine.create(function()
        local ok,result=bus:call(a,'b','worker')
        assert(ok and result=='completed')
    end)
    assert(coroutine.resume(child))
    for i=1,4094 do assert(bus:call(b,'a','ok')) end
end)
assert(bus:emit(a,'spawn')==1)
assert(bus:call(b,'a','ok'))
assert(coroutine.resume(child) and coroutine.status(child)=='dead')

assert(journal:watch('a','sample',false))
local original=journal:snapshot('a')
for i=1,5000 do
    tick=i
    assert(bus:call(b,'a','ok'))
    assert(journal:watch('a','sample',i))
    assert(journal:watch('a','sample',i))
end
local latest=journal:snapshot('a')
assert(latest.revision==original.revision+5000)
assert(latest.entries[1].value==5000 and latest.entries[1].changes==5000)
assert(latest.entries[1].seq==5001 and latest.entries[1].tick==5000)
assert(original.entries[1].value==false and original.entries[1].changes==0)
assert(original.entries[1].seq==1 and original.entries[1].tick==0)
assert(journal:unwatch('a','sample') and journal:watch('a','sample',0))
assert(journal:snapshot('a').entries[1].changes==0)
print('Suspended child budgets, independent root calls and immutable watch snapshots passed')
