-- Use an isolated, disposable fortress with both the library and demo present.
-- Run "test-copy prepare" on 0.5.0 or 1.0.0, play for a few days, pause and run
-- "test-copy record". Save, restart with the new 1.x release and run "test-copy verify"
-- while still paused. Discard the test save afterwards.
local guard, stage = ...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state,
    'Use a paused test copy')
local aw = reqscript('anvilweave')
local m = aw.mod('aw_upgrade_test', 1)
local demo = aw.mod('anvilweave_demo', 1)
local function sample()
    return {jobs=demo:get('jobs',0), industry=demo:get('industry',{}).count or 0,
            products=demo:get('products',{}).count or 0}
end
if stage=='prepare' then
    assert((aw.VERSION=='0.5.0' or aw.VERSION=='1.0.0') and aw.check('anvilweave_demo',aw.VERSION))
    assert(not m:get('saved') and not m:get('pending'), 'Test already in progress')
    assert(not dfhack.persistent.getSiteData('anvilweave.settings/anvilweave_demo'),
        'Need unused demo settings')
    local counts = sample()
    assert(counts.jobs==0 and counts.industry==0 and counts.products==0, 'Need unused demo')
    local unit = assert(m:citizens()[1])
    local value = m:stat(unit,'strength')
    assert(#value.sources==0 and value.max-value.value>=85)
    demo:configure{bonus=85,days=7,dailyReport=false}
    dfhack.run_script('anvilweave-demo','boost',tostring(unit.id))
    assert(m:stat(unit,'strength').value==value.value+85)
    m:set('pending',{id=unit.id, flag=false, nested={1,3,5}, version=aw.VERSION})
    dfhack.run_script('anvilweave-demo','start')
    dfhack.run_script('anvilweave-demo','monitor')
    print('Run until a manufacturing job and a RAW reaction complete. Pause and use test-copy record.')
elseif stage=='record' then
    local pending = assert(m:get('pending'))
    assert(aw.VERSION==pending.version)
    local saved = sample()
    assert(saved.jobs>0 and saved.industry>0 and saved.products>0, 'Wait for a reaction and a job')
    local stat = m:stat(pending.id,'strength')
    assert(#stat.sources==1 and stat.value==stat.base+85)
    saved.base, saved.expires = stat.base, assert(stat.sources[1].expires)
    m:set('saved',saved)
    print('Save while paused. Restart with both updated packages and use test-copy verify.')
elseif stage=='verify' then
    assert(aw.check('anvilweave','^1.0.0') and aw.check('anvilweave_demo','^1.0.0'))
    local pending = assert(m:get('pending'))
    assert(aw.VERSION~=pending.version and aw.check('anvilweave_demo',aw.VERSION))
    local saved = assert(m:get('saved'))
    assert(pending.flag==false and table.concat(pending.nested,',')=='1,3,5')
    local cfg = demo:config()
    if aw.COOP_API==1 then
        local imported, current = demo:importConfig{bonus=300,days=1,dailyReport=true}
        assert(imported==false and current.bonus==85 and current.days==7 and current.dailyReport==false)
        cfg = demo:config()
    end
    assert(cfg.bonus==85 and cfg.days==7 and cfg.dailyReport==false)
    for key,value in pairs(sample()) do assert(saved[key]==value,'Changed '..key) end
    local stat = m:stat(pending.id,'strength')
    assert(#stat.sources==1 and stat.base==saved.base and stat.value==saved.base+85)
    assert(stat.sources[1].expires==saved.expires)
    assert(not demo:off('production.completed','industry') and not demo:off('job.completed','count'))
    assert(not demo:off('reaction.product','products') and not demo:cancel('report'))
    dfhack.run_script('anvilweave-demo','undo',tostring(pending.id))
    local restored = m:stat(pending.id,'strength')
    assert(#restored.sources==0 and restored.value==saved.base)
    m:delete('pending')
    m:delete('saved')
    print(('PASS: upgrade, totals %d/%d/%d, settings, nested data, expiry and strength %d -> %d'):format(
        saved.jobs,saved.industry,saved.products,stat.value,restored.value))
else
    error('Specify prepare, record or verify')
end
