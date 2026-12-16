-- Map reads are bounded and never allocate DF blocks or retain a DF object.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local host_time=reqscript('internal/anvilweave/host-time')
local host_api=reqscript('internal/anvilweave/hosts')
local copy=reqscript('internal/anvilweave/queries').copySnapshot
local interval,budget,soft_ms=5,64,3
local query_limit,watch_limit=256,65536
local function tick() return host_time.tick() end
local function integer(n,lo,hi)
    return type(n)=='number' and math.tointeger(n) and n>=lo and n<=hi
end
local function valid(x,y,z)
    return integer(x,0,32767) and integer(y,0,32767) and integer(z,0,32767)
        and host_api.valid_tile(x,y,z)
end
local function position(p)
    assert((type(p)=='table' or type(p)=='userdata' and df.coord:is_instance(p))
        and valid(p.x,p.y,p.z),'expected a valid map position')
    return {x=math.tointeger(p.x),y=math.tointeger(p.y),z=math.tointeger(p.z)}
end
function around(center,radius,z_range)
    local p=position(center)
    if z_range==nil then z_range=0 end
    assert(integer(radius,0,32767) and integer(z_range,0,32767),'invalid area radius')
    local w,h,n=host_api.dimensions()
    return {x1=math.max(0,p.x-radius),y1=math.max(0,p.y-radius),z1=math.max(0,p.z-z_range),
        x2=math.min(w-1,p.x+radius),y2=math.min(h-1,p.y+radius),z2=math.min(n-1,p.z+z_range)}
end
local function bounds(p,limit)
    if type(p)~='table' or p.x~=nil then p=around(p,0) end
    assert(valid(p.x1,p.y1,p.z1) and valid(p.x2,p.y2,p.z2)
        and p.x2>=p.x1 and p.y2>=p.y1 and p.z2>=p.z1,'expected ordered area corners inside the map')
    local a={}
    for _,key in ipairs{'x1','y1','z1','x2','y2','z2'} do a[key]=math.tointeger(p[key]) end
    local total=(a.x2-a.x1+1)*(a.y2-a.y1+1)*(a.z2-a.z1+1)
    assert(total<=limit,('area exceeds %d tiles%s'):format(limit,
        limit==query_limit and ', use watchArea for a sliced scan' or ''))
    return a,total
end
local function point(a,index)
    local w=a.x2-a.x1+1
    local h=a.y2-a.y1+1
    return a.x1+index%w,a.y1+(index//w)%h,a.z1+index//w//h
end

-- The cursor is optional. Views can extend beyond the map at low zoom.
function focus()
    local gui=host_ui.dwarfmode()
    local p=gui.getCursorPos()
    if p and valid(p.x,p.y,p.z) then return position(p) end
    local v=gui.Viewport.get()
    local w,h=host_api.dimensions()
    return position{x=math.max(0,math.min(w-1,(v.x1+v.x2)//2)),
        y=math.max(0,math.min(h-1,(v.y1+v.y2)//2)),z=v.z}
end

-- One compact value per sampled tile. False denotes an unallocated block,
-- the empty string a hidden tile. No terrain details are read behind fog.
local fmt='<i4i4i4BB'
local function read(x,y,z)
    local b=host_api.tile_block(x,y,z)
    if not b then return false end
    local i,j=x%16,y%16
    local d=b.designation[i][j]
    if d.hidden then return '' end
    local depth=d.flow_size
    -- liquid_type is exposed as a bit by some DFHack versions.
    local magma=depth>0 and (d.liquid_type==true or d.liquid_type==df.tile_liquid.Magma)
    local flags=(magma and 1 or 0)+(d.light and 2 or 0)+(d.outside and 4 or 0)+(d.subterranean and 8 or 0)
    return string.pack(fmt,b.tiletype[i][j],b.temperature_1[i][j],d.dig,depth,flags)
end
local function decode(raw,x,y,z)
    if not raw then return nil end
    local s={pos={x=x,y=y,z=z},visible=raw~=''}
    if not s.visible then return s end
    local t,temp,dig,depth,flags=string.unpack(fmt,raw)
    local attr=df.tiletype.attrs[t]
    s.tiletype=df.tiletype[t]
    s.shape=df.tiletype_shape[attr.shape]
    s.material=df.tiletype_material[attr.material]
    s.special=df.tiletype_special[attr.special]
    s.temperature=temp
    s.dig=df.tile_dig_designation[dig]
    s.depth=depth
    s.liquid=depth==0 and 'dry' or (flags&1~=0 and 'magma' or 'water')
    s.light,s.outside,s.subterranean=flags&2~=0,flags&4~=0,flags&8~=0
    return s
end

local fields={shape=true,material=true,tiletype=true,liquid=true,light=true,
    outside=true,subterranean=true,dig=true,visible=true}
local function filter(spec)
    if spec==nil then return function() return true end end
    assert(type(spec)=='table' and not getmetatable(spec),'expected a tile filter')
    local enums={shape=df.tiletype_shape,material=df.tiletype_material,tiletype=df.tiletype,
        dig=df.tile_dig_designation}
    for k,v in pairs(spec) do
        assert(fields[k],'unknown tile filter '..tostring(k))
        if enums[k] then
            assert(type(v)=='string' and type(enums[k][v])=='number','unknown '..k)
        elseif k=='liquid' then assert(v=='dry' or v=='water' or v=='magma','invalid liquid')
        else assert(type(v)=='boolean','expected boolean '..k) end
    end
    return function(s)
        for k,v in pairs(spec) do if s[k]~=v then return false end end
        return true
    end
end

local names={terrain=true,dig=true,excavated=true,liquid=true,temperature=true,
    outside=true,light=true,subterranean=true,visibility=true,flood=true,magma=true,heat=true}
function watch(area,opts)
    local a,total=bounds(area,watch_limit)
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected area options')
    for k in pairs(opts) do
        assert(k=='changes' or k=='water_at' or k=='heat_at','unknown area option '..tostring(k))
    end
    assert(opts.water_at==nil or integer(opts.water_at,1,7),'water_at must be 1 to 7')
    assert(opts.heat_at==nil or integer(opts.heat_at,0,65535),'invalid heat_at temperature')
    local w={area=a,total=total,water_at=opts.water_at or 4,heat_at=opts.heat_at,events=0,
        id=table.concat({a.x1,a.y1,a.z1,a.x2,a.y2,a.z2},'/')}
    if opts.changes~=nil then
        local list=opts.changes
        assert(type(list)=='table' and not getmetatable(list) and #list>0,'expected change names')
        w.select={}
        local n=0
        for k,v in pairs(list) do
            assert(integer(k,1,#list) and names[v],'invalid area change')
            w.select[v]=true
            n=n+1
        end
        assert(n==#list,'expected a dense array of changes')
        assert(not w.select.heat or w.heat_at,'heat requires heat_at')
    end
    return w
end

local function changes(a,b,w)
    local changed,crossings={},{}
    local function cross(key,old,new)
        if old~=new then
            changed[key]=true
            crossings[key]=new and 'rise' or 'fall'
        end
    end
    if not a.visible or not b.visible then
        changed.visibility=true
    else
        if a.tiletype~=b.tiletype then changed.terrain=true end
        if a.liquid~=b.liquid or a.depth~=b.depth then changed.liquid=true end
        for _,k in ipairs{'dig','temperature','outside','light','subterranean'} do
            if a[k]~=b[k] then changed[k]=true end
        end
        -- DF clears the designation when creating the job. Worn walls
        -- provide evidence of mining even when that transition was missed.
        local worn=a.special=='WORN_1' or a.special=='WORN_2' or a.special=='WORN_3'
        local mined=a.shape=='WALL' and (worn or (a.dig and a.dig~='No'))
            and (b.shape=='FLOOR' or b.shape=='RAMP' or b.shape=='STAIR_UP'
                or b.shape=='STAIR_DOWN' or b.shape=='STAIR_UPDOWN' or b.shape=='EMPTY')
        local dug=a.dig=='Channel' and (b.shape=='EMPTY' or b.shape=='RAMP_TOP')
            or a.dig=='DownStair' and b.shape=='STAIR_DOWN'
        if b.dig=='No' and a.shape~=b.shape and (mined or dug) then
            changed.excavated=true
        end
        cross('flood',a.liquid=='water' and a.depth>=w.water_at,b.liquid=='water' and b.depth>=w.water_at)
        cross('magma',a.liquid=='magma',b.liquid=='magma')
        if w.heat_at then cross('heat',a.temperature>=w.heat_at,b.temperature>=w.heat_at) end
    end
    for k in pairs(changed) do
        if not w.select or w.select[k] then return changed,crossings end
    end
end

local function counts()
    return {visible=0,hidden=0,unavailable=0,water=0,magma=0,designated=0,outside=0,
        light=0,subterranean=0}
end
local function tally(c,raw)
    if not raw then c.unavailable=c.unavailable+1;return end
    if raw=='' then c.hidden=c.hidden+1;return end
    c.visible=c.visible+1
    local _,temp,dig,depth,flags=string.unpack(fmt,raw)
    if depth>0 then
        local kind=flags&1~=0 and 'magma' or 'water'
        c[kind]=c[kind]+1
    end
    if dig~=df.tile_dig_designation.No then c.designated=c.designated+1 end
    if flags&2~=0 then c.light=c.light+1 end
    if flags&4~=0 then c.outside=c.outside+1 end
    if flags&8~=0 then c.subterranean=c.subterranean+1 end
    c.min_temp=math.min(c.min_temp or temp,temp)
    c.max_temp=math.max(c.max_temp or temp,temp)
end

function new(ready,batch_for,dispatch,invoke)
    local monitor={}
    local groups,queue,cursor,ticket,slices
    local cache,cache_tick={},nil
    function monitor:invalidate() cache,cache_tick={},nil end
    local function sample(x,y,z)
        local now=tick()
        if cache_tick~=now then cache,cache_tick={},now end
        local key=(z*32768+y)*32768+x
        if cache[key]==nil then cache[key]=read(x,y,z) end
        return cache[key]
    end
    function monitor:tile(p)
        p=position(p)
        return decode(sample(p.x,p.y,p.z),p.x,p.y,p.z)
    end
    function monitor:tiles(area,spec)
        local a,total=bounds(area,query_limit)
        local matches,result=filter(spec),{}
        for i=0,total-1 do
            local x,y,z=point(a,i)
            local s=decode(sample(x,y,z),x,y,z)
            if s and matches(s) then result[#result+1]=s end
        end
        return result
    end
    function monitor:shutdown()
        local old=ticket
        groups,queue,cursor,ticket,slices={},{},1,nil,0
        if old then host_time.cancel(old.id) end
        self:invalidate()
    end
    monitor:shutdown()

    local function visit(g,out)
        local x,y,z=point(g.area,g.index)
        local raw=sample(x,y,z)
        local i=g.index+1
        local before=g.previous[i]
        g.reads=g.reads+1
        local plants=g.plants
        if plants then
            raw=plants:sample(g.partial,raw,x,y,z)
        else
            tally(g.partial,raw)
        end
        g.previous[i]=raw
        if i==g.total then
            g.counts,g.partial=g.partial,plants and plants.counts() or counts()
            g.finished=tick()
            g.passes=g.passes+1
            i=0
        end
        g.index=i
        if plants then
            plants:compare(g,before,raw,out)
            return
        end
        if not before or not raw or raw==before then return end
        local a,b=decode(before,x,y,z),decode(raw,x,y,z)
        for _,entry in ipairs(g.entries) do
            local w=entry.selection
            -- Joining an existing scan still requires one silent read per tile.
            if g.reads-w.since>g.total then
                local delta,crossings=changes(a,b,w)
                if delta then
                    w.events=w.events+1
                    w.last={tick=tick(),pos=b.pos,changes=delta,crossings=crossings}
                    out[#out+1]={entry,{event='tile.change',tick=tick(),pos=b.pos,
                        previous=a,current=b,changes=delta,crossings=crossings}}
                end
            end
        end
    end
    local function scan()
        local start=host_time.milliseconds()
        local left,spent,out=budget,{},{}
        local idle=0
        while left>0 and idle<#queue do
            local g=queue[cursor]
            cursor=cursor%#queue+1
            local n=math.min(g.total-(spent[g] or 0),8,left)
            if n==0 then idle=idle+1 else
                idle=0
                for _=1,n do visit(g,out) end
                spent[g]=(spent[g] or 0)+n
                left=left-n
                if host_time.milliseconds()-start>=soft_ms then break end
            end
        end
        slices=slices+1
        -- Deliver after advancing every cursor. A callback may replace or
        -- remove any watch, including another recipient in this same slice.
        for _,row in ipairs(out) do dispatch(row[2].event,row[2],{row[1]}) end
    end

    local task={owner={id='anvilweave'},label='terrain.sample',fn=scan,retry=true}
    local function arm()
        local token={}
        token.id=assert(host_time.after(interval,'ticks',function()
            if token~=ticket then return end
            ticket=nil
            if not ready() then return monitor:shutdown() end
            invoke(task)
            if #queue>0 and not ticket then arm() end
        end),'AnvilWeave: unable to observe terrain')
        ticket=token
    end
    function monitor:sync()
        local entries={}
        for _,event in ipairs{'tile.change','plant.change'} do
            for _,entry in ipairs(batch_for(event)) do entries[#entries+1]=entry end
        end
        if #entries==0 or not ready() then return self:shutdown() end
        if not ticket then arm() end
        local fresh,ordered={},{}
        local next_group=queue[cursor]
        for _,entry in ipairs(entries) do
            local w=entry.selection
            local g=fresh[w.id]
            if not g then
                g=groups[w.id] or {area=w.area,total=w.total,previous={},plants=w.plants,
                    partial=w.plants and w.plants.counts() or counts(),
                    index=0,reads=0,passes=0}
                g.entries={}
                fresh[w.id]=g
                ordered[#ordered+1]=g
            end
            w.since=w.since or g.reads
            g.entries[#g.entries+1]=entry
        end
        cursor=1
        for i,g in ipairs(ordered) do if g==next_group then cursor=i end end
        groups,queue=fresh,ordered
    end

    function monitor:info(entry)
        if not entry then return nil end
        local w=entry.selection
        local g=groups[w.id]
        return {id=entry.id,area=copy(w.area),total=g.total,index=g.index,passes=g.passes,
            ready=g.reads-w.since>=g.total,finished=g.finished,counts=copy(g.counts),
            events=w.events,last=copy(w.last),water_at=w.water_at,heat_at=w.heat_at}
    end
    function monitor:status(p)
        local x,y,z=host_api.dimensions()
        local result={size={x=x,y=y,z=z},tick=tick(),interval=interval,budget=budget,
            slices=slices,areas=0,watches={}}
        for _,g in ipairs(queue) do if not g.plants then result.areas=result.areas+1 end end
        if p then result.tile=self:tile(p) end
        for _,entry in ipairs(batch_for('tile.change')) do
            result.watches[#result.watches+1]=self:info(entry)
        end
        return result
    end
    return monitor
end

local function yes(v) return v and 'yes' or 'no' end
local function coords(p) return ('(%d,%d,%d)'):format(p.x,p.y,p.z) end

function content(s)
    local size=s.size
    local heading=('%d x %d x %d   %d areas   %d watches'):format(
        size.x,size.y,size.z,s.areas,#s.watches)
    local lines={heading,('Samples  %d   Budget  %d tiles every %d ticks'):format(
        s.slices,s.budget,s.interval)}
    local t=s.tile
    if not t then
        lines[#lines+1]='Tile unavailable.'
    elseif not t.visible then
        lines[#lines+1]='Tile  '..coords(t.pos)..'   Unexplored'
    else
        lines[#lines+1]=('Tile  %s   %s'):format(coords(t.pos),t.tiletype)
        lines[#lines+1]=('Shape  %s   Material  %s   %s'):format(t.shape,t.material,t.special)
        lines[#lines+1]=('Liquid  %s %d/7   Temperature  %d U'):format(t.liquid,t.depth,t.temperature)
        lines[#lines+1]=('Light  %s   Outside  %s   Subterranean  %s'):format(
            yes(t.light),yes(t.outside),yes(t.subterranean))
        lines[#lines+1]='Dig designation  '..t.dig
    end
    local rows={{id='summary',title='Terrain and environment',sub=t and coords(t.pos) or 'Map',
        detail=table.concat(lines,'\n')}}
    for _,w in ipairs(s.watches) do
        local a,c=w.area,w.counts
        local detail={w.id,('(%d,%d,%d) to (%d,%d,%d)'):format(a.x1,a.y1,a.z1,a.x2,a.y2,a.z2),
            ('Completed scans  %d   Next scan  %d / %d'):format(w.passes,w.index,w.total),
            ('Baseline ready  %s   Events  %d'):format(yes(w.ready),w.events)}
        if c then
            detail[#detail+1]=('Visible  %d   Hidden  %d   Unavailable  %d'):format(
                c.visible,c.hidden,c.unavailable)
            detail[#detail+1]=('Water  %d   Magma  %d   Dig orders  %d'):format(
                c.water,c.magma,c.designated)
            detail[#detail+1]=('Light  %d   Outside  %d   Subterranean  %d'):format(
                c.light,c.outside,c.subterranean)
            if c.min_temp then
                detail[#detail+1]=('Temperature  %d to %d U'):format(c.min_temp,c.max_temp)
            end
        end
        if w.last then
            local keys={}
            for k in pairs(w.last.changes) do
                keys[#keys+1]=k..(w.last.crossings[k] and ' '..w.last.crossings[k] or '')
            end
            table.sort(keys)
            detail[#detail+1]=('Last  %s   tick %d\n%s'):format(coords(w.last.pos),w.last.tick,table.concat(keys,', '))
        end
        rows[#rows+1]={id=w.id,title=w.id,sub=w.total..' tiles   '..w.events..' events',
            detail=table.concat(detail,'\n')}
    end
    return rows,heading
end
