-- Run with "lua -f <path>/tests/fortress.lua" in a disposable, paused fortress.
-- Unpause manually, let at least 10 ticks elapse, then run the script again.
local aw = reqscript('anvilweave')
assert(aw.API == 1 and df.global.pause_state, 'Pause the test fortress first')
local a, b = aw.mod('aw_test_a', 1), aw.mod('aw_test_b', 1)
if a:get('phase') == 'running' then
    assert(a:get('same') == 'replacement' and b:get('same') == 3, 'timer failure')
    assert(a:get('flag', true) == false, 'lost false value')
    assert(b:get('unpaused') and b:get('paused'), 'pause event failure')
    assert(b:get('jobs', 0) > 0, 'Wait for a completed job, then pause and retry')
    a:clear()
    b:clear()
    for _, key in ipairs({'phase','flag','same','paused','unpaused','jobs'}) do
        a:delete(key)
        b:delete(key)
    end
    print('PASS: shared events, error isolation, timers and site data')
    return
end

a:set('phase', 'running')
a:set('flag', false)
a:after('same', 5, 'ticks', function() a:set('same', 'old') end)
a:after('same', 5, 'ticks', function() a:set('same', 'replacement') end)
b:every('same', 3, 'ticks', function()
    local n = b:get('same', 0) + 1
    b:set('same', n)
    if n == 3 then b:cancel('same') end
end)
a:on('map.unpaused', 'same', function() error('intentional isolation test') end)
b:on('map.unpaused', 'same', function() b:set('unpaused', true) end)
b:on('map.paused', 'same', function() b:set('paused', true) end)
b:on('job.completed', 'count', function() b:set('jobs', b:get('jobs', 0) + 1) end)
print('Unpause until a job completes. One intentional error is expected. Pause and rerun.')
