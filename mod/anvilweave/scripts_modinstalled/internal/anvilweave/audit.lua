-- Author-facing compatibility checks. Read the current sample without
-- starting profiling, changing registrations or taking any resource.
--@ module=true
local diagnostics = reqscript('internal/anvilweave/diagnostics')
local registry = reqscript('internal/anvilweave/registry')
local runtime = reqscript('internal/anvilweave/runtime')
local native = reqscript('internal/anvilweave/native')

local function issue(report, owner, code, key, message, advice, warning)
    table.insert(report.issues, {id=code..'/'..owner..'/'..key, code=code, affected={owner},
        severity=warning and 'warning' or 'error', message=message, advice=advice})
end

local function callbacks(report, sample)
    -- Failures are retained even with timing off. A timed failure may also
    -- appear in that bounded history. Report each label once.
    local counts = {}
    local function failure(row, count)
        local key = row.owner..'/'..row.label
        counts[key] = math.max(counts[key] or 0, count)
    end
    for _,row in ipairs(sample.failures) do failure(row, row.count) end
    for _,row in ipairs(sample.callbacks) do
        if row.errors>0 then failure(row, row.errors) end
        if row.slow>0 then
            issue(report, row.owner, 'slow_callback', row.label,
                ('%s  %d/%d slow calls, peak %.2f ms self time'):format(
                    row.label,row.slow,row.calls,row.self_max_ms),
                'Review anvilweave performance and split expensive work across ticks.', true)
        end
    end
    for key,count in pairs(counts) do
        local owner,label = key:match('^([^/]+)/(.+)$')
        issue(report, owner, 'callback_error', label, label..'  failures recorded '..count,
            'Check the DFHack log and anvilweave performance for this callback.')
    end
end

local advice = {
    plugin_missing='Check the author installation notes and DFHack hack/plugins directory.',
    plugin_unloaded='Check plug and the DFHack log for load errors and ABI requirements.',
    plugin_unknown='Verify the plugin and DFHack version manually with plug and anvilweave doctor.',
    plugin_version='Use a matching DFHack build and plugin package.',
    plugin_disabled='Check whether this feature should be enabled for the current fortress.',
    plugin_no_switch='Check the declaration. This plugin has no enable switch.',
}

function snapshot(scope)
    assert(scope==nil or (type(scope)=='string' and scope:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')),
        'expected a mod ID')
    local ids, checks = registry.audit_targets(scope)
    local report = diagnostics.snapshot(scope,checks)
    if report.registered==0 then
        issue(report, scope, 'unregistered', '', 'No registration found.',
            'Check the mod ID and the startup log.')
    end
    for _,r in ipairs(report.plugins) do
        if not r.ok then
            issue(report, r.owner, r.code, r.name, native.describe(r), advice[r.code], r.optional)
        end
    end
    local coverage = {timing='outside_fortress', active=false, calls=0, overflow=false, untimed={}}
    local sampled = {}
    report.coverage = coverage
    if report.fortress then
        local store=reqscript('internal/anvilweave/records').snapshot(scope)
        report.storage={pending=store.pending,errors=store.errors,backups=store.backups}
        for _,row in ipairs(store.records) do
            if row.problem then
                issue(report,row.owner,'storage_'..row.status,row.id,row.id..'  '..row.advice,
                    'Run anvilweave storage '..row.owner..' to inspect saved versions.')
            end
        end
        local p = runtime.performance(scope)
        coverage.active, coverage.calls, coverage.overflow = p.active, p.calls, p.overflow
        coverage.timing = p.calls>0 and 'sampled' or 'no_samples'
        coverage.slow_ms = p.slow_ms
        for _,row in ipairs(p.owners) do sampled[row.owner]=true end
        callbacks(report, p)
    end
    for _,id in ipairs(ids) do
        if not sampled[id] then table.insert(coverage.untimed,id) end
    end
    report.errors, report.warnings = 0, 0
    for _,f in ipairs(report.issues) do
        if f.severity=='warning' then report.warnings=report.warnings+1
        else report.errors=report.errors+1 end
    end
    table.sort(report.issues,function(a,b)
        if a.severity~=b.severity then return a.severity=='error' end
        return a.id<b.id
    end)
    report.ok = report.errors==0
    report.status = not report.ok and 'fail' or report.warnings>0 and 'warn'
        or (coverage.calls==0 or coverage.overflow or #coverage.untimed>0) and 'partial' or 'pass'
    return report
end

function lines(report)
    local c = report.coverage
    local out = {('[%s] %s  registered %d  links %d  plugin checks %d  errors %d  warnings %d'):format(
        report.status:upper(), report.scope or 'all', report.registered, #report.dependencies,
        #report.plugins, report.errors, report.warnings)}
    for _,f in ipairs(report.issues) do
        local message = f.sources and f.title or f.message
        out[#out+1] = ('[%s] %s  %s  %s'):format(f.severity:upper(),f.code,
            table.concat(f.affected,', '),message)
        if f.chain then out[#out+1] = '  '..table.concat(f.chain,' -> ') end
        out[#out+1] = '  '..f.advice
        if f.sources then out[#out+1] = '  Run anvilweave diagnostics '..f.affected[1]..' for sources.' end
    end
    for _,slot in ipairs(report.claims) do
        if slot.waiting>0 then
            out[#out+1] = ('[QUEUE] %s  holder %s  waiting %d'):format(
                slot.resource,slot.owner,slot.waiting)
        end
    end
    if not report.fortress then
        out[#out+1]='[SKIP] Load a fortress to check live resources and callbacks.'
    elseif c.calls==0 then
        out[#out+1]='[SKIP] No timed calls. Run anvilweave profile start, exercise the mod and audit again.'
    else
        out[#out+1]=('[SAMPLE] %d timed calls  slow at %d ms self time  profiler %s'):format(
            c.calls,c.slow_ms,c.active and 'on' or 'off')
        if #c.untimed>0 then
            out[#out+1]='[SKIP] No timed callbacks for '..table.concat(c.untimed,', ')
        end
    end
    if c.overflow then out[#out+1]='[LIMIT] Some timings are grouped. Per-mod coverage is incomplete.' end
    if report.storage and report.storage.pending>0 then
        out[#out+1]='[INFO] Pending migrations  '..report.storage.pending..'  See anvilweave storage.'
    end
    return out
end
