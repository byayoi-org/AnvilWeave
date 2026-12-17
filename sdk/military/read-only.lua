-- Copy into scripts_modinstalled/internal/<your_mod>/ and load with reqscript.
-- Pass the registered client for this fortress. No timers, claims or orders.
--@ module=true
local function available(aw, m, feature)
    if not aw or aw.MILITARY_API ~= 1 then
        return nil, 'unsupported', 'Military API 1 is unavailable.'
    end
    local cap, code, why = m:militaryCapabilities()
    if not cap then return nil, code, why end
    if cap[feature] ~= true then
        return nil, 'unsupported', (cap.reasons or {})[feature] or 'Feature unavailable.'
    end
    return true
end

-- Call when the player opens or refreshes the list. An empty list is valid.
---@param aw AW.Core
---@param m AW.Client
function refresh(aw, m)
    local ok, code, why = available(aw, m, 'roster')
    if not ok then return nil, code, why end
    return m:squadRoster()
end

-- Pass the row the player selected. Do not silently substitute a newer revision.
---@param aw AW.Core
---@param m AW.Client
---@param squad AW.Squad
function preflight(aw, m, squad)
    local ok, code, why = available(aw, m, 'planning')
    if not ok then return nil, code, why end
    if not squad then return nil, 'no_squad', 'Select a squad first.' end
    return m:planExpedition(squad.id, squad.revision)
end
