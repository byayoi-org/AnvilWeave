-- Citizen observations. Only numbers, strings and booleans survive a tick.
--@ module=true
local host_jobs=reqscript('internal/anvilweave/host-jobs')
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')

local social = reqscript('internal/anvilweave/social')
local needs = reqscript('internal/anvilweave/needs')
local skills = reqscript('internal/anvilweave/skills')
local triggers = reqscript('internal/anvilweave/triggers')
local sampling = reqscript('internal/anvilweave/sampling')
events = {
    ['unit.trigger']='trigger',
    ['unit.skill.levelup']='career', ['unit.profession.change']='career',
    ['unit.need']='need',
    ['unit.range']='move',
    ['unit.move.start']='move', ['unit.move.step']='move', ['unit.move.stop']='move',
    ['unit.move.turn']='move', ['unit.move.zchange']='move',
    ['unit.job.change']='work', ['unit.work.start']='work',
    ['unit.work.change']='work', ['unit.work.stop']='work',
}
for event,group in pairs(social.events) do events[event]=group end

local lifeJobs = {
    Eat='eating', Drink='drinking', DrinkItem='drinking', Sleep='sleeping', Rest='resting',
}
local starts,stops,lifeStops = {},{},{}
for state,verb in pairs{eating='eat',drinking='drink',sleeping='sleep',resting='rest'} do
    starts[state],stops[state]='unit.'..verb..'.start','unit.'..verb..'.stop'
    events[starts[state]],events[stops[state]]='life','life'
    lifeStops[stops[state]]=true
end

local classes = {
    Digging='mining', Carving='carving', Hauling='hauling', Building='construction',
    Gathering='gathering', Manufacture='manufacturing', Improvement='improvement',
    Medicine='medicine', UnitHandling='animal_handling',
}
local categories = {
    FellTree='woodcutting', PlantSeeds='farming', HarvestPlants='farming',
    FertilizeField='farming', PrepareMeal='cooking', CustomReaction='reaction',
    Clean='cleaning', CleanTrap='cleaning', ManageWorkOrders='administration',
    UpdateStockpileRecords='administration', SpinThread='manufacturing',
    DestroyBuilding='demolition', RemoveConstruction='demolition',
}

-- Only static enum data is shared across maps, never a DF job or an attribute.
local job_names,job_categories={},{}
local function describe(job)
    local kind = job.job_type
    if job_names[kind] then return job_names[kind],job_categories[kind] end
    local token = df.job_type[kind]
    local attr = df.job_type.attrs[kind]
    local class = attr and df.job_type_class[attr.type]
    local category=categories[token] or classes[class]
    if token then job_names[kind],job_categories[kind]=token,category end
    return token,category
end

-- A disappearing assignment by itself never implies job completion.
function completed(job)
    local token,category = describe(job)
    if not category then return end
    local worker = host_jobs.worker(job)
    if not worker or not host_api.is_citizen(worker) or not host_api.is_active(worker) then return end
    return {event='unit.work.complete',source='job.completed',tick=host_time.tick(),
        unit_id=worker.id,job_id=job.id,job=token,category=category}
end

local function position(s)
    return {x=s.x,y=s.y,z=s.z}
end

local function snapshot(s)
    return social.snapshot({id=s.id,tick=s.tick,position=position(s),moving=s.moving,working=s.working,
        direction=s.direction,assigned=s.job_id~=nil,job_id=s.job_id,job=s.job,category=s.category,
        life=s.life,activity=s.moving and 'moving' or s.working and 'working' or s.life
            or s.job_id and 'assigned' or 'none'},s)
end

local function observe(u,id,tick,old,types,category,figures,s)
    local p = u.pos
    local x,y,z = p.x,p.y,p.z
    if x<0 or y<0 or z<0 then return end
    -- Size the record once for the common case. Job and movement fields
    -- otherwise force a table resize on almost every observed citizen.
    local job = host_units.current_job(u)
    local token,category_name
    if job then token,category_name=describe(job) end
    if s then
        -- This private record is two polls old. Reset optional observations
        -- and per-tick query caches even if the same unit ID has been reused.
        s.step,s.direction,s.life,s.last_work=nil,nil,nil,nil
        s.stress,s.stress_category,s.talks,s.groups=nil,nil,nil,nil
        s.needs,s.latest=nil,nil
        s.id,s.hf,s.tick,s.x,s.y,s.z=id,host_units.figure_id(u),tick,x,y,z
        s.job_id,s.job,s.category=job and job.id or nil,token,category_name
    else
        s={id=id,hf=host_units.figure_id(u),tick=tick,x=x,y=y,z=z,
            job_id=job and job.id or nil,job=token,category=category_name}
    end
    local move,work = false,false
    for _,action in ipairs(u.actions) do
        local kind = action.type
        if kind==types.Move then move=true end
        if kind==types.Talk then social.talk(s,action,figures) end
        if kind==types.Job or kind==types.JobRecover then work=true end
    end
    social.stress(s,u,category)
    if old then
        local dx,dy,dz = x-old.x,y-old.y,z-old.z
        -- Do not turn a relocation or a gap in observation into invented steps.
        if dx==0 and dy==0 and dz==0 then
            if move then s.direction=old.direction end
        elseif dx>=-1 and dx<=1 and dy>=-1 and dy<=1 and dz>=-1 and dz<=1 then
            s.step = true
            s.direction = (dy<0 and 'N' or dy>0 and 'S' or '')..
                (dx<0 and 'W' or dx>0 and 'E' or '')
            if s.direction=='' then s.direction=dz>0 and 'UP' or 'DOWN' end
        end
    end
    -- A worker en route to a bed or drink already has the job. The actual
    -- execution timer starts later. Job action slots may be empty mid-drink.
    local life=lifeJobs[s.job]
    if life and not move and (job.completion_timer or 0)>0 and
            (life~='sleeping' or u.counters.unconscious>0) then
        s.life=life
    end
    s.moving = move or (s.step==true and not work and not s.life)
    if s.category and not s.moving then
        if work then s.last_work=tick
        elseif old and old.job_id==s.job_id and old.job==s.job and old.last_work
                and tick-old.last_work<=6 then
            -- An action slot can briefly clear between successive work ticks.
            s.last_work=old.last_work
        end
    end
    s.working = s.last_work~=nil
    return s
end

local function changes(old,s,emit)
    local changed=old.job_id~=s.job_id or old.job~=s.job
    if changed then emit('unit.job.change',old,s) end
    local lifeChanged=changed or old.life~=s.life
    if lifeChanged and old.life then emit(stops[old.life],old,s) end
    if old.working and s.working then
        if changed then emit('unit.work.change',old,s) end
    elseif old.working then emit('unit.work.stop',old,s) end
    if not old.moving and s.moving then emit('unit.move.start',old,s) end
    if s.step then
        if old.moving and old.direction and old.direction~=s.direction then
            emit('unit.move.turn',old,s)
        end
        emit('unit.move.step',old,s)
        if old.z~=s.z then emit('unit.move.zchange',old,s) end
    end
    if old.moving and not s.moving then emit('unit.move.stop',old,s) end
    if not old.working and s.working then emit('unit.work.start',old,s) end
    if lifeChanged and s.life then emit(starts[s.life],old,s) end
end

-- Build a new payload for each listener. Never expose either cache row.
function payload(event,old,s,detail)
    if events[event]=='career' then return skills.payload(old) end
    local job = (event=='unit.work.stop' or lifeStops[event]) and old or s
    return social.enrich({event=event,source='sample',unit_id=s.id,tick=s.tick,previous_tick=old.tick,
        life=job.life,previous_life=old.life,
        from=position(old),to=position(s),moving=s.moving,working=s.working,
        direction=s.direction,previous_direction=old.direction,job_id=job.job_id,job=job.job,
        category=job.category,previous_job_id=old.job_id,previous_job=old.job,
        previous_category=old.category},detail)
end

function new(ready,batch_for,dispatch,invoke,network,careers,profiler)
    local b = {}
    local ctx={network=network,careers=careers,profiler=profiler}
    local base_period,regular_due
    local latest,previous,at,period,ticket,journal,career,ordered,retired
    local samples,delivered = 0,0
    local function read()
        local tick = host_time.tick()
        if at==tick then return latest end
        local rewind=at and tick<at
        if rewind then previous,latest,at,career,ctx.plan=nil,nil,nil,nil,nil end
        local reusable=not rewind and retired
        retired=nil
        -- Between polls, compare with the last poll even if another client
        -- has read this citizen. Without polling, only reuse recent readings.
        local baseline = previous or (at and tick-at<=6 and latest)
        local now,figures = {},{}
        local actions,category=df.unit_action_type,host_api.stress_category
        local types={Move=actions.Move,Talk=actions.Talk,Job=actions.Job,JobRecover=actions.JobRecover}
        local population=0
        for _,u in ipairs(host_api.citizens()) do
            local id=u.id
            local s=observe(u,id,tick,baseline and baseline[id],types,category,figures,
                reusable and reusable[id])
            now[id]=s
            if s then population=population+1 end
        end
        ctx.population=population
        social.collect(now,figures)
        if rewind and journal then journal=social.journal(now) end
        latest,at,ordered = now,tick,nil
        return now
    end

    b.space=reqscript('internal/anvilweave/spatial').new(read)
    ctx.space=b.space

    function b:trigger(key,rule) return triggers.watch(key,rule,ctx,read()) end
    function b:triggers(owner) return triggers.snapshot(batch_for('unit.trigger'),owner,profiler) end

    function b:needs(id) return needs.snapshot(read()[id]) end
    function b:need(id,key) return needs.scalar(read()[id],key) end
    function b:watchNeed(key,need,threshold,opts)
        return needs.watch(key,need,threshold,opts,read)
    end

    function b:state(id)
        local s = read()[id]
        if s then return snapshot(s) end
    end

    -- Keep the same tick/baseline semantics as state() without copying
    -- positions, conversations or group rosters to answer scalar queries.
    function b:matches(id,which)
        local s=read()[id]
        if not s then return false end
        if which=='moving' then return s.moving end
        if which=='working' then return s.working end
        if which=='talking' then return s.talks~=nil end
        if which=='socializing' then return s.groups~=nil end
        return s.life==which
    end

    function b:stress(id)
        local s=read()[id]
        if s then return s.stress,s.stress_category end
    end

    function b:emotion(id)
        local s=read()[id]
        if s and s.stress~=nil then return social.latest(s) end
    end

    function b:list(which)
        if which==nil then which='all' end
        assert(which=='all' or which=='working' or which=='moving' or which=='assigned' or starts[which]
                or which=='talking' or which=='socializing',
            'expected all, moving, working, assigned, eating, drinking, sleeping, resting, talking or socializing')
        local rows,now = {},read()
        -- Share only the ordering of a complete roster, never a client's
        -- mutable result. A lone selective query still sorts just its hits.
        if which=='all' then
            if not ordered then
                ordered={}
                for id in pairs(now) do ordered[#ordered+1]=id end
                table.sort(ordered)
            end
            for i,id in ipairs(ordered) do rows[i]=snapshot(now[id]) end
            return rows
        end
        local function include(s)
            if (which=='assigned' and s.job_id~=nil) or s[which] or s.life==which
                    or (which=='talking' and s.talks) or (which=='socializing' and s.groups) then
                rows[#rows+1] = snapshot(s)
            end
        end
        if ordered then
            for _,id in ipairs(ordered) do include(now[id]) end
        else
            for _,s in pairs(now) do include(s) end
            table.sort(rows,function(a,b) return a.id<b.id end)
        end
        return rows
    end

    local function sample()
        -- Reads between polls must not consume transitions. Freeze both the
        -- baseline and listener membership before entering any client code.
        local now = read()
        local before = previous
        previous,samples = now,samples+1
        if not before then
            career=skills.poll(now,nil,#batch_for('unit.skill.levelup')>0,#batch_for('unit.profession.change')>0)
            for _,entry in ipairs(batch_for('unit.range')) do entry.watch.initial=nil end
            for _,entry in ipairs(batch_for('unit.need')) do needs.poll(entry.watch,now,true) end
            triggers.collect(batch_for('unit.trigger'),ctx,now,true)
            return
        end
        if before==now then return end
        local batches,physical,interests = {}
        for event,group in pairs(events) do
            local batch=batch_for(event)
            batches[event]=batch
            if #batch>0 then
                if group=='talk' or group=='social' or group=='stress' then
                    interests=interests or {}
                    interests[group]=true
                elseif group=='work' or group=='life' or (group=='move' and event~='unit.range') then
                    physical=true
                end
            end
        end
        -- Freeze all readings before invoking any mod, including movement listeners.
        local progress
        if career then
            career,progress=skills.poll(now,career,#batches['unit.skill.levelup']>0,#batches['unit.profession.change']>0)
        end
        local changes_by_watch
        for _,entry in ipairs(batches['unit.need']) do
            local changes=needs.poll(entry.watch,now)
            if changes then
                changes_by_watch=changes_by_watch or {}
                changes_by_watch[entry]=changes
            end
        end
        changes_by_watch=triggers.collect(batches['unit.trigger'],ctx,now,false,changes_by_watch)
        local current_journal=journal
        local function emit(event,old,s,detail)
            local batch = batches[event]
            if #batch==0 or previous~=now then return end
            delivered = delivered+1
            dispatch(event,old,batch,s,detail)
        end
        -- Keep the full same-tick snapshot for queries. Only compare the
        -- transitions requested when this batch was frozen.
        if physical or interests then
            for id,s in pairs(now) do
                local old=before[id]
                if old then
                    if physical then changes(old,s,emit) end
                    if interests then social.changes(old,s,emit,interests) end
                end
            end
        end
        if progress then
            for _,change in ipairs(progress) do emit(change.event,change) end
        end
        if journal and journal==current_journal and previous==now then journal(before,now,emit) end
        if changes_by_watch then
            for _,kind in ipairs{'unit.need','unit.trigger'} do
                for _,entry in ipairs(batches[kind]) do
                    local changes=changes_by_watch[entry]
                    if changes then
                        for _,event in ipairs(changes) do
                            if previous~=now then return end
                            if not dispatch(kind,event,{entry}) then break end
                            delivered=delivered+1
                        end
                    end
                end
            end
        end
        for _,entry in ipairs(batches['unit.range']) do
            if previous~=now then return end
            for _,event in ipairs(b.space:crossings(entry.watch,before,now)) do
                if previous~=now then return end
                if not dispatch('unit.range',event,{entry}) then break end
                delivered=delivered+1
            end
        end
        -- Only recycle after all callbacks and crossing checks are finished.
        -- Keep a fresh map identity for spatial indexes. No extra allocations
        -- or retention for one-off queries, failed polls or stopped timers.
        if previous==now and latest==now then retired=before end
    end

    local poll={owner={id='anvilweave'},label='behavior.sample',fn=sample,retry=true}
    local function arm()
        local old = ticket
        local now,delay=host_time.tick(),period
        -- A temporary spread rule borrows the existing timer. Align extra
        -- wakes to the original 30-tick deadline, including on removal.
        if period<base_period then
            if not regular_due or regular_due<=now then
                regular_due=old and old.due>now and old.due or now+base_period
            end
            delay=1+(regular_due-now-1)%period
        elseif regular_due then
            if base_period==triggers.interval and regular_due>now then delay=regular_due-now end
            regular_due=nil
        end
        local token = {due=now+delay}
        token.id = assert(host_time.after(delay,'ticks',function()
            if ticket~=token then return end
            if host_time.tick()~=token.due then regular_due=nil end
            ticket=nil
            if not ready() then b:shutdown(); return end
            if not invoke(poll) then
                previous,latest,at,ordered,retired=nil,nil,nil,nil,nil
            end
            if period and not ticket then
                period=sampling.period(batch_for('unit.trigger'),base_period)
                arm()
            end
        end),'unable to start citizen sampling')
        ticket=token
        if old then host_time.cancel(old.id) end
    end

    local function stop()
        local old=ticket
        -- Retain this tick's immutable query result across unsubscription.
        ticket,period,previous,journal,career,retired=nil,nil,nil,nil,nil,nil
        ctx.plan,base_period,regular_due=nil,nil,nil
        if old then host_time.cancel(old.id) end
    end

    function b:sync(listeners)
        local interval
        for event,group in pairs(events) do
            if next(listeners[event]) then
                if group=='move' or group=='talk' then interval=3; break end
                interval=math.min(interval or skills.interval,group=='career' and skills.interval or
                    group=='need' and needs.interval or group=='trigger' and triggers.interval or 6)
            end
        end
        if not interval then stop(); return end
        if not period then previous=read() end
        local levels=next(listeners['unit.skill.levelup'])~=nil
        local jobs=next(listeners['unit.profession.change'])~=nil
        if not levels and not jobs then career=nil
        elseif not career then career=skills.poll(read(),nil,levels,jobs)
        else skills.sync(career,read,levels,jobs) end
        if not next(listeners['unit.emotion.new']) then journal=nil
        elseif not journal then journal=social.journal(read()) end
        base_period=interval
        period=sampling.period(batch_for('unit.trigger'),base_period)
        -- Bring a distant work poll forward for a new movement subscriber.
        -- Leave an earlier poll alone so subscription churn cannot delay it.
        if not ticket or ticket.due>host_time.tick()+period then arm() end
    end

    function b:status()
        return {active=period~=nil,interval=period,samples=samples,events=delivered,tick=at,
            emotions=journal~=nil}
    end

    function b:shutdown()
        stop()
        b.space:clear()
        latest,at,ordered=nil,nil,nil
        samples,delivered=0,0
    end
    return b
end
