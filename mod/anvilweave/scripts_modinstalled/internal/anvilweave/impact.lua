--@ module=true
-- Compare two resolutions of the same declarations. Never register a candidate,
-- open a package, run a callback, or consult a save to make a prediction.
local versions=reqscript('internal/anvilweave/versions')
local actions={'blocked','still_blocked','optional','restored','removed','review','compatible','unaffected'}

local function candidate(changes,declared)
    if type(changes)~='table' or getmetatable(changes)~=nil or next(changes)==nil then
        return nil,'invalid_request'
    end
    local keys,copy,plan={},{},{}
    for id in pairs(changes) do
        if type(id)~='string' or not id:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$') then
            return nil,'invalid_request'
        end
        keys[#keys+1]=id
    end
    table.sort(keys)
    for id,entries in pairs(declared) do copy[id]=entries end
    for _,id in ipairs(keys) do
        local value,entries=changes[id],declared[id]
        if value~=false and (type(value)~='string' or not pcall(versions.validate,value)) then
            return nil,'invalid_version',id
        end
        if not entries then return nil,'unknown_mod',id end
        local source,spec=next(entries)
        if next(entries,source) then return nil,'ambiguous_mod',id end
        if spec.invalid or spec.unavailable then return nil,'invalid_declaration',id end
        if value==false then
            if id=='anvilweave' then return nil,'core_required',id end
            copy[id]=nil
        elseif value~=spec.version then
            local replacement={}
            for k,v in pairs(spec) do replacement[k]=v end
            replacement.version=value
            copy[id]={[source]=replacement}
        end
        plan[#plan+1]={id=id,before=spec.version,after=value}
    end
    return copy,plan
end

-- Preserve every blocking cause without returning paths, arbitrary exception
-- messages, lifecycle functions, or tables from the registry.
local function blockers(graph,changes)
    local result={}
    for _,issue in ipairs(graph.issues) do
        if issue.severity=='error' then
            for _,id in ipairs(issue.affected) do
                local other=issue.target
                if issue.code=='exclusive' then
                    for _,peer in ipairs(issue.affected) do
                        if peer~=id and (not other or changes[peer]==false) then other=peer end
                    end
                end
                local list=result[id] or {}
                list[#list+1]={code=issue.code,target=other,range=issue.range,found=issue.found,
                    resource=issue.resource,issuer=issue.code=='conflict' and issue.affected[1] or nil}
                result[id]=list
            end
        end
    end
    return result
end

local function trace(id,causes)
    local chain,seen={},{}
    local first,root
    while id and not seen[id] do
        seen[id]=true
        chain[#chain+1]=id
        local list=causes[id]
        if not list then break end
        local cause=list[1]
        -- Prefer a direct constraint to an inherited failure at the same node.
        for _,entry in ipairs(list) do
            if entry.code~='blocked' then cause=entry; break end
        end
        first=first or cause.code
        root=cause
        if cause.code~='blocked' then
            local peer=cause.target
            if cause.code=='conflict' and id==peer then peer=cause.issuer end
            if (cause.code=='missing' or cause.code=='version' or cause.code=='conflict'
                    or cause.code=='exclusive') and peer and not seen[peer] then chain[#chain+1]=peer end
            break
        end
        id=cause.target
    end
    return chain,first,root
end

-- Required and optional lists have stable ordering since only versions and
-- presence change. Optional absence is a real loss even without a warning.
local function compare_links(old,new,id)
    local details,optional={},nil
    local prior=old.links[id]
    for i,edge in ipairs(new.links[id] or {}) do
        local was=prior[i]
        if was.state~=edge.state or was.found~=edge.found then
            local delta={target=edge.target,range=edge.range,optional=edge.optional,
                before=was.state,after=edge.state,previous=was.found,proposed=edge.found}
            details[#details+1]=delta
            if edge.optional and (was.state=='ready')~=(edge.state=='ready') then
                if not optional or (optional.after=='ready' and edge.state~='ready') then optional=delta end
            end
        end
    end
    return details,optional
end

-- Compare one complete hypothesis with the current graph, without tracing
-- per-row paths. A surviving client can gain and lose optional links together.
function project(changes,declared,resolve,old)
    local plan,why=candidate(changes,declared)
    if not plan then return nil,why end
    local new=resolve(plan,old.host)
    local out={restored={},blocked={},lost={},gained={},remaining=0}
    for _,row in ipairs(old.rows) do
        local key=row.id
        local after=new.reports[key]
        if after then
            if row.ok~=after.ok then
                local list=after.ok and out.restored or out.blocked
                list[#list+1]=key
            elseif row.ok then
                local changes,optional=compare_links(old,new,key)
                if optional then
                    local lost,gained=false,false
                    for _,edge in ipairs(changes) do
                        if edge.optional then
                            if edge.before=='ready' and edge.after~='ready' then lost=true end
                            if edge.after=='ready' and edge.before~='ready' then gained=true end
                        end
                    end
                    if lost then out.lost[#out.lost+1]=key end
                    if gained then out.gained[#out.gained+1]=key end
                end
            end
            if not after.ok then out.remaining=out.remaining+1 end
        end
    end
    return out
end

function effects(id,version,declared,resolve,old)
    local out,why=project({[id]=version},declared,resolve,old)
    if not out then return nil,why end
    out.id,out.version=id,version
    return out
end

-- Multi-source breadth-first walk. A dependent that stays usable may still
-- need a smoke test. Ignore optional providers that were never available.
local function routes(graph,seeds)
    local consumers,next_hop={},{}
    for _,row in ipairs(graph.rows) do
        if row.ok then
            for _,edge in ipairs(graph.links[row.id] or {}) do
                if edge.state=='ready' then
                    local users=consumers[edge.target] or {}
                    users[#users+1]=row.id
                    consumers[edge.target]=users
                end
            end
        end
    end
    for _,id in ipairs(seeds) do next_hop[id]=false end
    local i=1
    while i<=#seeds do
        local id=seeds[i]
        for _,user in ipairs(consumers[id] or {}) do
            if next_hop[user]==nil then
                next_hop[user]=id
                seeds[#seeds+1]=user
            end
        end
        i=i+1
    end
    return next_hop
end

function snapshot(changes,declared,resolve)
    local candidates,plan,who=candidate(changes,declared)
    if not candidates then return nil,plan,who end
    local old=resolve(declared)
    local new=resolve(candidates,old.host)
    local prior,causes=blockers(old,changes),blockers(new,changes)
    local report={scope='registered',changes=plan,mods={},counts={}}
    for _,key in ipairs(actions) do report.counts[key]=0 end
    local seeds={}
    for _,before in ipairs(old.rows) do
        local id=before.id
        local after=new.reports[id]
        local row={id=id,before=before.ok and 'ready' or 'blocked',
            after=not after and 'removed' or after.ok and 'ready' or 'blocked',
            previous=before.version,proposed=after and after.version,
            previous_errors=prior[id] or {},errors=causes[id] or {},chain={id}}
        local details,optional=compare_links(old,new,id)
        row.dependencies=details
        if not after then
            row.action='removed'
        elseif not after.ok then
            row.action=before.ok and 'blocked' or 'still_blocked'
            row.chain,row.reason,row.root=trace(id,causes)
        elseif not before.ok then
            row.action='restored'
            row.chain,row.reason,row.root=trace(id,prior)
        elseif optional then
            row.action='optional'
            row.reason=optional.after=='ready' and 'optional_restored' or 'optional_lost'
            row.chain=trace(optional.target,optional.after=='ready' and prior or causes)
            table.insert(row.chain,1,id)
        elseif before.version~=after.version then
            row.action='review'
        end
        if row.action and after and after.ok then seeds[#seeds+1]=id end
        report.mods[#report.mods+1]=row
    end
    local hops=routes(new,seeds)
    for _,row in ipairs(report.mods) do
        if not row.action then
            local id=hops[row.id]
            row.action=id and 'compatible' or 'unaffected'
            while id do
                row.chain[#row.chain+1]=id
                id=hops[id]
            end
        end
        report.counts[row.action]=report.counts[row.action]+1
    end
    return report
end

function parse(...)
    local n=select('#',...)
    if n==0 or n%2~=0 then return end
    local changes={}
    for i=1,n,2 do
        local id,version=select(i,...)
        if type(id)~='string' or type(version)~='string' or changes[id]~=nil then return end
        if version=='remove' then changes[id]=false else changes[id]=version end
    end
    return changes
end

function format(report)
    local lines={'Registered mods only. Current declarations and host, no changes applied.'}
    for _,c in ipairs(report.changes) do
        lines[#lines+1]=('  %s  %s -> %s'):format(c.id,c.before,c.after or 'remove')
    end
    local counts=report.counts
    lines[#lines+1]=('New blocks %d | already blocked %d | optional changes %d | restored %d'):format(
        counts.blocked,counts.still_blocked,counts.optional,counts.restored)
    for _,action in ipairs(actions) do
        for _,row in ipairs(report.mods) do
            if row.action==action then
                local text=('[%s] %s'):format(action,table.concat(row.chain,' -> '))
                local root=row.root
                if root then
                    text=text..'  '..root.code
                    if root.issuer then text=text..' declared by '..root.issuer end
                    if root.resource then text=text..' '..root.resource end
                    if root.range then text=text..' '..root.range end
                    if root.found then text=text..' (found '..root.found..')' end
                elseif row.reason then text=text..'  '..row.reason end
                lines[#lines+1]=text
                for _,dep in ipairs(row.dependencies) do
                    lines[#lines+1]=('    %s %s %s  %s -> %s'):format(
                        dep.optional and 'optional' or 'requires',dep.target,dep.range,dep.before,dep.after)
                end
            end
        end
    end
    lines[#lines+1]='Check replacement declarations and test behavior before updating.'
    return table.concat(lines,'\n')
end
