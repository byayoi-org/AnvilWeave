--@ module=true
-- Pure interpretation of one conflict-center issue and its discovery snapshot.
-- The verdict describes this evidence only, never a mod's overall compatibility.
local hints={
    diagnose_aw='Open dependency diagnostics for the affected AW ID.',
    install_dependency='Install the required mod and check its AW registration.',
    check_range='Compare the installed version with the required range.',
    check_cycle='Ask the authors to check the dependency chain.',
    test_separately='Check the declarations. Test one choice per test world.',
    check_host='Check the supported DF and DFHack versions.',
    check_optional='Check whether you use this optional mod feature.',
    check_script_order='Check which package supplies this command in Discovery.',
    check_scope='Check whether this mod uses a world-specific command.',
    compare_builds='Check the save and disk builds before changing packages.',
    test_hotkeys='Check both actions on this screen. Rebind one if needed.',
    check_provider='Check which mod registers the required AW ID.',
    check_source='Check the installed versions and registration source.',
    rescan='Rescan the installed builds before acting on this sample.',
    check_shared_raw='Same text. Check whether sharing was intended.',
    compare_raw='Check world activation and compare these definitions.',
    check_callbacks='Ask both authors if the shared callback key is intended.',
    compare_hotkeys='Compare the in-game keys before changing a shortcut.',
    refresh='Wait for loading to finish, then press Ctrl-R to recheck.',
}
local aw_actions={
    missing='install_dependency',version='check_range',cycle='check_cycle',
    exclusive='test_separately',conflict='test_separately',
    host_version='check_host',host_unknown='check_host',duplicate_id='check_source',
}

function messages()
    local copy={}
    for action,text in pairs(hints) do copy[action]=text end
    return copy
end

-- Package IDs are case sensitive, even on hosts with folded script paths.
local function unique(inv,id)
    if type(id)~='string' or id=='' then return end
    local found
    for _,row in ipairs(inv.packages) do
        if row.id==id then
            if found or row.duplicate then return end
            found=row
        end
    end
    return found
end

local function offline(f,inv)
    -- The importer already checks each sampled build against this inventory.
    -- A match permits review of the sample, never an observed or blocked result.
    if f.match~='matched' or not f.packages or #f.packages==0 then return 'unknown','rescan' end
    for _,id in ipairs(f.packages or {}) do
        if not unique(inv,id) then return 'unknown','rescan' end
    end
    if f.code=='raw_duplicate' then
        if f.context=='same' then return 'informational','check_shared_raw' end
        if f.context=='different' then return 'potential','compare_raw' end
        return 'unknown','compare_raw'
    elseif f.code=='state_callback_collision' then return 'potential','check_callbacks'
    elseif f.code=='keybinding_overlap' then return 'potential','compare_hotkeys' end
    return 'unknown','rescan'
end

-- A displaced script alone cannot identify the selected package. Require the
-- original collision group, including its explicit winner. On Windows the
-- winner's command spelling may differ from the losing entry's spelling.
local function resolved(f,inv,loser,other)
    local same=loser==other
    if not f.entry or not f.scope or not f.peer_scope or same and f.scope==f.peer_scope then return false end
    for _,group in ipairs(inv.collisions or {}) do
        local w=group.winner
        if group.resolution=='selected' and w and w.selected and w.id==other.id and w.scope==f.peer_scope
                and (same or group.cross_package) then
            for _,c in ipairs(group.candidates) do
                if c.id==loser.id and c.name==f.entry and c.scope==f.scope and c.selected==false then
                    return true
                end
            end
        end
    end
    return false
end

local function live(f,inv)
    local code,ids=f.code,f.packages or {}
    if code=='duplicate_id' or code=='different_origin' then return 'unknown','check_source' end
    if code=='missing_provider' then return 'unknown','check_provider' end
    if code=='resolution_changed' or code=='entry_unresolved' then return 'unknown','refresh' end
    local primary=unique(inv,ids[1])
    if not primary then return 'unknown','check_source' end
    if code=='active_version_mismatch' then
        local world,disk=primary.active_numeric_version,primary.numeric_version
        if inv.world and primary.active and math.type(world)=='integer' and math.type(disk)=='integer'
                and world>=0 and world<=2147483647 and disk>=0 and disk<=2147483647 and world~=disk then
            return 'observed','compare_builds'
        end
        return 'unknown','compare_builds'
    elseif code=='scope_override' then
        if #ids==1 and resolved(f,inv,primary,primary) then return 'informational','check_scope' end
        return 'unknown','refresh'
    elseif code=='entry_shadowed' or code=='hotkey_overlap' then
        local peer=unique(inv,ids[2])
        if #ids~=2 or not peer or peer==primary then return 'unknown','check_source' end
        if code=='entry_shadowed' then
            if resolved(f,inv,primary,peer) then return 'observed','check_script_order' end
        elseif inv.shortcuts and inv.shortcuts.status=='observed' then
            return 'potential','test_hotkeys'
        end
    end
    return 'unknown','refresh'
end

local function classify(f,inv)
    if f.source=='aw' then
        -- Registry decisions remain meaningful even when discovery fails.
        if f.severity=='blocked' then return 'blocked',aw_actions[f.code] or 'diagnose_aw' end
        if f.code=='optional_version' or f.code=='optional_blocked' then return 'potential','check_optional' end
        return 'unknown','diagnose_aw'
    end
    if not inv or inv.available~=true or inv.partial or not inv.packages then return 'unknown','refresh' end
    if f.source=='offline' then return offline(f,inv) end
    if f.source=='live' then return live(f,inv) end
    return 'unknown','refresh'
end

function assess(issue,inventory)
    local classification,action=classify(issue,inventory)
    return classification,action,hints[action]
end
