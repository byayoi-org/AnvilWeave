--@ module=true
-- Joint, read-only repair trials. Re-resolve a complete selection each time:
-- adding the totals of standalone previews misses shared prerequisites.
local registry=reqscript('internal/anvilweave/registry')
local versions=reqscript('internal/anvilweave/versions')
local max_trials,max_results,max_versions=64,8,8

local function sorted(map)
    local list={}
    for id in pairs(map) do list[#list+1]=id end
    table.sort(list)
    return list
end

local function plain(v) return type(v)=='table' and getmetatable(v)==nil end

local function normalize(input)
    if input==nil then return {} end
    if not plain(input) then return nil,'invalid_request' end
    for id in pairs(input) do
        if type(id)~='string' or not id:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$') then
            return nil,'invalid_request'
        end
    end
    local out={}
    for _,id in ipairs(sorted(input)) do
        local values=input[id]
        if type(values)=='string' then values={values} end
        if not plain(values) then return nil,'invalid_version',id end
        local n=0
        for k in pairs(values) do
            if math.type(k)~='integer' or k<1 or k>#values then return nil,'invalid_request',id end
            n=n+1
        end
        if n==0 or n~=#values then return nil,'invalid_request',id end
        if n>max_versions then return nil,'too_many_versions',id end
        local set={}
        for _,value in ipairs(values) do
            if type(value)~='string' or not pcall(versions.validate,value) then
                return nil,'invalid_version',id
            end
            set[value]=true
        end
        out[id]=sorted(set)
    end
    return out
end

function report(input)
    local candidates,why,id=normalize(input)
    if not candidates then return nil,why,id end
    local previous=reqscript('internal/anvilweave/compat-watch').reference()
    return registry.repair_plans(candidates,previous)
end

-- Only reuse a baseline for a current version problem. An unrelated AW or
-- client upgrade should never be rolled back merely because it was observed.
local function choices(graph,candidates,previous)
    local groups={}
    local function add(id,version,source)
        if version==nil or not graph.specs[id] or version==graph.specs[id].version then return end
        local g=groups[id]
        if not g then
            g={id=id,before=graph.specs[id].version,values={},source={}}
            groups[id]=g
        end
        if g.source[version] then return end
        g.source[version]=source
        g.values[#g.values+1]=version
    end
    for _,id in ipairs(sorted(candidates)) do
        local row=graph.reports[id]
        if not row then return nil,'unknown_mod',id end
        if #row.sources>1 then return nil,'ambiguous_mod',id end
        if not graph.specs[id] then return nil,'invalid_declaration',id end
        for _,version in ipairs(candidates[id]) do add(id,version,'candidate') end
    end
    local isolate={}
    for _,issue in ipairs(graph.issues) do
        local code=issue.code
        -- A blocked provider can also be outside an optional range. Its
        -- version may have to change along with its own prerequisites.
        local provider=graph.specs[issue.target]
        local masked=code=='optional_blocked' and provider and
            not versions.matches(provider.version,issue.range)
        if code=='version' or code=='optional_version' or code=='conflict' or masked then
            add(issue.target,previous[issue.target],'baseline')
        end
        if code=='exclusive' or code=='conflict' then
            for _,id in ipairs(issue.affected) do
                if id~='anvilweave' then isolate[id]=true end
            end
        end
    end
    for id in pairs(isolate) do add(id,false,'isolate') end
    local list={}
    for _,id in ipairs(sorted(groups)) do list[#list+1]=groups[id] end
    return list
end

-- Losses always sort below isolation-only trials, which always sort below
-- a version-only change with no observed regression. Keep stable ID ties.
local function better(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if #a.blocked~=#b.blocked then return #a.blocked<#b.blocked end
    if #a.lost~=#b.lost then return #a.lost<#b.lost end
    if #a.restored~=#b.restored then return #a.restored>#b.restored end
    if #a.removed~=#b.removed then return #a.removed<#b.removed end
    if #a.steps~=#b.steps then return #a.steps<#b.steps end
    if #a.gained~=#b.gained then return #a.gained>#b.gained end
    return a.key<b.key
end

function build(graph,candidates,previous,simulate)
    local groups,why,id=choices(graph,candidates,previous)
    if not groups then return nil,why,id end
    local out={scope='registered',blocked=0,targets=#groups,evaluated=0,limit=max_trials,
        truncated=false,omitted=0,plans={}}
    for _,row in ipairs(graph.rows) do if not row.ok then out.blocked=out.blocked+1 end end

    -- Saturate before the product can overflow. Never allocate the product.
    local size=1
    for _,g in ipairs(groups) do
        size=size*(1+#g.values)
        if size-1>max_trials then out.truncated=true;break end
    end
    local seen={}
    local function trial(selection)
        local parts,steps,changes,removed={},{},{},{}
        for i,entry in ipairs(selection) do
            local g,value=entry.group,entry.value
            steps[i]={id=g.id,before=g.before,after=value,source=g.source[value]}
            changes[g.id]=value
            parts[i]=g.id..'='..(value or '-')
            if value==false then removed[#removed+1]=g.id end
        end
        if #steps==0 then return end
        local key=table.concat(parts,',')
        if seen[key] then return end
        seen[key]=true
        out.evaluated=out.evaluated+1
        local plan=assert(simulate(changes))
        if #plan.restored==0 and #plan.gained==0 then return end
        plan.key,plan.changes,plan.steps,plan.removed=key,changes,steps,removed
        if #plan.blocked>0 or #plan.lost>0 then plan.rank,plan.status=3,'risk'
        elseif #removed>0 then plan.rank,plan.status=2,'isolation'
        else plan.rank,plan.status=1,'alternative' end
        local best=out.plans
        best[#best+1]=plan
        table.sort(best,better)
        if #best>max_results then
            best[#best]=nil
            out.omitted=out.omitted+1
        end
    end

    -- A wide input may exhaust the budget before testing any combination.
    -- Seed a joint trial of versions which address current constraints. Omit
    -- unrelated inputs, even if they precede the failing providers by ID.
    if out.truncated then
        local indexed,together={},{}
        for _,g in ipairs(groups) do indexed[g.id]=g end
        for _,issue in ipairs(graph.issues) do
            local code,g=issue.code,indexed[issue.target]
            if g and (code=='version' or code=='optional_version' or code=='conflict'
                    or (code=='optional_blocked' and not versions.matches(g.before,issue.range))) then
                for _,value in ipairs(g.values) do
                    if value and versions.matches(value,issue.range)~=(code=='conflict') then
                        g.score=g.score or {}
                        g.score[value]=(g.score[value] or 0)+1
                    end
                end
            end
        end
        for _,g in ipairs(groups) do
            if g.score then
                local best
                for _,value in ipairs(g.values) do
                    if (g.score[value] or 0)>(g.score[best] or 0) then best=value end
                end
                together[#together+1]={group=g,value=best}
            end
        end
        trial(together)
        -- One large exclusive group needs more than a pair of removals.
        -- Try keeping each provider without spending the entire budget on it.
        for _,issue in ipairs(graph.issues) do
            if issue.code=='exclusive' and #issue.affected>2 then
                for _,keep in ipairs(issue.affected) do
                    local others={}
                    for _,id in ipairs(issue.affected) do
                        if id~=keep then others[#others+1]={group=indexed[id],value=false} end
                    end
                    trial(others)
                    if out.evaluated>=max_trials//4 then break end
                end
                if out.evaluated>=max_trials//4 then break end
            end
        end
    end
    -- Increasing cardinality, at most one alternative per ID. Failed single
    -- changes do not prune larger plans. The trial cap bounds recursion depth.
    local selection={}
    local function choose(first,left)
        if left==0 then return trial(selection) end
        for i=first,#groups-left+1 do
            local g=groups[i]
            for _,value in ipairs(g.values) do
                selection[#selection+1]={group=g,value=value}
                choose(i+1,left-1)
                selection[#selection]=nil
                if out.evaluated>=max_trials then return end
            end
        end
    end
    for count=1,#groups do
        choose(1,count)
        if out.evaluated>=max_trials then break end
    end
    for i,plan in ipairs(out.plans) do
        if i==1 and plan.rank==1 then plan.status='recommended' end
        plan.rank,plan.key=nil,nil
    end
    return out
end

function parse(...)
    local n=select('#',...)
    if n%2~=0 then return end
    local input={}
    for i=1,n,2 do
        local id,version=select(i,...)
        if type(id)~='string' or type(version)~='string' then return end
        local list=input[id] or {}
        list[#list+1]=version
        input[id]=list
    end
    return input
end

function format(r)
    local lines={('Registered mods only. Blocked %d   Evaluated %d   Shown %d'):format(
        r.blocked,r.evaluated,#r.plans)}
    if r.truncated then lines[#lines+1]='Partial search. Rankings cover evaluated combinations only.' end
    if r.omitted>0 then lines[#lines+1]=('Other beneficial combinations  %d'):format(r.omitted) end
    if r.evaluated==0 then
        lines[#lines+1]='No candidates. Check anvilweave repair or supply registered IDs and versions.'
    elseif #r.plans==0 then
        lines[#lines+1]='No recoveries in the combinations checked.'
    end
    for i,p in ipairs(r.plans) do
        lines[#lines+1]=('%d [%s] Restored %d   New blocks %d   Remaining %d'):format(
            i,p.status,#p.restored,#p.blocked,p.remaining)
        for _,s in ipairs(p.steps) do
            lines[#lines+1]=('  %s  %s -> %s  [%s]'):format(s.id,s.before,s.after or 'remove',s.source)
        end
        for _,pair in ipairs{{'Restored',p.restored},{'New blocks',p.blocked},{'Optional loss',p.lost},
                {'Optional gain',p.gained},{'Simulated removal',p.removed}} do
            if #pair[2]>0 then lines[#lines+1]='  '..pair[1]..'  '..table.concat(pair[2],', ') end
        end
    end
    lines[#lines+1]='Current declarations only. Verify release availability. No changes applied.'
    return table.concat(lines,'\n')
end
