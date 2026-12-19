--@ module=true
-- Keep this projection independent of native plugin inventory, pack policy,
-- callbacks, installation paths and user-provided prose.
local versions=reqscript('internal/anvilweave/versions')
local keys={'df','dfhack','platform'}
local codes={missing=true,version=true,blocked=true,conflict=true,cycle=true,exclusive=true,
    host_version=true,host_unknown=true,component_unavailable=true,unavailable=true,
    duplicate_id=true,invalid_declaration=true,optional_blocked=true,optional_version=true}

local function identifier(s)
    return type(s)=='string' and #s<=256 and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')
end

local function valid_fields(t,fields)
    if type(t)~='table' or getmetatable(t) then return false end
    for k in pairs(t) do if not fields[k] then return false end end
    return true
end

-- A malformed or newer record must never look like a fresh install.
function valid(t)
    if not valid_fields(t,{schema=true,host=true,mods=true}) or t.schema~=1 or
            not valid_fields(t.host,{df=true,dfhack=true,platform=true}) or
            type(t.mods)~='table' or not t.mods.anvilweave then return false end
    for _,v in pairs(t.host) do if not identifier(v) then return false end end
    if t.host.df and not t.host.df:match('^%d+%.%d+$') then return false end
    local count,edges=0,0
    for id,v in pairs(t.mods) do
        count=count+1
        if count>4096 or not identifier(id) or not valid_fields(v,{version=true,ready=true,
                reasons=true,optional=true}) or type(v.ready)~='boolean' or
                type(v.version)~='string' or #v.version>128 or
                (v.version=='?' and (v.ready or id=='anvilweave')) or
                (v.version~='?' and not pcall(versions.validate,v.version)) then return false end
        if v.optional~=nil then
            if type(v.optional)~='table' then return false end
            for dep,available in pairs(v.optional) do
                edges=edges+1
                if edges>16384 or not identifier(dep) or type(available)~='boolean' then return false end
            end
        end
        if v.reasons~=nil then
            if type(v.reasons)~='table' then return false end
            for reason,flag in pairs(v.reasons) do
                edges=edges+1
                if edges>16384 or type(reason)~='string' or flag~=true then return false end
                local code,target=reason:match('^([a-z_]+) ?(.*)$')
                if not codes[code] or target~='' and not identifier(target) then return false end
            end
        end
    end
    return true
end

function capture(state,host)
    local t={schema=1,host={},mods={}}
    for _,key in ipairs(keys) do
        if identifier(host[key]) then t.host[key]=host[key] end
    end
    for _,r in ipairs(state.rows) do
        local m={version=#r.sources==1 and r.version or '?',ready=r.ok}
        t.mods[r.id]=m
        for _,edge in ipairs(state.links[r.id] or {}) do
            if edge.optional then
                m.optional=m.optional or {}
                m.optional[edge.target]=edge.state=='ready'
            end
        end
    end
    for _,issue in ipairs(state.issues) do
        if codes[issue.code] then
            for _,id in ipairs(issue.affected) do
                local m=t.mods[id]
                local dep=issue.target or issue.resource
                if issue.code=='conflict' and dep==id then dep=issue.affected[1] end
                local key=issue.code..(dep and ' '..dep or '')
                m.reasons=m.reasons or {}
                m.reasons[key]=true
            end
        end
    end
    return t
end

function equal(a,b)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end

local function sorted(t)
    local list={}
    for k in pairs(t or {}) do list[#list+1]=k end
    table.sort(list)
    return list
end

local function state(m) return not m and 'absent' or m.ready and 'ready' or 'blocked' end
local rank={blocked=1,lost=2,removed=3,review=4,updated=5,added=6,restored=7,gained=8}
function compare(old,new,saved)
    local c={host=0,added=0,removed=0,updated=0,blocked=0,restored=0,lost=0,gained=0}
    local out={mode=saved and 'saved' or 'session',counts=c,host={},mods={}}
    for _,key in ipairs(keys) do
        local a,b=old.host[key],new.host[key]
        if a and b and a~=b then
            c.host=c.host+1
            out.host[c.host]={key=key,before=a,after=b}
        end
    end
    local ids={}
    for id in pairs(old.mods) do ids[id]=true end
    for id in pairs(new.mods) do ids[id]=true end
    for id in pairs(ids) do
        local a,b=old.mods[id],new.mods[id]
        if not equal(a,b) then
            local r={id=id,before=state(a),after=state(b),previous=a and a.version,
                proposed=b and b.version,reasons=sorted(b and b.reasons),lost={},gained={}}
            if not a then c.added=c.added+1
            elseif not b then c.removed=c.removed+1
            elseif a.version~=b.version then c.updated=c.updated+1 end
            if a and b and a.ready and b.ready then
                for dep,was in pairs(a.optional or {}) do
                    local now=(b.optional or {})[dep]
                    if now~=nil and now~=was then
                        local list=now and r.gained or r.lost
                        list[#list+1]=dep
                    end
                end
                table.sort(r.lost)
                table.sort(r.gained)
                if #r.lost>0 then c.lost=c.lost+1 end
                if #r.gained>0 then c.gained=c.gained+1 end
            end
            if b and not b.ready and (not a or a.ready) then
                r.action='blocked'
                c.blocked=c.blocked+1
            elseif a and not a.ready and b and b.ready then
                r.action='restored'
                c.restored=c.restored+1
            elseif not a then r.action='added'
            elseif not b then r.action='removed'
            elseif #r.lost>0 then r.action='lost'
            elseif #r.gained>0 then r.action='gained'
            elseif a.version~=b.version then r.action='updated'
            else r.action='review' end
            out.mods[#out.mods+1]=r
        end
    end
    table.sort(out.mods,function(x,y)
        if x.action==y.action then return x.id<y.id end
        return rank[x.action]<rank[y.action]
    end)
    out.changed=c.host>0 or #out.mods>0
    return out
end
