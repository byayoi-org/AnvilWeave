-- Copy into scripts_modinstalled/internal/<your_mod>/ and load with reqscript.
-- Use one observation per UI refresh. Keep the token only for this client,
-- session and squad. This module never orders, authorizes or reserves anything.
--@ module=true

---@param aw AW.Core
---@param m AW.Client
---@param squad_id integer
---@param baseline? string From a previous observation of the selected squad
---@return AW.ExpeditionObservation? observation
---@return AW.MilitaryFailure? code
---@return string? explanation
function read(aw, m, squad_id, baseline)
    if not aw or aw.MILITARY_API ~= 1 then
        return nil, 'unsupported', 'Military API 1 is unavailable.'
    end
    local cap, code, why = m:militaryCapabilities()
    if not cap then return nil, code, why end
    if cap.observe ~= true then
        return nil, 'unsupported', (cap.reasons or {}).observe or 'Observation unavailable.'
    end
    -- Never retry a stale token by silently dropping it.
    return m:observeExpedition(squad_id, baseline)
end
