-- Test-only fortress with the core, demo and tests/fixtures/anvilweave-check.
-- Run "test-copy start", wait paused, "test-copy paused", then unpause
-- until a manufacturing job completes, pause and run "test-copy check".
local guard, stage = ...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state, 'Use a paused test copy')
local aw = reqscript('anvilweave')
assert(aw.COOP_API==1 and aw.check('anvilweave_demo','^1.1.0') and aw.check('anvilweave_check'))
local a, b = aw.mod('aw_coop_a'), aw.mod('aw_coop_b')
local demo, check = aw.mod('anvilweave_demo'), aw.mod('anvilweave_check')
local slot = 'aw_test.pose'
local function total() return demo:get('industry',{}).count or 0 end
local function run(cmd) dfhack.run_script('anvilweave-demo',cmd) end
if stage=='start' then
    assert(not a:get('probe') and not check:get('observed') and not aw.profile(), 'Use a fresh test session')
    assert(not b:holder(slot) and not demo:isListening('production.completed','industry'))
    local probe = {initial=total(), frame=df.global.world.frame_counter}
    a:set('probe',probe)
    aw.profile('reset')
    aw.profile('start')
    -- Subscribe before the provider exists, then replace the same listener.
    dfhack.run_script('anvilweave-check','connect')
    assert(not check:call('anvilweave_demo','stock'))
    run('link')
    run('link')
    dfhack.run_script('anvilweave-check','connect')
    local ok, stock = check:call('anvilweave_demo','stock')
    local drinks, stacks = a:countItems{type='DRINK'}
    assert(ok and stock.drinks==drinks and stock.stacks==stacks)
    assert(stock.workshops==#a:buildings{type='Workshop',complete=true})
    assert(b:claim(slot,10) and a:claim(slot,20))
    assert(not b:owns(slot) and a:owns(slot))
    local frames = 0
    a:every('frame',2,'frames',function()
        frames = frames+1
        if frames==3 then
            assert(a:release(slot) and b:owns(slot))
            a:set('frames',frames)
            a:cancel('frame')
        end
    end)
    b:after('tick',1,'ticks',function() b:set('ran',true) end)
    print('Remain paused for a second, then use test-copy paused.')
elseif stage=='paused' then
    local probe = assert(a:get('probe'))
    assert(df.global.world.frame_counter==probe.frame and not b:get('ran'))
    assert(a:get('frames')==3 and b:owns(slot))
    local manager = reqscript('internal/anvilweave/manager')
    assert(not manager.view,'Close the mod center')
    local v=aw.show('features','anvilweave_demo')
    local w=v.subviews.manager
    local key = w.item.feature.key
    local original = demo:enabled(key)
    v:onInput{SELECT=true}
    assert(demo:enabled(key)~=original)
    v:onInput{SELECT=true}
    assert(demo:enabled(key)==original)
    assert(aw.show('runtime')==v and w.item.operation=='stop')
    v:onInput{SELECT=true}
    assert(not aw.profile())
    v:onInput{SELECT=true}
    assert(aw.profile())
    v:onInput{LEAVESCREEN=true}
    assert(demo:enabled('tracking'))
    demo:setEnabled('tracking',false)
    assert(not demo:isListening('reaction.product','products'))
    demo:setEnabled('tracking',true)
    probe.checked = true
    a:set('probe',probe)
    print('PASS: frames during pause, handoff, switch and profiler UI. Unpause until production, pause and use test-copy check.')
elseif stage=='check' then
    local probe = assert(a:get('probe'))
    local n = total()-probe.initial
    assert(probe.checked and b:get('ran') and n>0, 'Wait for a production job')
    assert(n==check:get('observed'), 'Dropped or duplicated delivery')
    local _, rows = aw.profile('stop')
    local calls={}
    for _,row in ipairs(rows) do
        assert(row.errors==0, row.owner..'/'..row.label)
        calls[row.owner..'/'..row.label]=row.calls
    end
    assert(calls['aw_coop_a/timer/frame']==3 and calls['aw_coop_b/timer/tick']==1)
    assert(calls['anvilweave_check/listen/anvilweave_demo/produced/watch']==n)
    assert(calls['anvilweave_demo/service/stock']==2)
    run('unlink')
    assert(not check:call('anvilweave_demo','stock'))
    assert(not pcall(demo.enabled,demo,'tracking'))
    a:clear()
    b:clear()
    assert(not a:holder(slot))
    check:unlisten('anvilweave_demo','produced','watch')
    check:delete('observed')
    a:delete('probe')
    a:delete('frames')
    b:delete('ran')
    print(('PASS: %d jobs, %d remote events, %d profile rows. Discard this save.'):format(n,n,#rows))
else
    error('Specify start, paused or check')
end
