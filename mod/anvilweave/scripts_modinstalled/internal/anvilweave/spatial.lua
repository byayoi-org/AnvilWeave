-- Tile geometry for citizen observations and building footprints. Only Lua
-- values are retained. No timers or native references are owned here.
--@ module=true
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_site=reqscript('internal/anvilweave/host-site')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local stats=reqscript('internal/anvilweave/stats')
local buildings
local function integer(n,max)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=max
end

local function tile(p)
    return {x=p.x,y=p.y,z=p.z}
end

local function center(target)
    if type(target)=='table' and (target.x~=nil or target.y~=nil or target.z~=nil)
            or type(target)=='userdata' and df.coord:is_instance(target) then
        assert(integer(target.x,32767) and integer(target.y,32767) and integer(target.z,32767)
            and host_api.valid_tile(target.x,target.y,target.z),'invalid map tile')
        return tile(target)
    end
    return stats.unit_id(target)
end

local function resolve(anchor,rows)
    if type(anchor)=='table' then return anchor end
    return rows[anchor]
end

local function distance(a,b)
    return math.max(math.abs(a.x-b.x),math.abs(a.y-b.y),math.abs(a.z-b.z))
end

local function range(radius,opts,allow_limit,allow_buildings)
    assert(integer(radius,32767),'expected an integer radius from 0 to 32767')
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain spatial options')
    for k in pairs(opts) do
        assert(k=='z_range' or allow_limit and k=='limit' or
            allow_buildings and (k=='type' or k=='subtype' or k=='complete'),
            'unknown spatial option '..tostring(k))
    end
    assert(opts.z_range==nil or integer(opts.z_range,radius),'expected z_range between 0 and radius')
    assert(opts.limit==nil or integer(opts.limit,2147483647) and opts.limit>0,'expected a positive limit')
    return {radius=radius,z=opts.z_range or 0,limit=opts.limit}
end

local function ordered(list,limit)
    table.sort(list,function(a,b)
        if a.distance~=b.distance then return a.distance<b.distance end
        return a.id<b.id
    end)
    if limit then for i=#list,limit+1,-1 do list[i]=nil end end
    return list
end

-- A cell is 8 x 8 tiles on one floor. For very large volumes walking the
-- bounded list is cheaper than visiting millions of empty cells.
local function key(x,y,z) return (z*4096+y)*4096+x end
local function insert(cells,k,v)
    local list=cells[k]
    if not list then list={};cells[k]=list end
    list[#list+1]=v
end
local function visit(index,p,q,fn)
    local r=q.radius
    local left,right=math.max(0,(p.x-r)//8),math.min(4095,(p.x+r)//8)
    local top,bottom=math.max(0,(p.y-r)//8),math.min(4095,(p.y+r)//8)
    if (right-left+1)*(bottom-top+1)*(q.z*2+1)>index.count then
        for _,row in pairs(index.rows) do fn(row) end
        return
    end
    for z=math.max(0,p.z-q.z),p.z+q.z do
        for y=top,bottom do for x=left,right do
            local list=index.cells[key(x,y,z)]
            if list then for _,row in ipairs(list) do fn(row) end end
        end end
    end
end

local function citizens(rows)
    local index={cells={},rows=rows,count=0}
    for _,s in pairs(rows) do
        insert(index.cells,key(s.x//8,s.y//8,s.z),s)
        index.count=index.count+1
    end
    return index
end

local function neighbors(index,anchor,q,fn)
    local p=resolve(anchor,index.rows)
    if not p then return end
    visit(index,p,q,function(s)
        if s.id~=anchor and math.abs(s.z-p.z)<=q.z then
            local d=distance(p,s)
            if d<=q.radius then fn(s,d) end
        end
    end)
    return p
end

local rooms={Bedroom=true,Office=true,DiningHall=true,Dormitory=true,Barracks=true,
    MeetingHall=true,Tomb=true,Dungeon=true,Shrine=true}
local function zones(p,rooms_only)
    local result={}
    if not p then return result end
    local site
    for _,b in ipairs(host_buildings.zones_at(p) or {}) do
        local kind=df.civzone_type[b.type]
        if b.z==p.z and (not rooms_only or rooms[kind]) and
                host_buildings.contains(b,p.x,p.y) then
            local row={id=b.id,type=kind,active=b.spec_sub_flag.active,room=rooms[kind] or false}
            if b.location_id>=0 and b.site_id==host_site.id() then
                row.location_id=b.location_id
                site=site or df.world_site.find(b.site_id)
                if site then
                    for _,place in ipairs(site.buildings) do
                        if place.id==b.location_id then
                            row.location=df.abstract_building_type[place:getType()]
                            break
                        end
                    end
                end
            end
            result[#result+1]=row
        end
    end
    table.sort(result,function(a,b) return a.id<b.id end)
    return result
end

local function footprint_index()
    local index={cells={},rows={},count=0}
    for _,b in ipairs(host_buildings.all()) do
        if b.x1>=0 and b.y1>=0 and b.z>=0 and b.x1<=b.x2 and b.y1<=b.y2 then
            local row={id=b.id,x1=b.x1,y1=b.y1,x2=b.x2,y2=b.y2,z=b.z,kind=host_buildings.kind(b)}
            index.rows[row.id]=row
            index.count=index.count+1
            for y=row.y1//8,row.y2//8 do for x=row.x1//8,row.x2//8 do
                insert(index.cells,key(x,y,row.z),row)
            end end
        end
    end
    return index
end

-- A zone, stockpile or farm may have holes. Check the nearest point of its
-- bounding box first, then only the overlapping part of the footprint.
local function nearest(b,p,r)
    local dz=math.abs(p.z-b.z)
    local x=math.max(b.x1,math.min(p.x,b.x2))
    local y=math.max(b.y1,math.min(p.y,b.y2))
    local lower=math.max(dz,math.abs(p.x-x),math.abs(p.y-y))
    if lower>r then return end
    if host_buildings.contains(b,x,y) then return lower end
    local best=r+1
    for ty=math.max(b.y1,p.y-r),math.min(b.y2,p.y+r) do
        for tx=math.max(b.x1,p.x-r),math.min(b.x2,p.x+r) do
            local d=math.max(dz,math.abs(p.x-tx),math.abs(p.y-ty))
            if d<best and host_buildings.contains(b,tx,ty) then
                best=d
                if best==lower then return best end
            end
        end
    end
    if best<=r then return best end
end

function new(read)
    local space={}
    local indexes,footprints,building_tick
    function space:clear()
        indexes=setmetatable({},{__mode='k'})
        footprints,building_tick=nil,nil
    end
    space:clear()
    local function index(rows)
        if not indexes[rows] then indexes[rows]=citizens(rows) end
        return indexes[rows]
    end
    local function position(target)
        local a=center(target)
        if type(a)=='table' then return a end
        return read()[a]
    end
    function space:distance(first,second)
        local a,b=position(first),position(second)
        if a and b then return distance(a,b) end
    end
    -- Internal visitor for rules. Reuse the sample's index without allocating
    -- a sorted list of positions for every citizen in the fortress.
    function space:visit(rows,id,query,visit)
        neighbors(index(rows),id,query,visit)
    end
    function space:units(target,radius,opts)
        local q=range(radius,opts,true)
        local a=center(target)
        local out={}
        neighbors(index(read()),a,q,function(s,d)
            out[#out+1]={id=s.id,position=tile(s),distance=d,tick=s.tick}
        end)
        return ordered(out,q.limit)
    end
    function space:zones(target,rooms_only)
        local p=position(target)
        return zones(p and tile(p),rooms_only)
    end
    -- A shared place is context only. Neither proximity nor a common zone
    -- proves these citizens spoke. Overlapping active rooms are ambiguous.
    function space:sharedRoom(first,second,radius)
        if radius~=nil then assert(integer(radius,32767),'invalid room radius') end
        local a,b=stats.unit_id(first),stats.unit_id(second)
        local rows=read()
        local p,q=rows[a],rows[b]
        if a==b or not p or not q or p.z~=q.z then return end
        local d=distance(p,q)
        if radius and d>radius then return end
        local active,match={}
        for _,r in ipairs(zones(tile(p),true)) do
            if r.active then active[r.id]=true end
        end
        if not next(active) then return end
        for _,r in ipairs(zones(tile(q),true)) do
            if r.active and active[r.id] then
                if match then return nil,'ambiguous' end
                match=r
            end
        end
        if match then
            match.first_id,match.second_id=a,b
            match.first_hf,match.second_hf=p.hf,q.hf
            match.z,match.distance,match.tick=p.z,d,p.tick
            return match
        end
    end
    function space:buildings(target,radius,opts)
        local q=range(radius,opts,true,true)
        opts=opts or {}
        buildings=buildings or reqscript('internal/anvilweave/buildings')
        local kind,ids,complete=buildings.prepareFilter{
            type=opts.type,subtype=opts.subtype,complete=opts.complete}
        local p=position(target)
        if not p then return {} end
        local tick=host_time.tick()
        if not footprints or building_tick~=tick then
            footprints,building_tick=footprint_index(),tick
        end
        local out,seen={},{}
        visit(footprints,p,q,function(row)
            if seen[row.id] or math.abs(row.z-p.z)>q.z or
                    (kind and row.kind~=kind) or (not kind and row.kind==df.building_type.Civzone) then return end
            seen[row.id]=true
            local b=host_buildings.find(row.id)
            if not b or ids and ids[row.kind]~=host_buildings.subtype(b) or
                    complete~=nil and complete~=(host_buildings.complete(b)) then return end
            local d=nearest(b,p,radius)
            if d then out[#out+1]={id=row.id,distance=d} end
        end)
        ordered(out,q.limit)
        for i,row in ipairs(out) do
            local info=buildings.buildingInfo(row.id)
            info.distance=row.distance
            out[i]=info
        end
        return out
    end
    function space:watch(key,target,radius,opts)
        local q=range(radius,opts)
        local a=center(target)
        local rows=read()
        local p=assert(resolve(a,rows),'range center is not an available citizen')
        return {key=key,anchor=a,hf=p.hf,range=q,initial=rows,tick=host_time.tick()}
    end
    -- Compare endpoint membership. First sightings, vanishing units, reused
    -- IDs and a missing center do not constitute observed crossings.
    function space:crossings(w,before,now)
        local start=w.initial
        w.initial=nil
        if start and w.tick<host_time.tick() then before=start end
        local a,q=w.anchor,w.range
        local from,to=resolve(a,before),resolve(a,now)
        local out={}
        if not from or not to or from.hf~=w.hf or to.hf~=w.hf then return out end
        local function collect(s,other,origin,enter)
            local peer=other[s.id]
            if not peer or peer.hf~=s.hf or
                    (math.abs(origin.z-peer.z)<=q.z and distance(origin,peer)<=q.radius) then return end
            local old,current=before[s.id],now[s.id]
            out[#out+1]={event=enter and 'range.enter' or 'range.leave',source='sample',
                key=w.key,unit_id=s.id,center_id=type(a)=='number' and a or nil,
                tick=current.tick,previous_tick=old.tick,radius=q.radius,z_range=q.z,
                center=tile(to),previous_center=tile(from),from=tile(old),to=tile(current),
                distance=distance(current,to),previous_distance=distance(old,from)}
        end
        neighbors(index(now),a,q,function(s) collect(s,before,from,true) end)
        neighbors(index(before),a,q,function(s) collect(s,now,to,false) end)
        table.sort(out,function(x,y)return x.unit_id<y.unit_id end)
        return out
    end
    return space
end
