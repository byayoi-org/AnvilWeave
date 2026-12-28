--@ module=true
-- Format 10: envelopes, roof surfaces, wall openings and condition cues.
-- The only history is scalar durability readings and emitted tile stamps.
local function uint(n) return type(n)=='number' and math.tointeger(n) and n>=0 end
local function on(b) return b==true or b==1 end
local function off(b) return b==false or b==0 end
local function key(x,y) return (x<<16)|y end
local function adjacent(k,i)
    if i==1 then return k%65536>0 and k-1 or -1 end
    if i==2 then return k+65536 end
    if i==3 then return k%65536<65535 and k+1 or -1 end
    return k-65536
end
local function mask(set,k)
    local m=0
    for i=1,4 do if set[adjacent(k,i)] then m=m|(1<<(i-1)) end end
    return tostring(m)
end
local solid={W=true,F=true,G=true}
local masonry={W=true,F=true}
local devices={Door=true,Floodgate=true}
local designs={TradeDepot=true,Workshop=true,Furnace=true,Door=true,Floodgate=true}
local moving={opening=true,closing=true,breaking=true,repairing=true}
local fields={
    layout={'size','shape'},pitch={'size','shape'},banner={'size','shape','at'},
    wall={'mask'},battlement={'mask'},roof={'mask'},gate={'axis','state'},
    tier={'part'},condition={'state'},floor={'size','level'},cap={'size'},
}
local accepted={
    gate={closed=true,open=true,opening=true,closing=true},
    tier={base=true,middle=true,top=true},
    condition={damaged=true,critical=true,breaking=true,repairing=true},
}
local visibility='auto'
function roof_mode(mode)
    if mode~=nil then
        if mode~='hide' and mode~='auto' then return nil,'invalid_roof_mode' end
        visibility=mode
    end
    return visibility
end

-- A footprint is a tightly cropped, row-major bit mask. Bit 3 of
-- the first nibble is the north-west cell. Empty padding is significant.
local function footprint(w,h,hex)
    local length=w*h
    if #hex~=(length+3)//4 or hex:find('[^0-9a-f]') then return end
    local cells,points,edges={},{},{}
    local west,north,east,south=false,false,false,false
    for i=0,#hex*4-1 do
        local n=tonumber(hex:sub(i//4+1,i//4+1),16)
        if n&(8>>(i%4))~=0 then
            if i>=length then return end
            local x,y=i%w,i//w
            local p={dx=x,dy=y,offset=key(x,y)}
            points[#points+1],cells[p.offset]=p,p
            west,north=west or x==0,north or y==0
            east,south=east or x==w-1,south or y==h-1
        end
    end
    if not (west and north and east and south) then return end
    for _,p in ipairs(points) do
        for col=-1,1 do for row=-1,1 do
            if not cells[p.offset+col*65536+row] then p.edge=true end
        end end
        if p.edge then edges[p.offset]=true end
    end
    -- Reject spurious disconnected pixels, including detached strokes.
    local seen={}
    for _,first in ipairs(points) do
        if not seen[first] then
            local queue,inside={first},false
            seen[first]=true
            for _,p in ipairs(queue) do
                if not p.edge then inside=true end
                for d=1,4 do
                    local q=cells[adjacent(p.offset,d)]
                    if q and not seen[q] then seen[q]=true;queue[#queue+1]=q end
                end
            end
            if not inside then return end
        end
    end
    local required,empty={},{}
    for y=0,h-1 do for x=0,w-1 do
        local k=key(x,y)
        if edges[k] then required[#required+1]=k else empty[#empty+1]=k end
    end end
    return {w=w,h=h,edges=edges,points=points,required=required,empty=empty,first=points[1]}
end

local function ward()
    return reqscript('internal/anvilweave/ascii-v1/ward')
end
local function district()
    return reqscript('internal/anvilweave/ascii-v1/district')
end

function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^keep%[([^%[%]]+)%]$')
    if not body then return end
    local r,count={},0
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
        count=count+1
    end
    if r.kind=='ward' then return ward().parse(r,count) end
    if r.kind=='sector' or r.kind=='ridge' or r.kind=='vane' then return district().parse(r,count) end
    local f=fields[r.kind]
    if not f or count~=#f+(r.alpha and 2 or 1) then return end
    for _,name in ipairs(f) do if not r[name] then return end end
    if r.mask then
        if not (r.mask=='0' or r.mask:match('^[1-9]%d?$')) or tonumber(r.mask)>15 then return end
    elseif r.size then
        local w,h=r.size:match('^([1-9]%d?)x([1-9]%d?)$')
        if not w or tonumber(w)<3 or tonumber(w)>16 or tonumber(h)<3 or tonumber(h)>16 then return end
        if r.level and not r.level:match('^[1-8]$') then return end
        r.w,r.h=tonumber(w),tonumber(h)
        if r.shape then
            r.plan=footprint(r.w,r.h,r.shape)
            if not r.plan then return end
            r.plan.label=r.size..'/'..r.shape
            if r.at then
                local x,y=r.at:match('^(%d%d?)x(%d%d?)$')
                if not x or r.at~=tonumber(x)..'x'..tonumber(y) then return end
                r.anchor=key(tonumber(x),tonumber(y))
                if not r.plan.edges[r.anchor] then return end
                -- A banner is one sprite, not an atlas rectangle.
                r.w,r.h=nil,nil
            end
        end
    else
        if not accepted[r.kind][r.state or r.part] then return end
        if r.axis and r.axis~='NS' and r.axis~='EW' then return end
    end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or 255
    if r.alpha>255 then return end
    r.animated=r.kind=='banner' or not not moving[r.state]
    r.key=r[f[1]]..(f[2] and '/'..r[f[2]] or '')..(r.at and '/'..r.at or '')
    return r
end

local function index(spec)
    local out,names,lines,plans={},{},spec.lines or {},{}
    for name in pairs(spec.rules) do names[#names+1]=name end
    table.sort(names,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,name in ipairs(names) do
        local r=parse(name)
        if r and r.kind~='ward' then out.mixed=true end
        if not r or spec.format~=10 then return nil,'unknown_rule',name end
        local n=spec.rules[name]
        if r.w then
            local c=spec.columns
            if not uint(c) or c<r.w or c>65536 or not uint(n) or n%c+r.w>c or n+(r.h-1)*c+r.w-1>65535 then
                return nil,'rectangle_bounds',name
            end
        end
        local list=out[r.kind] or {}
        if list[r.key] then return nil,'duplicate_condition',name end
        list[r.key]={index=spec.selectors and spec.selectors[name] or n,
            opacity=((spec.opacity or 255)*r.alpha+127)//255}
        if r.kind=='ward' and (r.pin or r.style) then
            if r.part=='zone' and n~=0 then return nil,'invalid_ward',name end
            list[r.key].ward=r
        end
        out[r.kind]=list
        if r.district then
            out.groups=out.groups or {}
            district().collect(out.groups,r,name)
        end
        if r.plan then
            local label=r.plan.label
            for _,point in ipairs(r.plan.points) do point.label=label end
            local plan=plans[label]
            if not plan then
                out.plans=out.plans or {}
                if #out.plans>=32 then return nil,'plan_limit',name end
                plan=r.plan
                plans[label]=plan
                out.plans[#out.plans+1]=plan
            end
            if r.anchor then
                plan.banners=plan.banners or {}
                plan.banners[r.anchor]=r.key
            else plan[r.kind]=true end
        end
    end
    if out.ward then
        out.locations=ward().palette(out.ward)
        if out.locations==nil or not ward().valid(out.ward) then return nil,'invalid_ward',names[1] end
    end
    if out.groups then
        local groups,why,key=district().compile(out.groups)
        if not groups then return nil,why,key end
        out.groups=groups
    end
    return out
end

-- Yield only between complete host calls. Geometry, coordinates and counters
-- are ordinary Lua values. The only DF block cache is discarded at each
-- boundary, even if a reader fails. No timer or world object belongs to a job.
local generation=0
local projection
local function progress(w)
    return {phase=w.phase,pending=w.pending,steps=w.steps,budget=w.budget,
        used=(w.spent+255)//256,blocks=w.blocks,entries=w.entries}
end
function projection_status()
    if projection then
        local out={}
        for k,v in pairs(projection) do out[k]=v end
        return out
    end
    return {phase='idle',pending=false,steps=0,budget=0,used=0,blocks=0,entries=0}
end
function cancel_jobs()
    generation=generation+1
    projection=nil
end

local checkpoint={}
local function charge(w,phase,cells)
    w.phase=phase
    if w.spent+cells>w.budget*256 then coroutine.yield(checkpoint) end
    w.spent=w.spent+cells
end
local function sliced(budget,run)
    local w={budget=budget,steps=0,charge=charge,generation=generation}
    w.thread=coroutine.create(run)
    return w
end
local function resume(w)
    w.spent,w.blocks,w.entries,w.steps,w.cache=0,0,0,w.steps+1,{}
    local ok,a,b,c=coroutine.resume(w.thread,w)
    w.cache=nil
    -- A host or third-party callback is never allowed to suspend this job
    -- on its own, e.g. while it holds a tile or a building reference.
    local suspended=ok and coroutine.status(w.thread)=='suspended'
    w.pending=suspended and a==checkpoint
    if w.pending then return nil,'pending' end
    w.thread=nil
    if not ok or suspended then
        w.phase='host_error'
        return nil,w.phase
    end
    w.phase=a and 'done' or b or 'host_error'
    return a,b,c
end

-- A DF vector may move on any game tick. Resolve it again after every
-- checkpoint. Lua fixture arrays start at 1, DF vectors start at 0.
local function span(get,visit,count,i,n)
    local v=get()
    if not v or #v~=count then return false end
    local start=v[0] and i or i+1
    for j=start,start+n-1 do visit(v[j]) end
    return true
end
local function each(get,visit,count,w)
    if not w then
        for _,v in ipairs(get()) do visit(v) end
        return true
    end
    for i=0,count-1,128 do
        local n=math.min(128,count-i)
        charge(w,'index',n*2)
        w.entries=w.entries+n
        if not span(get,visit,count,i,n) then return false end
    end
    return true
end

local function gate(b,t)
    if t=='Door' then
        local c=b.door_flags.closed
        return on(c) and 'closed' or off(c) and 'open'
    end
    local f=b.gate_flags
    if on(f.opening) and off(f.closing) then return 'opening' end
    if on(f.closing) and off(f.opening) then return 'closing' end
    if off(f.opening) and off(f.closing) then return on(f.closed) and 'closed' or off(f.closed) and 'open' end
end
local function inside(v,x,y)
    return x>=v.x1 and y>=v.y1 and x<=v.x2 and y<=v.y2
end
-- Hosts with typed door vectors avoid running virtual type lookups on
-- unrelated workshops, stockpiles, and every tile under construction.
local function gate_index()
    local other=df.global.world.buildings.other
    return other.DOOR,other.FLOODGATE
end
local function gate_counts()
    local doors,water=gate_index()
    return #doors,#water
end
local function floods() return select(2,gate_index()) end
local function structures(api,v,a,gates_only,all_levels,work)
    local get,n,m=api.all,nil,0
    if gates_only then
        local ok,doors,water=pcall(gate_counts)
        if ok then get,n,m=gate_index,doors,water end
    end
    n=n or #get()
    if n+m>65536 then return end
    local gates,health,doors={},{},all_levels and {}
    local function sample(b)
        local z=b.z
        if not all_levels and (z<v.z-8 or z>v.z+3) then return end
        local t=df.building_type[api.kind(b)]
        if not devices[t] and not (not gates_only and z==v.z and designs[t]) then return end
        local x,y=b.centerx,b.centery
        if not (uint(b.id) and inside(a,x,y) and api.is_actual(b) and api.complete(b)
            and api.contains(b,x,y) and api.at(x,y,z)==b) then return end
        local k=key(x,y)
        if devices[t] then
            local state=gate(b,t)
            gates[(z<<32)|k]=state or nil
            if doors and state and t=='Door' then
                doors[z]=doors[z] or {}
                doors[z][k]=true
            end
        end
        if not gates_only and z==v.z and inside(v,x,y) then
            local d=b.design
            if d and uint(d.hitpoints) and uint(d.max_hitpoints) and d.max_hitpoints>0 and d.hitpoints<=d.max_hitpoints then
                health[k]={id=b.id,kind=t,z=z,hp=d.hitpoints,maximum=d.max_hitpoints}
            end
        end
    end
    local function visit(b) pcall(sample,b) end
    if not each(get,visit,n,work) or m>0 and not each(floods,visit,m,work) then return end
    return gates,health,doors
end

local function fires() return df.global.world.event.fires end
local function fire_index(v,work)
    local n=#fires()
    if n>65536 then return end
    local fire={}
    local function visit(f)
        local p=f.pos
        if f.timer>0 and (not v or p.z>=v.z-8 and p.z<=v.z+3) then
            fire[(p.z<<32)|key(p.x,p.y)]=true
        end
    end
    if each(fires,visit,n,work) then return fire end
end

local function survey(host,v,a,depth,gates,fire,work)
    fire=fire or fire_index(v,work)
    if not fire then return end
    local cache,blocks={},{}
    local function block(x,y,z)
        local id=(z<<32)|key(x//16,y//16)
        if work then
            if work.cache[id]~=nil then return work.cache[id] end
            charge(work,'blocks',256)
            work.blocks=work.blocks+1
            work.cache[id]=host.tile_block(x,y,z) or false
            return work.cache[id]
        end
        if blocks[id]==nil then blocks[id]=host.tile_block(x,y,z) or false end
        return blocks[id]
    end
    local function kind(n)
        if cache[n]==nil then
            local t=df.tiletype.attrs[n]
            local m=t and df.tiletype_material[t.material]
            local shape=t and df.tiletype_shape[t.shape]
            cache[n]=m and m~='TREE' and df.tiletype[n]~='Fire' and
                (shape=='WALL' and m=='CONSTRUCTION' and 'W' or shape=='FORTIFICATION' and 'F'
                or shape=='FLOOR' and (m=='CONSTRUCTION' and 'c' or 'i')) or false
        end
        return cache[n]
    end
    local function read(n,des,z,k)
        local id=(z<<32)|k
        if not off(des.hidden) or des.flow_size~=0 or fire[id] then return end
        local t=kind(n)
        if (t=='c' or t=='i') and gates[id] then return 'G' end
        return t
    end
    local function plane(z,below,lazy)
        local grid,frame={},{}
        if z<0 or z>=depth then return grid,frame end
        local function floor(k,t,o,d)
            if o.building~=0 or not off(o.item) then t='p'
            elseif t=='c' and on(d.outside) then t='r' end
            grid[k]=t
        end
        for bx=a.x1//16,a.x2//16 do for by=a.y1//16,a.y2//16 do
            local b=block(bx*16,by*16,z)
            if b then
                local y0,y1=math.max(a.y1,16*by),math.min(a.y2,16*by+15)
                for x=math.max(a.x1,16*bx),math.min(a.x2,16*bx+15) do
                    local ts=b.tiletype[x%16]
                    for y=y0,y1 do
                        local j=y%16
                        local n=ts[j]
                        -- Lazy scans need only wall candidates here. Query
                        -- known gates separately instead of hashing every
                        -- empty halo cell in the map against a sparse set.
                        local shape=cache[n]
                        if shape==nil then shape=kind(n) end
                        if shape and (masonry[shape] or not lazy and (z==v.z or gates[(z<<32)|key(x,y)])) then
                            local k=key(x,y)
                            local d=b.designation[x%16][j]
                            local t=read(n,d,z,k)
                            if solid[t] then
                                frame[k]=true
                                grid[k]=t
                            elseif t and z==v.z and not lazy then
                                floor(k,t,b.occupancy[x%16][j],d)
                            end
                        end
                    end
                end
            end
        end end
        if lazy then
            for id in pairs(gates) do
                if id>>32==z then
                    local k=id&0xffffffff
                    local x,y=k>>16,k%65536
                    local b=block(x,y,z)
                    if b and inside(a,x,y) then
                        local i,j=x%16,y%16
                        local t=read(b.tiletype[i][j],b.designation[i][j],z,k)
                        if t=='G' then frame[k],grid[k]=true,t end
                    end
                end
            end
            local function sample(k)
                if grid[k] then return grid[k] end
                local x,y=k>>16,k%65536
                local b=block(x,y,z)
                if not b then return end
                local i,j=x%16,y%16
                local d=b.designation[i][j]
                local t=read(b.tiletype[i][j],d,z,k)
                if t then
                    if below then grid[k]=t else floor(k,t,b.occupancy[i][j],d) end
                    return grid[k]
                end
            end
            return grid,frame,sample
        end
        return grid,frame
    end
    -- Only sample coordinates needed by a vertical seam or a complete perimeter.
    local function supported(k,z)
        if z<0 or z>=depth then return false end
        local x,y=k>>16,k%65536
        local b=block(x,y,z)
        if not b then return false end
        return solid[read(b.tiletype[x%16][y%16],b.designation[x%16][y%16],z,k)]
    end
    return plane,supported
end

-- A 16-cell halo contains the entire shell and its outside neighbours even
-- at a map edge. An irregular or connected outline keeps its automatic joins.
local function rings(frame,visit)
    local seen={}
    for first in pairs(frame) do
        if not seen[first] then
            local points={first}
            seen[first]=true
            local lo,hi,top,bot=65536,0,65536,0
            for _,k in ipairs(points) do
                local x,y=k>>16,k%65536
                lo,hi,top,bot=math.min(lo,x),math.max(hi,x),math.min(top,y),math.max(bot,y)
                for i=1,4 do
                    local n=adjacent(k,i)
                    if frame[n] and not seen[n] then
                        seen[n]=true
                        points[#points+1]=n
                    end
                end
            end
            local w,h=hi-lo+1,bot-top+1
            if w>=3 and h>=3 and w<=16 and h<=16 and #points==2*w+2*h-4 then
                local complete=true
                for _,k in ipairs(points) do
                    local x,y=k>>16,k%65536
                    if x~=lo and x~=hi and y~=top and y~=bot then complete=false;break end
                end
                if complete then visit(lo,top,w,h,points) end
            end
        end
    end
end

local function partitions(r,frame,lower,supported,z)
    local floors,caps,support={},{},{}
    local function fill(dest,x,y,w,h,label,over)
        for i=x,x+w-1 do for j=y,y+h-1 do
            local k=key(i,j)
            if over then support[k]=true end
            -- If complete shells are nested, prefer the smallest enclosing shell.
            if label and (not dest[k] or w*h<dest[k].area) then
                dest[k]={label=label,area=w*h,dx=i-x,dy=j-y,edge=i==x or i==x+w-1 or j==y or j==y+h-1}
            end
        end end
    end
    if r.floor then
        rings(frame,function(x,y,w,h,perimeter)
            local level=1
            while level<=8 do
                local full=true
                for _,k in ipairs(perimeter) do
                    if not (level==1 and lower[k] or level>1 and supported(k,z-level)) then full=false;break end
                end
                if not full then break end
                level=level+1
            end
            local label=w..'x'..h..'/'..level
            if r.floor[label] then fill(floors,x,y,w,h,label) end
        end)
    end
    if r.roof or r.cap then
        rings(lower,function(x,y,w,h)
            local label=w..'x'..h
            fill(caps,x,y,w,h,r.cap and r.cap[label] and label,true)
        end)
    end
    return floors,caps,support
end

local function condition(now,previous,tick)
    if not uint(tick) then return end
    now.tick=tick
    if previous and previous.id==now.id and previous.kind==now.kind and previous.z==now.z
        and previous.maximum==now.maximum and previous.tick and previous.tick<=tick then
        if previous.hp~=now.hp then
            now.motion=previous.hp>now.hp and 'breaking' or 'repairing'
            now.until_tick=tick+12
        elseif previous.until_tick and previous.until_tick>tick then
            now.motion,now.until_tick=previous.motion,previous.until_tick
        end
    end
    if now.hp<now.maximum then return now.motion,now.hp<=now.maximum//3 and 'critical' or 'damaged' end
    return now.motion
end

-- Match complete structures in world space, including detached wings.
-- The survey halo includes a one-tile border even if only a single cell
-- of a 16x16 plan intersects the viewport. Never match at a clipped edge.
local function anchored(plan,frame,origin,x,y,width,height)
    for _,offset in ipairs(plan.required) do if not frame[origin+offset] then return false end end
    for _,offset in ipairs(plan.empty) do if frame[origin+offset] then return false end end
    for _,p in ipairs(plan.points) do
        local k=origin+p.offset
        if p.dx==0 and x>0 and frame[k-65536]
            or p.dx==plan.w-1 and x+plan.w<width and frame[k+65536]
            or p.dy==0 and y>0 and frame[k-1]
            or p.dy==plan.h-1 and y+plan.h<height and frame[k+1] then return false end
    end
    return true
end

local function match_plans(plans,frame,v,w,h,roof)
    local out={}
    if not plans or not next(frame) then return out end
    -- The first occupied cell has neither a northern nor a western neighbour.
    local starts={}
    for k in pairs(frame) do
        if not frame[adjacent(k,1)] and not frame[adjacent(k,4)] then starts[#starts+1]=k end
    end
    for _,plan in ipairs(plans) do
        if (roof and plan.pitch) or (not roof and (plan.layout or plan.banners)) then
            for _,k in ipairs(starts) do
                local x,y=(k>>16)-plan.first.dx,k%65536
                if x>=0 and x+plan.w<=w and y+plan.h<=h and x<=v.x2 and x+plan.w>v.x1 and y<=v.y2 and y+plan.h>v.y1 then
                    local origin=key(x,y)
                    if anchored(plan,frame,origin,x,y,w,h) then
                        for _,p in ipairs(plan.points) do
                            local id=origin+p.offset
                            local prior=out[id]
                            -- First matching plan in declaration order. For repeated
                            -- equal plans, use the smaller world origin on overlaps.
                            if not prior or prior.plan==plan and origin<prior.origin then
                                out[id]={plan=plan,origin=origin,cell=p}
                            end
                        end
                    end
                end
            end
        end
    end
    return out
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local root='internal/anvilweave/'
    local host,api=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local last,history={},{}
    local function project(v,work)
        local w,h,d=host.dimensions()
        if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.y1)
            and uint(v.x2) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
            or v.x2>=w or v.y2>=h or v.z>=d or v.x1>v.x2 or v.y1>v.y2
            or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
        local radius=r.ward and 128 or r.groups and 32 or (r.plans or r.floor or r.cap or r.roof) and 16 or 1
        local area={x1=math.max(v.x1-radius,0),x2=math.min(v.x2+radius,w-1),
            y1=math.max(v.y1-radius,0),y2=math.min(v.y2+radius,h-1)}
        local gates,health=structures(api,v,area,not r.condition,nil,work)
        if not gates then return end
        local plane,supported=survey(host,v,area,d,gates,nil,work)
        if not plane then return end
        local lazy=r.ward and not r.mixed
        local grid,frame,sample=plane(v.z,false,lazy)
        local lower,below,subsample={},{}
        if r.ward and visibility=='auto' then below,lower,subsample=plane(v.z-1,true,true)
        elseif r.groups or r.pitch or r.tier or r.floor or r.roof or r.cap then lower=select(2,plane(v.z-1)) end
        local covered,flags,top,flow,owners,roofOwners,tag,salt
        if r.ward then
            local mod=ward()
            if r.locations then tag,salt=mod.pin,mod.tag_source() end
            covered,flags,top,owners,roofOwners=mod.surfaces(grid,frame,below,lower,visibility=='auto',sample,subsample,v,not not salt,work)
            if sample then for k in pairs(top) do if inside(v,k>>16,k%65536) then sample(k) end end end
            -- Finish the halo first. Only the current viewport can publish
            -- stamps. Read flags, wind and moving units on the commit frame.
            if work then v=work.actual end
            if (r.ward.still or r.locations) and next(flags) then
                flow=reqscript(root..'ascii-v1/wind').flag_reader()
            end
        end
        local sectors,ridges,wind
        if r.groups then
            local mod=district()
            sectors,ridges=mod.project(r.groups,v,w,h,d,frame,lower,supported,visibility=='auto')
            if r.vane and next(sectors) then wind=mod.direction() end
        end
        local floors,caps,cover=partitions(r,frame,lower,supported,v.z)
        local layouts=match_plans(r.plans,frame,v,w,h,false)
        local pitches=visibility=='auto' and match_plans(r.plans,lower,v,w,h,true) or {}
        local roof={}
        if visibility=='auto' and (r.roof or r.cap) then
            for k,c in pairs(grid) do if c=='r' and (lower[k] or cover[k]) then roof[k]=true end end
        end
        local active=df.global.world.units.active
        if #active>32768 then return end
        local faded={}
        local function protect(u)
            local x,y,z=host.unit_position(u)
            if z==v.z and off(u.flags1.caged) and host.is_alive(u) and host.is_active(u)
                and dfhack.units.isVisible(u) then faded[key(x,y)]=true end
        end
        for _,u in ipairs(active) do pcall(protect,u) end
        local stamps,added,n={},{},0
        local function paint(k,pass,kind,label,offset,interior,face)
            local rule=r[kind] and r[kind][label]
            if kind=='ward' and owners then
                local roof=face=='roof'
                local p=(roof and roofOwners or owners)[k]
                if p then
                    if p.style_slot==nil then
                        p.style_slot=r.locations[tag(p.x,p.y,v.z-(roof and 1 or 0),salt)] or false
                    end
                    local loc=p.style_slot
                    if loc then
                        if loc.set then rule=loc.set[label] end
                        local tiles=loc[face]
                        if tiles then rule=tiles[k-key(p.x,p.y)] or rule end
                    end
                end
            end
            if not rule or rule.opacity==0 then return end
            n=n+1
            if n>32768 then error('keep_capacity') end
            local id=(pass<<48)|(v.z<<32)|k
            local index=rule.index+(offset or 0)
            local alpha=math.min(rule.opacity,faded[k] and 60 or interior and 100 or 255)
            local stamp=(index<<8)|alpha
            stamps[id]=stamp
            if last[id]~=stamp then
                added[#added+1]={id='k'..id,x=k>>16,y=k%65536,z=v.z,atlas='art',
                    index=index,layer=spec.layer or 0,keep_pass=pass,opacity=alpha}
            end
        end
        local function whole(k,kind,p,interior)
            paint(k,0,kind,p.label,p.dy*spec.columns+p.dx,interior)
        end
        for k,c in pairs(grid) do
            if inside(v,k>>16,k%65536) then
                local part=sectors and sectors[k]
                local crest=ridges and ridges[k]
                local floor=floors[k]
                local match=layouts[k]
                local layout=match and match.plan.layout
                local banner=match and match.plan.banners and match.plan.banners[match.cell.offset]
                if c=='G' then
                    local axis=masonry[grid[adjacent(k,2)]] and masonry[grid[adjacent(k,4)]] and 'EW'
                        or masonry[grid[adjacent(k,1)]] and masonry[grid[adjacent(k,3)]] and 'NS'
                    if axis then paint(k,0,'gate',axis..'/'..gates[(v.z<<32)|k]) end
                elseif masonry[c] then
                    if part then whole(k,'sector',part)
                    elseif layout then whole(k,'layout',match.cell)
                    elseif covered and covered[k] then paint(k,0,'ward','wall'..mask(frame,k),0,false,'wall')
                    elseif floor and floor.edge then whole(k,'floor',floor)
                    else
                        paint(k,0,c=='W' and 'wall' or 'battlement',mask(frame,k))
                        if r.tier and not banner then
                            local up,down=supported(k,v.z+1),lower[k]
                            if up or down then paint(k,1,'tier',up and (down and 'middle' or 'base') or 'top') end
                        end
                    end
                    if part then
                        if part.flag then paint(k,1,'vane',part.flag[wind]) end
                    elseif banner then paint(k,1,'banner',banner)
                    elseif flow and flags[k] and not layout then paint(k,1,'ward',flow(k>>16,k%65536,v.z),0,false,'flag') end
                elseif c~='p' and not faded[k] then
                    if part then whole(k,'sector',part,true)
                    elseif crest and c=='r' then paint(k,0,'ridge',crest.roof,crest.y*spec.columns+crest.x)
                    elseif layout then whole(k,'layout',match.cell,true)
                    elseif c=='r' and pitches[k] then whole(k,'pitch',pitches[k].cell)
                    elseif covered and covered[k] then paint(k,0,'ward','floor',0,true,'floor')
                    elseif top and top[k] and c=='r' then paint(k,0,'ward','roof'..mask(top,k),0,false,'roof')
                    elseif floor then whole(k,'floor',floor,true)
                    elseif roof[k] then
                        if caps[k] then whole(k,'cap',caps[k]) else paint(k,0,'roof',mask(roof,k)) end
                    end
                end
            end
        end
        local observed={}
        if r.condition then
            local tick=df.global.world.frame_counter
            for k,item in pairs(health) do
                if grid[k] and not masonry[grid[k]] then
                    local cue,grade=condition(item,history[k],tick)
                    observed[k]=item
                    paint(k,2,'condition',r.condition[cue] and cue or grade)
                end
            end
        end
        return stamps,added,observed
    end
    -- Full live viewports include dimensions. Preserve synchronous direct
    -- projections, mixed keep rules and small maps. A small pan can finish
    -- within the same overscan area without resampling a whole new halo.
    local job,epoch=nil,generation
    local function run(work) return project(work.region,work) end
    local function step(v)
        local w,h,z=v.map_w,v.map_h,v.z
        local a=job and job.region
        if not a or job.roofs~=visibility or a.z~=z
            or w~=job.width or h~=job.height or v.depth~=job.depth
            or v.x1<a.x1 or v.x2>a.x2 or v.y1<a.y1 or v.y2>a.y2 then
            job=sliced(128,run)
            job.width,job.height,job.depth,job.roofs=w,h,v.depth,visibility
            local pad=(v.x2-v.x1+17)*(v.y2-v.y1+17)<=65536 and 8 or 0
            job.region={x1=math.max(0,v.x1-pad),x2=math.min(w-1,v.x2+pad),
                y1=math.max(0,v.y1-pad),y2=math.min(h-1,v.y2+pad),z=z}
        end
        job.actual={x1=v.x1,y1=v.y1,x2=v.x2,y2=v.y2,z=z}
        local now,added,observed=resume(job)
        projection=progress(job)
        if job.pending then return end
        job=nil
        return true,now,added,observed
    end
    return function(v)
        local ok,now,added,observed
        if epoch~=generation then
            -- Old layers are released on unload. Even the same coordinates
            -- in a reloaded fortress must send a complete first batch.
            job,last,history,epoch=nil,{},{},generation
        end
        if r.ward and not r.mixed and type(v)=='table' and uint(v.map_w) and uint(v.map_h)
            and v.map_w*v.map_h>16384 and uint(v.x1) and uint(v.x2) and uint(v.y1) and uint(v.y2)
            and v.x1<=v.x2 and v.y1<=v.y2 and v.x2<v.map_w and v.y2<v.map_h then
            ok,now,added,observed=step(v)
            if not ok then return end
        else
            job=nil
            ok,now,added,observed=pcall(project,v)
        end
        if not ok or not now then now,added,observed={},{},{} end
        local removed={}
        for id in pairs(last) do if not now[id] then removed[#removed+1]='k'..id end end
        last,history=now,observed
        if #added>0 or #removed>0 then return added,removed end
    end
end

-- Explicit one-shot survey. Do not retain host objects or install a timer.
function inspect_layout(x,y,z,width,height,levels)
    if not (uint(x) and uint(y) and uint(z) and uint(width) and uint(height) and uint(levels))
        or width<3 or width>32 or height<3 or height>32 or levels<1 or levels>4 then return nil,'invalid_area' end
    local base='internal/anvilweave/'
    local host,api=reqscript(base..'hosts'),reqscript(base..'host-buildings')
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d)) or x>w-width or y>h-height or z>d-levels then return nil,'out_of_map' end
    local view={x1=x,y1=y,x2=x+width-1,y2=y+height-1,z=z}
    local area={x1=math.max(0,x-1),y1=math.max(0,y-1),x2=math.min(w-1,x+width),y2=math.min(h-1,y+height)}
    return district().extract(view,levels,function(i)
        view.z=z+i-1
        local gates=structures(api,view,area,true)
        if gates then
            local plane=survey(host,view,area,d,gates)
            if plane then return plane(view.z) end
        end
    end)
end

-- Explicit export, never an automatic per-frame sweep. Use the construction
-- index only to identify candidate levels. Every exported cell must pass
-- the same visibility and material filters as the live projector.
local function constructions() return df.construction.get_vector() end
local function scan(work)
    local root='internal/anvilweave/'
    local host,api=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d)) or w>1024 or h>1024 or d>1024 then return nil,'scan_limit' end
    if not constructions() then return nil,'no_map' end
    local count=#constructions()
    if count>524288 then return nil,'scan_limit' end
    local bounds={}
    local function visit(c)
        local p=c.pos
        local x,y,z=p.x,p.y,p.z
        if uint(x) and uint(y) and uint(z) and x<w and y<h and z<d then
            local a=bounds[z] or {x1=w,y1=h,x2=0,y2=0,z=z}
            a.x1,a.x2=math.min(x,a.x1),math.max(x,a.x2)
            a.y1,a.y2=math.min(y,a.y1),math.max(y,a.y2)
            bounds[z]=a
        end
    end
    if not each(constructions,visit,count,work) then return nil,'stale_scan' end
    local levels,area,used={},0,0
    local mod=ward()
    local gates,_,doors=structures(api,{z=0},{x1=0,y1=0,x2=w-1,y2=h-1},true,true,work)
    local fire=fire_index(nil,work)
    if not gates or not fire then return nil,'no_map' end
    for z,a in pairs(bounds) do
        a.x1,a.y1=math.max(0,a.x1-1),math.max(0,a.y1-1)
        a.x2,a.y2=math.min(w-1,a.x2+1),math.min(h-1,a.y2+1)
        area=area+(a.x2-a.x1+1)*(a.y2-a.y1+1)
        if area>8388608 then return nil,'scan_limit' end
        local plane=survey(host,a,a,d,gates,fire,work)
        if not plane then return nil,'no_map' end
        local grid,frame,sample=plane(z,true,true)
        local parts,reason=mod.split(grid,frame,sample,nil,work)
        if not parts then return nil,reason end
        for _,p in ipairs(parts) do
            used=used+(p.right-p.x+1)*(p.bottom-p.y+1)
            if used>262144 then return nil,'scan_limit' end
        end
        if #parts>0 then levels[z]=parts end
    end
    return mod.export(levels,doors,work)
end

function scan_fort() return scan() end

-- The caller drives one step per frame. No partial layouts are observable.
-- Bind at creation rather than first use so a dormant handle cannot follow a
-- save switch. 'cancel_jobs' also invalidates a reload of the same fortress.
local function signature()
    local host=reqscript('internal/anvilweave/hosts')
    local w,h,d=host.dimensions()
    local list=constructions()
    if not (w and h and d and list) then return end
    return table.concat({w,h,d,#list,tostring(ward().tag_source())},'/')
end

function scan_job(opts)
    if opts~=nil and type(opts)~='table' then return nil,'invalid_budget' end
    local budget=opts and rawget(opts,'blocks_per_step')
    if budget==nil then budget=32 end
    if not uint(budget) or budget<1 or budget>512 then return nil,'invalid_budget' end
    local ok,stamp=pcall(signature)
    if not ok or not stamp then return nil,'no_map' end
    local w=sliced(budget,scan)
    w.spent,w.blocks,w.entries=0,0,0
    local job={}
    local function stop(phase)
        w.thread,w.pending,w.phase=nil,false,phase
    end
    function job:cancel()
        if w.thread then stop('cancelled') end
        return true
    end
    function job:step()
        if w.generation~=generation then stop('stale_scan') end
        if w.thread then
            local valid,current=pcall(signature)
            if not valid or current~=stamp then stop('stale_scan') end
        end
        if not w.thread then return nil,w.phase,progress(w) end
        local layout,reason,origin=resume(w)
        return layout,reason,progress(w),origin
    end
    return job
end
