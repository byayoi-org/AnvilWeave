--@ module=true
-- Pure comparison of a single inventory. Keep filesystem keys in temporary
-- records only. Never consult the registry, resolver or filesystem here.
local function add(row,code,severity,fields)
    local f=fields or {}
    f.code,f.severity=code,severity
    table.insert(row.findings,f)
end

local function less(a,b)
    if a.row.id~=b.row.id then return a.row.id<b.row.id end
    if a.entry.scope~=b.entry.scope then return a.entry.scope<b.entry.scope end
    return a.entry.name<b.entry.name
end

local function candidate(ref)
    return {id=ref.row.id,scope=ref.entry.scope,name=ref.entry.name,
        selected=ref.entry.selected,numeric_version=ref.row.numeric_version}
end

local function compare(out,group,scope)
    table.sort(group,less)
    local winner,resolved,changed,unknown,shared
    for _,ref in ipairs(group) do
        if ref.entry.selected then
            if winner then changed=true end
            winner=ref
        elseif ref.entry.selected==nil then unknown=true end
        -- An inconsistent result between two lookups is not proof that
        -- the selected entry actually displaced the other one.
        if ref.resolved then
            if resolved and resolved~=ref.resolved then changed=true end
            resolved=ref.resolved
        end
        if ref.row~=group[1].row then shared=true end
    end
    if changed then
        out.partial=true
        out.reason=out.reason or 'resolution_changed'
        winner=nil
    end
    local g,visible
    if #group>1 then
        g={candidates={},cross_package=shared or false,
            resolution=changed and 'inconsistent' or unknown and 'unknown'
                or winner and 'selected' or 'unattributed'}
        if winner and not unknown then g.winner=candidate(winner) end
        for _,ref in ipairs(group) do
            if not scope or ref.row.id==scope then visible=true end
            table.insert(g.candidates,candidate(ref))
        end
    end
    local displaced={}
    for _,ref in ipairs(group) do
        local row,e=ref.row,ref.entry
        local f={entry=e.name,scope=e.scope}
        if changed or e.selected==nil then
            add(row,changed and 'resolution_changed' or 'entry_unresolved','unknown',f)
        elseif not e.selected then
            if winner then
                e.resolved_by=winner.row.id
                e.resolved_scope=winner.entry.scope
                f.peer,f.peer_scope=e.resolved_by,e.resolved_scope
            end
            if winner and row==winner.row then
                add(row,'scope_override','info',f)
            else
                if winner then displaced[#displaced+1]=ref end
                add(row,'entry_shadowed','warning',f)
            end
        end
    end
    if winner and #displaced>0 then
        local first=displaced[1]
        add(winner.row,'entry_shadows','warning',{entry=winner.entry.name,scope=winner.entry.scope,
            peer=first.row.id,peer_scope=first.entry.scope,count=#displaced})
    end
    return visible and g or nil,not unknown and winner or nil
end

-- One finding at each end, irrespective of argument variants or repeated
-- registrations. A conflict is about the observed targets, not who bound
-- those keys, or which command DFHack will decide is applicable.
local function shortcut_finding(ref,other,combo,focus)
    add(ref.row,'hotkey_overlap','warning',{
        entry=ref.entry.name,scope=ref.entry.scope,combo=combo,focus=focus,
        peer=other.row.id,peer_entry=other.entry.name,peer_scope=other.entry.scope,
    })
end

local function shortcuts(out,targets,scope)
    local report={status='unavailable',matched=0,overlaps=0}
    out.shortcuts=report
    if not out.available then report.reason='inventory_unavailable';return end
    local hotkeys=reqscript('internal/anvilweave/hotkeys')
    local ok,bindings,reason=pcall(hotkeys.inspect_bindings,targets)
    if not ok or not bindings then report.reason='bindings_unavailable';return end
    local by_combo,seen,budget={},{},8192
    for _,b in ipairs(bindings) do
        if not scope or targets[b.name].row.id==scope then report.matched=report.matched+1 end
    end
    for _,b in ipairs(bindings) do
        local refs=by_combo[b.combo] or {}
        by_combo[b.combo]=refs
        local ref=targets[b.name]
        for _,prior in ipairs(refs) do
            budget=budget-1
            if budget<0 then reason='truncated';break end
            local other=targets[prior.name]
            if ref.row~=other.row and (not scope or ref.row.id==scope or other.row.id==scope) then
                local x,y=prior.name,b.name
                if x>y then x,y=y,x end
                local k=b.combo..':'..x..':'..y
                if not seen[k] then
                    local focus=hotkeys.shared_focus(prior.paths,b.paths)
                    if focus then
                        if report.overlaps>=256 then reason='truncated';budget=-1;break end
                        seen[k]=true
                        report.overlaps=report.overlaps+1
                        shortcut_finding(ref,other,b.combo,focus)
                        shortcut_finding(other,ref,b.combo,focus)
                    end
                end
            end
        end
        if budget<0 then break end
        refs[#refs+1]=b
    end
    report.reason=reason or out.partial and 'inventory_partial' or nil
    report.status=report.reason and 'partial' or 'observed'
end

function analyze(out,rows,groups,scope,skip_keys)
    local a={warnings=0,unknown=0,affected=0,collisions=0,entries=0}
    out.analysis_api,out.analysis,out.collisions=1,a,{}
    for _,row in ipairs(rows) do
        if row.active and row.active_numeric_version and row.numeric_version
                and row.active_numeric_version~=row.numeric_version then
            add(row,'active_version_mismatch','warning',
                {world_build=row.active_numeric_version,disk_build=row.numeric_version})
        end
        if row.duplicate then add(row,'duplicate_id','warning') end
        if row.other_source then add(row,'different_origin','warning') end
        if row.legacy then add(row,'legacy_client','info') end
        for _,d in ipairs(row.declarations) do
            if not d.ok then add(row,'declaration_blocked','warning',{peer=d.id}) end
        end
    end
    local keys,targets={},{}
    for key in pairs(groups) do keys[#keys+1]=key end
    table.sort(keys)
    for _,key in ipairs(keys) do
        local g,winner=compare(out,groups[key],scope)
        if winner and not winner.row.duplicate then targets[winner.entry.name]=winner end
        if g then
            table.insert(out.collisions,g)
            if g.cross_package then a.collisions=a.collisions+1 end
        end
    end
    if not skip_keys then shortcuts(out,targets,scope) end
    for _,row in ipairs(rows) do
        if not scope or row.id==scope then
            a.entries=a.entries+#row.entries
            local affected=false
            for _,f in ipairs(row.findings) do
                if f.severity=='warning' then
                    a.warnings=a.warnings+1
                    affected=true
                elseif f.severity=='unknown' then a.unknown=a.unknown+1 end
            end
            if affected then a.affected=a.affected+1 end
        end
    end
    a.status=not out.available and 'unavailable' or out.partial and 'partial'
        or (scope and #out.packages==0) and 'not_found'
        or a.entries==0 and 'no_entries' or 'observed'
end
