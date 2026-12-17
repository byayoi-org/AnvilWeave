-- Run with Lua 5.3. All data and clients are synthetic. No game, AW or network.
local dir = debug.getinfo(1, 'S').source:match('^@(.+[/\\])') or './'
local fixtures = dofile(dir..'fixtures.lua')
local batch = setmetatable({}, {__index=_G})
assert(loadfile(dir..'batch.lua', 't', batch))()

local aw = {MILITARY_API=1}
local cap = {planning=true, batch_planning=true, item_claims=true}
local calls = {batch=0, single=0}
local client = {}
function client:militaryCapabilities() return cap end
local function select_row(sample)
    local s = sample.roster.squads[1]
    return {squad_id=s.id, revision=s.revision}
end
local selected = {select_row(fixtures.blocked), select_row(fixtures.normal)}
local blocked, ready = fixtures.blocked.plans[2], fixtures.normal.plans[0]
function client:planExpeditions(input)
    calls.batch = calls.batch + 1
    if #input == 1 and input[1].squad_id == ready.squad_id then
        return {ok=true, plans={ready}, reasons={}}
    end
    assert(input[1].squad_id == blocked.squad_id and input[2].squad_id == ready.squad_id)
    return {ok=false, plans={blocked,ready}, reasons=blocked.reasons}
end
function client:planExpedition(id, revision)
    calls.single = calls.single + 1
    local plan = fixtures.normal.plans[id] or fixtures.blocked.plans[id]
    if not plan then return nil, 'no_squad', 'Missing sample squad.' end
    if revision ~= plan.revision then return nil, 'stale_revision', 'Select again.' end
    return plan
end

local result = assert(batch.preflight(aw, client, selected))
assert(result.mode == 'batch' and result.item_claims and result.ok == false)
assert(not result.plans[1].ok and result.plans[2].ok and #result.reasons > 0)
assert(calls.batch == 1 and calls.single == 0)
assert(batch.preflight(aw, client, {selected[2]}).ok)
print('PASS batch  one call, ordered results, one blocked squad')

-- A rejected batch must not trigger a second attempt on the legacy path.
function client:planExpeditions() return nil, 'stale_session', 'Reopen the list.' end
local function expect(code, core, m, rows)
    local value, err = batch.preflight(core, m, rows)
    assert(value == nil and err == code, tostring(err))
end
expect('stale_session', aw, client, selected)
assert(calls.single == 0)
client.planExpeditions = nil
expect('unsupported', aw, client, selected)
expect('unsupported', {}, client, selected)
expect('unsupported', aw, {}, selected)
expect('no_fortress', aw, {militaryCapabilities=function() return nil, 'no_fortress', 'Load a fortress.' end}, selected)
cap = {}
expect('unsupported', aw, client, selected)
print('PASS unavailable capability and failed batch  no silent retry')

-- Older clients can display individual checks but cannot assert a single snapshot.
cap = {planning=true}
result = assert(batch.preflight(aw, client, selected))
assert(result.mode == 'sequential' and result.ok == nil and not result.item_claims)
assert(not result.plans[1].ok and result.plans[2].ok and calls.single == 2)
cap.batch_planning = false
local one = assert(batch.preflight(aw, client, {selected[2]}))
assert(one.plans[1].ok and one.ok == nil and calls.single == 3)
expect('invalid_argument', aw, client, {selected[1],selected[1]})
expect('invalid_argument', aw, client, {[2]=selected[2]})
expect('invalid_argument', aw, client, {})
assert(calls.single == 3)
expect('stale_revision', aw, client, {selected[1],{squad_id=0, revision='mock-old'}})
assert(calls.single == 5)
print('PASS sequential  individual checks only, invalid or stale selections refused')
