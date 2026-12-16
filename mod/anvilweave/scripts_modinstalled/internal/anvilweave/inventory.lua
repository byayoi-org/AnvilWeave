-- Read-only inventory observers. Only plain Lua values survive a game tick.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')
local host_units=reqscript('internal/anvilweave/host-units')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')

local stock
local slice,interval,meal_interval=512,60,20
local budget_ms,change_limit=2,64
local order={'item.stack','item.container','item.moved','item.wear','item.rotten',
    'item.destroyed','stock.threshold'}
events={['item.consumed']='meal'}
for _,event in ipairs(order) do events[event]='scan' end

local function tick() return host_time.tick() end

function selection(filter,threshold)
    stock=stock or reqscript('internal/anvilweave/stock')
    if filter~=nil then
        assert(type(filter)=='table' and getmetatable(filter)==nil,'expected an item filter')
        assert(threshold or filter.rotten==nil,'rotten is a count filter. Use item.rotten for spoilage.')
    end
    local key,matches=stock.prepareCount(filter)
    return {key=key,matches=matches,threshold=threshold}
end

function threshold(filter,n)
    assert(math.type(n)=='integer' and n>=1 and n<=2147483647,'expected a positive stock threshold')
    return selection(filter,n)
end

-- Keep the API 1 raw item.created ID. Capture a single snapshot for filtered
-- listeners before an earlier callback can move or delete the new item.
function created(id,batch)
    local result,obj
    for _,entry in ipairs(batch) do
        if entry.selection then
            if not result then
                result={}
                obj=stock.item(id)
                if not obj then return result end
            end
            if entry.selection.matches(obj) then
                result[entry]=true
                result.value=result.value or {id=id,event='item.created',tick=tick(),item=stock.describe(obj)}
            end
        end
    end
    return result
end

-- Never dereference item pointers from Eventful's completed job copy. Capture
-- exactly one active Other input and correlate it by job ID at completion.
local function meals(batch,old)
    local active={}
    for _,unit in ipairs(host_api.citizens()) do
        local job=host_units.current_job(unit)
        if job and (job.job_type==df.job_type.Eat or job.job_type==df.job_type.DrinkItem)
                and #job.items==1 then
            local ref=job.items[0] or job.items[1]
            local obj=ref.item
            if obj and ref.role==df.job_role_type.Other and host_items.live(obj) and (job.job_type==df.job_type.Eat
                    or host_items.kind(obj)==df.item_type.DRINK) then
                local known=old[job.id]
                if known and known.before.id==obj.id and known.worker_id==unit.id then
                    active[job.id]=known
                else
                    local recipients={}
                    for _,entry in ipairs(batch) do
                        if entry.selection.matches(obj) then recipients[#recipients+1]=entry end
                    end
                    if #recipients>0 then
                        active[job.id]={worker_id=unit.id,job_type=job.job_type,
                            before=stock.describe(obj),batch=recipients}
                    end
                end
            end
        end
    end
    return active
end

local function consumed(meal,job)
    if not meal or meal.job_type~=job.job_type then return end
    local old=meal.before
    local obj=host_items.find(old.id)
    if not obj or host_items.quantity(obj)~=old.stack-1 then return end
    local current
    if old.stack>1 then
        if not host_items.live(obj) then return end
        current=stock.describe(obj)
        if current.type~=old.type or current.material~=old.material then return end
    elseif not host_items.discarded(obj) then return end
    return {event='item.consumed',tick=tick(),id=old.id,previous=old,item=current,
        delta=-1,job_id=job.id,job=df.job_type[job.job_type],worker_id=meal.worker_id},meal.batch
end

-- Freeze subscribers at the start of a pass. A filter can serve both stock
-- counts and multiple lifecycle events. Count-only filters retain no items.
local function begin(batch_for,history)
    local groups,index={},{}
    for _,name in ipairs(order) do
        for _,entry in ipairs(batch_for(name)) do
            local spec=entry.selection
            local g=index[spec.key]
            if not g then
                g={key=spec.key,matches=spec.matches,units=0,objects=0,batches={},
                    before=history[spec.key] or {}}
                index[spec.key]=g
                groups[#groups+1]=g
            end
            if name~='stock.threshold' then g.after=g.after or {} end
            local batch=g.batches[name] or {}
            g.batches[name]=batch
            if entry.observed or name=='stock.threshold' then batch[#batch+1]=entry end
            entry.observed=true
        end
    end
    return {groups=groups,started=tick(),cursor=-1,visited=0,cleanup=1,tokens={}}
end

local function change(out,g,name,old,current,reason)
    local batch=g.batches[name]
    if not batch or #batch==0 then return end
    local e={event=name,id=old.id,previous=old,item=current,tick=tick(),reason=reason}
    if name=='item.stack' then e.delta=current.stack-old.stack end
    out[#out+1]={name,e,batch}
end

local function compare(out,g,old,now)
    if old.stack~=now.stack then change(out,g,'item.stack',old,now) end
    if old.container_id~=now.container_id then change(out,g,'item.container',old,now) end
    local a,b=old.pos,now.pos
    if a and b and (a.x~=b.x or a.y~=b.y or a.z~=b.z) then change(out,g,'item.moved',old,now) end
    if old.wear~=now.wear then change(out,g,'item.wear',old,now) end
    if now.rotten and not old.rotten then change(out,g,'item.rotten',old,now) end
end

local function observe(pass,obj,out)
    local info
    for _,g in ipairs(pass.groups) do
        if g.matches(obj) then
            if g.after then
                local prior=g.before[obj.id]
                info=info or stock.describe(obj,pass.tokens,prior)
                if prior then
                    compare(out,g,prior,info)
                    g.before[obj.id]=nil
                end
                g.after[obj.id]=info
            end
            if g.batches['stock.threshold'] then
                g.units=g.units+(info and info.stack or host_items.quantity(obj))
                g.objects=g.objects+1
            end
        end
    end
end

-- Reacquire the sorted IN_PLAY vector each slice. Resume by ID so removals
-- before the cursor cannot shift a later item past us. New IDs wait a pass.
local function advance(pass,out)
    local started=os.clock()
    local function exhausted(remaining)
        if remaining==0 or #out>=change_limit then return true end
        return remaining<slice and remaining%32==0 and (os.clock()-started)*1000>=budget_ms
    end
    local list=host_items.in_play()
    local first=type(list)=='table' and list[0]==nil and 1 or 0
    local i,last=first,first+#list-1
    if pass.traversed then last=first-1 end
    if not pass.ceiling then pass.ceiling=last>=first and list[last].id or -1 end
    local hi=last+1
    while i<hi do
        local mid=(i+hi)//2
        if list[mid].id<=pass.cursor then i=mid+1 else hi=mid end
    end
    local budget=slice
    while i<=last and list[i].id<=pass.ceiling do
        if exhausted(budget) then return false end
        local obj=list[i]
        assert(obj.id>pass.cursor,'unexpected IN_PLAY ordering')
        observe(pass,obj,out)
        pass.cursor,pass.visited=obj.id,pass.visited+1
        i,budget=i+1,budget-1
    end
    pass.traversed=true
    -- Leaving the active vector or ceasing to match a filter is insufficient
    -- evidence. Confirm the ID has vanished or is marked for garbage collection.
    while pass.cleanup<=#pass.groups do
        local g=pass.groups[pass.cleanup]
        if g.batches['item.destroyed'] then
            while true do
                if exhausted(budget) then return false end
                local id,old=next(g.before,g.last)
                if not id then break end
                local obj=host_items.find(id)
                if not obj or host_items.discarded(obj) then
                    change(out,g,'item.destroyed',old,nil,obj and 'garbage_collect' or 'missing')
                end
                g.last,budget=id,budget-1
            end
        end
        pass.cleanup=pass.cleanup+1
    end
    return true
end

local function finish(pass,out)
    local history={}
    for _,g in ipairs(pass.groups) do
        history[g.key]=g.after
        for _,entry in ipairs(g.batches['stock.threshold'] or {}) do
            local previous,n=entry.units,entry.selection.threshold
            if previous and (previous<n)~=(g.units<n) then
                local e={event='stock.threshold',tick=tick(),started=pass.started,
                    threshold=n,direction=g.units<n and 'below' or 'recovered',
                    previous=previous,units=g.units,objects=g.objects,previous_objects=entry.objects}
                out[#out+1]={'stock.threshold',e,{entry}}
            end
            entry.units,entry.objects=g.units,g.objects
        end
    end
    return history
end

function new(ready,batch_for,dispatch,invoke)
    local monitor={}
    local ticket,pass,history,active,next_scan,next_meal,stats
    local function cancel()
        local old=ticket
        ticket=nil
        if old then host_time.cancel(old.id) end
    end
    function monitor:shutdown()
        cancel()
        pass,history,active,next_scan,next_meal=nil,{},{},nil,nil
        stats={passes=0,slices=0,visited=0,filters=0}
    end
    monitor:shutdown()

    function monitor:complete(job)
        local meal=active[job.id]
        active[job.id]=nil
        return consumed(meal,job)
    end

    local function poll()
        local now=tick()
        if next_meal and now>=next_meal then
            active=meals(batch_for('item.consumed'),active)
            next_meal=now+meal_interval
        end
        if not next_scan or now<next_scan then return end
        pass=pass or begin(batch_for,history)
        stats.filters=#pass.groups
        local out={}
        stats.slices=stats.slices+1
        if advance(pass,out) then
            history=finish(pass,out)
            stats.visited,stats.passes=pass.visited,stats.passes+1
            next_scan=math.max(pass.started+interval,now+1)
            pass=nil
        else
            next_scan=now+1
        end
        -- Call clients only after releasing the current slice's DF handles.
        for _,args in ipairs(out) do dispatch(table.unpack(args)) end
    end
    local task={owner={id='anvilweave'},label='inventory.sample',fn=poll,retry=true}
    local function arm()
        local due=next_scan and next_meal and math.min(next_scan,next_meal) or next_scan or next_meal
        if not due then cancel();return end
        if ticket and ticket.due<=due then return end
        local token={due=due}
        token.id=assert(host_time.after(math.max(1,due-tick()),'ticks',function()
            if ticket~=token then return end
            ticket=nil
            if not ready() then return monitor:shutdown() end
            if not invoke(task) then
                pass,history,active=nil,{},{}
                if next_scan then next_scan=tick()+interval end
                if next_meal then next_meal=tick()+meal_interval end
            end
            arm()
        end),'AnvilWeave: unable to schedule inventory scan')
        cancel()
        ticket=token
    end
    function monitor:sync(listeners,changed)
        if not ready() then return self:shutdown() end
        local scan=false
        for _,name in ipairs(order) do
            if next(listeners[name]) then scan=true;break end
        end
        if scan then next_scan=next_scan or tick()+1
        else pass,history,next_scan=nil,{},nil;stats.filters=0 end
        if not next(listeners['item.consumed']) then
            active,next_meal={},nil
        elseif changed=='item.consumed' then
            active=meals(batch_for('item.consumed'),{})
            next_meal=tick()+meal_interval
        end
        arm()
    end

    function monitor:status()
        local s={slice=slice,budget_ms=budget_ms,interval=interval,passes=stats.passes,slices=stats.slices,
            visited=stats.visited,filters=stats.filters,progress=pass and pass.visited or 0,
            scanning=next_scan~=nil,meals=next_meal~=nil,subscriptions={}}
        for _,name in ipairs(order) do
            for _,entry in ipairs(batch_for(name)) do
                s.subscriptions[#s.subscriptions+1]={id=entry.id,event=name,
                    units=entry.units,objects=entry.objects,threshold=entry.selection.threshold}
            end
        end
        for _,name in ipairs{'item.consumed','item.created'} do
            for _,entry in ipairs(batch_for(name)) do
                s.subscriptions[#s.subscriptions+1]={id=entry.id,event=name}
            end
        end
        return s
    end
    return monitor
end

function content(s)
    local heading=('%d subscriptions   %d filters   %d passes'):format(#s.subscriptions,s.filters,s.passes)
    local rows={{id='scan',title=s.scanning and 'Shared inventory scan' or 'Inventory scan idle',
        sub=('%d items last pass'):format(s.visited),detail=table.concat({
            heading,'Max items per slice  '..s.slice,'Scan target  '..s.budget_ms..' ms',
            'Slices  '..s.slices,'Items last pass  '..s.visited,
            'Items this pass  '..s.progress,'Meal tracking  '..(s.meals and 'on' or 'off')},'\n')}}
    for _,v in ipairs(s.subscriptions) do
        local detail=v.event..'   '..v.id
        if v.threshold then
            detail=detail..'\nThreshold  '..v.threshold..'\n'..(v.units and
                ('%d units in %d stacks   %s'):format(v.units,v.objects,v.units<v.threshold and 'LOW' or 'OK')
                or 'Waiting for first count')
        end
        rows[#rows+1]={id=v.event..'/'..v.id,title=v.id,sub=v.event,detail=detail}
    end
    return rows,heading
end
