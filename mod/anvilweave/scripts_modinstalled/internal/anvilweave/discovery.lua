--@ module=true
-- Match declarations by script origin. A DF package ID alone is never a
-- provider, a running client, a grant of authority or a compatibility verdict.
local host=reqscript('internal/anvilweave/host-discovery')
local registry=reqscript('internal/anvilweave/registry')
local runtime=reqscript('internal/anvilweave/runtime')
local check=reqscript('internal/anvilweave/discovery-check')
local builtin=debug.getinfo(1,'S').source

local function label(s)
    return type(s)=='string' and #s<=255 and s:find('%S') and not s:find('[/\\:%c]') and s or nil
end

local function partial(out)
    out.partial=true
    out.reason=out.reason or 'invalid_metadata'
end

local function declare(roots,by_id)
    local names={}
    for _,d in ipairs(registry.diagnose()) do
        names[d.id]=true
        local matched={}
        for _,origin in ipairs(d.sources) do
            if d.id=='anvilweave' and origin=='builtin' then origin=builtin end
            local path=origin:sub(1,1)=='@' and host.normalize(origin)
            -- An entry can call register from internal/ rather than its command.
            local root=path and (path:match('^(.+/scripts_modinstalled)/') or
                                  path:match('^(.+/scripts_modactive)/'))
            local row=roots[root]
            if row and not matched[row] then
                matched[row]=true
                table.insert(row.declarations,{id=d.id,ok=d.ok,version=d.version})
            end
        end
    end
    for _,dep in ipairs(registry.findings().dependencies) do
        if dep.state=='missing' and by_id[dep.target] then
            for _,row in ipairs(by_id[dep.target]) do
                table.insert(row.needed_by,dep.owner)
                table.insert(row.findings,{code='missing_provider',severity='warning',peer=dep.owner,range=dep.range})
            end
        end
    end
    return names
end

local function less(a,b)
    if a.name~=b.name then return a.name<b.name end
    return a.scope<b.scope
end

local function collect(out,packages)
    local rows,roots,by_id,groups={},{},{},{}
    for _,pkg in ipairs(packages) do
        local id=label(pkg.id)
        if not id then
            partial(out)
        else
            local r={id=id,version=label(pkg.version),numeric_version=pkg.numeric_version,
                active_numeric_version=pkg.active_numeric_version,active=pkg.active,mounted=#pkg.roots>0,entries={},declarations={},needed_by={},findings={}}
            if pkg.version and not r.version then partial(out) end
            rows[#rows+1]=r
            by_id[id]=by_id[id] or {}
            table.insert(by_id[id],r)
            for _,dir in ipairs(pkg.roots) do
                local key=host.normalize(dir)
                if not key or roots[key]~=nil then
                    if key then roots[key]=false end
                    partial(out)
                else roots[key]=r end
            end
            for _,e in ipairs(pkg.entries) do
                local name=label(e.name)
                if not name then partial(out)
                else
                    local entry={name=name,scope=e.scope,selected=e.selected}
                    table.insert(r.entries,entry)
                    local key=e.command or name
                    groups[key]=groups[key] or {}
                    table.insert(groups[key],{row=r,entry=entry,resolved=e.resolved})
                end
            end
            table.sort(r.entries,less)
        end
    end
    local names=declare(roots,by_id)
    for _,r in ipairs(rows) do
        r.duplicate=#by_id[r.id]>1
        local same=false
        for _,d in ipairs(r.declarations) do
            if d.id==r.id then same=true end
            if not d.ok then r.blocked=true end
        end
        r.other_source=names[r.id]==true and not same
        r.legacy=not names[r.id] and runtime.has_client(r.id)
        if #r.declarations>0 then r.state='registered'
        elseif r.other_source then r.state='unlinked'
        elseif not r.mounted then r.state='no_scripts'
        else r.state='external' end
        r.shadowed=0
        for _,e in ipairs(r.entries) do
            if e.selected==false then
                r.shadowed=r.shadowed+1
            end
        end
    end
    return rows,groups
end

local function inventory(scope,request)
    assert(scope==nil or label(scope),'Expected one DF package ID')
    local ok,sample=pcall(host.snapshot)
    if not ok then sample={available=false,reason='inventory_unavailable'} end
    local out={available=sample.available,world=sample.world or false,partial=sample.partial or false,
        reason=sample.reason,packages={},registered=0,external=0,no_scripts=0,unlinked=0,shadowed=0}
    if not out.available then
        check.analyze(out,{},{},scope,request)
        return out
    end
    if request then
        for _,pkg in ipairs(sample.packages) do
            if pkg.id==scope then
                for _,entry in ipairs(pkg.entries) do
                    if entry.name==request.name then request[#request+1]=entry end
                end
            end
        end
    end
    -- Resolve all entries before filtering so the winner can be outside the filter.
    local rows,groups=collect(out,sample.packages)
    for _,r in ipairs(rows) do
        if not scope or r.id==scope then
            out.packages[#out.packages+1]=r
            out[r.state]=out[r.state]+1
            out.shadowed=out.shadowed+r.shadowed
        end
    end
    check.analyze(out,rows,groups,scope,request)
    table.sort(out.packages,function(a,b)
        if a.id~=b.id then return a.id<b.id end
        if a.numeric_version~=b.numeric_version then return (a.numeric_version or -1)>(b.numeric_version or -1) end
        return (a.version or '')<(b.version or '')
    end)
    return out
end

function snapshot(scope)
    return inventory(scope)
end

-- This identifies one file on disk, never the identity of a running script.
function script_info(id,name)
    if not label(id) or not label(name) or id=='.' or id=='..' or name=='.' or name=='..' then
        return nil,'invalid_request'
    end
    local request={name=name}
    local out=inventory(id,request)
    if not out.available then return nil,'inventory_unavailable' end
    if out.partial then return nil,'incomplete' end
    local pkg=out.packages[1]
    if not pkg then return nil,'missing_package' end
    if pkg.duplicate then return nil,'ambiguous_package' end
    if #request==0 then return nil,'missing_entry' end
    if #request~=1 then return nil,'ambiguous_entry' end
    local entry=request[1]
    if entry.selected==false then return nil,'shadowed' end
    if entry.selected~=true then return nil,'incomplete' end
    local ok,hash,n=pcall(host.fingerprint,entry)
    if not ok then return nil,'read_failed' end
    if not hash then return nil,n end
    return {id=id,name=name,scope=entry.scope,world=out.world,active=pkg.active,
        version=pkg.version,numeric_version=pkg.numeric_version,state=pkg.state,
        legacy=pkg.legacy,other_source=pkg.other_source,sha256=hash,bytes=n}
end

local labels={registered='AW declaration',external='No AW declaration',
    no_scripts='No script mount',unlinked='ID only'}
local hints={
    hotkey_overlap='Possible hotkey overlap',
    entry_shadows='Selected ahead of another package',
    entry_shadowed='Command resolves elsewhere',
    scope_override='Override within this package',
    entry_unresolved='Command source unknown',
    resolution_changed='Source changed during scan',
    active_version_mismatch='World and disk builds differ',
    duplicate_id='Multiple packages share this ID',
    different_origin='Same AW ID, source not matched',
    legacy_client='Same-ID client, ownership unknown',
    declaration_blocked='Blocked AW declaration',
    missing_provider='Required AW provider missing',
}
local function summary(report)
    if not report.available then return 'Discovery unavailable  /  '..report.reason end
    return ('%s%d packages   %d linked   %d warnings   %d shadowed'):format(
        report.partial and 'PARTIAL   ' or '',#report.packages,report.registered,
        report.analysis.warnings,report.shadowed)
end

local function evidence(f)
    if f.code=='hotkey_overlap' then
        local focus=f.focus=='' and '*' or f.focus
        return f.combo..' @ '..focus..'   '..f.entry..' / '..f.peer..' ('..f.peer_entry..')'
    end
    if f.code=='active_version_mismatch' then
        return ('world #%d  /  disk #%d'):format(f.world_build,f.disk_build)
    end
    local value=f.entry and f.entry..' / '..f.scope or ''
    if f.peer then
        if f.entry then value=value..'  /  ' end
        value=value..f.peer..(f.peer_scope and ' / '..f.peer_scope or '')
    end
    if f.range then value=value..'  '..f.range end
    if (f.count or 0)>1 then value=value..'  +'..(f.count-1) end
    return value~='' and value or nil
end

-- The console, text manager and graphic manager use the same evidence.
-- Labels are fixed captions. Values cannot provide markup or UI actions.
local function present(r,report,line,brief)
    if report.partial and not brief then line('Incomplete inventory',report.reason,'unknown') end
    local version=(r.version or '?')..(r.numeric_version and '  #'..r.numeric_version or '')
    line('DF package',r.id..'  '..version)
    if not brief then
        line(labels[r.state])
        line(report.world and (r.active and 'World active' or 'Outside world list') or 'No world loaded')
    end
    local search,versions,dependency,keys,uncertain,blocked
    for _,f in ipairs(r.findings) do
        line(hints[f.code],evidence(f),f.severity,brief and f.code)
        if f.code=='entry_shadowed' or f.code=='entry_shadows' then search=true end
        if f.code=='duplicate_id' or f.code=='different_origin' or f.code=='active_version_mismatch' then
            versions=true
        end
        if f.code=='missing_provider' then dependency=true end
        if f.code=='hotkey_overlap' then keys=true end
        if f.severity=='unknown' then uncertain=true end
        if f.code=='declaration_blocked' then blocked=true end
    end
    if keys then line('Check both actions on this screen. Rebind one if needed.') end
    if uncertain then line('Wait for loading to finish, then press Ctrl-R to recheck.') end
    if blocked then line('Open dependency diagnostics for the blocked AW ID.') end
    if search then line('Check script search order and use distinct command names.') end
    if versions then line('Check the installed versions and registration source.') end
    if dependency then line('A package ID alone cannot satisfy an AW dependency.') end
    if brief then return end
    if #r.findings==0 then
        if #r.entries==0 then line('No mounted entries to compare.')
        elseif not report.partial then line('No observed entry conflict.') end
    end
    for _,d in ipairs(r.declarations) do
        line(d.ok and 'Declared' or 'Blocked',d.id..'  '..(d.version or '?'))
    end
    for _,e in ipairs(r.entries) do
        local text='unresolved'
        if e.selected then text='selected'
        elseif e.selected==false then text='shadowed by '..(e.resolved_by or 'another script path') end
        line('Command',e.name..'  /  '..e.scope..'  /  '..text)
    end
    if report.shortcuts and report.shortcuts.status~='observed' then
        line('Hotkey check incomplete',report.shortcuts.reason,'unknown')
    end
    if r.state~='registered' then line('Runtime compatibility unknown.') end
end

local function describe(r,report,brief)
    local lines={}
    present(r,report,function(label,value,_,code)
        local prefix=code and '['..code..'] ' or ''
        lines[#lines+1]=prefix..label..(value and '  '..value or '')
    end,brief)
    return table.concat(lines,'\n')
end

function content(scope)
    local report,items=snapshot(scope),{}
    for i,r in ipairs(report.packages) do
        local warning,unknown
        for _,f in ipairs(r.findings) do
            if f.severity=='warning' then warning=warning or f end
            if f.severity=='unknown' then unknown=unknown or f end
        end
        local target=#r.declarations==1 and r.declarations[1].id or nil
        local first=warning or unknown
        local caption=first and hints[first.code] or labels[r.state]
        items[i]={id=r.duplicate and r.id..'/'..i or r.id,title=r.id,sub=caption,
            state=r.blocked and 'BLOCKED' or warning and 'WARNING' or nil,
            detail=describe(r,report),owner=target,action=target and 'Diagnose' or nil,
            discovery=r,inventory={world=report.world,partial=report.partial,reason=report.reason,shortcuts=report.shortcuts}}
    end
    return items,summary(report),report.available and 'No matching DF package in this inventory.'
        or 'DFHack package inventory unavailable. Registered mods are still listed in Mods.'
end

function draw(item,line)
    present(item.discovery,item.inventory,function(label,value,severity)
        line(label,value,severity=='warning' and COLOR_YELLOW or severity and COLOR_GREY or COLOR_WHITE)
    end)
end

function format(report,brief)
    local lines={summary(report)}
    if report.partial then table.insert(lines,'Incomplete inventory  /  '..report.reason) end
    local a=report.analysis
    if brief then
        table.insert(lines,('Read-only  /  %s  /  %d cross-package names  /  %d unresolved'):format(
            a.status,a.collisions,a.unknown))
    end
    if report.shortcuts and report.available then
        local keys=report.shortcuts
        table.insert(lines,('Hotkeys  /  %s  /  %d matched  /  %d possible overlaps%s'):format(
            keys.status,keys.matched,keys.overlaps,keys.reason and '  /  '..keys.reason or ''))
    end
    local found=false
    for _,r in ipairs(report.packages) do
        if not brief or #r.findings>0 then
            table.insert(lines,describe(r,report,brief))
            found=true
        end
    end
    if brief and report.available then
        -- Single-package scans must still account for every other claimant.
        for _,g in ipairs(report.collisions) do
            if g.cross_package then
                local candidates={}
                for _,c in ipairs(g.candidates) do
                    candidates[#candidates+1]=c.id..'/'..c.scope..'/'..c.name
                end
                table.insert(lines,'['..g.resolution..'] '..table.concat(candidates,'  |  '))
            end
        end
        if not found then
            table.insert(lines,a.status=='not_found' and 'No matching DF package.'
                or 'No findings in the observed entries.')
        end
        table.insert(lines,'Runtime compatibility unknown. No scripts executed by this scan.')
    end
    return table.concat(lines,'\n')
end
