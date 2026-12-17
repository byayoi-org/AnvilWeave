-- Run with Lua 5.3 from any directory. No game, plugins or network required.
local dir = debug.getinfo(1, 'S').source:match('^@(.+[/\\])') or './'
local samples = dofile(dir..'fixtures.lua')
local view = setmetatable({}, {__index=_G})
assert(loadfile(dir..'read-only.lua', 't', view))()

local function copy(value)
    if type(value) ~= 'table' then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- This test double returns fixed display data. It never calls AW or DFHack.
local function mock(sample)
    local m = {}
    function m:militaryCapabilities() return copy(sample.capabilities) end
    function m:squadRoster() return copy(sample.roster) end
    function m:planExpedition(id, revision)
        local p = sample.plans[id]
        if not p then return nil, 'no_squad', 'No matching sample squad.' end
        if revision ~= p.revision then return nil, 'stale_revision', 'Refresh the list.' end
        return copy(p)
    end
    return {MILITARY_API=1}, m
end

for _, name in ipairs{'empty','vacant','normal','blocked'} do
    local aw, m = mock(samples[name])
    local cap = assert(m:militaryCapabilities())
    assert(cap.observe == false and cap.depart == false and cap.recall == false)
    local roster = assert(view.refresh(aw, m))
    local squad = roster.squads[1]
    if squad then
        local plan = assert(view.preflight(aw, m, squad))
        assert(plan.squad_id == squad.id and plan.revision == squad.revision)
        assert(plan.ok == (name == 'normal'))
        assert(plan.ok or #plan.reasons > 0)
        print(('PASS %s  assigned=%d present=%d eligible=%d  %s'):format(name,
            roster.assigned, roster.present, roster.eligible,
            plan.ok and 'eligible for display only' or table.concat(plan.reasons, ', ')))
    else
        assert(name == 'empty' and roster.assigned == 0 and roster.skipped == 0)
        print('PASS empty  no squads')
    end
end

local aw, m = mock(samples.normal)
local selected = assert(view.refresh(aw, m)).squads[1]
assert(selected.id == 0 and selected.members[2].slot == 2)
selected.revision = 'mock-outdated'
local plan, code = view.preflight(aw, m, selected)
assert(not plan and code == 'stale_revision')
assert(view.refresh(aw, m).squads[1].revision == 'mock-normal')
assert(select(2, view.refresh({}, m)) == 'unsupported')
assert(select(2, view.preflight(aw, {militaryCapabilities=function() return {} end}, selected)) == 'unsupported')
print('PASS stale selection and unavailable capability checks. Synthetic data only.')
return mock
