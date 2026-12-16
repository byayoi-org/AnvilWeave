-- Shared building lifecycle sampler and workshop queue observer.
--@ module=true
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_time=reqscript('internal/anvilweave/host-time')

local lifecycle={'building.created','building.completed','building.removed'}
local activity={'workshop.queue','workshop.stop','workshop.state','workshop.start','workshop.idle'}
local slice,period,shop_period=128,30,10
events={}
for _,name in ipairs(lifecycle) do events[name]='life' end
for _,name in ipairs(activity) do events[name]='shop' end

local api
local function buildings()
    api=api or reqscript('internal/anvilweave/buildings')
    return api
end

local copy=reqscript('internal/anvilweave/queries').copySnapshot

function filter(event,spec)
    assert(events[event],'expected a building or workshop event')
    if spec==nil then return end
    assert(type(spec)=='table' and getmetatable(spec)==nil,'expected a building event filter')
    local id=spec.id
    assert(id==nil or (math.type(id)=='integer' and id>=0 and id<=2147483647),'invalid building ID')
    local fields={}
    for key,value in pairs(spec) do
        assert(key~='limit','limit is only supported by building queries')
        if key~='id' then fields[key]=value end
    end
    local kind,ids,complete=buildings().prepareFilter(fields)
    if events[event]=='shop' then
        local w,f=df.building_type.Workshop,df.building_type.Furnace
        assert((not kind or kind==w or kind==f) and (not ids or ids[w] or ids[f]),
            'expected a workshop or furnace filter')
    end
    return function(e)
        local b=e.building or e.previous
        return (not id or id==b.id) and (not kind or kind==b.type_id)
            and (not ids or ids[b.type_id]==b.subtype_id)
            and (complete==nil or complete==b.complete)
    end
end

local function tick() return host_time.tick() end

local function queue_changed(a,b)
    if #a.jobs~=#b.jobs then return true end
    for i,j in ipairs(a.jobs) do
        local k=b.jobs[i]
        if j.id~=k.id or j.job~=k.job or j.reaction~=k.reaction or
                j.suspended~=k.suspended or j.repeating~=k.repeating then return true end
    end
    return false
end

-- One listener cohort per full pass. Never replay an older observation to
-- someone who subscribed midway through a pass or from another callback.
local function capture(names,batch_for)
    local batches={}
    for _,event in ipairs(names) do
        local batch={}
        for _,entry in ipairs(batch_for(event)) do
            if entry.primed then batch[#batch+1]=entry end
            entry.primed=true
        end
        batches[event]=batch
    end
    return batches
end

local function emit(out,batches,event,a,b,job)
    local batch=batches[event]
    if #batch==0 then return end
    local e={event=event,id=(b or a).id,tick=tick(),previous=a,building=b}
    if job then e.job_id,e.worker_id=job.active_job_id,job.worker_id end
    out[#out+1]={event,e,batch}
end

local function compare(out,batches,a,b)
    local was=a.state=='working'
    local working=b and b.state=='working'
    local same=was and working and a.active_job_id==b.active_job_id and a.worker_id==b.worker_id
    if b and queue_changed(a,b) then emit(out,batches,'workshop.queue',a,b) end
    if was and not same then emit(out,batches,'workshop.stop',a,b,a) end
    if not b then return end
    if a.state~=b.state then emit(out,batches,'workshop.state',a,b) end
    if working and not same then emit(out,batches,'workshop.start',a,b,b) end
    if b.state=='idle' and a.state~='idle' then emit(out,batches,'workshop.idle',a,b) end
end

local function sample_shops(previous,queries,batches,out)
    local current={}
    host_buildings.visit_workshops(function(b)
        local s=queries:buildingState(b)
        current[s.id]=s
        local old=previous[s.id]
        if old then compare(out,batches,old,s) end
    end)
    for id,old in pairs(previous) do
        if not current[id] and not host_buildings.find(id) then compare(out,batches,old,nil) end
    end
    return current
end

-- Merge the last pass with the live, sorted ID vector. Reacquire the vector
-- and resume by ID each tick, since insertions and removals shift indices.
local function advance(pass,out)
    local all=host_buildings.all()
    local first=type(all)=='table' and all[0]==nil and 1 or 0
    local i,last=first,first+#all-1
    pass.ceiling=pass.ceiling or (last>=first and all[last].id or -1)
    local hi=last+1
    while i<hi do
        local mid=(i+hi)//2
        if all[mid].id<=pass.cursor then i=mid+1 else hi=mid end
    end
    local started=os.clock()
    for n=1,slice do
        local b=i<=last and all[i] or nil
        if b and b.id>pass.ceiling then b=nil end
        local old=pass.prior[pass.index]
        if not b and not old then return true end
        if old and (not b or old.id<b.id) then
            if not host_buildings.find(old.id) then
                emit(out,pass.batches,'building.removed',old,nil)
            end
            pass.index=pass.index+1
            pass.cursor=old.id
        else
            assert(b.id>pass.cursor,'unexpected building ID order')
            local s=buildings().describe(b)
            pass.rows[#pass.rows+1]=s
            if old and old.id==b.id then
                if s.complete and not old.complete then emit(out,pass.batches,'building.completed',old,s) end
                pass.index=pass.index+1
            elseif pass.initialized then
                emit(out,pass.batches,'building.created',nil,s)
            end
            pass.cursor,i=b.id,i+1
        end
        if n%16==0 and os.clock()-started>=0.002 then break end
    end
    return false
end

function new(ready,batch_for,dispatch,invoke,queries)
    local monitor={}
    local ticket,next_life,next_shop,pass,prior,shops,stats
    local function cancel()
        local old=ticket
        ticket=nil
        if old then host_time.cancel(old.id) end
    end
    function monitor:shutdown()
        cancel()
        next_life,next_shop,pass,prior,shops=nil,nil,nil,nil,{}
        stats={passes=0,slices=0,samples=0}
    end
    monitor:shutdown()

    local function poll()
        local now,out=tick(),{}
        if next_life and now>=next_life then
            pass=pass or {started=now,index=1,cursor=-1,batches=capture(lifecycle,batch_for),
                rows={},prior=prior or {},initialized=prior~=nil}
            stats.slices=stats.slices+1
            if advance(pass,out) then
                stats.passes=stats.passes+1
                next_life=math.max(now+1,pass.started+period)
                prior,pass=pass.rows,nil
            else next_life=now+1 end
        end
        if next_shop and now>=next_shop then
            shops=sample_shops(shops,queries,capture(activity,batch_for),out)
            stats.samples=stats.samples+1
            next_shop=now+shop_period
        end
        -- No building, worker or job pointers survive into user callbacks.
        for _,args in ipairs(out) do dispatch(table.unpack(args)) end
    end
    local task={owner={id='anvilweave'},label='buildings.sample',fn=poll,retry=true}
    local function arm()
        local due=next_life and next_shop and math.min(next_life,next_shop) or next_life or next_shop
        if not due then cancel();return end
        if ticket and ticket.due<=due then return end
        local token={due=due}
        token.id=assert(host_time.after(math.max(1,due-tick()),'ticks',function()
            if ticket~=token then return end
            ticket=nil
            if not ready() then return monitor:shutdown() end
            if not invoke(task) then
                pass,prior,shops=nil,nil,{}
                if next_life then next_life=tick()+period end
                if next_shop then next_shop=tick()+shop_period end
            end
            arm()
        end),'AnvilWeave: unable to observe buildings')
        cancel()
        ticket=token
    end

    function monitor:sync(listeners)
        if not ready() then return self:shutdown() end
        local life,shop=false,false
        for event,group in pairs(events) do
            if next(listeners[event]) then
                if group=='life' then life=true else shop=true end
            end
        end
        if life then next_life=next_life or tick()+1
        else pass,prior,next_life=nil,nil,nil end
        if shop then next_shop=next_shop or tick()+1
        else shops,next_shop={},nil end
        arm()
    end

    function monitor:status()
        local s={tick=tick(),total=#host_buildings.all(),workshops={},counts={},
            scanning=next_life~=nil,watching=next_shop~=nil,slice=slice,interval=period,
            workshop_interval=shop_period,passes=stats.passes,slices=stats.slices,
            samples=stats.samples,progress=pass and #pass.rows or 0}
        host_buildings.visit_workshops(function(b)
            local row=queries:buildingState(b)
            s.workshops[#s.workshops+1]=copy(row)
            s.counts[row.state]=(s.counts[row.state] or 0)+1
        end)
        table.sort(s.workshops,function(a,b) return a.id<b.id end)
        return s
    end
    return monitor
end

function content(s)
    local heading=('%d buildings   %d workshops and furnaces'):format(s.total,#s.workshops)
    local lines={heading}
    for _,state in ipairs{'working','queued','suspended','idle','building','removing'} do
        lines[#lines+1]=state..'  '..(s.counts[state] or 0)
    end
    lines[#lines+1]=('Lifecycle  %s    %d passes    %d slices'):format(
        s.scanning and 'on' or 'off',s.passes,s.slices)
    lines[#lines+1]=('Workshops  %s    %d samples'):format(s.watching and 'on' or 'off',s.samples)
    local rows={{id='summary',title='Buildings',sub=('%d working   %d idle'):format(
        s.counts.working or 0,s.counts.idle or 0),detail=table.concat(lines,'\n')}}
    for _,b in ipairs(s.workshops) do
        local title=('#%d  %s'):format(b.id,b.name)
        local p=b.bounds
        local detail={title..'   '..b.state,
            ('Tiles  (%d,%d) to (%d,%d)  z=%d'):format(p.x1,p.y1,p.x2,p.y2,p.z),
            ('Build  %d/%d    Jobs  %d'):format(b.stage,b.max_stage,b.job_count)}
        for _,j in ipairs(b.jobs) do
            detail[#detail+1]=('#%d  %s%s%s%s'):format(j.id,j.reaction or j.job,
                j.suspended and '  suspended' or j.active and '  working' or '  queued',
                j.repeating and '  repeat' or '',j.worker_id and '  worker #'..j.worker_id or '')
        end
        rows[#rows+1]={id='building/'..b.id,title=title,sub=b.state..'   '..b.job_count..' jobs',
            detail=table.concat(detail,'\n')}
    end
    return rows,heading
end
