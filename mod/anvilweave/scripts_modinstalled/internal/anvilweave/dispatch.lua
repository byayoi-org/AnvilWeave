-- Fortress-local delivery. Only plain data enters the queue. No native handles
-- or callbacks from publishers are retained. Times for posted events are ticks.
--@ module=true
local host_time=reqscript('internal/anvilweave/host-time')
local copy=reqscript('internal/anvilweave/bus').copy_message
local LIMIT,OWNER_LIMIT,BATCH,MS=256,64,8,2
local function number(v,lo,hi)
    assert(type(v)=='number' and math.tointeger(v) and v>=lo and v<=hi,'invalid event option')
    return math.tointeger(v)
end
local function priority(v) return v==nil and 1 or number(v,0,3) end
local function check(t,keys)
    assert(type(t)=='table' and not getmetatable(t),'expected plain event options')
    for k in pairs(t) do
        if not keys[k] then error('unknown event option '..tostring(k)) end
    end
end
-- Same decision for an automatic queue and for an eligible subset supplied
-- by a paced consumer. Never hand back an expired index. Ties preserve order.
local function choose(rows,turn,window,tick)
    local best,best_age,best_priority,oldest,oldest_age,last
    for i,r in ipairs(rows) do
        -- Posted events wait a tick. Explicit pick() candidates may have age 0.
        local age=tick and tick-r.born or r.age
        if (not tick or age>0) and age<=r.ttl then
            if not oldest or age>oldest_age then oldest,oldest_age=i,age end
            local urgent=r.ttl-age<window
            local p=r.priority or 1
            if not best or urgent and not last or urgent==last and
                (p>best_priority or p==best_priority and age>best_age) then
                best,best_age,best_priority,last=i,age,p,urgent
            end
        end
    end
    if not best then return end
    if turn%4==0 then return oldest,'oldest' end
    return best,last and 'deadline' or 'priority'
end
local rank_keys={age=true,ttl=true,priority=true}
function pick(rows,turn,window)
    assert(type(rows)=='table' and not getmetatable(rows) and #rows<=LIMIT,'expected at most 256 candidates')
    -- Validate the entire dense array. Selection is synchronous, read-only and
    -- retains no candidate, so a second set of per-row tables is unnecessary.
    local count=0
    for i,r in ipairs(rows) do
        check(r,rank_keys)
        number(r.age,0,2147483647)
        number(r.ttl,1,2147483647)
        priority(r.priority)
        count=i
    end
    for i in pairs(rows) do number(i,1,count) end
    return choose(rows,number(turn,1,math.maxinteger),number(window,0,2147483647))
end

local outcomes={queued=true,merged=true,duplicate=true,delivered=true,expired=true,
    cancelled=true,rejected=true,failed=true,unhandled=true,partial=true,dropped=true}
local lost={expired=true,cancelled=true,rejected=true,failed=true,unhandled=true,partial=true,dropped=true}
local options={key=true,ttl=true,priority=true,mode=true}
local fields={key=true,age_ms=true,reason=true,blocked=true,priority=true,pending=true}
local function now() return host_time.tick() end
local function ms() return os.clock()*1000 end
local function flat(t)
    local x={}
    for k,v in pairs(t) do x[k]=v end
    return x
end
function new(ready,bus,name,journal)
    local api={}
    local session,timer,running
    local function reset()
        session={queue={},topics={},recent={},turn=0,tick=nil,seq=0}
        running=false
    end
    reset()
    local function token(s)
        assert(#name(s)<=120,'event label exceeds 120 bytes')
        return s
    end
    -- Separate bounded topic aggregates and recent transitions. A busy topic
    -- cannot erase another topic's last drop by logging many cooldowns.
    local function record(owner,topic,outcome,data,unit)
        if journal and journal.tracing then journal:event(owner,'queue/'..topic,outcome,lost[outcome],data.reason) end
        local t=session
        t.seq=t.seq+1
        local r={owner=owner,topic=topic,outcome=outcome,tick=now(),unit=unit,seq=t.seq,
            key=data.key,reason=data.reason,blocked=data.blocked,age=data.age_ms or data.age or 0,
            priority=data.priority,pending=data.pending}
        local topics=t.topics
        local summary
        for i,v in ipairs(topics) do
            if v.owner==owner and v.topic==topic and v.unit==unit then
                summary=table.remove(topics,i);break
            end
        end
        summary=summary or {owner=owner,topic=topic,unit=unit,counts={}}
        local counts=summary.counts
        counts[outcome]=(counts[outcome] or 0)+1
        summary.last=r
        if lost[outcome] then summary.last_drop=r end
        topics[#topics+1]=summary
        if #topics>256 then table.remove(topics,1) end
        -- Keep writes constant-time even when many owners report each tick.
        t.recent[(t.seq-1)%128+1]=r
    end
    function api:recordEvent(client,topic,outcome,data)
        token(topic)
        assert(outcomes[outcome],'invalid event outcome')
        check(data,fields)
        for _,field in ipairs{'key','reason','blocked'} do
            if data[field]~=nil then token(data[field]) end
        end
        number(data.age_ms,0,2147483647)
        if data.pending~=nil then number(data.pending,0,2147483647) end
        if data.priority~=nil then priority(data.priority) end
        record(client.id,topic,outcome,data,'ms')
    end
    local function trace(e,outcome,reason)
        record(e.client.id,e.topic,outcome,{key=e.key,priority=e.priority,
            age=math.max(0,now()-e.born),reason=reason},'ticks')
    end
    local function stop()
        if timer then
            local old=timer;timer=nil
            host_time.cancel(old)
        end
    end
    function api:shutdown() stop();reset() end
    local function sweep(tick)
        local t=session
        -- Merging never changes a deadline and new messages have positive TTL.
        if t.tick==tick then return end
        local rewind=t.tick and t.tick>tick
        t.tick=tick
        for i=#t.queue,1,-1 do
            local e=t.queue[i]
            if rewind or tick-e.born>e.ttl then
                table.remove(t.queue,i)
                trace(e,rewind and 'cancelled' or 'expired',rewind and 'clock_rewind' or 'deadline')
            end
        end
        if rewind then t.turn=0 end
        if #t.queue==0 then stop() end
    end
    local function deliver(t,tick)
        local start=ms()
        for _=1,BATCH do
            -- Rescan after callbacks can cancel or merge a pending message.
            -- Read the queue directly instead of allocating one row per candidate.
            local selected,why=choose(t.queue,t.turn+1,1,tick)
            if not selected then return end
            local e=table.remove(t.queue,selected)
            t.turn=t.turn+1
            local sent,failed=bus:emit(e.client,e.topic,e.payload)
            if session~=t then return end
            if failed>0 then trace(e,sent>0 and 'partial' or 'failed','listener_error')
            elseif sent==0 then trace(e,'unhandled','no_listener')
            else trace(e,'delivered',why) end
            if ms()-start>=MS or not ready() then return end
        end
    end
    local function arm()
        if running or timer or #session.queue==0 then return end
        local t,id=session
        id=host_time.after(1,'ticks',function()
            if t~=session or timer~=id then return end
            timer=nil
            if not ready() then api:shutdown();return end
            running=true
            local tick=now()
            sweep(tick)
            deliver(t,tick)
            if t~=session then return end
            running=false
            if not ready() then api:shutdown();return end
            local ok,err=pcall(arm)
            if not ok then
                for _,e in ipairs(t.queue) do trace(e,'failed','timer_error') end
                t.queue={}
                dfhack.printerr('[AnvilWeave] event timer failed: '..tostring(err))
            end
        end)
        timer=assert(id,'unable to schedule events')
    end
    function api:post(client,topic,payload,opts)
        token(topic)
        if opts==nil then opts={} end
        check(opts,options)
        local key=opts.key
        if key~=nil then token(key) end
        local mode=opts.mode
        if mode==nil then mode='latest' else assert(key,'merge mode requires a key') end
        assert(mode=='latest' or mode=='first' or mode=='sum','invalid merge mode')
        local ttl=opts.ttl==nil and 1200 or number(opts.ttl,1,2147483647)
        local p=priority(opts.priority)
        local message=copy(payload)
        if mode=='sum' then assert(type(message)=='number','sum requires a number') end
        local tick=now()
        sweep(tick)
        local q,count=session.queue,0
        for _,e in ipairs(q) do
            if e.client==client then
                count=count+1
                if key and e.topic==topic and e.key==key then
                    assert(e.mode==mode,'cannot change pending merge mode')
                    if mode=='first' then trace(e,'duplicate','first');return 'duplicate' end
                    if mode=='sum' then
                        local value=e.payload+message
                        assert(not (message>0 and value<e.payload or message<0 and value>e.payload),'sum overflow')
                        message=copy(value)
                    end
                    e.payload,e.priority=message,math.max(e.priority,p)
                    trace(e,'merged',mode)
                    return 'merged'
                end
            end
        end
        local e={client=client,topic=topic,key=key,payload=message,mode=mode,
            priority=p,ttl=ttl,born=tick}
        if #q>=LIMIT or count>=OWNER_LIMIT then
            local reason=count>=OWNER_LIMIT and 'owner_full' or 'queue_full'
            trace(e,'rejected',reason);return nil,reason
        end
        q[#q+1]=e
        local ok,err=pcall(arm)
        if not ok then table.remove(q);trace(e,'failed','timer_error');error(err,0) end
        trace(e,'queued')
        return 'queued'
    end
    local function remove(client,topic,key)
        local q,found=session.queue,false
        for i=#q,1,-1 do
            local e=q[i]
            if e.client==client and (not topic or e.topic==topic and e.key==key) then
                table.remove(q,i);trace(e,'cancelled',topic and 'cancel' or 'clear')
                found=true
            end
        end
        if #q==0 then stop() end
        return found
    end
    function api:cancelPost(client,topic,key) return remove(client,token(topic),token(key)) end
    function api:clear(client) remove(client) end
    function api:snapshot(owner)
        if owner then name(owner) end
        local out={topics={},recent={},pending={},turn=session.turn,limit=LIMIT,batch=BATCH,budget_ms=MS}
        for _,e in ipairs(session.queue) do
            if not owner or owner==e.client.id then
                table.insert(out.pending,{owner=e.client.id,topic=e.topic,key=e.key,age=math.max(0,now()-e.born),
                    priority=e.priority,ttl=e.ttl,unit='ticks'})
            end
        end
        for _,v in ipairs(session.topics) do
            if not owner or owner==v.owner then
                table.insert(out.topics,{owner=v.owner,topic=v.topic,unit=v.unit,counts=flat(v.counts),
                    last=flat(v.last),last_drop=v.last_drop and flat(v.last_drop)})
            end
        end
        for seq=math.max(1,session.seq-127),session.seq do
            local v=session.recent[(seq-1)%128+1]
            if not owner or owner==v.owner then table.insert(out.recent,flat(v)) end
        end
        return out
    end
    return api
end
