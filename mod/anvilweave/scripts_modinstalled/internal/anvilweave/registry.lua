-- Declarations are independent of fortress handles. Resolve the whole graph
-- lazily so registration order never decides whether a dependency exists.
--@ module=true

local versions = reqscript('internal/anvilweave/versions')
local compat = reqscript('internal/anvilweave/compat')
local settings = reqscript('internal/anvilweave/settings')
local pack_policy=reqscript('internal/anvilweave/pack-policy')
local core = 'anvilweave'
local cache
-- DFHack retains this environment when the registry script is reloaded.
declarations = declarations or {}

local function sorted(t)
    local keys = {}
    for k in pairs(t) do keys[#keys+1] = k end
    table.sort(keys)
    return keys
end

local function copy(t, path)
    if type(t) ~= 'table' then return t end
    path = path or {}
    assert(not path[t] and not getmetatable(t), 'expected plain, acyclic declaration tables')
    path[t] = true
    local result = {}
    for k,v in pairs(t) do result[k] = copy(v, path) end
    path[t] = nil
    return result
end

local function name(id)
    assert(type(id) == 'string' and id:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),
        'invalid mod ID or resource name: '..tostring(id))
end

local fields = {version=true, unavailable=true, requires=true, optional=true, conflicts=true, exclusive=true, ui=true,
                translations=true,default_language=true,language_packs=true,resources=true,resource_packs=true,
                config=true, configVersion=true, migrations=true, plugin_checks=true, records=true,
                compatibility=true,lifecycle=true}
local function validate(spec)
    assert(type(spec)=='table', 'expected a declaration table')
    for k in pairs(spec) do assert(fields[k], 'unknown declaration key: '..tostring(k)) end
    versions.validate(spec.version)
    if spec.unavailable~=nil then
        local why=spec.unavailable
        assert(type(why)=='string' and #why<=512 and why:find('%S') and not why:find('%c'),
            'expected a single-line unavailability reason (1-512 bytes)')
        for k in pairs(spec) do
            assert(k=='version' or k=='unavailable','an unavailable mod can only report its version and reason')
        end
        return
    end
    for _, kind in ipairs({'requires','optional','conflicts'}) do
        if spec[kind] == nil then spec[kind] = {} end
        assert(type(spec[kind]) == 'table', 'expected a dependency map: '..kind)
        for id, range in pairs(spec[kind]) do
            name(id)
            versions.check_range(range)
        end
    end
    if spec.exclusive == nil then spec.exclusive = {} end
    assert(type(spec.exclusive)=='table', 'expected exclusive resource names')
    local seen, length = {}, 0
    for k, resource in pairs(spec.exclusive) do
        name(resource)
        assert(math.type(k)=='integer' and k>0 and k<=#spec.exclusive and not seen[resource],
            'expected an array of distinct exclusive resource names')
        seen[resource], length = true, length+1
    end
    assert(length == #spec.exclusive, 'sparse resource list')
    if spec.ui ~= nil then reqscript('internal/anvilweave/panels').validate(spec.ui) end
    if spec.plugin_checks ~= nil then reqscript('internal/anvilweave/native').validate(spec.plugin_checks) end
    if spec.compatibility~=nil then compat.validate(spec.compatibility) end
    if spec.lifecycle~=nil then reqscript('internal/anvilweave/lifecycle').validate(spec.lifecycle) end
    if spec.records~=nil then
        assert(type(spec.records)=='table','expected a map of data records')
        local data=reqscript('internal/anvilweave/data')
        for key,record in pairs(spec.records) do name(key); data.validate(record) end
    end
    if spec.resources~=nil or spec.resource_packs~=nil then
        reqscript('internal/anvilweave/packs').validate(spec)
    end
    if spec.translations~=nil or spec.default_language~=nil or spec.language_packs~=nil then
        reqscript('internal/anvilweave/localization').validate(spec)
    end
    settings.validate(spec)
end

function init(version)
    if not declarations[core] or declarations[core].builtin.version ~= version then
        declarations[core] = {builtin={version=version, requires={}, optional={}, conflicts={}, exclusive={}}}
        cache = nil
    end
end

function declare(id, spec, origin)
    name(id)
    assert(id ~= core, 'reserved Mod ID: '..core)
    local ok, result = pcall(function()
        local snapshot = copy(spec)
        validate(snapshot)
        return snapshot
    end)
    -- DFHack's module scanner catches errors. Keep the failing source visible
    -- in doctor instead of silently letting its mod use legacy access.
    declarations[id] = declarations[id] or {}
    declarations[id][origin] = ok and result or {invalid=tostring(result)}
    cache = nil
    if not ok then return false, result end
    return true
end

function forget(id, origin)
    if id == core or not declarations[id] or not declarations[id][origin] then return false end
    declarations[id][origin] = nil
    if not next(declarations[id]) then declarations[id] = nil end
    cache = nil
    return true
end

-- A duplicate ID is absent from the resolved plan even while its original
-- source remains registered. Do not expose the declaration or its callbacks.
function has_lifecycle_source(id,origin)
    local spec=declarations[id] and declarations[id][origin]
    return spec~=nil and spec.lifecycle~=nil
end

function unload_world()
    for id, sources in pairs(declarations) do
        for origin in pairs(sources) do
            -- A Lua file source can also be relative, e.g. @scripts_modactive/mod.lua.
            local path = '/'..origin:gsub('^@','')
            if path:find('/scripts_modactive/',1,true) then forget(id, origin) end
        end
    end
end

function clear_locale_observations()
    if cache and cache.locale then cache.locale.observed,cache.locale.seen={},{} end
end

-- The same resolver evaluates live declarations and hypothetical versions.
-- No cache writes, pack preferences or client callbacks belong in this pass.
local function resolve_graph(declarations,host)
    local ids, specs, reports, owners = sorted(declarations), {}, {}, {}
    -- Keep one structured finding for a shared cause. The legacy reports
    -- still describe the effect from each participant's point of view.
    local issues, links, mismatches = {}, {}, {}
    local function link(owner, target, range, optional)
        local provider = specs[target]
        local entry = {owner=owner, target=target, range=range, optional=optional,
            found=provider and provider.version, state='ready'}
        links[owner] = links[owner] or {}
        table.insert(links[owner],entry)
        return entry
    end
    local function issue(affected, detail, message, reverse)
        detail.affected = affected
        detail.message = message
        detail.severity = detail.severity or 'error'
        issues[#issues+1] = detail
        for i, id in ipairs(affected) do
            local row = reports[id]
            local list = detail.severity=='warning' and row.warnings or row.errors
            list[#list+1] = i>1 and reverse or message
        end
    end
    for _, id in ipairs(ids) do
        local sources = sorted(declarations[id])
        local spec = declarations[id][sources[1]]
        reports[id] = {id=id, version=spec.version, sources=sources, errors={}, warnings={}}
        if #sources > 1 then
            issue({id}, {code='duplicate_id', sources=sources},
                'duplicate ID '..id..' in '..table.concat(sources, ', '))
        elseif spec.invalid then
            issue({id}, {code='invalid_declaration', sources=sources},
                'invalid declaration in '..sources[1]..': '..spec.invalid)
        elseif spec.unavailable then
            -- Keep a blocked report for dependents without activating any declarations.
            issue({id}, {code='unavailable',sources=sources}, id..' unavailable: '..spec.unavailable)
        else
            specs[id] = spec
            local rule=spec.compatibility
            if rule and (rule.df or rule.dfhack or rule.profile) then
                host=host or compat.host()
                for _,c in ipairs(compat.host_checks(rule,host)) do
                    if not c.ok then
                        issue({id},{code=c.code,target=c.name,range=c.expected,found=c.actual,profile=c.profile},
                            id..'  '..c.reason)
                    end
                end
            end
            for _, resource in ipairs(spec.exclusive) do
                owners[resource] = owners[resource] or {}
                table.insert(owners[resource], id)
            end
        end
    end
    for _, resource in ipairs(sorted(owners)) do
        local list = owners[resource]
        if #list > 1 then
            issue(list, {code='exclusive', resource=resource},
                'exclusive resource '..resource..' claimed by '..table.concat(list, ', '))
        end
    end
    for _, id in ipairs(ids) do
        local spec = specs[id]
        if spec then
            for _, dep in ipairs(sorted(spec.conflicts)) do
                if specs[dep] and versions.matches(specs[dep].version, spec.conflicts[dep]) then
                    local affected = {id}
                    if dep ~= id and dep ~= core then affected[2] = dep end
                    issue(affected, {code='conflict', target=dep, range=spec.conflicts[dep],
                        found=specs[dep].version}, 'conflict with '..dep..' '..specs[dep].version,
                        'conflict declared by '..id)
                end
            end
        end
    end

    -- Mark every member of a cycle. Other dependents receive a blocked edge.
    local stack, visiting, done, order = {}, {}, {}, {}
    local function visit(id)
        if done[id] or not specs[id] then return end
        if visiting[id] then
            local first = visiting[id]
            local message = 'dependency cycle: '..table.concat(stack, ' -> ', first)..' -> '..id
            issue({table.unpack(stack,first)}, {code='cycle'}, message)
            return
        end
        stack[#stack+1] = id
        visiting[id] = #stack
        local required = specs[id].requires
        for _, dep in ipairs(sorted(required)) do
            local range = required[dep]
            local edge = link(id,dep,range,false)
            if not reports[dep] then
                edge.state = 'missing'
                issue({id}, {code='missing', target=dep, range=range}, 'missing '..dep..' '..range)
            else
                visit(dep)
                if specs[dep] and not versions.matches(specs[dep].version, range) then
                    edge.state = 'version'
                    issue({id}, {code='version', target=dep, range=range, found=specs[dep].version},
                        'requires '..dep..' '..range..', found '..specs[dep].version)
                elseif #reports[dep].errors > 0 then
                    edge.state = 'blocked'
                    if not visiting[dep] then
                        issue({id}, {code='blocked', target=dep, range=range}, 'blocked dependency '..dep)
                    end
                end
            end
        end
        stack[#stack], visiting[id], done[id] = nil, nil, true
        order[#order+1]=id
    end
    for _, id in ipairs(ids) do visit(id) end
    local rows = {}
    for _, id in ipairs(ids) do
        local row, spec = reports[id], specs[id]
        row.ok = #row.errors == 0
        -- diagnose() copies the report. Keep the config schema and executable
        -- migrations private even when showing a blocked module's dependencies.
        row.requires = spec and spec.requires or {}
        row.optional = spec and spec.optional or {}
        row.conflicts = spec and spec.conflicts or {}
        row.exclusive = spec and spec.exclusive or {}
        row.configKeys = sorted(spec and spec.config or {})
        if spec then
            for _, dep in ipairs(sorted(spec.optional)) do
                local edge = link(id,dep,spec.optional[dep],true)
                if not reports[dep] then
                    edge.state = 'absent'
                elseif #reports[dep].errors > 0 then
                    edge.state = 'blocked'
                    issue({id}, {code='optional_blocked', severity='warning', target=dep,
                        range=spec.optional[dep]}, 'optional dependency blocked: '..dep)
                elseif specs[dep] and not versions.matches(specs[dep].version, spec.optional[dep]) then
                    edge.state = 'version'
                    mismatches[id]=mismatches[id] or {}
                    mismatches[id][dep]=true
                    issue({id}, {code='optional_version', severity='warning', target=dep,
                        range=spec.optional[dep], found=specs[dep].version},
                        'optional '..dep..' '..spec.optional[dep]..', found '..specs[dep].version)
                end
            end
        end
        rows[#rows+1] = row
    end
    return {rows=rows, reports=reports, specs=specs, issues=issues, links=links,
        mismatches=mismatches,host=host,order=order},issue
end

function update_impact(changes)
    return reqscript('internal/anvilweave/impact').snapshot(changes,declarations,resolve_graph)
end

-- A single host snapshot for all alternatives. Never activate candidate specs.
function repair_advice(candidates,previous)
    local impact=reqscript('internal/anvilweave/impact')
    local graph=resolve_graph(declarations)
    return reqscript('internal/anvilweave/repair').build(graph,candidates,previous,function(id,version)
        return impact.effects(id,version,declarations,resolve_graph,graph)
    end)
end

-- Every trial starts from the same unmodified declarations and host.
function repair_plans(candidates,previous)
    local impact=reqscript('internal/anvilweave/impact')
    local graph=resolve_graph(declarations)
    return reqscript('internal/anvilweave/repair-plans').build(graph,candidates,previous,function(changes)
        return impact.project(changes,declarations,resolve_graph,graph)
    end)
end

local function resolve()
    local host
    if cache and pack_policy.entered_site(cache.packs.prefs) then cache=nil end
    if cache then
        if not cache.host then return cache end
        host=compat.host(cache.host)
        if cache.host.df_raw==host.df_raw and cache.host.dfhack==host.dfhack
                and cache.host.platform==host.platform then return cache end
    end
    local state,issue=resolve_graph(declarations,host)
    state.packs={targets={},issues={},slots={},providers={},revision={}}
    for _,row in ipairs(state.rows) do
        local spec=state.specs[row.id]
        if spec and (spec.resources or spec.resource_packs or spec.language_packs) then
            state.packs=reqscript('internal/anvilweave/packs').build(state.rows,state.specs,issue)
            break
        end
    end
    cache=state
    return cache
end

-- Read-only projection for the version watch. Neither private declarations
-- nor their origins are exposed. Reuse it until the graph or host changes.
function watch_source()
    local state=resolve()
    if not state.reports[core] then return end
    local h=state.watch_host
    local host=state.host or compat.host(h)
    if not h or h.df~=host.df or h.dfhack~=host.dfhack or h.platform~=host.platform then
        state.watch_sample=reqscript('internal/anvilweave/watch-model').capture(state,host)
        state.watch_host=host
    end
    return state.watch_sample
end

-- The graph is borrowed by the projection only. Never store it, call
-- compatibility probes or put provider declarations in the baseline.
function watch_review(sample,report)
    assert(cache and cache.watch_sample==sample,'Watch sample changed')
    return reqscript('internal/anvilweave/watch-review').build(report,cache)
end

-- Private, provider-first plan. Walk through unmanaged libraries so a managed
-- consumer also waits for the services behind those libraries.
function lifecycle_plan()
    local state=resolve()
    if state.plan then return state.plan end
    local plan={list={},by_id={}}
    for _,id in ipairs(state.order) do
        local spec,row=state.specs[id],state.reports[id]
        if spec.lifecycle then
            local providers,seen={},{}
            local function visit(key)
                if seen[key] then return end
                seen[key]=true
                local dep=state.specs[key]
                if dep.lifecycle then providers[key]=true
                else for sub in pairs(dep.requires) do visit(sub) end end
            end
            if row.ok then for key in pairs(spec.requires) do visit(key) end end
            local entry={id=id,origin=row.sources[1],version=spec.version,rule=spec.lifecycle,
                blocked=row.errors[1],requires=sorted(providers)}
            plan.list[#plan.list+1]=entry
            plan.by_id[id]=entry
        end
    end
    state.plan=plan
    return plan
end

-- Site choices affect only optional resources and warnings. They never
-- restart mod lifecycles or change whether a dependency is available.
function reset_pack_state()
    pack_policy.shutdown()
    cache=nil
end

function change_pack(action,key,value,revision)
    local index=pack_index()
    assert(not revision or revision==index.revision,'Pack list changed. Refresh Packs.')
    pack_policy.update(index,action,key,value)
    cache=nil
    return index,pack_index()
end

function pack_index()
    local state=resolve()
    if not state.packs.prefs then
        state.packs.prefs=pack_policy.preferences()
    end
    locale_index()
    return state.packs
end

function resource_index()
    return resolve().packs
end

-- Only the consumer's own declaration grants access. Optional dependency
-- warnings leave the consumer running, but never waive a version constraint.
function shared_access(id,target)
    local s=resolve()
    local consumer=s.reports[id]
    if not consumer or not consumer.ok then return false,'not_registered' end
    if id==target then return true end
    local range=consumer.requires[target] or consumer.optional[target]
    if not range then return false,'undeclared' end
    local provider=s.reports[target]
    if not provider then return false,'missing' end
    if not provider.ok then return false,'blocked' end
    -- A required mismatch already blocks the reader. Reuse the optional
    -- verdict from this resolution only, including after a re-registration.
    if not consumer.requires[target] and s.mismatches[id] and s.mismatches[id][target] then return false,'mod_version' end
    return true
end

function resource_access(id,target)
    local s=resolve()
    if not s.reports[id] or not s.reports[id].ok then return false,'not_registered' end
    if id~=target and not s.specs[id].requires[target] then return false,'not_required' end
    return true
end

function locale_index()
    local state=resolve()
    if not state.locale then
        state.locale=reqscript('internal/anvilweave/localization').build(state.rows,state.specs,state.packs)
    end
    return state.locale
end

function check(id, range)
    local row = resolve().reports[id]
    if not row then return false, 'not registered: '..tostring(id) end
    if not row.ok then return false, id..': '..table.concat(row.errors, '; ') end
    if range ~= nil and not versions.matches(row.version, range) then
        return false, id..' '..range..' required, found '..row.version
    end
    return true
end

-- Resolve paths from a single, unambiguous mod declaration.
function script_origin(id)
    if not declarations[id] then return nil end
    local row=resolve().reports[id]
    return row and row.ok and row.sources[1] or nil
end

function allowed(id)
    if not declarations[id] then return true end
    return check(id)
end

function diagnose()
    return copy(resolve().rows)
end

-- Only unique, valid, available declarations participate in a preview.
-- A provider blocked by its dependencies still has a usable spec.
function preview_roster()
    local state,rows=resolve(),{}
    for i,r in ipairs(state.rows) do
        local reason
        if not state.specs[r.id] then
            reason=#r.sources>1 and 'duplicate_id' or r.version and 'unavailable' or 'invalid_declaration'
        end
        rows[i]={id=r.id,version=r.version,ok=r.ok,warning=#r.warnings>0,reason=reason}
    end
    return rows
end

-- Mirror the dashboard's blocked count without copying the graph or
-- querying native plugins on every toolbar update.
function has_blocked(sample)
    -- The launcher has just observed this exact graph. A reentrant
    -- registration invalidates cache and forces an independent resolution.
    local state=sample and cache and cache.watch_sample==sample and cache or resolve()
    if state.has_blocked==nil then
        state.has_blocked=false
        for _,row in ipairs(state.rows) do
            if row.id~=core and not row.ok then state.has_blocked=true;break end
        end
    end
    return state.has_blocked
end

function findings(scope)
    local state = resolve()
    local report = {registered=0, blocked=0, warnings=0, dependencies={}}
    for _,row in ipairs(state.rows) do
        if not scope or row.id==scope then
            report.registered = report.registered+1
            if not row.ok then report.blocked = report.blocked+1 end
            report.warnings = report.warnings+#row.warnings
            for _,link in ipairs(state.links[row.id] or {}) do
                table.insert(report.dependencies,copy(link))
            end
        end
    end
    return report, copy(state.issues)
end

-- Native checks describe the current machine. Keep them out of the cached
-- dependency graph, including when a plugin is loaded after registration.
function audit_targets(scope)
    local state, checks, ids = resolve(), {}, {}
    for _, row in ipairs(state.rows) do
        if not scope or row.id==scope then
            ids[#ids+1] = row.id
            local spec = state.specs[row.id]
            local plugins = spec and spec.plugin_checks
            for _, plugin in ipairs(plugins and sorted(plugins) or {}) do
                local check = copy(plugins[plugin])
                check.owner, check.name = row.id, plugin
                checks[#checks+1] = check
            end
        end
    end
    return ids, checks
end

-- Expose only the declarative host requirements to the compatibility reader.
function compat_targets(scope)
    local state,targets=resolve(),{}
    for _,row in ipairs(state.rows) do
        if not scope or row.id==scope then
            local spec=state.specs[row.id]
            targets[#targets+1]={id=row.id,version=row.version,ok=row.ok,reason=row.errors[1],
                spec=spec and spec.compatibility,plugins=spec and spec.plugin_checks}
        end
    end
    return targets
end

function capability(id,key)
    local ok,reason=check(id)
    if not ok then return false,reason end
    local spec=resolve().specs[id].compatibility
    local rule=spec and spec.features and spec.features[key]
    if not rule then return false,'undeclared capability '..id..'/'..key end
    local row=compat.probe(rule)
    return row.ok,row.reason
end

function schema(id)
    assert(check(id))
    return resolve().specs[id]
end

function record(id,key)
    if not declarations[id] then return end
    local spec=resolve().specs[id]
    return spec and spec.records and spec.records[key]
end
