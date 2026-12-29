--@ module=true
-- Read the shared job monitor. Queries never subscribe, retain DF objects or
-- walk stockpile contents. A pile association describes the *current* layout.
local buildings=reqscript('internal/anvilweave/host-buildings')
local capacity=32
local function valid(id) return math.type(id)=='integer' and id>=0 and id<=2147483647 end
local function elapsed(a,b)
    if a and b and b>=a then return b-a end
end

-- findAtTile can miss stockpiles. Index only their bounding boxes once per
-- query, then check actual room extents on the relevant z for each distinct
-- endpoint. A partial index cannot exclude an overlapping pile.
local function pile_index()
    local piles=buildings.stockpiles()
    local all=piles or buildings.all()
    if not all then return nil,'unavailable' end
    if #all>(piles and 512 or 2048) then return nil,'limit' end
    local base=type(all)=='table' and all[0]==nil and 1 or 0
    local levels={}
    for i=base,base+#all-1 do
        local b=all[i]
        if not b then return nil,'unavailable' end
        if piles or df.building_type[buildings.kind(b)]=='Stockpile' then
            if not valid(b.id) or not b.z or not b.x1 or not b.y1 or not b.x2 or not b.y2 then
                return nil,'unavailable'
            end
            local rows=levels[b.z] or {}
            levels[b.z]=rows
            rows[#rows+1]={id=b.id,b=b,x1=b.x1,x2=b.x2,y1=b.y1,y2=b.y2}
        end
    end
    return levels
end
local function resolver()
    local levels,reason
    local cache,budget,checks={},256,512
    local function locate(p)
        if not levels and not reason then
            local ok
            ok,levels,reason=pcall(pile_index)
            if not ok then levels,reason=nil,'unavailable' end
        end
        if not levels then return nil,reason end
        local found
        for _,r in ipairs(levels[p.z] or {}) do
            if p.x>=r.x1 and p.x<=r.x2 and p.y>=r.y1 and p.y<=r.y2 then
                if checks==0 then return nil,'limit' end
                checks=checks-1
                local ok,inside=pcall(buildings.contains,r.b,p.x,p.y)
                if not ok or type(inside)~='boolean' then return nil,'unavailable' end
                if inside then
                    if found and found~=r.id then return nil,'ambiguous' end
                    found=r.id
                end
            end
        end
        return found,found and 'identified' or 'outside'
    end
    return function(p)
        if not p then return nil,'unobserved' end
        local key=p.x..'/'..p.y..'/'..p.z
        local hit=cache[key]
        if hit then return hit.id,hit.status end
        if budget==0 then return nil,'limit' end
        budget=budget-1
        local id,status=locate(p)
        cache[key]={id=id,status=status}
        return id,status
    end
end

local function describe(s,h,resolve,item)
    local route=s.haul
    local finish=h and (h.finished_tick or h.tick)
    local r={id=s.id,job=s.job,state=s.state,worker_id=s.worker_id,worker_pos=s.worker_pos,
        first_observed=s.first_tick,tick=finish or s.tick,last_observed=s.tick,end_tick=finish,
        outcome=h and h.outcome or 'active',reason=h and h.reason,item_lost=s.item_lost,
        source=route.source,destination=route.destination,container_id=route.container_id,
        cargo={},cargo_incomplete=route.incomplete,in_transit=route.in_transit,complete=false,
        elapsed_observed=elapsed(s.first_tick,finish or s.tick),confidence='confirmed'}
    if h then
        r.finished_tick,r.end_observed=h.finished_tick,h.tick
        if h.inferred then r.confidence='inferred'
        elseif h.outcome=='unknown' then r.confidence='unknown' end
    end
    local arrivals={}
    for _,id in ipairs(h and h.delivered_ids or {}) do arrivals[id]=h.tick end
    for _,c in ipairs(route.cargo) do
        if not item or c.id==item then
            local start,pickup
            local arrival=arrivals[c.id]
            if not c.first_in_transit then start,pickup=c.first_pos,c.pickup_tick end
            local row={id=c.id,pos=c.pos,source=start,holder_id=c.holder_id,carried=c.carried,
                first_in_transit=c.first_in_transit,pickup_tick=pickup,
                observed_distance=c.observed_distance,arrival_observed=arrival,
                delivery=arrival and 'observed' or 'unknown',
                wait_observed=elapsed(s.first_tick,pickup),
                transport_observed=elapsed(pickup,arrival)}
            if resolve then
                row.source_pile_now,row.source_status=resolve(start)
                -- Delivery into a mobile container proves no particular tile.
                if route.container_id then row.target_status='container'
                else row.target_pile_now,row.target_status=resolve(route.destination) end
            end
            r.cargo[#r.cargo+1]=row
        end
    end
    if item and #r.cargo==0 then return nil end
    return r
end
function haulInfo(m,id)
    if not valid(id) then return nil,'invalid_id' end
    local s=m:jobInfo(id)
    if not s or not s.haul then return nil,'haul_not_found' end
    return describe(s,nil,resolver())
end

local function history(m,f,resolve)
    if f==nil then f={} end
    if type(f)~='table' or getmetatable(f)~=nil or (f.hauling~=nil and f.hauling~=true)
        or (f.limit~=nil and (not valid(f.limit) or f.limit==0)) then return nil,'invalid_filter' end
    local filter={hauling=true}
    for k,v in pairs(f) do filter[k]=v end
    -- The native filter also matches carts and receiving containers. Narrow
    -- to actual cargo before applying limit so those never mask an older hit.
    local limit=math.min(f.limit or capacity,capacity)
    filter.limit=f.item_id~=nil and capacity or limit
    local ok,rows=pcall(m.jobHistory,m,filter)
    if not ok then return nil,'invalid_filter' end
    local out={rows={},complete=false,source='observed_jobs',capacity=capacity}
    for _,h in ipairs(rows) do
        local s=h.previous
        if s and s.haul then
            local r=describe(s,h,resolve,f.item_id)
            if r then out.rows[#out.rows+1]=r end
            if #out.rows==limit then break end
        end
    end
    return out
end
function haulHistory(m,f) return history(m,f,resolver()) end
function itemMovementHistory(m,id)
    if not valid(id) then return nil,'invalid_id' end
    return haulHistory(m,{item_id=id})
end
function stockpileFlows(m,id)
    if not valid(id) then return nil,'invalid_id' end
    local r,err=haulHistory(m)
    if not r then return nil,err end
    local out={rows={},unresolved=0,complete=false,observed_transfers=0}
    for _,h in ipairs(r.rows) do for _,c in ipairs(h.cargo) do
        local a,b=c.source_pile_now,c.target_pile_now
        if a==id or b==id then
            local direction='unknown'
            if a and b then direction=a==b and 'internal' or (a==id and 'out' or 'in') end
            if c.arrival_observed and a and b and a~=b then
                out.observed_transfers=out.observed_transfers+1
            end
            out.rows[#out.rows+1]={job_id=h.id,item_id=c.id,from=a,to=b,direction=direction,
                source_status=c.source_status,target_status=c.target_status,
                delivery=c.delivery,delivered=c.arrival_observed~=nil,outcome=h.outcome,
                tick=h.tick,confidence='inferred'}
        elseif (not a and c.source_status~='outside') or (not b and c.target_status~='outside') then
            out.unresolved=out.unresolved+1
        end
    end end
    return out
end
function logisticsSummary(m,f)
    local r,err=history(m,f)
    if not r then return nil,err end
    local out={completed=0,cancelled_inferred=0,unknown=0,observed_distance=0,delivered=0,
        item_lost=0,wait_ticks=0,wait_samples=0,transport_ticks=0,transport_samples=0,
        history_size=#r.rows,complete=false}
    for _,h in ipairs(r.rows) do
        local key=h.outcome=='cancelled' and 'cancelled_inferred' or h.outcome
        out[key]=out[key]+1
        if h.item_lost then out.item_lost=out.item_lost+1 end
        for _,c in ipairs(h.cargo) do
            out.observed_distance=out.observed_distance+(c.observed_distance or 0)
            if c.arrival_observed then out.delivered=out.delivered+1 end
            if c.wait_observed then
                out.wait_ticks,out.wait_samples=out.wait_ticks+c.wait_observed,out.wait_samples+1
            end
            if c.transport_observed then
                out.transport_ticks,out.transport_samples=out.transport_ticks+c.transport_observed,out.transport_samples+1
            end
        end
    end
    return out
end
