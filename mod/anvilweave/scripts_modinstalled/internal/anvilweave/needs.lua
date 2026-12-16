-- Lazy values are attached to the existing citizen sample for this tick.
-- Watch baselines contain only scalar values, never units or souls.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local stats=reqscript('internal/anvilweave/stats')
interval=30
local metrics={hunger='hunger_timer',thirst='thirst_timer',fatigue='sleepiness_timer',
    exhaustion='exhaustion',stress='stress',social='Socialize',entertainment='MakeMerry'}
local function integer(v)
    return type(v)=='number' and math.tointeger(v) and v>=-2147483648 and v<=2147483647
end

local function deficit(n)
    if n.need_level>0 then return math.max(0,-n.focus_level) end
end

local function values(s,mental,full)
    if not s then return end
    local r=s.needs
    if not r or mental and not r.focused or full and not r.checked then
        local u=host_api.find_unit(s.id)
        if not u or host_units.figure_id(u)~=s.hf then return end
        if not r then
            local c=u.counters2
            r={unit_id=s.id,histfig_id=s.hf,tick=s.tick,stress=s.stress,stress_category=s.stress_category}
            if c then
                r.hunger,r.thirst=c.hunger_timer,c.thirst_timer
                r.fatigue,r.exhaustion=c.sleepiness_timer,c.exhaustion
            end
            s.needs=r
        end
        if mental then
            local soul=host_units.soul(u)
            local native=soul and soul.personality and soul.personality.needs
            if native and #native<=128 then
                -- A fortress-wide threshold watch only needs two enum values.
                -- Allocate the raw entries on demand for a full snapshot.
                local types=df.need_type
                local social,fun=types.Socialize,types.MakeMerry
                local ns,nf=0,0
                if full then r.entries={} end
                for i=0,#native-1 do
                    local n=native[i]
                    local id=n.id
                    if id==social and not r.focused then
                        ns=ns+1
                        r.social=ns==1 and deficit(n) or nil
                    elseif id==fun and not r.focused then
                        nf=nf+1
                        r.entertainment=nf==1 and deficit(n) or nil
                    end
                    if full then
                        r.entries[i+1]={index=i,id=id,token=types[id],focus_level=n.focus_level,
                            need_level=n.need_level,deity_id=n.deity_id}
                    end
                end
            end
            r.focused=true
            r.checked=full or not native or #native>128
        end
    end
    return r
end

function snapshot(s)
    local r=values(s,true,true)
    if not r then return end
    local result={}
    for k,v in pairs(r) do
        if k=='entries' then
            result.entries={}
            for i,e in ipairs(v) do
                result.entries[i]={index=e.index,id=e.id,token=e.token,focus_level=e.focus_level,
                    need_level=e.need_level,deity_id=e.deity_id}
            end
        elseif k~='checked' and k~='focused' then result[k]=v end
    end
    return result
end

function valid_key(key)
    return metrics[key]~=nil
end

function scalar(s,key)
    assert(metrics[key],'unknown need '..tostring(key))
    if key=='stress' then return s and s.stress end
    local r=values(s,key=='social' or key=='entertainment')
    if r then return r[key] end
end

-- Emit a pair of edges, optionally separated by a dead band. A missing
-- reading breaks continuity, as do a new historical figure and a rewind.
function poll(w,rows,reset)
    local tick=host_time.tick()
    if not reset and tick>=w.tick and tick-w.tick<interval then return end
    local last=not reset and tick>w.tick and w.last or {}
    local out={}
    local function check(s)
        if not s or w.unit_id and s.hf~=w.hf then return end
        local value=scalar(s,w.need)
        if value==nil then return end
        local old=last[s.id]
        if old and old.hf~=s.hf then old=nil end
        local high=value>=w.threshold or (old and old.high and w.reset~=nil and value>w.reset) or false
        if old and high~=old.high then
            out[#out+1]={event=high and 'need.high' or 'need.recovered',source='sample',
                key=w.key,unit_id=s.id,histfig_id=s.hf,need=w.need,value=value,previous_value=old.value,
                threshold=w.threshold,reset=w.reset,tick=tick,previous_tick=w.tick}
        end
        local state=old or {}
        state.hf,state.value,state.high,state.tick=s.hf,value,high,tick
        last[s.id]=state
    end
    if w.unit_id then check(rows[w.unit_id]) else for _,s in pairs(rows) do check(s) end end
    for id,state in pairs(last) do if state.tick~=tick then last[id]=nil end end
    w.last,w.tick=last,tick
    if #out>0 then
        table.sort(out,function(a,b)return a.unit_id<b.unit_id end)
        return out
    end
end

function watch(key,need,threshold,opts,read)
    assert(metrics[need],'unknown need '..tostring(need))
    assert(integer(threshold),'expected an integer threshold')
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain need options')
    for k in pairs(opts) do assert(k=='unit' or k=='reset','unknown need option '..tostring(k)) end
    assert(opts.reset==nil or integer(opts.reset) and opts.reset<threshold,'expected reset below threshold')
    local w={key=key,need=need,threshold=threshold,reset=opts.reset}
    local rows=read()
    if opts.unit~=nil then
        w.unit_id=stats.unit_id(opts.unit)
        w.hf=assert(rows[w.unit_id],'need target is not an available citizen').hf
    end
    poll(w,rows,true)
    return w
end
