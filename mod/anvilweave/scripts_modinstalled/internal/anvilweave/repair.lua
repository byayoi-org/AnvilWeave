--@ module=true
-- Read-only advice for the registered dependency graph. No downloads, package
-- scans, lifecycle callbacks or invented releases. Only simulate known versions,
-- explicit hypotheses and single-provider isolation in actual conflicts.
local registry=reqscript('internal/anvilweave/registry')
local versions=reqscript('internal/anvilweave/versions')
local ranges=reqscript('internal/anvilweave/repair-ranges')
local limit=24

local function keys(set)
    local out={}
    for id in pairs(set or {}) do out[#out+1]=id end
    table.sort(out)
    return out
end

local function validate(input)
    if type(input)~='table' or getmetatable(input)~=nil then return nil,'invalid_request' end
    for id in pairs(input) do
        if type(id)~='string' or not id:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$') then
            return nil,'invalid_request'
        end
    end
    for _,id in ipairs(keys(input)) do
        local version=input[id]
        if type(version)~='string' or not pcall(versions.validate,version) then
            return nil,'invalid_version',id
        end
    end
    return true
end

function report(candidates)
    if candidates==nil then candidates={} end
    local ok,why,id=validate(candidates)
    if not ok then return nil,why,id end
    local previous=reqscript('internal/anvilweave/compat-watch').reference()
    return registry.repair_advice(candidates,previous)
end

-- Index all constraints, including ready clients and currently inactive bans.
-- Only propagate through edges actually blocked by a failed prerequisite.
local function index(graph)
    local rules,users={},{}
    local function rule(id,target,kind,range)
        local list=rules[target] or {}
        list[#list+1]={id=id,kind=kind,range=range}
        rules[target]=list
    end
    for _,row in ipairs(graph.rows) do
        local id=row.id
        for _,edge in ipairs(graph.links[id] or {}) do
            rule(id,edge.target,edge.optional and 'optional' or 'required',edge.range)
            if not edge.optional and edge.state=='blocked' then
                local list=users[edge.target] or {}
                list[#list+1]=id
                users[edge.target]=list
            end
        end
        for _,target in ipairs(keys(row.conflicts)) do rule(id,target,'conflict',row.conflicts[target]) end
    end
    return rules,users
end

local function affected(owners,users)
    local queue,seen={},{}
    local function add(id)
        if not seen[id] then queue[#queue+1]=id; seen[id]=true end
    end
    for _,id in ipairs(owners) do add(id) end
    local i=1
    while i<=#queue do
        for _,id in ipairs(users[queue[i]] or {}) do add(id) end
        i=i+1
    end
    table.sort(queue)
    return queue
end

local function constraints(item)
    local required,excluded,optional={},{},{}
    for _,rule in ipairs(item.rules) do
        if rule.kind=='conflict' then excluded[#excluded+1]=rule.range
        elseif rule.kind=='required' then required[#required+1]=rule.range
        else optional[#optional+1]=rule.range end
    end
    if item.code=='optional_version' then
        for _,range in ipairs(optional) do required[#required+1]=range end
    end
    item.ranges=ranges.intersect(required,excluded)
    if item.found and #item.ranges>0 then
        local lower,higher=false,false
        for _,range in ipairs(item.ranges) do
            lower=lower or #ranges.intersect({range,'<'..item.found},{})>0
            higher=higher or #ranges.intersect({range,'>'..item.found},{})>0
        end
        item.direction=lower and higher and 'either' or lower and 'downgrade' or 'upgrade'
    end
    if #item.ranges==0 and #required>0 and item.code~='optional_version' then
        item.code='incompatible'
    end
end

-- One card per provider. Never treat a blocked follower as another root.
local priority={optional_version=1,conflict=2,version=3,missing=4}
local function collect(graph,out)
    local rules,users=index(graph)
    local groups={}
    local function new(code,target)
        local item={code=code,target=target,owners={},rules={},ranges={},previews={},isolate={}}
        out.items[#out.items+1]=item
        return item
    end
    for _,issue in ipairs(graph.issues) do
        local code,id=issue.code,issue.affected[1]
        if issue.severity=='warning' then out.warnings=out.warnings+1 end
        local item
        if priority[code] then
            local target=issue.target
            item=groups[target] or new(code,target)
            groups[target]=item
            if priority[code]>priority[item.code] then item.code=code end
            item.rules=rules[target] or {}
            item.found=issue.found
        elseif code~='blocked' and code~='optional_blocked' then
            item=new(code,id)
            item.resource=issue.resource
            if code=='host_unknown' or code=='host_version' or code=='component_unavailable' then
                item.host,item.expected,item.found=issue.target,issue.range,issue.found
            end
        end
        if item then
            for _,owner in ipairs(issue.affected) do
                item.owners[owner]=true
                if (code=='exclusive' or code=='conflict') and owner~='anvilweave' then
                    item.isolate[owner]=true
                end
            end
        end
    end
    for _,item in ipairs(out.items) do
        item.owners=keys(item.owners)
        if priority[item.code] then constraints(item) end
        item.affected=affected(item.owners,item.code=='optional_version' and {} or users)
    end
    table.sort(out.items,function(a,b)
        if (a.code=='optional_version')~=(b.code=='optional_version') then return b.code=='optional_version' end
        if #a.affected~=#b.affected then return #a.affected>#b.affected end
        if a.target~=b.target then return a.target<b.target end
        if a.code~=b.code then return a.code<b.code end
        if a.host~=b.host then return (a.host or '')<(b.host or '') end
        if a.resource~=b.resource then return (a.resource or '')<(b.resource or '') end
        return table.concat(a.owners,'/')<table.concat(b.owners,'/')
    end)
end

local function fits(item,version)
    for _,range in ipairs(item.ranges) do
        if versions.matches(version,range) then return true end
    end
    return false
end

function build(graph,candidates,previous,simulate)
    local out={scope='registered',items={},blocked=0,warnings=0,truncated=false}
    for _,id in ipairs(keys(candidates)) do
        local row=graph.reports[id]
        if not row then return nil,'unknown_mod',id end
        if #row.sources>1 then return nil,'ambiguous_mod',id end
        if not graph.specs[id] then return nil,'invalid_declaration',id end
    end
    for _,row in ipairs(graph.rows) do if not row.ok then out.blocked=out.blocked+1 end end
    collect(graph,out)
    local remaining=limit
    local function preview(item,id,version,source)
        if remaining==0 then out.truncated=true;return end
        remaining=remaining-1
        local p=simulate(id,version)
        if p then
            p.source=source
            if version then p.fits=fits(item,version) end
            item.previews[#item.previews+1]=p
        end
    end
    -- Give explicit hypotheses priority over remembered versions and removals.
    for _,item in ipairs(out.items) do
        local id=item.target
        if #item.rules>0 and candidates[id] and candidates[id]~=item.found then
            preview(item,id,candidates[id],'candidate')
        end
    end
    for _,item in ipairs(out.items) do
        local id=item.target
        local old=previous[id]
        if #item.rules>0 and old and old~=item.found and old~=candidates[id] and graph.specs[id] then
            preview(item,id,old,'baseline')
        end
    end
    for _,item in ipairs(out.items) do
        for _,id in ipairs(keys(item.isolate)) do preview(item,id,false,'isolate') end
        item.isolate=nil
    end
    return out
end

function parse(...)
    if select('#',...)==0 then return {} end
    return reqscript('internal/anvilweave/impact').parse(...)
end

local hints={
    missing='Check installation, activation and AW registration of the provider.',
    version='Compare provider releases against all required ranges.',
    incompatible='No common version. Check for updated client requirements or conflicting declarations.',
    optional_version='Optional feature only. Preserve required dependencies first.',
    conflict='Check the excluded versions. Test alternatives separately in a disposable copy.',
    exclusive='Choose one provider for this exclusive resource in a test copy.',
    cycle='Ask the authors to break the required dependency cycle.',
    duplicate_id='Check for multiple registration sources before selecting one.',
    invalid_declaration='Ask the author to check the registration error in diagnostics.',
    unavailable='Check the startup reason and requirements in diagnostics.',
    host_version='Check releases of this mod for the current host.',
    host_unknown='Verify host detection before choosing a release.',
    component_unavailable='Verify the AW component and restart DFHack.',
}
function format(r)
    local lines={('Registered declarations only. %d blocked, %d %s. No changes applied.'):format(
        r.blocked,r.warnings,r.warnings==1 and 'warning' or 'warnings')}
    if #r.items==0 then lines[#lines+1]='No dependency repairs identified.' end
    local function list(label,ids)
        if #ids>0 then lines[#lines+1]='    '..label..'  '..table.concat(ids,', ') end
    end
    for _,item in ipairs(r.items) do
        lines[#lines+1]=('[%s] %s  %s'):format(item.code,item.target,item.found or '')
        lines[#lines+1]='  '..hints[item.code]
        if item.direction then
            local look={upgrade='a newer',downgrade='an older',either='a newer or older'}
            lines[#lines+1]='  Look for '..look[item.direction]..' release within the matching range.'
        end
        if item.host then lines[#lines+1]='  '..item.host..'  '..(item.expected or '?') end
        if item.resource then lines[#lines+1]='  Resource  '..item.resource end
        list('Affected',item.affected)
        for _,rule in ipairs(item.rules) do
            lines[#lines+1]=('    %s  %s  %s'):format(rule.id,rule.kind,rule.range)
        end
        if #item.ranges>0 then lines[#lines+1]='  Matching ranges  '..table.concat(item.ranges,' OR ')
        elseif #item.rules>0 then lines[#lines+1]='  No common range for these constraints.' end
        for _,p in ipairs(item.previews) do
            lines[#lines+1]=('  Preview [%s] %s %s  %d still blocked%s'):format(
                p.source,p.id,p.version or 'remove',p.remaining,p.fits==false and '  OUTSIDE RANGE' or '')
            list('Restored',p.restored)
            list('New blocks',p.blocked)
            list('Optional losses',p.lost)
            list('Optional gains',p.gained)
        end
    end
    if r.truncated then lines[#lines+1]='Preview limit reached. Use anvilweave impact for a specific change.' end
    lines[#lines+1]='Alternatives are independent. Check actual release availability and test in a copy.'
    return table.concat(lines,'\n')
end
