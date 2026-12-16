-- Declarative citizen rules. No native references or user code in a poll.
--@ module=true
local host_time=reqscript('internal/anvilweave/host-time')
local stats=reqscript('internal/anvilweave/stats')
local needs=reqscript('internal/anvilweave/needs')
local skills=reqscript('internal/anvilweave/skills')
local relations=reqscript('internal/anvilweave/relationships')
local sampling=reqscript('internal/anvilweave/sampling')
interval=sampling.interval

local function plain(t)
    assert(type(t)=='table' and not getmetatable(t),'expected a plain rule table')
end

local function integer(n,low,high)
    assert(type(n)=='number' and math.tointeger(n) and n>=low and n<=high,
        ('expected an integer from %d to %d'):format(low,high))
    return math.tointeger(n)
end

local function bounds(value,skill)
    plain(value)
    for k in pairs(value) do
        assert(k=='min' or k=='max' or skill and k=='name','unknown threshold field '..tostring(k))
    end
    local lo,hi=value.min,value.max
    assert(lo~=nil or hi~=nil,'expected min or max')
    local floor=skill and 0 or -2147483648
    if lo~=nil then lo=integer(lo,floor,2147483647) end
    if hi~=nil then hi=integer(hi,floor,2147483647) end
    assert(not lo or not hi or lo<=hi,'min exceeds max')
    return {min=lo,max=hi},(lo and '>='..lo or '')..(hi and '<='..hi or '')
end

local flags={moving=true,working=true,assigned=true,talking=true,socializing=true,
    eating=true,drinking=true,sleeping=true,resting=true}
local control={hold=true,cooldown=true,near=true,alone=true,stress_gain=true,spread=true}
local neighbor={radius=true,relation=true}
local function compile(rule,rows,other)
    plain(rule)
    local filter={flags={},metrics={}}
    local labels={}
    for k,v in pairs(rule) do
        local label
        if flags[k] then
            assert(type(v)=='boolean','expected a boolean for '..k)
            filter.flags[k]=v
            label=k..'='..tostring(v)
        elseif k=='job' then
            assert(type(v)=='string' and type(df.job_type[v])=='number' and df.job_type[v]>=0
                and df.job_type[df.job_type[v]]==v,'unknown job token')
            filter.job=v
            label='job='..v
        elseif k=='unit' then
            filter.id=stats.unit_id(v)
            filter.hf=assert(rows[filter.id],'trigger target is not an available citizen').hf
        elseif k=='skill' then
            local range,text=bounds(v,true)
            range.id=skills.validate_skill(v.name)
            range.name=v.name
            filter.skill=range
            label=v.name..text
        elseif needs.valid_key(k) then
            local range,text=bounds(v)
            filter.metrics[k]=range
            label=k..text
        else
            assert((other and neighbor or control)[k],'unknown trigger condition '..tostring(k))
        end
        if label then labels[#labels+1]=label end
    end
    table.sort(labels)
    local count=#labels
    if filter.id then table.insert(labels,1,'#'..filter.id) end
    return filter,labels,count
end

local function within(v,r)
    return v~=nil and (not r.min or v>=r.min) and (not r.max or v<=r.max)
end

local function flag(s,k)
    if k=='moving' or k=='working' then return s[k] end
    if k=='assigned' then return s.job_id~=nil end
    if k=='talking' then return s.talks~=nil end
    if k=='socializing' then return s.groups~=nil end
    return s.life==k
end

local function matches(f,s,careers)
    if f.id and (s.id~=f.id or s.hf~=f.hf) then return false end
    if f.job and s.job~=f.job then return false end
    for k,v in pairs(f.flags) do if flag(s,k)~=v then return false end end
    for k,r in pairs(f.metrics) do if not within(needs.scalar(s,k),r) then return false end end
    if f.skill and not within(careers:rating(s,f.skill.id),f.skill) then return false end
    return true
end

-- Keep a qualifying partner during a hold even if a third citizen moves
-- closer. Otherwise select by distance, then ID, independent of map order.
local function match(w,ctx,rows,s,old)
    if not matches(w.filter,s,ctx.careers) then return false end
    if not w.query then return true end
    local best,dist,locked
    ctx.space:visit(rows,s.id,w.query,function(p,d)
        if locked then return end
        if not w.near then best,locked=p,true;return end
        local prior=old and old.partner==p.id and old.partner_hf==p.hf
        if not prior and best and (d>dist or d==dist and p.id>best.id) then return end
        if not matches(w.near,p,ctx.careers) then return end
        if w.relation and not ctx.network:observed(s,p,w.relation) then return end
        best,dist,locked=p,d,prior
    end)
    if not w.near then return best==nil end
    return best~=nil,best,dist
end

-- The same spatial condition can select different neighbors if two mods
-- began observing at different times. Only reuse a compatible choice.
local function shared(cache,w,ctx,rows,s,old)
    local prior,hf=old and old.partner,old and old.partner_hf
    local prev=cache[s.id]
    if prev and prev.prior==prior and prev.hf==hf then
        return prev.ok,prev.partner,prev.distance,true
    end
    local ok,p,d=match(w,ctx,rows,s,old)
    cache[s.id]={prior=prior,hf=hf,ok=ok,partner=p,distance=d}
    return ok,p,d
end

local function event(w,s,partner,d,r)
    return {event='unit.trigger',source='sample',key=w.key,tick=s.tick,since=r.since,
        duration=s.tick-r.since,unit_id=s.id,histfig_id=s.hf,job=s.job,category=s.category,
        stress_gain=w.stress_gain and s.stress-r.stress,
        partner_id=partner and partner.id,partner_histfig_id=partner and partner.hf,distance=d}
end

local function poll(w,ctx,rows,reset,cache)
    local tick=host_time.tick()
    if reset or tick<w.tick then
        w.states,w.fired,w.last,w.cost={},0,nil,nil
        reset=true
    end
    local started=not reset and ctx.profiler and ctx.profiler.active and os.clock()*1000
    local checked,reused=0,0
    w.tick=tick
    w.population=ctx.population
    w.matched,w.waiting,w.cooling,w.latched=0,0,0,0
    local out={}
    local function observe(s)
        if not s then return end
        local id=s.id
        local old=w.states[id]
        if old and old.hf~=s.hf then old=nil end
        checked=checked+1
        local ok,p,d,hit
        if not w.stress_gain or s.stress~=nil then
            if cache then
                ok,p,d,hit=shared(cache,w,ctx,rows,s,old)
                if hit then reused=reused+1 end
            else ok,p,d=match(w,ctx,rows,s,old) end
        end
        local until_tick=old and old.until_tick
        if until_tick and until_tick<=tick then until_tick=nil end
        if not ok then
            -- Leave the cooldown on the actor when the condition breaks.
            w.states[id]=until_tick and {hf=s.hf,tick=tick,until_tick=until_tick} or nil
            return
        end
        local partner,ph=p and p.id,p and p.hf
        local r=old or {hf=s.hf}
        if not r.since or r.partner~=partner or r.partner_hf~=ph then
            r.since,r.partner,r.partner_hf,r.fired=tick,partner,ph,false
            r.stress=s.stress
        end
        r.tick,r.until_tick=tick,until_tick
        w.states[id]=r
        if not r.fired then
            if reset or tick-r.since<w.hold or w.stress_gain and s.stress-r.stress<w.stress_gain then
                r.stage='waiting'
            elseif until_tick then
                r.stage='cooling'
            else
                r.fired,r.stage=true,'latched'
                if w.cooldown>0 then r.until_tick=tick+w.cooldown end
                out[#out+1]=event(w,s,p,d,r)
            end
        end
    end
    sampling.visit(w,ctx,rows,tick,reset,observe)
    -- Pending parts keep their last observed status. Lost identities must
    -- never pass a hold or cooldown to the next occupant of a unit ID.
    for id,r in pairs(w.states) do
        local s=rows[id]
        if not s or s.hf~=r.hf then w.states[id]=nil
        elseif r.stage then
            w.matched=w.matched+1
            w[r.stage]=w[r.stage]+1
        end
    end
    if #out>0 then
        table.sort(out,function(a,b) return a.unit_id<b.unit_id end)
        w.fired=w.fired+#out
        local e=out[#out]
        w.last={tick=tick,unit_id=e.unit_id,partner_id=e.partner_id,duration=e.duration}
    end
    if not reset then sampling.record(w,ctx.profiler,started,checked,reused) end
    if #out>0 then return out end
end

-- Scope the match cache to one frozen batch. Conditions can be identical
-- across mods even when hold times, cooldowns or callbacks differ.
function collect(batch,ctx,rows,reset,changes)
    if #batch==0 then return changes end
    local tick=host_time.tick()
    local groups={}
    for _,entry in ipairs(batch) do
        local w=entry.watch
        if reset or tick<w.tick or tick>=w.due then
            if groups[w.signature]==nil then groups[w.signature]=false
            elseif groups[w.signature]==false then groups[w.signature]={} end
        end
    end
    for _,entry in ipairs(batch) do
        local w=entry.watch
        if reset or tick<w.tick or tick>=w.due then
            local out=poll(w,ctx,rows,reset,groups[w.signature])
            if out then
                changes=changes or {}
                changes[entry]=out
            end
        end
    end
    return changes
end

function watch(key,rule,ctx,rows)
    local f,labels,count=compile(rule,rows,false)
    assert(count>0 or rule.near~=nil or rule.alone~=nil,'expected at least one trigger condition')
    assert(rule.spread==nil or type(rule.spread)=='boolean','expected a boolean for spread')
    assert(not rule.spread or not f.id,'spread requires a fortress-wide rule')
    local w={key=key,filter=f,spread=rule.spread or false,
        hold=rule.hold==nil and 0 or integer(rule.hold,0,2147483647),
        cooldown=rule.cooldown==nil and 0 or integer(rule.cooldown,0,2147483647)}
    if rule.stress_gain~=nil then
        w.stress_gain=integer(rule.stress_gain,1,2147483647)
    end
    if rule.near~=nil then
        assert(rule.alone==nil,'near and alone are mutually exclusive')
        local n,terms=compile(rule.near,rows,true)
        assert(not n.id or n.id~=f.id,'a unit cannot be its own neighbor')
        w.near=n
        w.relation=rule.near.relation
        if w.relation~=nil then
            relations.check(w.relation)
            terms[#terms+1]='relation='..w.relation
        end
        w.query={radius=integer(rule.near.radius,0,32767),z=0}
        table.insert(terms,1,'radius='..w.query.radius)
        labels[#labels+1]='near('..table.concat(terms,', ')..')'
    elseif rule.alone~=nil then
        w.query={radius=integer(rule.alone,0,32767),z=0}
        labels[#labels+1]='alone='..w.query.radius
    end
    w.signature=table.concat(labels,' + ')..'/'..tostring(f.hf)..'/'..tostring(w.near and w.near.hf)
    if w.stress_gain then labels[#labels+1]='stress_gain>='..w.stress_gain end
    w.description=table.concat(labels,' + ')
    poll(w,ctx,rows,true)
    return w
end

function snapshot(batch,owner,profiler)
    local out={}
    for _,entry in ipairs(batch) do
        local w=entry.watch
        if not owner or entry.owner.id==owner then
            local r={owner=entry.owner.id,key=w.key,description=w.description,tick=w.tick,
                interval=interval,hold=w.hold,cooldown=w.cooldown,matched=w.matched,
                waiting=w.waiting,cooling=w.cooling,latched=w.latched,fired=w.fired}
            sampling.describe(r,w,profiler)
            if w.last then
                r.last={}
                for k,v in pairs(w.last) do r.last[k]=v end
            end
            out[#out+1]=r
        end
    end
    return out
end
