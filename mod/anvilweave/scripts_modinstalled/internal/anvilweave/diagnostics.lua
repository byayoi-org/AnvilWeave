-- Read-only, on-demand snapshot for the console, mod center and API.
--@ module=true
local registry = reqscript('internal/anvilweave/registry')
local runtime = reqscript('internal/anvilweave/runtime')

local titles = {
    unavailable='Mod reported unavailable',
    missing='Missing dependency', version='Version mismatch', blocked='Dependency blocked',
    optional_version='Optional version mismatch', optional_blocked='Optional mod blocked',
    duplicate_id='Duplicate mod ID', invalid_declaration='Invalid declaration',
    cycle='Dependency cycle', exclusive='Exclusive resource', conflict='Declared conflict',
    resource_unknown='Unknown resource key',resource_conflict='Conflicting resource packs',
    resource_animation='Incompatible animation preset',
    component_unavailable='AW component unavailable',
    host_version='Host version mismatch',host_unknown='Host version unavailable',
}

local function advice(f)
    local code, owner = f.code, f.affected[1]
    if code=='resource_conflict' then
        return 'Choose a source for '..f.resource..' in Packs or increase one pack priority.'
    elseif code=='resource_unknown' or code=='resource_animation' then
        return 'Check '..f.resource..' and the target version with anvilweave packs '..owner..'.'
    elseif code=='component_unavailable' then
        return ('Check anvilweave compat %s. Verify the AW package for %s and fully restart DFHack.'):format(
            owner,f.profile)
    elseif f.profile then
        return ('Check anvilweave compat %s. Update AnvilWeave for the %s profile or use a listed host.'):format(
            owner,f.profile)
    elseif code=='host_version' or code=='host_unknown' then
        return ('Check %s %s with anvilweave compat %s. Use a matching mod release.'):format(
            f.target,f.range,owner)
    elseif code=='missing' then
        return ('Check that %s %s is installed, enabled and registered. Compare same-name packages with anvilweave conflicts %s. A DF ID alone is insufficient.'):
            format(f.target, f.range, f.target)
    elseif code=='version' or code=='optional_version' then
        return ('Use %s %s or update %s to a compatible release.'):format(f.target, f.range, owner)
    elseif code=='duplicate_id' then
        return 'Check the source paths. Keep one copy, or ask the authors to use distinct mod IDs.'
    elseif code=='unavailable' then
        return 'Check the startup reason reported by '..owner..' and its installation or host requirements.'
    elseif code=='invalid_declaration' then
        return 'Update '..owner..' or send its author the registration error and source below.'
    elseif code=='cycle' then
        return 'Check for compatible updates. Authors can remove a required link or make it optional.'
    elseif code=='exclusive' then
        return 'Keep one provider of '..f.resource..' or use releases that share it via claim().'
    elseif code=='conflict' then
        if owner==f.target then return 'Ask the author of '..owner..' to remove the self-conflict.' end
        return 'Update '..owner..' or use a compatible '..f.target..' outside '..f.range..'.'
    end
end

local function describe(f)
    if f.code=='conflict' then
        return ('%s conflicts with %s %s, found %s'):format(f.affected[1],f.target,f.range,f.found)
    end
    if f.code=='missing' then
        return ('%s requires %s %s, not registered'):format(f.affected[1], f.target, f.range)
    end
    if f.code=='version' or f.code=='optional_version' then return f.affected[1]..' '..f.message end
    return f.message
end

-- Propagate the nearest direct failure back through required links once.
-- Optional links never block a provider. A cycle already explains its own edges.
local function index(findings)
    local roots, dependents, queue, cycles = {}, {}, {}, {}
    local function mark(id, issue, via)
        if roots[id] then return end
        roots[id] = {issue=issue, via=via}
        queue[#queue+1] = id
    end
    for _, f in ipairs(findings) do
        f.message = describe(f)
        if f.code=='blocked' then
            local list = dependents[f.target] or {}
            list[#list+1] = f.affected[1]
            dependents[f.target] = list
        elseif f.severity=='error' then
            for i,id in ipairs(f.affected) do
                mark(id,f)
                if f.code=='cycle' then
                    cycles[id..'/'..f.affected[i % #f.affected + 1]] = true
                end
            end
        end
    end
    local head = 1
    while head<=#queue do
        local target = queue[head]
        for _, id in ipairs(dependents[target] or {}) do mark(id,roots[target].issue,target) end
        head = head+1
    end
    return roots, cycles
end

local function explain(f, roots)
    f.title = titles[f.code]
    f.id = table.concat({f.code, table.concat(f.affected,'/'), f.resource or f.target or ''},'/')
    local cause = f
    if f.code=='blocked' or f.code=='optional_blocked' then
        local chain, id = {f.affected[1]}, f.target
        while id do
            chain[#chain+1] = id
            f.cause_owner = id
            cause, id = roots[id].issue, roots[id].via
        end
        if cause.code=='missing' or cause.code=='version' then chain[#chain+1] = cause.target end
        f.chain, f.cause_code, f.cause = chain, cause.code, cause.message
    end
    f.advice = advice(cause)
    if f.severity=='warning' and not f.resource then
        f.advice = 'Optional for '..f.affected[1]..'. This link alone does not block startup. '..f.advice
    end
end

local function includes(ids, scope)
    if not scope then return true end
    for _,id in ipairs(ids) do if id==scope then return true end end
    return false
end

local function involved(slot, scope)
    if not scope or slot.owner==scope then return true end
    for _, waiter in ipairs(slot.waiters) do if waiter.id==scope then return true end end
    return false
end

-- Explain metadata only. Do not include a shared value or a raw callback error.
local function shared_findings(report)
    report.shared=report.fortress and runtime.shared_issues(report.scope) or {}
    for _,s in ipairs(report.shared) do
        local reason=s.reason
        local route=s.provider..'/'..s.key
        local owner=s.id..'/'..s.listener
        local advice
        if reason=='missing' then
            advice='Optional provider absent. Base features still work. Install '..s.provider..' for this link.'
        elseif reason=='interface_version' or reason=='mod_version' then
            local what=reason=='interface_version' and 'Interface' or 'Mod'
            advice=('%s version needs %s, found %s. Check compatible releases of both mods.'):format(
                what,s.expected,s.actual)
        elseif reason=='not_shared' then
            local provider=runtime.lifecycle_report(s.provider).mods[1]
            if provider and provider.status~='running' then
                advice='Provider '..provider.status..'. Check anvilweave lifecycle '..s.provider..'.'
            else
                advice='Key unavailable. Check publication of '..route..' with the provider author.'
            end
        elseif reason=='listener_error' then
            advice='Listener stopped after a callback error. Check anvilweave logs '..s.id..' and re-subscribe.'
        elseif reason=='feedback_limit' then
            advice='Notification limit reached. Check for callbacks that write back to '..route..'.'
        else
            advice='Check anvilweave doctor '..s.provider..' and the direct dependency declared by '..s.id..'.'
        end
        s.message=owner..' <- '..route..'  '..reason
        s.advice=advice
        if reason=='listener_error' or reason=='feedback_limit' then
            report.warnings=report.warnings+1
            report.issues[#report.issues+1]={id='shared/'..owner..'/'..route,
                code='shared_'..reason,title='Shared data / '..reason,affected={s.id},
                severity='warning',message=s.message,advice=advice}
        else
            s.waiting=true
        end
    end
end

-- The dashboard and diagnostics collect the same live warnings. These are
-- queries only, never a key rebind, option getter or client callback.
local function runtime_findings(report,audit_checks)
    local scope=report.scope
    if report.fortress then
        -- Report bad media after an explicit bind. Static conflicts already
        -- have a single finding in the registry, independent of client count.
        for _,r in ipairs(runtime.resource_bindings(scope)) do
            if r.state=='failed' or r.state=='fallback' and r.attempted then
                local resource=r.owner..'/'..r.kind..'/'..r.key
                -- A consumer's local key is qualified by its library ID.
                local key=r.owner==r.target and r.key or r.key:sub(#r.target+2)
                local affected={r.owner}
                if r.target~=r.owner then affected[#affected+1]=r.target end
                if r.attempted then affected[#affected+1]=r.attempted end
                report.warnings=report.warnings+1
                report.issues[#report.issues+1]={id='media/'..r.target..'/'..resource,
                    pack_path=r.target..'/'..r.kind..'/'..key,
                    code='resource_binding',title='Media '..r.state,severity='warning',
                    affected=affected,message=resource..'  '..(r.reason or r.fallback)..
                        (r.attempted and '  pack '..r.attempted or ''),
                    advice=r.reason=='occupied' and
                        'Check for a manual binding or another pack using this key in '..r.owner..'.'
                        or 'Inspect anvilweave packs '..r.owner..' and check the source files.'}
            end
        end
        -- Group by target and kind, leaving the full key list in Languages.
        local grouped={}
        for _,f in ipairs(runtime.languages(scope).issues) do
            local id='translation/'..f.owner..'/'..f.code
            local item=grouped[id]
            if not item then
                item={id=id,language=true,code='translation_'..f.code,severity='warning',
                    affected={f.owner},message=f.message,count=0,
                    advice='Inspect anvilweave ui languages '..f.owner..' for details.'}
                if f.code=='conflict' then
                    item.pack_path=f.owner..'/translations/'..f.language..'/'..f.key
                    item.advice='Choose a translation in anvilweave ui packs '..f.owner..'.'
                end
                grouped[id]=item
                report.warnings=report.warnings+1
                report.issues[#report.issues+1]=item
            end
            item.count=item.count+1
            item.title='Translations / '..f.code..' ('..item.count..')'
        end
        for _,r in ipairs(runtime.hotkeys(scope).entries) do
            if r.reason then
                report.warnings=report.warnings+1
                report.issues[#report.issues+1]={id='hotkey/'..r.id,hotkey=r.id,
                    title='Hotkey '..r.state,code='hotkey_'..r.state,severity='warning',
                    affected={r.owner},message=r.id..'  '..r.combo..'  '..r.reason,
                    advice='Open anvilweave ui hotkeys '..r.owner..' to change or disable the shortcut.'}
            end
        end
    end
    shared_findings(report)
    report.lifecycle=runtime.lifecycle_report(scope)
    local services=reqscript('internal/anvilweave/lifecycle')
    for _,r in ipairs(report.lifecycle.mods) do
        local code=services.warning(r)
        if code then
            report.warnings=report.warnings+1
            report.issues[#report.issues+1]={id='lifecycle/'..r.id,code=code,
                title='Lifecycle '..r.status,severity='warning',affected={r.id},
                message=r.id..'  '..(r.reason or r.stop_error or r.last_error or r.status),
                advice='Inspect anvilweave lifecycle '..r.id..' before restarting.'}
        end
    end
    local compatibility,plugins=reqscript('internal/anvilweave/compat').snapshot(scope,nil,audit_checks)
    report.compatibility=compatibility
    if audit_checks then report.plugins=plugins end
    for _,mod in ipairs(compatibility.mods) do
        if mod.status=='degraded' then
            for _,f in ipairs(mod.features) do
                if not f.ok then
                    report.warnings=report.warnings+1
                    report.issues[#report.issues+1]={id='capability/'..mod.id..'/'..f.key,
                        title='Unavailable feature '..f.key,code='feature_unavailable',severity='warning',
                        affected={mod.id},feature=f.key,message=f.key..'  '..f.reason,
                        advice='Inspect anvilweave compat '..mod.id..' for all requirements.'}
                end
            end
        end
    end
end

-- Read once when opening/refreshing Home or Mods. Avoid building dependency
-- chains, claim queues and scoped reports per mod. Only enrich detached copies.
-- Keep a legacy client's warnings visible without counting it as registered.
function center_clients()
    local rows=registry.diagnose()
    local live={fortress=runtime.ready(),issues={},warnings=0}
    runtime_findings(live)
    local totals={registered=0,blocked=0,warnings=live.warnings}
    local by_id,other={},{}
    for _,row in ipairs(rows) do
        by_id[row.id]=row
        if row.id~='anvilweave' then
            totals.registered=totals.registered+1
            if not row.ok then totals.blocked=totals.blocked+1 end
            totals.warnings=totals.warnings+#row.warnings
        end
    end
    for _,f in ipairs(live.issues) do
        -- A binding can involve several mods but is one runtime warning.
        local owner=f.affected[1]
        local row=by_id[owner]
        if row then row.warnings[#row.warnings+1]=f.message
        else other[owner]=(other[owner] or 0)+1 end
    end
    return rows,totals,other
end

function snapshot(scope,audit_checks)
    assert(scope==nil or type(scope)=='string', 'expected a mod ID')
    local report,findings = registry.findings(scope)
    report.scope, report.fortress, report.issues, report.claims = scope, runtime.ready(), {}, {}
    local roots, cycles = index(findings)
    for _, f in ipairs(findings) do
        if includes(f.affected,scope) and
                not (f.code=='blocked' and cycles[f.affected[1]..'/'..f.target]) then
            explain(f,roots)
            table.insert(report.issues,f)
        end
    end
    runtime_findings(report,audit_checks)
    table.sort(report.issues,function(a,b)
        if a.severity~=b.severity then return a.severity=='error' end
        if (a.chain~=nil)~=(b.chain~=nil) then return not a.chain end
        return a.id<b.id
    end)
    if report.fortress then
        for _, slot in ipairs(runtime.claims()) do
            if involved(slot,scope) then table.insert(report.claims,slot) end
        end
    end
    return report
end

function heading(report,clients_only)
    local registered=report.registered
    if clients_only and not report.scope and registry.check('anvilweave') then
        registered=registered-1
    end
    return ('%s%d blocked   %d warnings   %d registered   %s'):format(
        report.scope and report.scope..'  /  ' or '', report.blocked, report.warnings,
        registered, report.fortress and 'Resources '..#report.claims or 'outside fortress')
end

function summary(report)
    if report.registered==0 then
        return 'No registration for '..report.scope..'. Check the mod ID and startup log. Inspect compares the same DF package ID only.'
    end
    return 'No blocking dependencies or declared conflicts. Only registered mods are checked.'
        ..('\n\nDependency checks   %d'):format(#report.dependencies)
        ..(report.fortress and '' or '\nLoad a fortress to see live ownership.')
end

function dependency(link)
    return ('%s  %s\n%s  %s\nRegistered  %s'):format(link.optional and 'Optional for' or 'Required by',
        link.owner, link.target, link.range, link.found or (link.state=='blocked' and 'unknown' or 'absent'))
end

function detail(f)
    local lines = {'Affected  '..table.concat(f.affected,', ')}
    if f.chain then lines[#lines+1] = table.concat(f.chain,' -> ') end
    lines[#lines+1] = '\n'..f.advice
    lines[#lines+1] = '\n'..(f.cause or f.message)
    return table.concat(lines,'\n')
end

function group_detail(row)
    if not row.resources then return '' end
    local text='Group  '..table.concat(row.resources,' + ')
    if row.blocked_resource then
        text=text..'  /  needs '..row.blocked_resource..' from '..row.blocked_by
    end
    return text
end

function resource(slot)
    local lines = {('Holder    %s  (%d)'):format(slot.owner, slot.priority), 'Waiting   '..slot.waiting}
    if slot.resources then table.insert(lines,2,group_detail(slot)) end
    for i, waiter in ipairs(slot.waiters) do
        lines[#lines+1] = ('  %d. %s  (%d)'):format(i,waiter.id,waiter.priority)
        if waiter.resources then lines[#lines+1]='     '..group_detail(waiter) end
    end
    lines[#lines+1] = '\nPriority first, then mod ID. A group needs all its resources together.'
    return table.concat(lines,'\n')
end
