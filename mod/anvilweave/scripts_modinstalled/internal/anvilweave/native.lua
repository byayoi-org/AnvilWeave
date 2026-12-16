-- Read DFHack's plugin inventory on demand. Never load or enable native code.
--@ module=true
local host_api=reqscript('internal/anvilweave/hosts')
local function validate_name(name)
    assert(type(name)=='string' and name:match('^[a-zA-Z0-9_][a-zA-Z0-9_%-]*$'),
        'expected a plugin name without a path or .plug.dll suffix')
end

local function validate_version(version)
    assert(type(version)=='string' and version:match('^%d+%.%d+%-[a-zA-Z0-9][a-zA-Z0-9._%-]*$'),
        'expected an exact DFHack version such as 53.17-r1')
end

function validate(checks)
    assert(type(checks)=='table', 'expected a plugin_checks map')
    for name, options in pairs(checks) do
        validate_name(name)
        assert(type(options)=='table', 'expected plugin check options for '..name)
        for k,v in pairs(options) do
            if k=='dfhack' then validate_version(v)
            else
                assert((k=='enabled' or k=='optional') and type(v)=='boolean',
                    'expected dfhack, enabled or optional in plugin check for '..name)
            end
        end
    end
end

local function inspect(check, version, rows, incomplete)
    local row = rows and rows[check.name]
    local result = {name=check.name, owner=check.owner, optional=check.optional==true,
        expected=check.dfhack, require_enabled=check.enabled==true,
        dfhack=version}
    result.state = row and row.state or (rows and not incomplete and 'missing' or 'unknown')
    result.loaded = result.state=='loaded'
    if row and row.flag~='n/a' then result.enabled = row.flag=='enabled' end
    if result.expected and result.dfhack then result.version_match = result.expected==result.dfhack end
    if result.version_match==false then result.code='plugin_version'
    elseif result.state=='missing' then result.code='plugin_missing'
    elseif result.state=='unknown' or (result.expected and not result.dfhack) then result.code='plugin_unknown'
    elseif not result.loaded then result.code='plugin_unloaded'
    elseif result.require_enabled and result.enabled~=true then
        result.code=result.enabled==false and 'plugin_disabled' or 'plugin_no_switch'
    end
    result.ok = result.code==nil
    return result
end

function status(name, expected)
    validate_name(name)
    if expected~=nil then validate_version(expected) end
    return inspect({name=name,dfhack=expected}, host_api.release(), host_api.plugin_inventory())
end

function check_all(checks)
    local results = {}
    if #checks>0 then
        local version = host_api.release()
        local rows, incomplete = host_api.plugin_inventory()
        for i,check in ipairs(checks) do results[i] = inspect(check,version,rows,incomplete) end
    end
    return results
end

-- Group all owners before filtering. A scoped view should still explain
-- another mod's incompatible target for the same native plugin.
function center(scope)
    assert(scope==nil or (type(scope)=='string' and scope:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')),
        'expected a mod ID')
    local ids, checks = reqscript('internal/anvilweave/registry').audit_targets()
    local rows, incomplete = host_api.plugin_inventory()
    local report = {scope=scope, registered=not scope, dfhack=host_api.release(), available=rows~=nil,
        complete=rows~=nil and not incomplete, plugins={}, conflicts=0, errors=0, warnings=0, declared=0}
    for _,id in ipairs(ids) do if id==scope then report.registered=true end end
    local groups, selected = {}, {}
    local function group(name)
        if not groups[name] then
            local p = inspect({name=name},report.dfhack,rows,incomplete)
            groups[name]={name=name, state=p.state, loaded=p.loaded, enabled=p.enabled, checks={}}
        end
        return groups[name]
    end
    if not scope then
        for name in pairs(rows or {}) do group(name) end
    end
    for _,check in ipairs(checks) do
        if scope==check.owner then selected[check.name]=true end
        table.insert(group(check.name).checks,inspect(check,report.dfhack,rows,incomplete))
    end
    for name,g in pairs(groups) do
        if not scope or selected[name] then
            local expected, required, warn, fail
            for _,r in ipairs(g.checks) do
                if r.expected then
                    if expected and expected~=r.expected then g.conflict=true end
                    expected=r.expected
                    if not r.optional then
                        if required and required~=r.expected then g.required_conflict=true end
                        required=r.expected
                    end
                end
                if not r.ok then
                    if r.optional then warn=true else fail=true end
                end
            end
            if #g.checks>0 then report.declared=report.declared+1 end
            if g.conflict then report.conflicts=report.conflicts+1 end
            if fail then
                g.level='error'
                report.errors=report.errors+1
            elseif warn then
                g.level='warning'
                report.warnings=report.warnings+1
            else
                g.level=#g.checks>0 and 'ready' or 'other'
            end
            table.insert(report.plugins,g)
        end
    end
    local order={error=1,warning=2,ready=3,other=4}
    table.sort(report.plugins,function(a,b)
        if a.level~=b.level then return order[a.level]<order[b.level] end
        return a.name<b.name
    end)
    return report
end

function describe(r)
    local flag = r.enabled==nil and 'n/a' or (r.enabled and 'enabled' or 'disabled')
    return ('%s  %s  %s  DFHack %s%s  [%s]'):format(r.name, r.state, flag, r.dfhack or '?',
        r.expected and ' (expected '..r.expected..')' or '', r.code or 'OK')
end
