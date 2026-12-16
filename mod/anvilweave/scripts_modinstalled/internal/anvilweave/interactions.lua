-- Cooperative, fortress-local interactions. Participants are reserved as one
-- group. No jobs, poses, paths or native unit references are kept here.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local stats=reqscript('internal/anvilweave/stats')
local copy=reqscript('internal/anvilweave/bus').copy_message
local limit,history_limit,interval=16,128,6
local options={duration=true,cooldown=true,radius=true}

local function integer(n,low,high)
    assert(type(n)=='number' and math.tointeger(n) and n>=low and n<=high,
        ('expected an integer from %d to %d'):format(low,high))
    return math.tointeger(n)
end

local function roster(input)
    assert(type(input)=='table' and not getmetatable(input),'expected participants or a trigger event')
    if input.event=='unit.trigger' then
        assert(input.unit_id and input.partner_id and input.histfig_id and input.partner_histfig_id,
            'expected a paired trigger')
        input={{id=input.unit_id,histfig_id=input.histfig_id},
               {id=input.partner_id,histfig_id=input.partner_histfig_id}}
    end
    local n=0
    for i in pairs(input) do integer(i,1,limit);n=n+1 end
    assert(n>=2,'expected 2 to 16 participants')
    local ids,figures,used={},{},{}
    for i=1,n do
        local actor=assert(input[i],'expected a dense participant list')
        local id=stats.unit_id(actor)
        assert(not used[id],'duplicate participant')
        ids[i],used[id]=id,true
        if type(actor)=='table' and actor.histfig_id~=nil then
            figures[i]=integer(actor.histfig_id,-1,2147483647)
        end
    end
    return ids,figures
end

-- Same-floor Chebyshev diameter, not a chain of adjacent pairs.
local function validate(r)
    local left,right,top,bottom,floor
    for i,id in ipairs(r.participant_ids) do
        local u=host_api.find_unit(id)
        if not u or not host_api.is_active(u) or not host_api.is_citizen(u) then
            return 'unavailable',id
        end
        local hf=host_units.figure_id(u)
        if not hf or hf<0 then return 'unavailable',id end
        if r.histfig_ids[i] and r.histfig_ids[i]~=hf then return 'replaced',id end
        r.histfig_ids[i]=hf
        if u.counters and (u.counters.unconscious or 0)>0 then return 'unconscious',id end
        local x,y,z=u.pos.x,u.pos.y,u.pos.z
        if x<0 or y<0 or z<0 then return 'unavailable',id end
        left,right=math.min(left or x,x),math.max(right or x,x)
        top,bottom=math.min(top or y,y),math.max(bottom or y,y)
        floor=floor or z
        if floor~=z or right-left>r.radius or bottom-top>r.radius then return 'out_of_range',id end
    end
end

function new(ready,name,dispatch,invoke)
    local api={}
    local active,by_unit,rest,recent,notifications={},{},{},{},{}
    local totals={}
    local last,ticket,notifying
    local serial=0
    local function stop()
        local old=ticket
        ticket=nil
        if old then host_time.cancel(old.id) end
    end

    function api:shutdown()
        stop()
        active,by_unit,rest,recent,notifications={},{},{},{},{}
        totals={}
        last,notifying=nil,false
    end

    local function log(r)
        local counts=totals[r.owner] or {started=0,completed=0,interrupted=0,rejected=0}
        totals[r.owner]=counts
        local key=r.event=='interaction.start' and 'started'
            or r.event=='interaction.rejected' and 'rejected'
            or r.reason=='completed' and 'completed' or 'interrupted'
        counts[key]=counts[key]+1
        if #recent==history_limit then table.remove(recent,1) end
        recent[#recent+1]=r
    end
    local function notify(r,event)
        local e=copy(r)
        e.event=event
        log(e)
        notifications[#notifications+1]=e
    end
    -- A start listener may cancel or clear. Deliver the corresponding end
    -- after every remaining start listener has seen its independent snapshot.
    local function drain()
        if notifying then return end
        notifying=true
        local queue=notifications
        local i=1
        while queue[i] do
            local e=queue[i]
            dispatch(e.event,e)
            -- A suspended callback may resume after another map has
            -- started its own drain. Never consume or unlock that queue.
            if queue~=notifications then return end
            i=i+1
        end
        notifications,notifying={},false
    end

    local function close(r,tick,reason,unit)
        active[r.id]=nil
        r.reason,r.tick,r.reason_unit=reason,tick,unit
        for i,id in ipairs(r.participant_ids) do
            by_unit[id]=nil
            if reason=='completed' and r.cooldown>0 then
                local map=rest[r.owner] or {}
                rest[r.owner]=map
                map[id]={hf=r.histfig_ids[i],until_tick=tick+r.cooldown}
            end
        end
        notify(r,'interaction.end')
    end

    local function now()
        local tick=host_time.tick()
        if last and tick<last then
            stop()
            rest={}
            local old=active
            last=tick
            for _,r in pairs(old) do close(r,tick,'rewind') end
            drain()
            assert(old==active,'AnvilWeave: inactive fortress session')
        end
        last=tick
        return tick
    end

    local function sweep(tick)
        local finished={}
        for _,r in pairs(active) do
            local why,unit=validate(r)
            if not why and tick>=r.expires then why='completed' end
            if why then finished[#finished+1]={r=r,why=why,unit=unit} end
        end
        table.sort(finished,function(a,b)return a.r.id<b.r.id end)
        for _,item in ipairs(finished) do close(item.r,tick,item.why,item.unit) end
        if not next(active) then stop() end
        drain()
    end

    local function inspect() sweep(now()) end
    local poll={owner={id='anvilweave'},label='interaction.check',fn=inspect,retry=true}
    local function arm(tick)
        if not next(active) then stop();return true end
        local due=tick+interval
        for _,r in pairs(active) do due=math.min(due,r.expires) end
        if ticket and ticket.due<=due then return true end
        local token={due=due}
        local ok,id=pcall(host_time.after,math.max(1,due-tick),'ticks',function()
            if ticket~=token then return end
            ticket=nil
            if not ready() then api:shutdown();return end
            local session=active
            local success=invoke(poll)
            if session~=active then return end
            if not success or not arm(host_time.tick()) then
                for _,r in pairs(active) do close(r,host_time.tick(),
                    success and 'timer_error' or 'check_error') end
                drain()
            end
        end)
        if not ok or not id then return false end
        stop()
        token.id,ticket=id,token
        return true
    end

    function api:interact(client,kind,input,opts)
        if notifying then return nil,'notifying' end
        name(kind)
        assert(#kind<=64,'expected a kind up to 64 characters')
        if opts==nil then opts={} end
        assert(type(opts)=='table' and not getmetatable(opts),'expected plain interaction options')
        for k in pairs(opts) do assert(options[k],'unknown interaction option '..tostring(k)) end
        local ids,hfs=roster(input)
        local duration=opts.duration==nil and 60 or integer(opts.duration,1,403200)
        local radius=opts.radius==nil and 4 or integer(opts.radius,0,32767)
        local cooldown=opts.cooldown==nil and 0 or integer(opts.cooldown,0,403200)
        local tick=now()
        local r={owner=client.id,kind=kind,participant_ids=ids,histfig_ids=hfs,unit_id=ids[1],
            partner_id=ids[2],radius=radius,duration=duration,cooldown=cooldown,tick=tick,
            started=tick,expires=tick+duration}
        local function refuse(why,id,other)
            -- Do not retain a partial roster or an unfinished identity vector.
            log({event='interaction.rejected',owner=r.owner,kind=kind,tick=tick,
                reason=why,reason_unit=id,blocked_by=other and other.owner,blocking_id=other and other.id})
            return nil,why,id,other and other.owner
        end
        local why,bad=validate(r)
        if why then return refuse(why,bad) end
        local map=rest[r.owner]
        for i,id in ipairs(ids) do
            local other=by_unit[id]
            if other then return refuse('busy',id,other) end
            local wait=map and map[id]
            if wait and wait.hf==hfs[i] and tick<wait.until_tick then return refuse('cooldown',id) end
        end
        serial=serial+1
        r.id=serial
        active[r.id]=r
        if not arm(tick) then
            active[r.id]=nil
            return refuse('timer_error')
        end
        for _,id in ipairs(ids) do
            by_unit[id]=r
            if map then map[id]=nil end
        end
        notify(r,'interaction.start')
        drain()
        return r.id
    end

    local function finish(client,id,reason)
        local tick=now()
        local r=active[integer(id,1,math.maxinteger)]
        if not r then return false,'inactive' end
        if r.owner~=client.id then return false,'not_owner' end
        close(r,tick,reason)
        if not next(active) then stop() end
        drain()
        return true
    end
    function api:finishInteraction(client,id) return finish(client,id,'completed') end
    function api:cancelInteraction(client,id) return finish(client,id,'cancelled') end
    function api:interactionFor(_,target)
        now()
        local r=by_unit[stats.unit_id(target)]
        if r then return copy(r) end
    end
    function api:isInteracting(_,target)
        local id=stats.unit_id(target)
        if not next(active) then return false end
        now()
        local r=by_unit[id]
        if r then return true,r.owner,r.id end
        return false
    end

    function api:snapshot(owner)
        if owner~=nil then name(owner) end
        local result={tick=now(),active={},recent={},counts={started=0,completed=0,interrupted=0,rejected=0}}
        for id,counts in pairs(totals) do
            if not owner or id==owner then
                for key,n in pairs(counts) do result.counts[key]=result.counts[key]+n end
            end
        end
        for _,r in pairs(active) do
            if not owner or owner==r.owner then result.active[#result.active+1]=copy(r) end
        end
        table.sort(result.active,function(a,b)return a.id<b.id end)
        for i=#recent,1,-1 do
            local e=recent[i]
            if not owner or e.owner==owner then result.recent[#result.recent+1]=copy(e) end
        end
        return result
    end
    function api:clear(client)
        rest[client.id]=nil
        if not next(active) then return end
        local tick=now()
        for _,r in pairs(active) do
            if r.owner==client.id then close(r,tick,'cleared') end
        end
        if not next(active) then stop() end
        drain()
    end
    return api
end
