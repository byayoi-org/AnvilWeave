-- Host constraints and read-only capability probes. Never require a mod's
-- module, execute a probed function or change plugin state.
--@ module=true
local versions=reqscript('internal/anvilweave/versions')
local native=reqscript('internal/anvilweave/native')
local hosts=reqscript('internal/anvilweave/hosts')
local function sorted(map)
    local keys={}
    for k in pairs(map or {}) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end
local function identifier(s)
    return type(s)=='string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')
end
local function plain(t,what)
    assert(type(t)=='table' and not getmetatable(t),'expected a plain '..what..' table')
end
function host(previous) return hosts.info(previous) end

-- Numeric stable releases reuse AW's arbitrary-precision comparison.
-- Pre-release/build suffixes must be named explicitly and never pass a range.
local function stable(kind,s)
    if type(s)~='string' then return end
    local a,b,c
    if kind=='df' then a,b=s:match('^(%d+)%.(%d+)$');c='0'
    else a,b,c=s:match('^(%d+)%.(%d+)%-r(%d+)$') end
    if not a then return end
    local function digits(v) return (v:gsub('^0+(%d)','%1')) end
    return digits(a)..'.'..digits(b)..'.'..digits(c)
end
local function exact_hack(s)
    return type(s)=='string' and s:match('^%d+%.%d+%-[a-zA-Z0-9][a-zA-Z0-9._%-]*$')
end
local function matches(kind,actual,range)
    assert(type(range)=='string' and range:find('%S') and not range:find('%c'),
        'expected a nonempty '..kind..' version constraint')
    local current=stable(kind,actual)
    local pass=true
    for term in range:gmatch('%S+') do
        local op,want=term:match('^([<>=]*)(%d.*)$')
        assert(op and (op=='' or op=='=' or op=='<' or op=='<=' or op=='>' or op=='>='),
            'invalid '..kind..' comparison '..term)
        local normalized=stable(kind,want)
        if normalized then
            if not current or not versions.matches(current,op..normalized) then pass=false end
        else
            assert(kind=='dfhack' and exact_hack(want) and (op=='' or op=='='),
                'invalid '..kind..' release '..term)
            if actual~=want then pass=false end
        end
    end
    return pass
end

local function validate_paths(list)
    plain(list,'Lua API list')
    local count,seen=0,{}
    for k,path in pairs(list) do
        assert(math.type(k)=='integer' and k>=1 and k<=#list and type(path)=='string'
            and path:match('^dfhack%.') and not path:find('%.%.') and not path:match('%.$')
            and not seen[path],'expected distinct dfhack function paths')
        for part in path:gmatch('[^.]+') do
            assert(part:match('^[a-zA-Z_][a-zA-Z0-9_]*$'),'invalid Lua API path '..path)
        end
        seen[path]=true
        count=count+1
    end
    assert(count==#list and count>0,'expected a nonempty dense Lua API list')
end
local function validate_rule(rule,root)
    plain(rule,'compatibility')
    assert(next(rule),'empty compatibility declaration')
    for k,v in pairs(rule) do
        if k=='df' or k=='dfhack' then matches(k,nil,v)
        elseif k=='profile' then
            assert(identifier(v) and hosts.known(v),'unknown AW host profile '..tostring(v))
        elseif root and k=='features' then
            plain(v,'feature map')
            assert(next(v),'empty compatibility feature map')
            for key,feature in pairs(v) do
                assert(identifier(key),'invalid compatibility feature name')
                validate_rule(feature,false)
            end
        elseif not root and k=='lua' then validate_paths(v)
        elseif not root and k=='plugins' then
            plain(v,'plugin check')
            assert(next(v),'empty plugin check map')
            for _,opts in pairs(v) do
                plain(opts,'plugin options')
                assert(opts.optional==nil,'a feature requires every listed plugin')
            end
            native.validate(v)
        else error('unknown compatibility field '..tostring(k)) end
    end
end
function validate(spec) validate_rule(spec,true) end

local function add(row,kind,name,expected,actual,ok,code,reason)
    local item={kind=kind,name=name,expected=expected,actual=actual,ok=ok}
    if not ok then
        item.code,item.reason=code,reason
        row.ok=false
        row.reason=row.reason or reason
    end
    row.checks[#row.checks+1]=item
    return item
end
local function version_checks(rule,h)
    local row={ok=true,checks={}}
    if rule.profile then
        local key=rule.profile
        local expected,component=hosts.describe(key)
        local actual=('%s DF %s / %s'):format(h.platform or '?',h.df_raw or '?',h.dfhack or '?')
        local known=h.platform and h.df_raw and h.dfhack
        local item
        if component then
            item=add(row,'profile',key,'verified component',expected,false,'component_unavailable',
                ('AW profile %s unavailable (%s)'):format(key,expected))
        else
            item=add(row,'profile',key,expected,actual,hosts.accepts(key,h,h.dfhack),
                known and 'host_version' or 'host_unknown',
                ('AW profile %s requires %s, found %s'):format(key,expected,actual))
        end
        item.profile=key
    end
    for _,kind in ipairs{'df','dfhack'} do
        local range=rule[kind]
        if range then
            local actual=h[kind]
            local label=kind=='df' and 'DF' or 'DFHack'
            local reason=('%s requires %s, found %s'):format(label,range,actual or 'unknown')
            add(row,kind,label,range,actual,matches(kind,actual,range),
                actual and 'host_version' or 'host_unknown',reason)
        end
    end
    return row
end
function host_checks(rule,h) return version_checks(rule,h).checks end

local function available(path)
    local value=dfhack
    for part in path:sub(8):gmatch('[^.]+') do
        if type(value)~='table' then return false end
        value=rawget(value,part)
    end
    return type(value)=='function'
end

-- Batch every plugin check in a report, including existing audit checks.
local function prepare(rule,h,requests,targets)
    local row=version_checks(rule,h)
    for _,path in ipairs(rule.lua or {}) do
        local ok=available(path)
        add(row,'lua',path,'function',ok and 'function' or 'unavailable',ok,
            'lua_missing','Unavailable Lua function '..path)
    end
    for _,name in ipairs(sorted(rule.plugins)) do
        local spec=rule.plugins[name]
        requests[#requests+1]={name=name,enabled=spec.enabled,dfhack=spec.dfhack}
        targets[#requests]=row
    end
    return row
end
local function finish(requests,targets)
    local extra={}
    for i,plugin in ipairs(native.check_all(requests)) do
        local row=targets[i]
        if row then
            local item=add(row,'plugin',plugin.name,plugin.expected,plugin.state,
                plugin.ok,plugin.code,native.describe(plugin))
            item.plugin=plugin
        else extra[#extra+1]=plugin end
    end
    return extra
end
function probe(rule)
    validate_rule(rule,false)
    local h,requests,targets=host(),{},{}
    local row=prepare(rule,h,requests,targets)
    finish(requests,targets)
    row.host=h
    return row
end

local function compare_plugin(report,owner,key,name,expected)
    local previous,current=report.previous_dfhack,report.host.dfhack
    if not previous or not current or not expected then return end
    if (previous==expected)~=(current==expected) then
        report.changes[#report.changes+1]={owner=owner,feature=key,kind='plugin',
            name=name,expected=expected,before=previous==expected,after=current==expected}
    end
end
local function compare(report,owner,key,row)
    local previous=report.previous_dfhack
    if not previous or not report.host.dfhack then return end
    for _,c in ipairs(row.checks) do
        if c.kind=='plugin' then
            compare_plugin(report,owner,key,c.name,c.expected)
        elseif c.code~='host_unknown' and c.code~='component_unavailable' then
            local before
            if c.kind=='profile' then
                -- Test the previous release pair against today's profiles.
                -- Pairing an old DFHack with today's DF gives spurious changes.
                local prior={df=report.previous_df,df_raw=report.previous_df,platform=report.host.platform}
                before=hosts.accepts(c.profile,prior,previous)
            elseif c.kind=='df' then
                before=matches('df',report.previous_df,c.expected)
            elseif c.kind=='dfhack' then
                before=matches('dfhack',previous,c.expected)
            end
            if before~=nil and before~=c.ok then
                report.changes[#report.changes+1]={owner=owner,feature=key,kind=c.kind,
                    name=c.name,expected=c.expected,before=before,after=c.ok}
            end
        end
    end
end

-- Advice is independent of the legacy registration status. A declaration
-- cannot demonstrate working gameplay, or that a future AW build will fix it.
local advice={
    declared_match='Declared checks match. Test the mod in a fortress.',
    fallback='Optional functionality is unavailable. Check the fallback in a fortress.',
    check_aw='Check for an AW release verified for this host or use a listed host.',
    check_mod='Check the mod release and its declared requirements with the author.',
    dependencies='Check required mods with anvilweave diagnostics %s.',
    conflict='Resolve conflicting declarations with anvilweave diagnostics %s.',
    plugin='Verify required native plugins with anvilweave plugins %s.',
    component='Check the AW component package and its supported hosts.',
    lifecycle='Check the session state with anvilweave lifecycle %s.',
    unverified='Insufficient host or mod evidence. Verify the requirements before relying on this mod.',
}
local registry_actions={
    missing='dependencies',version='dependencies',blocked='dependencies',
    duplicate_id='conflict',exclusive='conflict',conflict='conflict',cycle='conflict',
    invalid_declaration='check_mod',unavailable='unverified',
    optional_version='fallback',optional_blocked='fallback',
}
local function recommend(report,registry,sources,plugins)
    local pending={}
    for _,row in ipairs(report.mods) do pending[row.id]={} end
    local _,issues=registry.findings(report.scope)
    for _,issue in ipairs(issues) do
        local action=registry_actions[issue.code]
        if action then
            for _,owner in ipairs(issue.affected) do
                if pending[owner] then pending[owner][action]=true end
            end
        end
    end
    local lifecycle=reqscript('internal/anvilweave/lifecycle')
    for _,r in ipairs(reqscript('internal/anvilweave/runtime').lifecycle_report(report.scope).mods) do
        if pending[r.id] and (lifecycle.warning(r) or r.status=='stopped') then
            pending[r.id].lifecycle=true
        end
    end
    -- An audit already has a batched native inventory. A normal query must
    -- not initiate extra plugin scans or infer success from a missing scan.
    for _,p in ipairs(plugins or {}) do
        if pending[p.owner] and not p.ok then
            pending[p.owner][p.optional and 'fallback' or 'plugin']=true
        end
    end
    local h=report.host
    local coherent=h.platform and h.df and exact_hack(h.dfhack) and h.dfhack:match('^(%d+%.%d+)%-')==h.df
    local standard=coherent and hosts.accepts('fortress-lua',h,h.dfhack)
    for i,row in ipairs(report.mods) do
        local flags=pending[row.id]
        if not plugins then
            for _,p in pairs(sources[i].plugins or {}) do
                if not p.optional then flags.plugin=true
                elseif p.dfhack and h.dfhack and p.dfhack~=h.dfhack then flags.fallback=true end
            end
        end
        for _,check in ipairs(row.checks) do
            if not check.ok then
                if check.code=='component_unavailable' then flags.component=true
                elseif check.code=='host_unknown' or (check.kind=='dfhack' and not exact_hack(h.dfhack)) then
                    flags.unverified=true
                elseif check.kind=='profile' then flags[coherent and 'check_aw' or 'unverified']=true
                else flags.check_mod=true end
            end
        end
        local degraded=flags.fallback or row.status=='degraded'
        flags.fallback=nil
        local actions=sorted(flags)
        if #actions==0 then
            local spec=sources[i].spec
            if not row.ok or not coherent or not spec or (not spec.profile and not standard) then
                actions[1]='unverified'
            elseif degraded then actions[1]='fallback'
            elseif spec.profile or spec.df or spec.dfhack then actions[1]='declared_match'
            else actions[1]='unverified' end
        end
        row.action=#actions>1 and 'multiple' or actions[1]
        local messages={}
        for _,action in ipairs(actions) do messages[#messages+1]=advice[action]:format(row.id) end
        row.advice=table.concat(messages,' ')
    end
end

function snapshot(scope,previous,extra)
    assert(scope==nil or identifier(scope),'expected a mod ID')
    assert(previous==nil or exact_hack(previous),'expected an exact previous DFHack version')
    local registry=reqscript('internal/anvilweave/registry')
    local h=host()
    local report={scope=scope,host=h,previous_dfhack=previous,previous_df=previous and previous:match('^(%d+%.%d+)%-'),
        mods={},changes={},
        ready=0,undeclared=0,degraded=0,blocked=0,unavailable=0}
    local requests,targets={},{}
    for _,check in ipairs(extra or {}) do requests[#requests+1]=check end
    local sources=registry.compat_targets(scope)
    for _,source in ipairs(sources) do
        local spec=source.spec
        local row=version_checks(spec or {},h)
        row.id,row.version,row.features=source.id,source.version,{}
        row.status=not source.ok and 'blocked' or spec and 'ready' or 'undeclared'
        row.reason=row.reason or source.reason
        row.ok=source.ok and row.ok
        if not row.ok then row.status='blocked' end
        if previous then
            for _,name in ipairs(sorted(source.plugins)) do
                compare_plugin(report,row.id,nil,name,source.plugins[name].dfhack)
            end
        end
        for _,key in ipairs(sorted(spec and spec.features)) do
            local f=prepare(spec.features[key],h,requests,targets)
            f.key=key
            row.features[#row.features+1]=f
        end
        report.mods[#report.mods+1]=row
    end
    local audit_checks=finish(requests,targets)
    for _,row in ipairs(report.mods) do
        compare(report,row.id,nil,row)
        for _,f in ipairs(row.features) do
            compare(report,row.id,f.key,f)
            if not row.ok then
                f.ok=false
                f.reason=f.reason or row.reason
            elseif not f.ok then
                row.status='degraded'
                report.unavailable=report.unavailable+1
            end
        end
        report[row.status]=report[row.status]+1
    end
    recommend(report,registry,sources,extra and audit_checks)
    return report,audit_checks
end
local function heading(r)
    return ('DF %s   DFHack %s   Ready %d   Degraded %d   Blocked %d   Undeclared %d'):format(
        r.host.df or '?',r.host.dfhack or '?',r.ready,r.degraded,r.blocked,r.undeclared)
end
function content(r)
    local title=heading(r)
    local lines={title,'Only registered mods and declared requirements are checked.'}
    for _,key in ipairs(sorted(hosts.profiles())) do
        local state=hosts.accepts(key,r.host,r.host.dfhack) and 'MATCH' or 'UNVERIFIED'
        local detail,component=hosts.describe(key)
        if component then state=component=='absent' and 'OPTIONAL' or 'UNAVAILABLE' end
        lines[#lines+1]=('AW profile %s [%s]  %s'):format(key,state,detail)
    end
    if #r.mods==0 then lines[#lines+1]='No registration for '..(r.scope or 'any mod') end
    if r.previous_dfhack then
        lines[#lines+1]='Comparison assumes DF '..r.previous_df..' on this platform with current AW policies.'
        lines[#lines+1]=r.host.dfhack and ('Host constraint matches changed since %s  %d'):format(
            r.previous_dfhack,#r.changes) or 'Current DFHack version unknown. Cannot compare.'
        for _,change in ipairs(r.changes) do
            lines[#lines+1]=('[%s] %s%s  %s  %s'):format(change.after and 'NOW MATCHES' or 'NO LONGER MATCHES',
                change.owner,change.feature and '/'..change.feature or '',change.name,change.expected)
        end
    end
    local items={{id='summary',title='Host compatibility',sub=r.host.dfhack or 'Unknown host',
        detail=table.concat(lines,'\n')}}
    local function detail(list,row)
        for _,c in ipairs(row.checks) do
            list[#list+1]=c.plugin and native.describe(c.plugin) or
                ('[%s] %s   needs %s   found %s'):format(c.ok and 'OK' or c.code,c.name,c.expected,c.actual or '?')
        end
    end
    for _,m in ipairs(r.mods) do
        local list={('[%s] %s  %s'):format(m.status:upper(),m.id,m.version or '?')}
        list[#list+1]=m.advice
        if m.status=='undeclared' then list[#list+1]='No host requirements declared.' end
        if m.reason then list[#list+1]=m.reason end
        detail(list,m)
        for _,f in ipairs(m.features) do
            list[#list+1]=('[%s] %s'):format(f.ok and 'READY' or 'UNAVAILABLE',f.key)
            detail(list,f)
        end
        items[#items+1]={id='compat/'..m.id,owner=m.id,title=m.id,sub=m.status,
            state=m.status=='blocked' and 'BLOCKED' or m.status=='degraded' and 'WARNING' or nil,
            detail=table.concat(list,'\n')}
    end
    return items,title
end
