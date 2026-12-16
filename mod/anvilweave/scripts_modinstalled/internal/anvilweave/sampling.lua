-- One 30-tick cycle per rule. Plans contain sorted IDs, never DF objects.
--@ module=true
interval=30
local step, target, max_parts=6,32,5
local slow_ms=3

local function plan(ctx,rows,tick)
    if ctx.plan and ctx.plan.tick==tick then return ctx.plan end
    local ids={}
    for id in pairs(rows) do ids[#ids+1]=id end
    table.sort(ids)
    ctx.plan={tick=tick,ids=ids,parts=math.max(1,math.min(max_parts,math.ceil(#ids/target)))}
    return ctx.plan
end

local function due(p,i)
    return p.tick+math.ceil(i*max_parts/p.parts)*step
end

-- Keep the roster fixed throughout a cycle. Rebalance at the boundary, so
-- migration cannot move the same ID into two different parts of that cycle.
function start(w,ctx,rows,tick)
    if w.spread then
        w.plan=plan(ctx,rows,tick)
        w.next_part=1
        w.due=due(w.plan,1)
    else
        w.due=tick+interval
    end
end

function period(batch,base)
    if base<=step then return base end
    for _,entry in ipairs(batch) do
        local p=entry.watch.plan
        if p and p.parts>1 then return math.min(step,base) end
    end
    return base
end

-- A late poll can cover several adjacent parts. Observations always come
-- from the current tick, without making up states for skipped ticks.
function visit(w,ctx,rows,tick,baseline,observe)
    local p=w.plan
    if baseline or not p then
        if w.filter.id then observe(rows[w.filter.id])
        else for _,s in pairs(rows) do observe(s) end end
        start(w,ctx,rows,tick)
        return
    end
    local first=w.next_part
    local last=first
    while last<p.parts and due(p,last+1)<=tick do last=last+1 end
    local n=#p.ids
    for i=1+((first-1)*n)//p.parts,(last*n)//p.parts do
        observe(rows[p.ids[i]])
    end
    if last==p.parts then start(w,ctx,rows,tick)
    else
        w.next_part=last+1
        w.due=due(p,last+1)
    end
end

local function metrics(w,profiler)
    local epoch=profiler and profiler.epoch or 0
    if not w.cost or w.cost.epoch~=epoch then
        w.cost={epoch=epoch,batches=0,checked=0,reused=0,timed=0,total_ms=0,peak_ms=0,slow=0}
    end
    return w.cost
end

-- These timings are a breakdown of behavior.sample, not nested callback
-- rows. Counting them again in the global profile would inflate totals.
function record(w,profiler,started,checked,reused)
    local m=metrics(w,profiler)
    m.batches=m.batches+1
    m.checked=m.checked+checked
    m.reused=m.reused+reused
    if started then
        local elapsed=math.max(0,os.clock()*1000-started)
        m.timed=m.timed+1
        m.total_ms=m.total_ms+elapsed
        m.peak_ms=math.max(m.peak_ms,elapsed)
        if elapsed>=slow_ms then m.slow=m.slow+1 end
    end
end

function describe(r,w,profiler)
    local m=metrics(w,profiler)
    r.spread=w.spread
    r.parts=w.plan and w.plan.parts or 1
    r.next_tick=w.due
    r.population=w.population
    r.cost={batches=m.batches,checked=m.checked,reused=m.reused,evaluated=m.checked-m.reused,
        timed=m.timed,total_ms=m.total_ms,peak_ms=m.peak_ms,slow=m.slow,slow_ms=slow_ms}
    if m.slow>0 then
        if not w.spread and not w.filter.id and w.population>target then
            r.advice='Try spread=true to distribute checks across ticks.'
        elseif w.query then
            r.advice='Reduce the radius or narrow the actor and neighbor filters.'
        else
            r.advice='Narrow the actor filter or specify a unit.'
        end
    end
end
