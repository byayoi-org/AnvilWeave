-- Map-local cache of numbers, snapshots and ID arrays. No live DF handles are retained.
--@ module=true
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')
local capacity, slice = 128, 512
local stock,buildings

-- Only for immutable acyclic rows built by our own observers. Job and
-- workshop lists can exceed the inter-mod message bus's size limit.
function copySnapshot(row)
    if type(row)~='table' then return row end
    local result={}
    for k,v in pairs(row) do result[k]=copySnapshot(v) end
    return result
end

local function tick()
    return host_time.tick()
end

local function ids(objects)
    local result = {}
    for _,obj in ipairs(objects) do result[#result+1] = obj.id end
    return result
end

local function copy(list)
    local result = {}
    for i,id in ipairs(list) do result[i] = id end
    return result
end

function new(scheduler)
    local q = {}
    local records,order,scans,stats
    function q:shutdown()
        records,order,scans = {},{},{}
        stats = {hits=0,misses=0,evictions=0,joined=0,slices=0,restarts=0,scans=0}
    end
    q:shutdown()

    function q:invalidate()
        records,order = {},{}
        for _,scan in pairs(scans) do
            scan.offset,scan.started = nil,nil
        end
    end

    local function lookup(key,max_age)
        if max_age==nil then max_age=0 end
        assert(math.type(max_age)=='integer' and max_age>=0 and max_age<=1200,
            'expected a cache age from 0 to 1200 ticks')
        local hit = records[key]
        if hit then
            local age = tick()-hit.tick
            if age>=0 and age<=max_age then
                stats.hits = stats.hits+1
                return hit.value
            end
        end
        stats.misses = stats.misses+1
    end

    local function store(key,value)
        if not records[key] then
            if #order==capacity then
                records[table.remove(order,1)] = nil
                stats.evictions = stats.evictions+1
            end
            order[#order+1] = key
        end
        records[key] = {tick=tick(),value=value}
        return value
    end

    function q:citizenIds(max_age)
        local hit = lookup('citizens',max_age)
        return copy(hit or store('citizens',ids(host_api.citizens())))
    end

    function q:buildingIds(filter,max_age)
        buildings = buildings or reqscript('internal/anvilweave/buildings')
        local key,collect = buildings.prepareIds(filter)
        return copy(lookup(key,max_age) or store(key,collect()))
    end

    -- Private immutable snapshot. Public methods and events copy it on exit.
    function q:buildingState(b,max_age)
        buildings = buildings or reqscript('internal/anvilweave/buildings')
        local key='building_state/'..b.id
        return lookup(key,max_age) or store(key,buildings.state(b))
    end

    function q:count(filter,max_age)
        stock = stock or reqscript('internal/anvilweave/stock')
        local key,matches = stock.prepareCount(filter)
        local result = lookup(key,max_age) or store(key,{stock.countPrepared(matches)})
        return result[1],result[2]
    end

    local function advance(scan,frame)
        if scan.frame==frame then return end
        scan.frame = frame
        if not scan.started then
            local hit = lookup(scan.key)
            if hit then
                scan.units,scan.objects,scan.done = hit[1],hit[2],true
                return
            end
            scan.started = tick()
            stats.scans = stats.scans+1
        end
        local retries = scan.restarts
        stats.slices = stats.slices+1
        local ok,result = pcall(stock.advanceCount,scan,slice)
        stats.restarts = stats.restarts+scan.restarts-retries
        if not ok then
            local readable,message = pcall(tostring,result)
            scan.error,scan.done = readable and message or 'Unprintable inventory error',true
        elseif result then
            scan.done = true
            scan.rolling = scan.started~=tick()
            -- Never serve a rolling count as an instantaneous snapshot.
            if not scan.rolling then store(scan.key,{scan.units,scan.objects}) end
        end
    end

    function q:async(client,key,filter,done)
        assert(type(done)=='function','expected a count callback')
        stock = stock or reqscript('internal/anvilweave/stock')
        local id,matches = stock.prepareCount(filter)
        local scan = scans[id]
        local joined = scan~=nil
        if not scan then
            scan = {key=id,matches=matches,refs=0,restarts=0}
            scans[id] = scan
        end
        scan.refs = scan.refs+1
        local detached = false
        local function detach()
            if detached then return end
            detached = true
            scan.refs = scan.refs-1
            if scan.refs==0 and scans[id]==scan then scans[id]=nil end
        end
        local function step(_,frame)
            if not scan.done then advance(scan,frame) end
            if not scan.done then return true end
            if scans[id]==scan then scans[id]=nil end
            if scan.error then done(nil,nil,scan.error)
            else done(scan.units,scan.objects,nil,scan.rolling or false) end
        end
        local ok,err = pcall(scheduler.add,scheduler,client,key,step,detach)
        if not ok then detach(); error(err,0) end
        if joined then stats.joined = stats.joined+1 end
    end

    function q:snapshot()
        local out = {entries=#order,capacity=capacity,slice=slice}
        for k,v in pairs(stats) do out[k]=v end
        return out
    end
    return q
end
