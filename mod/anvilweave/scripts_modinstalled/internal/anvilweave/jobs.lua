-- Map-local jobs and haul observations. DF pointers never leave the read step.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_jobs=reqscript('internal/anvilweave/host-jobs')
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local host_events=reqscript('internal/anvilweave/host-events')

-- Pass the adapters we already loaded to late-bound simulation readers.
-- No native job, item or map vector is retained here.
function simulation_adapters()
    return host_items,host_jobs,host_buildings
end

local copy=reqscript('internal/anvilweave/queries').copySnapshot
local period,stall_ticks,history_limit=10,1200,32
events={}
for _,name in ipairs{'job.created','job.assigned','job.started','job.waiting','job.suspended',
        'job.resumed','job.stalled','job.finished','job.cancelled','job.ended',
        'haul.started','haul.delivered'} do events[name]=true end

local function tick() return host_time.tick() end
local function integer(n,lo,hi)
    return math.type(n)=='integer' and n>=lo and n<=hi
end
local function coord(x,y,z)
    if x and y and z and x>=0 and y>=0 and z>=0 and x<=32767 and y<=32767 and z<=32767
            and host_api.valid_tile(x,y,z) then return {x=x,y=y,z=z} end
end
local function pos(p)
    if p then return coord(p.x,p.y,p.z) end
end
local function same(a,b)
    return a==b or (a and b and a.x==b.x and a.y==b.y and a.z==b.z) or false
end
local function has(list,id)
    for _,n in ipairs(list) do if n==id then return true end end
    return false
end

local states={waiting=true,assigned=true,working=true,hauling=true,suspended=true}
local id_keys={id=true,worker_id=true,item_id=true,building_id=true}

-- Compile filters once and capture scalars only. No user code runs during matching.
local function prepare(spec,mode)
    if spec==nil then spec={} end
    assert(type(spec)=='table' and getmetatable(spec)==nil,'expected a job filter')
    local f={}
    for key,v in pairs(spec) do
        if id_keys[key] then assert(integer(v,0,2147483647),'invalid '..key)
        elseif key=='state' then assert(states[v],'invalid job state')
        elseif key=='job' then
            local n=type(v)=='string' and df.job_type[v]
            assert(type(n)=='number' and n>=0 and df.job_type[n]==v,'unknown job type')
        elseif key=='reaction' then assert(type(v)=='string' and v:find('%S'),'invalid reaction')
        elseif key=='hauling' then assert(type(v)=='boolean','expected boolean hauling')
        elseif key=='limit' and (mode=='list' or mode=='history') then
            assert(integer(v,1,2147483647),'invalid limit')
        elseif key=='outcome' and mode=='history' then
            assert(v=='unknown' or v=='completed' or v=='cancelled','invalid outcome')
        elseif key=='after' and mode=='job.stalled' then
            assert(integer(v,period,2147483647),'expected a stall interval of at least 10 ticks')
        else error('unknown job filter: '..tostring(key)) end
        f[key]=v
    end
    local function matches(s)
        return (not f.id or s.id==f.id) and (not f.worker_id or s.worker_id==f.worker_id)
            and (not f.building_id or s.building_id==f.building_id)
            and (not f.job or s.job==f.job) and (not f.state or s.state==f.state)
            and (not f.reaction or s.reaction==f.reaction)
            and (f.hauling==nil or s.hauling==f.hauling)
            and (not f.item_id or has(s.item_ids,f.item_id))
    end
    return matches,f.limit,f.after,f.outcome
end

function filter(event,spec)
    assert(events[event],'expected a job or haul event')
    local matches,_,after=prepare(spec,event)
    return function(e) return matches(e.current or e.previous) end,after
end

local function locate(obj)
    if not host_items.live(obj) then return end
    local box=host_items.container(obj)
    local holder=host_items.holder(obj)
    return {id=obj.id,pos=coord(host_items.position(obj)),container_id=box and box.id,
        holder_id=holder and holder.id}
end

local function arrived(route,cargo)
    if not cargo or cargo.holder_id then return false end
    if route.container_id then return cargo.container_id==route.container_id end
    return not cargo.container_id and route.destination~=nil and same(route.destination,cargo.pos)
end

-- TargetContainer is the receiver. QueuedContainer refers to contents,
-- sometimes alongside a barrel being hauled to collect them. A wheelbarrow
-- is transport equipment, never an additional cargo item.
local function route_for(s,links,old)
    local queued,hauled={},{}
    local route={destination=s.pos,cargo={},in_transit=false,incomplete=false}
    local cart
    for _,r in ipairs(links) do
        local o=r.item
        if o then
            local role=df.job_role_type[r.role]
            if role=='TargetContainer' then
                route.container_id=o.id
                route.destination=route.destination or coord(host_items.position(o))
            elseif role=='PushHaulVehicle' then cart=o.id
            elseif role=='QueuedContainer' then queued[#queued+1]=o
            elseif role=='Hauled' then hauled[#hauled+1]=o end
        end
    end
    if #queued>0 and not route.container_id and #hauled==1
            and (s.job=='StoreItemInBin' or s.job=='StoreItemInBarrel') then
        route.container_id=hauled[1].id
    end
    local previous={}
    if old and old.haul then
        route.incomplete=old.haul.incomplete
        for _,c in ipairs(old.haul.cargo) do previous[c.id]=c end
    end
    local seen={}
    for _,o in ipairs(#queued>0 and queued or hauled) do
        local c=locate(o)
        if not c then
            route.incomplete=true
        elseif not seen[c.id] then
            seen[c.id]=true
            local before=previous[c.id]
            c.carried=(c.holder_id~=nil and c.holder_id==s.worker_id)
                or (cart~=nil and c.container_id==cart)
            c.first_pos=before and before.first_pos or c.pos
            c.first_in_transit=before and before.first_in_transit or false
            if not before then c.first_in_transit=c.carried or c.holder_id~=nil end
            -- Observations only. A route can turn between samples, and a
            -- first sighting inside a carrier says nothing about the source.
            c.observed_distance=before and before.observed_distance or 0
            c.pickup_tick=before and before.pickup_tick
            if before and before.pos and c.pos then
                local a,b=before.pos,c.pos
                c.observed_distance=c.observed_distance+math.abs(a.x-b.x)+math.abs(a.y-b.y)+math.abs(a.z-b.z)
            end
            if before and not before.carried and c.carried and not c.pickup_tick then c.pickup_tick=s.tick end
            if before and same(old.haul.destination,route.destination)
                    and old.haul.container_id==route.container_id then
                c.seen_away=before.seen_away
            end
            if c.carried or (c.pos and not arrived(route,c)) then c.seen_away=true end
            route.in_transit=route.in_transit or c.carried
            route.cargo[#route.cargo+1]=c
        end
    end
    -- A disappearing reference can shrink a multi-item load to a single
    -- apparently successful item. Do not certify a partial delivery.
    for id in pairs(previous) do if not seen[id] then route.incomplete=true end end
    if not route.incomplete and #route.cargo==1 and not route.cargo[1].first_in_transit then
        route.source=route.cargo[1].first_pos
    end
    return route
end

-- A stockpile order can disappear without a JOB_COMPLETED notification.
-- Verify every observed cargo ID against the target at first disappearance.
local function delivery(s)
    local r=s.haul
    if not r or r.incomplete or #r.cargo==0 or (not r.destination and not r.container_id) then return end
    local ids={}
    for _,c in ipairs(r.cargo) do
        if not c.seen_away or not arrived(r,locate(host_items.find(c.id))) then return end
        ids[#ids+1]=c.id
    end
    return ids
end

local function unchanged(a,b)
    if a.worker_id~=b.worker_id or a.state~=b.state or a.timer~=b.timer
            or a.building_id~=b.building_id or a.item_lost~=b.item_lost
            or not same(a.worker_pos,b.worker_pos) or not same(a.pos,b.pos)
            or #a.item_ids~=#b.item_ids then return false end
    for i,id in ipairs(a.item_ids) do if id~=b.item_ids[i] then return false end end
    if b.haul then
        if not a.haul or a.haul.container_id~=b.haul.container_id
                or not same(a.haul.destination,b.haul.destination) or #a.haul.cargo~=#b.haul.cargo then
            return false
        end
        for i,c in ipairs(b.haul.cargo) do
            local p=a.haul.cargo[i]
            if c.id~=p.id or p.container_id~=c.container_id or not same(c.pos,p.pos) then return false end
        end
    end
    return true
end

local function executing(j,u,kind)
    if kind=='Sleep' and u.counters and u.counters.unconscious>0 then return true end
    local moving,acting=false,false
    for _,a in ipairs(u.actions or {}) do
        local t=df.unit_action_type
        if a.type==t.Move then moving=true end
        if a.type==t.Job or a.type==t.JobRecover then acting=true end
    end
    local life=kind=='Eat' or kind=='DrinkItem' or kind=='Drink' or kind=='Rest'
    return not moving and (acting or j.flags.working or (life and j.completion_timer>0))
end

local function snapshot(j,old,now)
    local u,h=host_jobs.worker(j),host_jobs.holder(j)
    local kind=df.job_type[j.job_type]
    local attrs=df.job_type.attrs[j.job_type]
    local hauling=attrs and attrs.type==df.job_type_class.Hauling or false
    if old and (old.job~=kind or old.tick>now) then old=nil end
    local s={id=j.id,job=kind,hauling=hauling,tick=now,first_tick=old and old.first_tick or now,
        worker_id=u and u.id,worker_pos=u and pos(u.pos),building_id=h and h.id,
        pos=pos(j.pos),reaction=j.reaction_name~='' and j.reaction_name or nil,
        repeating=not not j.flags['repeat'],suspended=not not j.flags.suspend,do_now=j.flags.do_now,
        item_lost=not not j.flags.item_lost,timer=j.completion_timer,item_ids={},inputs={}}
    if h and kind=='CustomReaction' and s.reaction then
        s.order_key=h.id..'/'..s.reaction
    elseif h and attrs and attrs.type==df.job_type_class.Manufacture then
        s.order_key=table.concat({h.id,kind,j.item_type or -1,j.item_subtype or -1,
            j.mat_type or -1,j.mat_index or -1},'/')
    end
    for _,ref in ipairs(j.items) do
        if ref.item then
            local id=ref.item.id
            local role=df.job_role_type[ref.role]
            s.item_ids[#s.item_ids+1]=id
            if role=='Hauled' or role=='QueuedContainer' or role=='Reagent' then
                s.inputs[#s.inputs+1]=id
            end
        end
    end
    if hauling then s.haul=route_for(s,j.items,old) end
    local assigned=u and host_units.assigned(u,j)
    if s.suspended then s.state='suspended'
    elseif not u then s.state='waiting'
    elseif assigned and hauling and s.haul.in_transit then s.state='hauling'
    elseif assigned and executing(j,u,kind) then s.state='working'
    else s.state='assigned' end
    -- Job action slots can disappear between two work ticks. One start per
    -- assignment, even when the sampled state briefly falls back to assigned.
    local continuing=old and not old.suspended and not s.suspended and s.worker_id
        and old.worker_id==s.worker_id
    s.started=s.state=='working' or s.state=='hauling' or (continuing and old.started) or false
    s.picked_up=s.state=='hauling' or (continuing and old.picked_up) or false
    s.unchanged_ticks=0
    local resting=s.state=='working' and (kind=='Sleep' or kind=='Rest')
    if old and not s.suspended and not resting and unchanged(old,s) then
        s.unchanged_ticks=old.unchanged_ticks+now-old.tick
    end
    return s
end

-- A live reference describes only the present assignment. Do not copy
-- progress from a potentially different job with the same numeric ID.
function describe(job)
    return snapshot(job,nil,tick())
end

local function index(now,prior,issued)
    local view={tick=now,rows={},by_id={}}
    for j in host_jobs.each() do
        local s=snapshot(j,prior[j.id] or issued[j.id],now)
        view.rows[#view.rows+1]=s
        view.by_id[s.id]=s
    end
    table.sort(view.rows,function(a,b) return a.id<b.id end)
    return view
end

-- Group by resource, not pairs of jobs. Sharing a stack or repeating an
-- order can be intentional, so these are candidates for review only.
local function issues(rows,after)
    local groups,result={},{}
    local function add(kind,resource,id)
        local key=kind..'/'..resource
        local g=groups[key]
        if not g then
            g={kind=kind,resource=resource,job_ids={}}
            groups[key]=g
        end
        if g.job_ids[#g.job_ids]~=id then g.job_ids[#g.job_ids+1]=id end
    end
    for _,s in ipairs(rows) do
        if not s.suspended then
            if s.unchanged_ticks>=after then
                result[#result+1]={kind='stalled',job_ids={s.id},ticks=s.unchanged_ticks}
            end
            if s.worker_id then add('shared_worker',s.worker_id,s.id) end
            for _,id in ipairs(s.inputs) do add('shared_item',id,s.id) end
            if s.order_key and not s.repeating then add('duplicate_order',s.order_key,s.id) end
        end
    end
    for _,g in pairs(groups) do
        if #g.job_ids>1 then result[#result+1]=g end
    end
    table.sort(result,function(a,b)
        if a.job_ids[1]~=b.job_ids[1] then return a.job_ids[1]<b.job_ids[1] end
        if a.kind~=b.kind then return a.kind<b.kind end
        return tostring(a.resource)<tostring(b.resource)
    end)
    return result
end

local function running(s)
    return s and (s.state=='working' or s.state=='hauling')
end

local function enqueue(out,batches,name,a,b,extra,stamp)
    local batch=batches[name]
    if #batch==0 then return end
    local s=b or a
    local e={event=name,tick=tick(),id=s.id,job=s.job,worker_id=s.worker_id,
        building_id=s.building_id,previous=a,current=b}
    if extra then for k,v in pairs(extra) do e[k]=v end end
    if name=='job.stalled' or stamp then
        local eligible={}
        for _,entry in ipairs(batch) do
            if name=='job.stalled' then
                local n=entry.selection or stall_ticks
                if b.unchanged_ticks>=n and (not a or a.unchanged_ticks<n) then
                    eligible[#eligible+1]=entry
                end
            elseif entry.job_since<stamp then eligible[#eligible+1]=entry end
        end
        if #eligible==0 then return end
        batch=eligible
    end
    out[#out+1]={name,e,batch}
end

local function transitions(out,batches,a,b,stamp,new_cycle)
    if not a then enqueue(out,batches,'job.created',nil,b,nil,stamp) end
    if b.suspended then
        if not a or not a.suspended then enqueue(out,batches,'job.suspended',a,b,nil,stamp) end
        return
    end
    if a and a.suspended then enqueue(out,batches,'job.resumed',a,b) end
    if b.state=='waiting' and (not a or a.state~='waiting') then
        enqueue(out,batches,'job.waiting',a,b,nil,stamp)
    end
    local changed=not a or a.worker_id~=b.worker_id
    if b.worker_id and changed then enqueue(out,batches,'job.assigned',a,b,nil,stamp) end
    if running(b) and (changed or new_cycle or not a.started) then
        enqueue(out,batches,'job.started',a,b,nil,stamp)
    end
    if b.state=='hauling' and (changed or new_cycle or not a.picked_up) then
        enqueue(out,batches,'haul.started',a,b,nil,stamp)
    end
    if b.unchanged_ticks>=period then enqueue(out,batches,'job.stalled',a,b) end
end

local function ended(out,batches,s,receipt,delivered,stamp,recent)
    local data={outcome='unknown',reason='disappeared',inferred=false}
    if receipt then
        data.outcome,data.reason,data.finished_tick='completed','native',receipt.tick
    elseif delivered then
        data.outcome,data.reason='completed','destination'
    elseif s.item_lost or (s.suspended and not s.worker_id and s.building_id
            and host_buildings.find(s.building_id)) then
        -- DFHack has no universal cancellation callback. Keep the inference
        -- visible and do not guess from a positive timer or a missing ID alone.
        data.outcome,data.inferred='cancelled',true
        data.reason=s.item_lost and 'item_lost' or 'removed_suspended'
    end
    if delivered then
        data.delivered_ids=delivered
        enqueue(out,batches,'haul.delivered',s,nil,data,stamp)
    end
    if data.outcome=='completed' then enqueue(out,batches,'job.finished',s,nil,data,stamp)
    elseif data.inferred then enqueue(out,batches,'job.cancelled',s,nil,data,stamp) end
    enqueue(out,batches,'job.ended',s,nil,data,stamp)
    data.tick,data.previous=tick(),s
    table.insert(recent,1,data)
    if #recent>history_limit then table.remove(recent) end
end

function new(ready,batch_for,dispatch,invoke,tag)
    local monitor={}
    local recent={}
    local ticket,disconnect,view,prior,issued,receipts,missing,seq,scans
    local function reset()
        view,prior,issued,receipts,missing=nil,{},{},{},{}
    end
    local function read()
        local now=tick()
        if view and view.tick==now then return view end
        if view and view.tick>now then reset() end
        view=index(now,prior,issued)
        return view
    end
    function monitor:invalidate() view=nil end
    local function stop()
        local old=ticket
        ticket=nil
        if old then host_time.cancel(old.id) end
        if disconnect then disconnect();disconnect=nil end
        reset()
        scans,seq=0,0
    end
    function monitor:shutdown()
        stop()
        recent={}
    end
    monitor:shutdown()

    -- Eventful's completed job is a historical copy. Keep only scalar
    -- evidence and never follow its now potentially stale item references.
    function monitor:completed(j)
        if not disconnect or not j.id then return end
        seq=seq+1
        local list=receipts[j.id] or {}
        list[#list+1]={tick=tick(),stamp=seq,kind=df.job_type[j.job_type]}
        receipts[j.id]=list
        view=nil
    end

    local function initiated(j)
        if not ready() or not disconnect or prior[j.id] or issued[j.id] then return end
        seq=seq+1
        local ok,s=pcall(snapshot,j,nil,tick())
        if ok then
            s.stamp=seq
            issued[j.id]=s
        else dfhack.printerr('[AnvilWeave] job.created: '..tostring(s)) end
        view=nil
    end

    local function poll()
        local now=tick()
        local current=read().by_id
        local batches,out,ids,seen={},{},{},{}
        for event in pairs(events) do batches[event]=batch_for(event) end
        local function include(rows)
            for id in pairs(rows) do
                if not seen[id] then seen[id]=true;ids[#ids+1]=id end
            end
        end
        include(current);include(prior);include(issued);include(receipts);include(missing)
        table.sort(ids)
        local pending={}
        for _,id in ipairs(ids) do
            local last,first,b,absent=prior[id],issued[id],current[id],missing[id]
            local a=last or (absent and absent.row)
            if not a and first then
                local stamp=first.stamp
                first.stamp=nil
                transitions(out,batches,nil,first,stamp)
                a=first
            end
            local notices=receipts[id]
            if notices then
                for _,notice in ipairs(notices) do
                    local s=a or b
                    if s and s.job==notice.kind then
                        local delivered
                        if absent then delivered=absent.delivered
                        elseif not b then delivered=delivery(s) end
                        ended(out,batches,s,notice,delivered,notice.stamp,recent)
                    end
                end
                -- A repeat order keeps its ID. Each native completion ends
                -- one cycle and resets the no-progress clock for the next.
                if b then
                    b.unchanged_ticks=0
                    b.started,b.picked_up=running(b),b.state=='hauling'
                end
            end
            if b then
                transitions(out,batches,a,b,nil,notices~=nil)
            elseif not notices and a then
                if absent then
                    ended(out,batches,a,nil,absent.delivered,absent.stamp,recent)
                else
                    -- Allow one sampling period for a completion notification
                    -- arriving after the list update in the same game tick.
                    seq=seq+1
                    pending[id]={row=a,delivered=delivery(a),stamp=seq}
                end
            end
        end
        prior,issued,receipts,missing=current,{},{},pending
        scans=scans+1
        for _,args in ipairs(out) do dispatch(table.unpack(args)) end
    end

    local task={owner={id='anvilweave'},label='jobs.sample',fn=poll,retry=true}
    local function arm()
        local token={}
        token.id=assert(host_time.after(period,'ticks',function()
            if token~=ticket then return end
            ticket=nil
            if not ready() then return monitor:shutdown() end
            if not invoke(task) then
                reset()
                local ok,initial=pcall(read)
                if ok then prior=initial.by_id else monitor:shutdown() end
            end
            if disconnect and not ticket then arm() end
        end),'AnvilWeave: unable to observe jobs')
        ticket=token
    end

    function monitor:sync(listeners)
        local wanted=false
        for name in pairs(events) do
            if next(listeners[name]) then wanted=true;break end
        end
        if not ready() then return self:shutdown() end
        if not wanted then return stop() end
        if disconnect then return end
        view=nil
        prior=read().by_id
        disconnect=host_events.subscribe('job.initiated',tag,initiated)
        arm()
    end

    function monitor:sequence() return seq end

    function monitor:one(id)
        assert(integer(id,0,2147483647),'invalid job ID')
        return copy(read().by_id[id])
    end
    function monitor:list(spec,hauling)
        local matches,limit=prepare(spec,'list')
        local rows={}
        for _,s in ipairs(read().rows) do
            if (not hauling or s.hauling) and matches(s) then
                rows[#rows+1]=copy(s)
                if #rows==limit then break end
            end
        end
        return rows
    end
    function monitor:issues(after)
        assert(after==nil or integer(after,period,2147483647),'invalid stall interval')
        return issues(read().rows,after or stall_ticks)
    end
    function monitor:history(spec)
        local matches,limit,_,outcome=prepare(spec,'history')
        local result={}
        for _,row in ipairs(recent) do
            if (not outcome or outcome==row.outcome) and matches(row.previous) then
                result[#result+1]=copy(row)
                if #result==limit then break end
            end
        end
        return result
    end
    function monitor:status()
        local current=read()
        local s={tick=current.tick,interval=period,observing=disconnect~=nil,scans=scans,
            jobs=copy(current.rows),counts={},hauls=0,issues=self:issues(),recent=copy(recent)}
        for _,row in ipairs(current.rows) do
            s.counts[row.state]=(s.counts[row.state] or 0)+1
            if row.hauling then s.hauls=s.hauls+1 end
        end
        return s
    end
    return monitor
end

local function location(p)
    return p and ('(%d,%d,%d)'):format(p.x,p.y,p.z) or '?'
end

function content(s,id)
    local heading=('%d jobs   %d haul orders   %d issues'):format(#s.jobs,s.hauls,#s.issues)
    local lines={heading,('Observer  %s     Samples  %d'):format(s.observing and 'on' or 'off',s.scans)}
    for _,state in ipairs{'waiting','assigned','working','hauling','suspended'} do
        lines[#lines+1]=state..'  '..(s.counts[state] or 0)
    end
    lines[#lines+1]='Potential conflicts require review. No jobs are edited.'
    local rows={}
    if not id then
        rows[1]={id='summary',title='Jobs and hauling',sub=#s.issues..' to review',detail=table.concat(lines,'\n')}
        for i,issue in ipairs(s.issues) do
            local ids=table.concat(issue.job_ids,', ')
            rows[#rows+1]={id='issue/'..i,title=issue.kind,sub='Jobs  '..ids,
                detail=issue.kind..'   '..tostring(issue.resource or issue.ticks..' ticks')..'\nJobs  '..ids}
        end
    end
    for i,e in ipairs(s.recent) do
        local r=e.previous
        if not id or id==r.id then
            local title=('#%d  %s'):format(r.id,r.job)
            local detail={title..'   tick '..e.tick,
                (e.inferred and 'Possible ' or '')..e.outcome..'   '..e.reason,
                ('Worker  %s   Building  %s'):format(r.worker_id or '-',r.building_id or '-'),
                'Items  '..table.concat(r.item_ids,', ')}
            if e.delivered_ids then detail[#detail+1]='Delivered  '..table.concat(e.delivered_ids,', ') end
            rows[#rows+1]={id='ended/'..e.tick..'/'..r.id..'/'..i,title=title,
                sub='Ended   '..(e.inferred and 'possible ' or '')..e.outcome,detail=table.concat(detail,'\n')}
        end
    end
    for _,r in ipairs(s.jobs) do
        if not id or r.id==id then
            local title=('#%d  %s'):format(r.id,r.job)
            local detail={title..'   '..r.state,
                ('Worker  %s   Building  %s'):format(r.worker_id or '-',r.building_id or '-'),
                'Job position  '..location(r.pos),'Worker position  '..location(r.worker_pos),
                'Items  '..table.concat(r.item_ids,', ')}
            if r.reaction then detail[#detail+1]='Reaction  '..r.reaction end
            if r.haul then
                local h=r.haul
                detail[#detail+1]='Destination  '..location(h.destination)..(h.container_id and '  container #'..h.container_id or '')
                for _,c in ipairs(h.cargo) do
                    detail[#detail+1]=('Item #%d  first %s  now %s'):format(c.id,location(c.first_pos),location(c.pos))
                end
            end
            if s.observing and not r.suspended then
                detail[#detail+1]='Unchanged for '..r.unchanged_ticks..' observed ticks'
            end
            rows[#rows+1]={id='job/'..r.id,title=title,sub=r.state..(r.worker_id and '   #'..r.worker_id or ''),
                detail=table.concat(detail,'\n')}
        end
    end
    return rows,heading
end
