-- Run only in a disposable fortress: lua -f <path> test-copy
assert((...) == 'test-copy' and dfhack.isSiteLoaded(), 'Use a disposable fortress copy')
local aw = reqscript('anvilweave')
local prefix = 'aw_qa_'
local storage = 'anvilweave.settings/'..prefix..'provider'
assert(not dfhack.persistent.getSiteDataString(storage), 'QA record already exists')
for _, row in ipairs(aw.diagnose()) do
    assert(row.id:sub(1,#prefix) ~= prefix, 'QA IDs already in use')
end
local ids = {}
local function declare(id, spec)
    ids[prefix..id] = true
    aw.register(prefix..id, spec)
end
local function test()
    assert(aw.check('anvilweave', '^1.0.0') and aw.check('anvilweave', '>=0.5.0 <2.0.0'))
    assert(not aw.check('anvilweave', '^0.5.0') and not aw.check('anvilweave', '<1.0.0'))
    declare('consumer', {version='1.0.0', requires={aw_qa_provider='^2.0.0'}})
    assert(not aw.check('aw_qa_consumer'))
    declare('provider', {version='1.5.0'})
    assert(not aw.check('aw_qa_consumer'))
    declare('provider', {version='2.1.0', config={old={default=10}, visible={default=true}}})
    assert(aw.check('aw_qa_consumer'))
    local client = aw.mod('aw_qa_provider')
    client:configure({old=46, visible=false})
    local before = dfhack.persistent.getSiteDataString(storage)
    local spec = {version='2.2.0', configVersion=2, config={
        bonus={default=10, min=0, max=500, integer=true}, visible={default=true},
    }, migrations={[2]=function() error('intentional migration failure') end}}
    declare('provider', spec)
    assert(not pcall(client.config, client))
    assert(dfhack.persistent.getSiteDataString(storage) == before)
    spec.migrations[2] = function() return client:config() end
    declare('provider', spec)
    local success, reason = pcall(client.config, client)
    assert(not success and tostring(reason):find('recursive config access', 1, true))
    assert(dfhack.persistent.getSiteDataString(storage) == before)
    spec.migrations[2] = function(v) return {bonus=v.old*2, visible=v.visible} end
    declare('provider', spec)
    assert(client:config('bonus') == 92 and client:config('visible') == false)
    assert(dfhack.persistent.getSiteData(storage).version == 2)
    local consumer = aw.mod('aw_qa_consumer')
    consumer:every('test', 5, 'days', function() error('blocked timer fired') end)
    declare('rival', {version='1.0.0', conflicts={aw_qa_provider='>=2.0.0'}})
    assert(not aw.check('aw_qa_consumer') and not pcall(consumer.get, consumer, 'any'))
    declare('cycle_a', {version='1.0.0', requires={aw_qa_cycle_b='*'}})
    declare('cycle_b', {version='1.0.0', requires={aw_qa_cycle_a='*'}})
    declare('missing', {version='1.0.0', requires={aw_qa_absent='*'}})
    declare('version', {version='1.0.0', requires={anvilweave='>=9.0.0'}})
    declare('optional', {version='1.0.0', optional={anvilweave='>=9.0.0'}})
    declare('panel_a', {version='1.0.0', exclusive={'aw_qa_panel'}})
    declare('panel_b', {version='1.0.0', exclusive={'aw_qa_panel'}})
    local blocked, warnings = 0, 0
    for _, row in ipairs(aw.diagnose()) do
        if ids[row.id] then
            if not row.ok then blocked = blocked + 1 end
            warnings = warnings + #row.warnings
        end
    end
    dfhack.run_script('anvilweave', 'doctor')
    assert(blocked==9 and warnings==1 and aw.check('aw_qa_optional'))
    print('PASS: 9 blocked, 1 optional warning, migration rollback and recovery')
end
local ok, err = xpcall(test, debug.traceback)
for id in pairs(ids) do aw.unregister(id) end
dfhack.persistent.deleteSiteData(storage)
if not ok then error(err) end
