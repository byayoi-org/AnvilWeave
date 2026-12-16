-- A one-tick, read-only graph. Only IDs and Lua values are kept between calls.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')

local year_ticks,day_ticks=403200,1200
local kinds={'mother','father','child','sibling','spouse','lover','friend','enemy','recent'}
local filters={family=true,partner=true}
for _,kind in ipairs(kinds) do filters[kind]=true end

local function valid(n)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=2147483647
end

local function census(sampled)
    local people,figures={},{}
    for _,u in ipairs(host_api.citizens()) do
        local id,hid=u.id,host_units.figure_id(u)
        local hf=valid(hid) and host_units.figure(hid)
        if valid(id) and hf and hf.unit_id==id then
            local p={id=id,hid=hid,spouse=u.relationship_ids and u.relationship_ids.Spouse}
            local partial=sampled and sampled[id]
            if partial and partial.hid==hid then p.offsets=partial.offsets end
            people[id],figures[hid]=p,p
        end
    end
    local year,tick=host_time.calendar()
    return {people=people,figures=figures,now=year*year_ticks+tick}
end

local function figure(p)
    local hf=host_units.figure(p.hid)
    if hf and hf.unit_id==p.id then return hf end
end

-- Identical links can repeat in a real fortress. Conflicting parents of
-- the same role are ambiguous, so never infer siblings through that role.
local function kin(p)
    if p.links then return end
    local hf=figure(p)
    local links,parents={},{}
    if hf then
        for _,link in ipairs(hf.histfig_links) do
            local target=link.target_hf
            if valid(target) and target~=p.hid then
                local kind=df.histfig_hf_link_type[link:getType()]
                if kind=='MOTHER' or kind=='FATHER' then
                    local prior=parents[kind]
                    parents[kind]=(not prior or prior==target) and target or -1
                elseif kind=='SPOUSE' or kind=='LOVER' or kind=='CHILD'
                        or kind=='FORMER_SPOUSE' or kind=='DECEASED_SPOUSE' then
                    local edge=links[target] or {}
                    edge[kind]=true
                    links[target]=edge
                end
            end
        end
    end
    p.links,p.parents=links,parents
end

local function siblings(a,b)
    local m,f=a.parents.MOTHER,a.parents.FATHER
    return (valid(m) and m==b.parents.MOTHER) or (valid(f) and f==b.parents.FATHER)
end

-- Index shared parents just once per tick, even when someone asks for
-- every citizen's family. The parent need not live in this fortress.
local function each_sibling(index,a,add)
    if not index.children then
        local children={}
        for _,p in pairs(index.people) do
            kin(p)
            for _,hid in pairs(p.parents) do
                if valid(hid) then
                    local group=children[hid] or {}
                    group[#group+1]=p
                    children[hid]=group
                end
            end
        end
        index.children=children
    end
    for _,hid in pairs(a.parents) do
        local group=index.children[hid]
        if group then for _,p in ipairs(group) do if siblings(a,p) then add(p) end end end
    end
end

local function attitude(record)
    local core=record.core
    local score=core and core.love
    if type(score)~='number' or not math.tointeger(score) or score< -100 or score>100 then score=nil end
    local rank=df.vague_relationship_type[record.rank]
    return {score=score,grudge=rank and rank:match('grudge$')~=nil or false}
end

local function contact(record,now)
    local result=attitude(record)
    local y,t,count=record.last_meet_year,record.last_meet_season_tick,record.meet_count
    local age
    if valid(y) and valid(t) and t<year_ticks and valid(count) and count>0 then
        local diff=now-(y*year_ticks+t)
        if diff>=0 then age=diff end
    end
    result.age=age
    return result
end

local function records(p)
    local hf=figure(p)
    local info=hf and hf.info
    local rel=info and info.relationships
    return rel and rel.hf_visual
end

local function visual(index,p)
    if p.visual then return p.visual end
    local source=records(p)
    local rows={}
    if source then
        for _,record in ipairs(source) do
            local id=record.histfig_id
            if id~=p.hid and index.figures[id] then
                -- Duplicate observations cannot be paired unambiguously.
                if rows[id]~=nil then rows[id]=false
                else rows[id]=contact(record,index.now) end
            end
        end
    end
    p.visual=rows
    return rows
end

local empty={}
local function likes(v) return not v.grudge and v.score~=nil and v.score>=50 end
local function hates(v) return v.grudge or (v.score~=nil and v.score<=-75) end

-- Nearby rules inspect a small subset of a citizen's contacts. Index only
-- their offsets for this tick. Resolve scores on demand and never retain a
-- reference into a DF vector. Ambiguous contacts remain unusable.
local function lookup(p,hid)
    if p.visual then return p.visual[hid] or empty end
    local source
    if not p.offsets then
        local offsets={}
        source=records(p)
        if source then
            for i,row in ipairs(source) do
                local id=row.histfig_id
                if offsets[id]~=nil then offsets[id]=false else offsets[id]=i end
            end
        end
        p.offsets=offsets
    end
    local i=p.offsets[hid]
    if not i then return empty end
    if type(i)=='table' then return i end
    source=source or records(p)
    local row=source and source[i]
    if not row or row.histfig_id~=hid then return empty end
    local value=attitude(row)
    p.offsets[hid]=value
    return value
end

local function describe(index,a,b,window)
    kin(a)
    kin(b)
    local ab,ba=a.links[b.hid] or empty,b.links[a.hid] or empty
    local mother=a.parents.MOTHER==b.hid and ba.CHILD==true
    local father=a.parents.FATHER==b.hid and ba.CHILD==true
    local child=ab.CHILD==true and (b.parents.MOTHER==a.hid or b.parents.FATHER==a.hid)
    local sibling=not (mother or father or child) and siblings(a,b)
    local spouse=ab.SPOUSE==true and ba.SPOUSE==true
        and not (ab.FORMER_SPOUSE or ba.FORMER_SPOUSE or ab.DECEASED_SPOUSE or ba.DECEASED_SPOUSE)
        and (a.spouse==nil or a.spouse==b.id) and (b.spouse==nil or b.spouse==a.id)
    local lover=ab.LOVER==true and ba.LOVER==true
    local out,back=visual(index,a)[b.hid] or empty,visual(index,b)[a.hid] or empty
    -- A common contact timestamp is not evidence of a private conversation.
    local age=out.age==back.age and out.age or nil
    return {source_id=a.id,unit_id=b.id,mother=mother,father=father,child=child,sibling=sibling,
        family=mother or father or child or sibling,spouse=spouse,lover=lover,partner=spouse or lover,
        friend=likes(out) and likes(back),enemy=hates(out) and hates(back),
        score=out.score,reverse_score=back.score,grudge=out.grudge==true,reverse_grudge=back.grudge==true,
        contact_age=age,recent=age~=nil and age<=window}
end

function check(kind)
    assert(filters[kind],'expected mother, father, child, sibling, family, spouse, lover, partner, friend, enemy or recent')
end

local function reciprocal(a,b,kind)
    if not a or not b then return false end
    local test=kind=='friend' and likes or hates
    return test(lookup(a,b.hid)) and test(lookup(b,a.hid))
end

function new()
    local graph={}
    local cache,tick,partial
    local function refresh(now)
        if tick~=now then cache,tick,partial=nil,now,nil end
    end
    local function current()
        refresh(host_time.tick())
        if not cache then cache,partial=census(partial),nil end
        return cache
    end
    function graph:clear() cache,tick,partial=nil,nil,nil end

    -- Both endpoints come from the current citizen sample. Each lookup
    -- verifies the historical figure's unit ID before reading its contacts.
    -- A small batch should not trigger a second fortress-wide census.
    local function person(s)
        if not valid(s.hf) then return end
        local p=partial[s.id]
        if not p or p.hid~=s.hf then
            p={id=s.id,hid=s.hf}
            partial[s.id]=p
        end
        return p
    end
    function graph:observed(first,second,kind)
        if kind~='friend' and kind~='enemy' then return self:has(first.id,second.id,kind) end
        refresh(first.tick)
        if cache then return reciprocal(cache.people[first.id],cache.people[second.id],kind) end
        partial=partial or {}
        return reciprocal(person(first),person(second),kind)
    end

    function graph:pair(first,second)
        if first==second then return nil end
        local index=current()
        local a,b=index.people[first],index.people[second]
        if a and b then return describe(index,a,b,day_ticks) end
    end

    function graph:has(first,second,kind)
        check(kind)
        if kind=='friend' or kind=='enemy' then
            if first==second then return false end
            local index=current()
            return reciprocal(index.people[first],index.people[second],kind)
        end
        local row=self:pair(first,second)
        return row and row[kind] or false
    end

    function graph:list(id,kind,window)
        if kind~=nil then check(kind) end
        if window==nil then window=day_ticks end
        assert(valid(window) and window<=year_ticks,'expected 0 to 403200 game ticks')
        local index=current()
        local a=index.people[id]
        if not a then return {} end
        local candidates,rows={},{}
        local function add(p)
            if p and p~=a then candidates[p.id]=p end
        end
        -- Only scan the reverse profile for plausible matches. All supported
        -- social predicates require evidence from both endpoints.
        if not kind or kind=='recent' or kind=='friend' or kind=='enemy' then
            for hid,v in pairs(visual(index,a)) do
                if v and ((not kind or kind=='friend') and likes(v)
                        or (not kind or kind=='enemy') and hates(v)
                        or (not kind or kind=='recent') and v.age and v.age<=window) then
                    add(index.figures[hid])
                end
            end
        end
        if kind~='recent' and kind~='friend' and kind~='enemy' then
            kin(a)
            for hid in pairs(a.links) do add(index.figures[hid]) end
            for _,hid in pairs(a.parents) do add(index.figures[hid]) end
            if (not kind or kind=='family' or kind=='sibling') and next(a.parents) then
                each_sibling(index,a,add)
            end
        end
        for _,b in pairs(candidates) do
            local r=describe(index,a,b,window)
            if (kind and r[kind]) or (not kind and (r.family or r.partner or r.friend or r.enemy or r.recent)) then
                rows[#rows+1]=r
            end
        end
        table.sort(rows,function(x,y)
            if kind=='recent' and x.contact_age~=y.contact_age then return x.contact_age<y.contact_age end
            return x.unit_id<y.unit_id
        end)
        return rows
    end
    return graph
end

function label(row)
    local keys={}
    for _,k in ipairs(kinds) do if row[k] then keys[#keys+1]=k end end
    return #keys>0 and table.concat(keys,', ') or 'No confirmed category'
end
