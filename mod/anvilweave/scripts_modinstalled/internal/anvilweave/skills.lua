-- Native ranks and current aptitude are different measurements.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')
local stats=reqscript('internal/anvilweave/stats')
interval=120
local function natural(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end
local function token(enum,n)
    if natural(n) and n<=enum._last_item and type(enum[n])=='string' and enum[enum[n]]==n then
        return enum[n]
    end
end
local function index(enum,key)
    assert(type(key)=='string' and token(enum,enum[key])==key,'unknown token '..tostring(key))
    return enum[key]
end
function validate_skill(key)
    return index(df.job_skill,key)
end
function job_skill(job)
    local attrs=df.job_type.attrs[index(df.job_type,job)]
    local id=attrs.skill
    -- A material-specific skill needs more information than a job type.
    for _,key in ipairs{'skill_stone','skill_wood','skill_metal'} do
        if natural(attrs[key]) and attrs[key]~=id then return end
    end
    return token(df.job_skill,id)
end

local function copy(row)
    if not row then return end
    local result={}
    for k,v in pairs(row) do result[k]=v end
    return result
end
local function list(u)
    local soul=host_units.soul(u)
    return soul and soul.skills
end
local function valid(k)
    return token(df.job_skill,k.id) and natural(k.rating) and natural(k.experience) and natural(k.rusty)
end
local function rank(a,b)
    if a.level~=b.level then return a.level>b.level end
    if a.experience~=b.experience then return a.experience>b.experience end
    if a.unit_id~=b.unit_id then return a.unit_id<b.unit_id end
    return a.skill_id<b.skill_id
end
local function aptitude(a,b)
    if a.effective~=b.effective then return a.effective>b.effective end
    return rank(a,b)
end
local function snapshot(u,tick,id,k)
    local level=k and k.rating or 0
    local attrs=level<=df.skill_rating._last_item and df.skill_rating.attrs[level]
    local threshold=attrs and attrs.xp_threshold
    return {unit_id=u.id,histfig_id=host_units.figure_id(u),tick=tick,skill=df.job_skill[id],skill_id=id,
        label=df.job_skill.attrs[id].caption,level=level,rank=attrs and attrs.caption or nil,
        trained=k~=nil,experience=k and k.experience or 0,rusty=k and k.rusty or 0,
        effective=host_api.effective_skill(u,id),total_experience=host_api.total_experience(u,id),
        next_xp=threshold and threshold>0 and threshold or nil}
end

function new()
    local api={}
    local at,cache
    function api:clear() at,cache=nil,nil end
    local function find(target)
        local tick=host_time.tick()
        if tick~=at then at,cache=tick,{} end
        local id=stats.unit_id(target)
        local u=host_api.find_unit(id)
        if not u then cache[id]=nil;return end
        local r=cache[id]
        if not r or r.hf~=host_units.figure_id(u) then
            r={hf=host_units.figure_id(u)}
            cache[id]=r
        end
        return u,r
    end
    function api:profession(target)
        local u,r=find(target)
        if not u then return end
        if not r.profession then
            local first=token(df.profession,u.profession)
            if not first then return end
            r.profession={unit_id=u.id,histfig_id=r.hf,tick=at,profession=first,profession_id=u.profession,
                profession2=token(df.profession,u.profession2),custom=u.custom_profession,
                title=host_api.profession_name(u)}
        end
        return copy(r.profession)
    end
    local function read(target)
        local u,r=find(target)
        if not u then return end
        local skills=list(u)
        if not skills then r.records=nil;return end
        if not r.records then
            local records={}
            for _,k in ipairs(skills) do
                if not valid(k) or records[k.id] then return end
                records[k.id]={rating=k.rating,experience=k.experience,rusty=k.rusty}
            end
            r.records=records
        end
        return r.records,u
    end
    local function resolve(u,id,k)
        if not k then return snapshot(u,at,id) end
        if not k.row then k.row=snapshot(u,at,id,k) end
        return copy(k.row)
    end
    -- Trigger filters only need the raw rating. Avoid building a full
    -- aptitude and experience snapshot for every potential neighbor.
    function api:rating(s,id)
        local records,u=read(s.id)
        if not records or host_units.figure_id(u)~=s.hf then return end
        local k=records[id]
        return k and k.rating or 0
    end
    function api:skill(target,key)
        local id=index(df.job_skill,key)
        local records,u=read(target)
        if not records then return end
        return resolve(u,id,records[id])
    end
    function api:skills(target)
        local records,u=read(target)
        if not records then return end
        local rows={}
        for id,r in pairs(records) do rows[#rows+1]=resolve(u,id,r) end
        table.sort(rows,rank)
        return rows
    end
    function api:workers(key,limit)
        local id=index(df.job_skill,key)
        assert(limit==nil or natural(limit) and limit>0,'expected a positive limit')
        local labor=df.job_skill.attrs[id].labor
        local rows={}
        for _,u in ipairs(host_api.citizens()) do
            local p=token(df.profession,u.profession)
            if p and df.profession.attrs[u.profession].can_assign_labor and
                    host_api.eligible_worker(u,natural(labor) and labor or nil) then
                local records=read(u)
                local r=records and records[id]
                if r and (r.rating>0 or r.experience>0) then rows[#rows+1]=resolve(u,id,r) end
            end
        end
        table.sort(rows,aptitude)
        if limit then for i=#rows,limit+1,-1 do rows[i]=nil end end
        return rows
    end
    return api
end

-- Scan only subscribed fields. Baselines are private to the sampler, so a
-- query or cache invalidation between two polls cannot swallow a transition.
local function levels(u)
    local skills=list(u)
    if not skills then return end
    local out={}
    for _,k in ipairs(skills) do
        local id,n=k.id,k.rating
        if not token(df.job_skill,id) or not natural(n) or out[id] then return end
        out[id]=n
    end
    return out
end
function poll(now,prior,want_levels,want_profession)
    if not want_levels and not want_profession then return end
    local tick=host_time.tick()
    if prior and tick<prior.tick then prior=nil end
    -- With a faster shared sampler, rotate four groups instead of walking
    -- every soul on the same frame. A standalone 120-tick poll covers all.
    local step=interval//4
    local slots=prior and math.min(4,(tick-prior.tick)//step) or 4
    if slots==0 then return prior end
    local phase=prior and prior.phase or 0
    local changes={}
    local next_state={tick=tick,units={},levels=want_levels,jobs=want_profession,phase=(phase+slots)%4}
    for id,s in pairs(now) do
        local old=prior and prior.units[id]
        local skip=old and old.hf==s.hf and (id-phase)%4>=slots
        if skip then next_state.units[id]=old end
        local u=not skip and host_api.find_unit(id)
        if u and host_units.figure_id(u)==s.hf then
            local row={id=id,hf=s.hf,tick=tick,levels=want_levels and levels(u) or nil,
                profession=want_profession and token(df.profession,u.profession) or nil}
            next_state.units[id]=row
            if old and old.hf==row.hf then
                if old.profession and row.profession and old.profession~=row.profession then
                    changes[#changes+1]={event='unit.profession.change',source='sample',tick=tick,
                        previous_tick=old.job_tick or old.tick,unit_id=id,histfig_id=row.hf,
                        previous_profession=old.profession,profession=row.profession}
                end
                if old.levels and row.levels then
                    for skill,level in pairs(row.levels) do
                        local before=old.levels[skill] or 0
                        if level>before then
                            changes[#changes+1]={event='unit.skill.levelup',source='sample',tick=tick,
                                previous_tick=old.level_tick or old.tick,unit_id=id,histfig_id=row.hf,skill_id=skill,
                                skill=df.job_skill[skill],previous_level=before,level=level,delta=level-before}
                        end
                    end
                end
            end
        end
    end
    return next_state,changes
end
function payload(event) return copy(event) end
-- Join or leave one stream without consuming changes in the other.
function sync(state,read,want,jobs)
    if state.levels==want and state.jobs==jobs then return end
    local now=read()
    local tick=host_time.tick()
    for id,row in pairs(state.units) do
        local u=now[id] and host_api.find_unit(id)
        if not u or host_units.figure_id(u)~=row.hf then state.units[id]=nil
        else
            if want~=state.levels then
                row.levels=want and levels(u) or nil
                row.level_tick=tick
            end
            if jobs~=state.jobs then
                row.profession=jobs and token(df.profession,u.profession) or nil
                row.job_tick=tick
            end
        end
    end
    state.levels,state.jobs=want,jobs
end
