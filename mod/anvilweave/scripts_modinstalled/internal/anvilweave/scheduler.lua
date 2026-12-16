-- One frame timer per fortress. Jobs rotate after a single cooperative step.
--@ module=true
local host_time=reqscript('internal/anvilweave/host-time')
local max_jobs, max_steps, budget_ms = 256, 8, 2

function new(ready,invoke)
    local s = {}
    local pending,queue,stats,timer,running
    local function reset()
        pending,queue,running = {},{},false
        stats = {pending=0,frames=0,steps=0,completed=0,cancelled=0,failed=0,
            max_jobs=max_jobs,max_steps=max_steps,budget_ms=budget_ms}
    end
    reset()

    local function stop()
        if not timer then return end
        local old = timer
        timer = nil
        host_time.cancel(old)
    end

    local function finish(job,reason)
        pending[job.id] = nil
        stats.pending = stats.pending-1
        stats[reason] = stats[reason]+1
        if job.detach then job.detach() end
    end

    function s:cancel(client,key)
        local job = pending[client.id..'/'..key]
        if not job or job.owner~=client then return false end
        for i,entry in ipairs(queue) do
            if entry==job then table.remove(queue,i); break end
        end
        finish(job,'cancelled')
        if stats.pending==0 then stop() end
        return true
    end

    function s:clear(client)
        for _,job in pairs(pending) do
            if job.owner==client then self:cancel(client,job.key) end
        end
    end

    function s:shutdown()
        stop()
        for _,job in pairs(pending) do
            if job.detach then job.detach() end
        end
        reset()
    end

    local pump
    local function arm()
        if running or timer or #queue==0 then return end
        local id
        local session = pending
        id = host_time.after(1,'frames',function()
            if pending~=session or timer~=id then return end
            timer = nil
            if not ready() then s:shutdown(); return end
            pump()
        end)
        timer = assert(id,'unable to schedule AnvilWeave work')
    end

    pump = function()
        local session,start = pending,os.clock()*1000
        running = true
        stats.frames = stats.frames+1
        for _=1,max_steps do
            if not queue[1] or queue[1].due>stats.frames then break end
            local job = table.remove(queue,1)
            job.steps,stats.steps = job.steps+1,stats.steps+1
            local ok,more = invoke(job,job.steps,stats.frames)
            -- A callback may replace itself, clear a client, or unload the map.
            if pending~=session then return end
            if pending[job.id]==job then
                if ok and more==true then
                    job.due = stats.frames+1
                    queue[#queue+1] = job
                else
                    finish(job,ok and 'completed' or 'failed')
                end
            end
            if not ready() then s:shutdown(); return end
            if os.clock()*1000-start>=budget_ms then break end
        end
        running = false
        local ok,err = pcall(arm)
        if not ok then
            s:shutdown()
            dfhack.printerr('[AnvilWeave] work queue stopped: '..tostring(err))
        end
    end

    function s:add(client,key,fn,detach)
        assert(type(fn)=='function','expected a task callback')
        local id = client.id..'/'..key
        assert(pending[id] or stats.pending<max_jobs,'AnvilWeave work queue full')
        self:cancel(client,key)
        local job = {owner=client,id=id,key=key,label='task/'..key,fn=fn,
            steps=0,due=stats.frames+1,detach=detach}
        pending[id],queue[#queue+1] = job,job
        stats.pending = stats.pending+1
        local ok,err = pcall(arm)
        if not ok then
            self:cancel(client,key)
            error(err,0)
        end
    end

    function s:snapshot()
        local out = {tasks={}}
        for k,v in pairs(stats) do out[k]=v end
        for _,job in pairs(pending) do
            out.tasks[#out.tasks+1] = {id=job.id,owner=job.owner.id,key=job.key,steps=job.steps}
        end
        table.sort(out.tasks,function(a,b) return a.id<b.id end)
        return out
    end
    return s
end
