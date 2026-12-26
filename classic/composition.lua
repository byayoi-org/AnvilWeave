--@ module=true
-- Pack arbitration runs after camera, mouse and UI clipping. The two
-- little-endian screen coordinates form a single exact unsigned cell key.
-- Never edit the retained renderer's layer tables or change painter order.
local unpack,sub,concat=string.unpack,string.sub,table.concat
local MAX_REPORTS=64

function policy(opts)
    if type(opts)~='table' or getmetatable(opts)~=nil then return nil,'argument' end
    for k in pairs(opts) do
        if k~='group' and k~='priority' then return nil,'argument' end
    end
    local group,priority=opts.group,opts.priority
    if group==nil and priority==nil then return {} end
    if type(group)~='string' or #group<1 or #group>64 or
        not group:match('^[A-Za-z0-9_.%-]+$') then return nil,'argument' end
    if priority==nil then priority=0 end
    if type(priority)~='number' or not math.tointeger(priority) or
        priority< -32768 or priority>32767 then return nil,'argument' end
    return {group=group,priority=math.tointeger(priority)}
end

local function precedes(a,b)
    local x,y=a.policy.priority,b.policy.priority
    if x~=y then return x>y end
    -- Lua string ordering can use locale-dependent collation.
    x,y=a.id,b.id
    for i=1,math.min(#x,#y) do
        local u,v=x:byte(i),y:byte(i)
        if u~=v then return u<v end
    end
    return #x<#y
end

local function copy(t)
    local result={}
    for k,v in pairs(t) do result[k]=v end
    return result
end

-- One static-frame snapshot. Weak source keys and values never keep the
-- original layer tables alive. Compare both identity and every packed string:
-- a client may reuse a table after replacing some same-size records.
local previous
function clear()
    previous=nil
end

local function matches(s,entries,limit)
    if not s or limit~=s.limit or #s~=#entries then return false end
    for i,e in ipairs(entries) do
        local p=e.policy
        local old=s[i]
        if e.id~=old.id or e.n~=old.input or (p and p.group)~=old.group
            or (p and p.priority)~=old.priority or s.sources[i]~=e.layers then return false end
        local layers=s.values[e.layers]
        for k,data in pairs(e.layers) do if data~=layers[k] then return false end end
        for k in pairs(layers) do if not e.layers[k] then return false end end
    end
    return true
end

local function snapshot(entries,limit)
    local s={limit=limit,sources=setmetatable({},{__mode='v'}),
        values=setmetatable({},{__mode='k'}),reports={}}
    for i,e in ipairs(entries) do
        local p=e.policy
        s[i]={id=e.id,input=e.n,group=p and p.group,priority=p and p.priority}
        s.sources[i]=e.layers
        s.values[e.layers]=copy(e.layers)
    end
    return s
end

local function replay(s,entries)
    for i,e in ipairs(entries) do
        local old=s[i]
        e.n,e.suppressed,e.error=old.n,old.suppressed,old.error
        if old.filtered then e.layers=copy(old.filtered) end
    end
    local reports={}
    for i,r in ipairs(s.reports) do reports[i]=copy(r) end
    return entries,reports
end

local function admit(e,remaining)
    if e.n<=remaining then return remaining-e.n end
    e.error,e.layers,e.n='capacity',{},0
    return remaining
end

local function arbitrate(g,remaining,reports)
    local index=g.next
    g.next=index+1
    local e=g[index]
    -- A pack that would fit only after suppression can provisionally own
    -- cells. Undo all such claims on rejection, so a fallback can still win.
    local claims=g.claims
    if not next(claims) and e.n>remaining then return admit(e,remaining) end
    local last=index==#g
    local undo=not last and e.n>remaining and {}
    local blocked,filtered
    for layer,data in pairs(e.layers) do
        local first,parts=1,nil
        for pos=1,#data,12 do
            -- Lua's integer hash uses low bits. Mix in Y so vertically
            -- aligned cells don't share one bucket. This is injective: the
            -- unsigned 32x32 product fits 64 bits and consecutive products
            -- differ by more than 2^16. Lua 5.3 shifts in zeroes.
            local key=(unpack('<I4',data,pos)*2654435761)>>16
            local owner=claims[key]
            if not owner then
                if not last then
                    claims[key]=e
                    if undo then undo[#undo+1]=key end
                end
            elseif owner~=e then
                blocked=blocked or {}
                blocked[owner]=(blocked[owner] or 0)+1
                e.suppressed=e.suppressed+1
                -- Copy contiguous winning spans, not one string per cell.
                if first<pos then
                    parts=parts or {}
                    parts[#parts+1]=sub(data,first,pos-1)
                end
                first=pos+12
            end
        end
        if first~=1 then
            filtered=filtered or copy(e.layers)
            if first<=#data then
                parts=parts or {}
                parts[#parts+1]=sub(data,first)
            end
            filtered[layer]=parts and concat(parts) or nil
        end
    end
    if blocked then
        -- Report in rank order, independent of the Lua layer hash order.
        for i=1,index-1 do
            if #reports>=MAX_REPORTS then break end
            local winner=g[i]
            if blocked[winner] then
                reports[#reports+1]={group=e.policy.group,winner=winner.id,
                    loser=e.id,count=blocked[winner]}
            end
        end
        e.layers,e.n=filtered,e.n-e.suppressed
    end
    if undo and e.n>remaining then
        for _,k in ipairs(undo) do claims[k]=nil end
    end
    return admit(e,remaining)
end

-- Input is the renderer's array of fresh descriptors, one per pack. Each
-- group keeps its AW budget slots. Only the admission order within that
-- group is ranked. Entries are returned in original AW order, including
-- zero-count entries so every owner can retrieve its result.
function resolve(entries,limit)
    if matches(previous,entries,limit) then return replay(previous,entries) end
    previous=nil
    local groups,contested={},false
    for _,e in ipairs(entries) do
        e.suppressed,e.error=0,nil
        local group=e.policy and e.policy.group
        if group and e.n>0 then
            local g=groups[group]
            if not g then g={};groups[group]=g end
            g[#g+1]=e
            if #g==2 then contested=true end
        end
    end
    local reports={}
    if not contested then
        for _,e in ipairs(entries) do limit=admit(e,limit) end
        return entries,reports
    end
    local s=snapshot(entries,limit)
    for _,g in pairs(groups) do
        if #g>1 then
            table.sort(g,precedes)
            g.next,g.claims=1,{}
        end
    end
    for i,e in ipairs(entries) do
        local g=e.policy and groups[e.policy.group]
        -- An earlier slot may already have processed this entry and changed n.
        if g and g.claims and s[i].input>0 then
            limit=arbitrate(g,limit,reports)
        else
            limit=admit(e,limit)
        end
    end
    for i,e in ipairs(entries) do
        local old=s[i]
        old.n,old.suppressed,old.error=e.n,e.suppressed,e.error
        if e.layers~=s.sources[i] then old.filtered=copy(e.layers) end
    end
    for i,r in ipairs(reports) do s.reports[i]=copy(r) end
    previous=s
    return entries,reports
end
