--@ module=true
-- Optional, read-only aw-fort-1 annotation. Only exported interior floor
-- cells can carry evidence. Never suspend with a native reference on stack.
local root='internal/anvilweave/'
local zones={Bedroom=true,DiningHall=true,Dormitory=true,Office=true,Tomb=true,
    Barracks=true,MeetingArea=true,Hospital=true,Tavern=true,Temple=true,Library=true,Guildhall=true}
local places={INN_TAVERN='Tavern',TAVERN='Tavern',TEMPLE='Temple',
    GUILDHALL='Guildhall',HOSPITAL='Hospital',LIBRARY='Library'}
local function uint(v) return type(v)=='number' and math.tointeger(v) and v>=0 end
local function limit(ok) if not ok then error('purpose_limit',0) end end
local function active(b) return b.spec_sub_flag.active==true or b.spec_sub_flag.active==1 end

-- Reacquire each DF vector after a checkpoint. The upper bound and the
-- item id are checked again before reading the individual room footprint.
local function each(work,get,max,visit)
    local count=#get()
    limit(count<=max)
    for start=0,count-1,128 do
        local n=math.min(128,count-start)
        if work then
            work:charge('purpose',2*n)
            work.entries=work.entries+n
        end
        local list=get()
        assert(#list==count)
        local first=list[0] and start or start+1
        for i=first,first+n-1 do visit(list[i],i) end
    end
end

local function site_id()
    local site=dfhack.world.getCurrentSite()
    return site and site.id
end
local function locations(work)
    local site=site_id()
    if not uint(site) then return {} end
    local byid={}
    local function get()
        local s=dfhack.world.getCurrentSite()
        assert(s.id==site)
        return s.buildings
    end
    each(work,get,16384,function(b)
        if uint(b.id) and b.site_id==site then
            if byid[b.id]~=nil then byid[b.id]=false
            else byid[b.id]=places[df.abstract_building_type[b:getType()]] or false end
        end
    end)
    return byid,site
end

local function zone_name(b)
    local name=df.civzone_type[b.type]
    if name=='MeetingHall' then name='MeetingArea' end
    return zones[name] and name or 'Unknown'
end

local function floors(data,x,y,z,work)
    local index,area,all={},0,{}
    for _,b in ipairs(data.buildings) do
        area=area+b.width*b.height*#b.levels
        limit(area<=262144)
        local left,top=x+b.x,y+b.y
        for i,rows in ipairs(b.levels) do
            local layer=z+b.z+i-1
            local n=0
            for _,s in ipairs(rows) do
                if work then work:charge('purpose',#s) end
                local _,count=s:gsub('o','')
                n=n+count
            end
            local f={target=b.uses,i=i,rows=rows,total=n,n=0,seen={},
                left=left,top=top,right=left+b.width-1,bottom=top+b.height-1}
            all[#all+1]=f
            local bucket=index[layer] or {}
            index[layer]=bucket
            bucket[#bucket+1]=f
        end
    end
    return index,all
end

local function collect(data,x,y,z,work)
    local host,api=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local index,all=floors(data,x,y,z,work)
    local ids,site
    local cache=work or {cache={}}
    local comparisons,cells=0,0
    local function block(tx,ty,tz)
        local k=(tz<<32)|((tx//16)<<16)|(ty//16)
        if cache.cache[k]==nil then
            if work then
                work:charge('purpose',256)
                work.blocks=work.blocks+1
            end
            cache.cache[k]=host.tile_block(tx,ty,tz) or false
        end
        return cache.cache[k]
    end
    local function valid(b,kind,station)
        if not kind then return active(b) end
        return api.kind(b)==df.building_type[kind]
            and (not station or (api.is_actual(b) and api.complete(b)))
    end
    -- One row within one 16x16 map block. Re-read both the block and
    -- the actual footprint on the same tick, including irregular holes.
    local function segment(f,c,row,x1,x2,ty)
        if work then work:charge('purpose',2*(x2-x1+1)) end
        local tile=block(x1,ty,c.z)
        if not tile then return end
        local b=c.get()[c.i]
        assert(b and b.id==c.id and b.z==c.z and valid(b,c.kind,c.station))
        if not c.kind then
            assert(b.type==c.type and b.site_id==c.site and b.location_id==c.location)
        elseif c.station then assert(b.centerx==x1 and b.centery==ty) end
        for tx=x1,x2 do
            local d=tile.designation[tx%16][ty%16]
            if row:byte(tx-f.left+1)==111 and (d.hidden==false or d.hidden==0) and d.flow_size==0
                and api.contains(b,tx,ty) and (not c.station or api.at(tx,ty,c.z)==b) then
                if not f.name then f.name=c.name
                elseif f.name~=c.name then f.name='Unknown' end
                if c.station then f.station=true;return end
                local k=(tx<<16)|ty
                if not f.seen[k] then f.seen[k]=true;f.n=f.n+1 end
            end
        end
    end
    local function overlap(f,c,x1,y1,x2,y2)
        cells=cells+(x2-x1+1)*(y2-y1+1)
        limit(cells<=65536)
        for ty=y1,y2 do
            local row=f.rows[ty-f.top+1]
            local tx=x1
            while tx<=x2 do
                local last=math.min(x2,tx|15)
                if row:sub(tx-f.left+1,last-f.left+1):find('o',1,true) then
                    segment(f,c,row,tx,last,ty)
                elseif work then work:charge('purpose',last-tx+1) end
                tx=last+1
            end
        end
    end
    local function visit(vector,kind,station)
        local function get() return df.global.world.buildings.other[vector] end
        if not get() then return end
        local pending={}
        each(work,get,8192,function(b,i)
            if not index[b.z] or not valid(b,kind,station) then return end
            local c={get=get,i=i,id=b.id,z=b.z,kind=kind,station=station,name=kind,
                left=b.x1,top=b.y1,right=b.x2,bottom=b.y2}
            if station then
                c.left,c.right,c.top,c.bottom=b.centerx,b.centerx,b.centery,b.centery
            elseif not kind then
                c.type,c.site,c.location,c.name=b.type,b.site_id,b.location_id,zone_name(b)
            end
            pending[#pending+1]=c
        end)
        for _,c in ipairs(pending) do
            local bucket=index[c.z]
            comparisons=comparisons+#bucket
            limit(comparisons<=262144)
            for i,f in ipairs(bucket) do
                if work and (i-1)%128==0 then work:charge('purpose',2*math.min(128,#bucket-i+1)) end
                if c.left<=f.right and c.right>=f.left and c.top<=f.bottom and c.bottom>=f.top then
                    if uint(c.location) then
                        if not ids then ids,site=locations(work) end
                        c.name=(site and site==c.site and ids[c.location]) or 'Unknown'
                    end
                    overlap(f,c,math.max(c.left,f.left),math.max(c.top,f.top),
                        math.min(c.right,f.right),math.min(c.bottom,f.bottom))
                end
            end
        end
    end
    visit('ACTIVITY_ZONE')
    visit('STOCKPILE','Stockpile')
    visit('WORKSHOP_ANY','Workshop',true)
    visit('FURNACE_ANY','Furnace',true)
    -- Never resolve ties by list order or assign a whole room from a sliver
    -- of an adjacent zone. A completed station has a unique physical anchor.
    for _,f in ipairs(all) do
        if f.name and (f.station or f.n*2>f.total) then f.target[f.i]=f.name end
    end
end

function annotate(data,x,y,z,work)
    if type(data)~='table' or data.format~='aw-fort-1' or type(data.buildings)~='table'
        or #data.buildings>512 then return nil,'invalid_layout' end
    for _,b in ipairs(data.buildings) do
        b.uses={}
        for i=1,#b.levels do b.uses[i]='Unknown' end
    end
    local ok,err=pcall(collect,data,x,y,z,work)
    if not ok then return data,err=='purpose_limit' and err or 'purpose_unavailable' end
    return data
end
