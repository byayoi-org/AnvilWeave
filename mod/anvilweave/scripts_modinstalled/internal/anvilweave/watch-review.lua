--@ module=true
-- This is a read-only projection of the resolved registry. Never probe a
-- feature, enumerate plugins or retain declarations in a public watch report.
local priority={blocked=1,lost=2,check=3}
local max_chain=16

local function host_axes(spec,changed)
    if not spec or not next(changed) then return end
    local rule=spec.compatibility or {}
    local df,hack,profile=rule.df,rule.dfhack,rule.profile
    -- Feature and plugin checks are reasons to retest, not hard blockers.
    if spec.plugin_checks and next(spec.plugin_checks) then hack=true end
    for _,feature in pairs(rule.features or {}) do
        df=df or feature.df
        hack=hack or feature.dfhack or feature.plugins or feature.lua
        profile=profile or feature.profile
    end
    local axes={}
    if changed.df and (df or profile) then axes[#axes+1]='df' end
    if changed.dfhack and (hack or profile) then axes[#axes+1]='dfhack' end
    if changed.platform and profile then axes[#axes+1]='platform' end
    if #axes>0 then return axes end
end

local function host_failures(graph,changed)
    local affected={}
    for _,issue in ipairs(graph.issues) do
        if (issue.code=='host_version' or issue.code=='host_unknown') and
                (issue.profile or issue.target=='DF' and changed.df or
                    issue.target=='DFHack' and changed.dfhack) then
            for _,id in ipairs(issue.affected) do affected[id]=true end
        end
    end
    return affected
end

local function reverse(users,edge)
    local list=users[edge.target] or {}
    list[#list+1]=edge
    users[edge.target]=list
end

local function root(id,host)
    return {id=id,origin=id,host=host}
end

local function step(edge,parent)
    return {id=edge.owner,origin=parent.origin,host=parent.host,edge=edge,parent=parent}
end

-- Multi-source breadth first traversal. Each vertex expands once. A version
-- change is a seed for its consumers, not a reason to list the provider itself.
-- Nodes keep their own immutable path even when two seeds depend on each other.
local function walk(users,queue,paths)
    local seen={}
    for _,node in ipairs(queue) do seen[node.id]=true end
    local i=1
    while i<=#queue do
        local node=queue[i]
        i=i+1
        for _,edge in ipairs(users[node.id] or {}) do
            local id=edge.owner
            if not paths[id] and id~=node.origin then
                local route=step(edge,node)
                paths[id]=route
                if not seen[id] then
                    seen[id]=true
                    queue[#queue+1]=route
                end
            end
        end
    end
end

local function project(kind,path)
    local item={kind=kind,id=path.id,host={},chain={},truncated=false}
    for i,key in ipairs(path.host or {}) do item.host[i]=key end
    if not path.parent then
        item.via=path.host and 'host' or 'declaration'
    else
        item.source=path.origin
        if path.parent.parent or path.host then
            item.via='indirect'
        else
            item.via=path.edge.optional and 'optional' or 'required'
            local range=path.edge.range
            -- Never show a clipped constraint as if it were the entire range.
            if range and #range<=256 and not range:find('%c') then item.range=range end
        end
    end
    while path and #item.chain<max_chain do
        item.chain[#item.chain+1]=path.id
        path=path.parent
    end
    item.truncated=path~=nil
    return item
end

function build(report,state)
    local out={items={},counts={blocked=0,lost=0,check=0}}
    if not report.changed then return out end
    local changed,mods={},{}
    for _,h in ipairs(report.host) do changed[h.key]=true end
    for _,m in ipairs(report.mods) do mods[m.id]=m end
    local failed=host_failures(state,changed)
    local active,blocked,losses={},{},{}
    local ready_users,blocked_users={},{}
    local ready_queue,blocked_queue,failures={},{},{}
    -- The resolver supplies ID-sorted rows and sorted required/optional edges.
    -- Failed required edges and still-usable edges form disjoint traversals.
    for _,row in ipairs(state.rows) do
        local id=row.id
        local delta=mods[id]
        local axes=host_axes(state.specs[id],changed)
        if row.ok then
            local updated=delta and delta.previous and delta.previous~='?' and
                delta.proposed and delta.proposed~='?' and delta.previous~=delta.proposed
            if axes or updated then
                local start=root(id,axes)
                ready_queue[#ready_queue+1]=start
                if axes then active[id]=start end
            end
            local lost=delta and delta.lost[1]
            for _,edge in ipairs(state.links[id] or {}) do
                if edge.state=='ready' then reverse(ready_users,edge) end
                if edge.optional and edge.target==lost then
                    losses[id]=step(edge,root(lost))
                end
            end
        else
            local direct,inherited
            for _,edge in ipairs(state.links[id] or {}) do
                if not edge.optional then
                    if edge.state=='blocked' then
                        reverse(blocked_users,edge)
                        inherited=true
                    elseif not direct and (edge.state=='missing' or edge.state=='version') and edge.target~=id then
                        direct=step(edge,root(edge.target))
                    end
                end
            end
            if axes and failed[id] then
                blocked[id]=root(id,axes)
            elseif direct then
                -- Depth-one faults follow all depth-zero declaration failures.
                blocked[id]=direct
                failures[#failures+1]=direct
            elseif not inherited then
                blocked[id]=root(id)
            end
            if blocked[id] and not blocked[id].parent then
                blocked_queue[#blocked_queue+1]=blocked[id]
            end
        end
    end
    for _,path in ipairs(failures) do blocked_queue[#blocked_queue+1]=path end
    walk(blocked_users,blocked_queue,blocked)
    walk(ready_users,ready_queue,active)

    for _,row in ipairs(state.rows) do
        local id=row.id
        local delta=mods[id]
        local kind,path
        if delta and delta.action=='blocked' then
            kind,path='blocked',blocked[id] or root(id)
        elseif losses[id] then
            kind,path='lost',losses[id]
        elseif row.ok and active[id] and (not delta or delta.before=='ready') then
            kind,path='check',active[id]
        end
        if kind and id~='anvilweave' then
            out.counts[kind]=out.counts[kind]+1
            out.items[#out.items+1]=project(kind,path)
        end
    end
    table.sort(out.items,function(a,b)
        if a.kind~=b.kind then return priority[a.kind]<priority[b.kind] end
        return a.id<b.id
    end)
    return out
end
