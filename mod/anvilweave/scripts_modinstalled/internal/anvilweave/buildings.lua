-- Read-only building queries and detached building snapshots.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_jobs=reqscript('internal/anvilweave/host-jobs')
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')

local subtypes = {
    Workshop=df.workshop_type, Furnace=df.furnace_type,
    Civzone=df.civzone_type, Construction=df.construction_type,
}

local function integer(n)
    return type(n)=='number' and math.tointeger(n) ~= nil
end

function building(id)
    if type(id)=='userdata' then
        assert(host_buildings.is_building(id), 'expected a DF building')
        id = id.id
    elseif type(id)=='table' then
        id = id.id
    end
    assert(integer(id) and id >= 0 and id <= 2147483647, 'invalid building ID')
    return host_buildings.find(math.tointeger(id))
end

function selectedBuilding()
    return host_buildings.selected()
end

function buildingAt(pos)
    assert(type(pos)=='table' or df.coord:is_instance(pos), 'expected a tile position')
    local x, y, z = pos.x, pos.y, pos.z
    assert(integer(x) and integer(y) and integer(z), 'expected integer tile coordinates')
    -- Check before converting to DF's signed 16-bit tile coordinates.
    if x < 0 or y < 0 or z < 0 or x > 32767 or y > 32767 or z > 32767
            or not host_api.valid_tile(x, y, z) then return nil end
    return host_buildings.at(x, y, z)
end

function jobBuilding(job)
    if job == nil then return nil end
    assert(host_jobs.is_job(job), 'expected a DF job')
    return host_jobs.holder(job)
end

function describe(b)
    local kind, subtype = host_buildings.kind(b), host_buildings.subtype(b)
    local name = df.building_type[kind]
    local enum = subtypes[name]
    local stage, max_stage = host_buildings.stages(b)
    return {
        id=b.id, name=host_buildings.name(b), type=name, type_id=kind,
        subtype=enum and subtype >= 0 and enum[subtype] or nil,
        subtype_id=subtype, custom_id=host_buildings.custom(b),
        pos={x=b.centerx, y=b.centery, z=b.z}, job_count=#b.jobs,
        bounds={x1=b.x1,y1=b.y1,x2=b.x2,y2=b.y2,z=b.z},
        stage=stage, max_stage=max_stage, complete=stage==max_stage,
    }
end

function buildingInfo(target)
    local b=building(target)
    if b then return describe(b) end
end

-- Room extents may have holes. Never treat the bounding box of a zone or
-- stockpile as the occupied footprint.
local function contains(b,p)
    return p.z==b.z and p.x>=b.x1 and p.x<=b.x2 and p.y>=b.y1 and p.y<=b.y2
        and host_buildings.contains(b,p.x,p.y)
end

function buildingContains(target,pos)
    assert((type(pos)=='table' or df.coord:is_instance(pos)) and integer(pos.x)
        and integer(pos.y) and integer(pos.z),'expected integer tile coordinates')
    local b=building(target)
    return b~=nil and contains(b,pos)
end

function buildingTiles(target,limit)
    assert(limit==nil or (integer(limit) and limit>0 and limit<=2147483647),
        'expected a positive tile limit')
    local b=building(target)
    if not b then return nil end
    local tiles={}
    for y=b.y1,b.y2 do
        for x=b.x1,b.x2 do
            if host_buildings.contains(b,x,y) then
                if #tiles==limit then return tiles,true end
                tiles[#tiles+1]={x=x,y=y,z=b.z}
            end
        end
    end
    return tiles,false
end

function buildingItemIds(target)
    local b=building(target)
    if not b then return nil end
    local ids,seen={},{}
    local function include(item)
        if item and not seen[item.id] and host_items.live(item) then
            seen[item.id]=true
            ids[#ids+1]=item.id
        end
    end
    if host_buildings.kind(b)==df.building_type.Stockpile then
        for _,item in ipairs(host_buildings.contents(b)) do include(item) end
    elseif host_buildings.is_actual(b) then
        for _,ref in ipairs(b.contained_items) do include(ref.item) end
    end
    for _,job in ipairs(b.jobs) do
        for _,ref in ipairs(job.items) do include(ref.item) end
    end
    table.sort(ids)
    return ids
end

-- An assigned worker may be collecting materials. A positive timer, the
-- worker's current job and the actual building footprint must all agree.
function state(b)
    local s=describe(b)
    s.tick=host_time.tick()
    s.jobs,s.worker_ids={},{}
    local workers,available,removing={},false,false
    for _,j in ipairs(b.jobs) do
        local u=host_jobs.worker(j)
        local name=df.job_type[j.job_type]
        local row={id=j.id,job=name,reaction=j.reaction_name~='' and j.reaction_name or nil,
            suspended=not not j.flags.suspend,repeating=not not j.flags['repeat'],
            worker_id=u and u.id,timer=j.completion_timer,active=false}
        if u and not workers[u.id] then
            workers[u.id]=true
            s.worker_ids[#s.worker_ids+1]=u.id
        end
        if name=='DestroyBuilding' then removing=true end
        if not row.suspended then
            available=true
            if u and row.timer>0 and host_units.assigned(u,j)
                    and contains(b,u.pos) then
                row.active=true
                if not s.active_job_id then
                    s.active_job_id,s.worker_id=j.id,u.id
                end
            end
        end
        s.jobs[#s.jobs+1]=row
    end
    table.sort(s.worker_ids)
    if removing then s.state='removing'
    elseif not s.complete then s.state='building'
    elseif #s.jobs==0 then s.state='idle'
    elseif not available then s.state='suspended'
    elseif s.active_job_id then s.state='working'
    else s.state='queued' end
    return s
end

local function enum_id(enum, token)
    if type(token) ~= 'string' then return nil end
    local key = token:lower()
    for i=0,enum._last_item do
        local name = enum[i]
        if name and name:lower()==key then return i end
    end
end

-- A subtype number only has meaning within its parent building type.
local function subtype_ids(kind, token)
    local ids = {}
    for name, enum in pairs(subtypes) do
        local id = df.building_type[name]
        if id and (not kind or kind == id) then ids[id] = enum_id(enum, token) end
    end
    assert(next(ids), 'unknown building subtype: '..tostring(token))
    return ids
end

local fields = {type=true, subtype=true, complete=true, limit=true}
function prepareFilter(filter)
    if filter == nil then filter = {} end
    assert(type(filter)=='table', 'expected a building filter')
    for key in pairs(filter) do
        assert(fields[key], 'unknown building filter: '..tostring(key))
    end
    local kind, ids
    if filter.type ~= nil then
        kind = assert(enum_id(df.building_type, filter.type), 'unknown building type: '..tostring(filter.type))
    end
    if filter.subtype ~= nil then ids = subtype_ids(kind, filter.subtype) end
    local complete, limit = filter.complete, filter.limit
    assert(complete == nil or type(complete)=='boolean', 'expected a boolean complete flag')
    assert(limit == nil or (integer(limit) and limit > 0 and limit <= 2147483647),
        'expected a positive building limit')

    return kind,ids,complete,limit
end

local function collect(ids_only,kind,ids,complete,limit)
    local result = {}
    for _, b in ipairs(host_buildings.all()) do
        local id = host_buildings.kind(b)
        if (not kind or kind==id) and (not ids or ids[id]==host_buildings.subtype(b))
                and (complete == nil or complete == (host_buildings.complete(b))) then
            result[#result+1] = ids_only and b.id or b
            if #result == limit then break end
        end
    end
    return result
end

function buildings(filter)
    return collect(false,prepareFilter(filter))
end

function prepareIds(filter)
    local kind,ids,complete,limit = prepareFilter(filter)
    local subtype = filter and filter.subtype and filter.subtype:lower() or '-'
    local key = table.concat({'buildings',kind or '-',subtype,tostring(complete),math.tointeger(limit or 0)},'/')
    return key,function() return collect(true,kind,ids,complete,limit) end
end
