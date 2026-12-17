-- Copy into scripts_modinstalled/internal/<your_mod>/ and load with reqscript.
-- Read-only. Never retry a failed batch as individual calls or replace revisions.
--@ module=true

-- Legacy hosts have no batch validator. Reject repeated squads before any
-- individual read and keep only the two fields supplied at selection time.
local function legacy_rows(input)
    if type(input) ~= 'table' or getmetatable(input) ~= nil then return end
    local rows, seen, count = {}, {}, 0
    for i, row in next, input do
        if math.type(i) ~= 'integer' or i < 1 or i > 8
            or type(row) ~= 'table' or getmetatable(row) ~= nil then return end
        local id, rev = row.squad_id, row.revision
        if math.type(id) ~= 'integer' or id < 0 or seen[id] or type(rev) ~= 'string'
            or #rev > 128 or not rev:find('%S') then return end
        rows[i], seen[id], count = {squad_id=id, revision=rev}, true, count+1
    end
    if count == 0 then return end
    for i = 1, count do if not rows[i] then return end end
    return rows
end

---@param aw AW.Core
---@param m AW.Client
---@param selections AW.ExpeditionSelection[]
function preflight(aw, m, selections)
    if not aw or aw.MILITARY_API ~= 1 or not m or type(m.militaryCapabilities) ~= 'function' then
        return nil, 'unsupported', 'Military API 1 is unavailable.'
    end
    local cap, code, why = m:militaryCapabilities()
    if not cap then return nil, code or 'unsupported', why or 'Capabilities unavailable.' end
    if cap.batch_planning == true then
        if type(m.planExpeditions) ~= 'function' then
            return nil, 'unsupported', 'Batch preflight method unavailable.'
        end
        local result, err, detail = m:planExpeditions(selections)
        if not result then return nil, err, detail end
        return {mode='batch', item_claims=cap.item_claims == true,
            plans=result.plans, ok=result.ok, reasons=result.reasons}
    end
    if cap.planning ~= true or type(m.planExpedition) ~= 'function' then
        return nil, 'unsupported', 'Individual preflight unavailable.'
    end
    local rows = legacy_rows(selections)
    if not rows then return nil, 'invalid_argument', 'Select 1 to 8 distinct squads with revisions.' end
    local plans = {}
    for i, row in ipairs(rows) do
        local plan, err, detail = m:planExpedition(row.squad_id, row.revision)
        if not plan then return nil, err, detail end
        plans[i] = plan
    end
    -- Independent reads are suitable for display. They have no collective ok.
    return {mode='sequential', item_claims=cap.item_claims == true, plans=plans}
end
