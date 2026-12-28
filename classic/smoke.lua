--@ module=true
-- A live native flow is the entire lifetime of a plume. No DF objects,
-- visibility decisions, or independent particle clocks outlive a callback.
local root='internal/anvilweave/'
local kinds={Smoke=true,Mist=true,Steam=true}
local bounds={count={1,8,3},life={2,16,8},wind={-2,2,0},rise={1,3,2},alpha={1,255,180}}
local MAX_FLOWS,MAX_PARTICLES,MAX_ATTEMPTS=8192,1024,2048

function parse(key)
    local body=type(key)=='string' and key:match('^smoke%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-zA-Z0-9%-]+)$')
        if not k or r[k]~=nil then return end
        if k=='kind' then
            if not kinds[v] then return end
        elseif k~='wind' or v~='auto' then
            local b=bounds[k]
            if not b or not v:match('^%-?%d+$') then return end
            local n=tonumber(v)
            if not n or tostring(n)~=v or n<b[1] or n>b[2] then return end
            v=n
        end
        r[k]=v
    end
    if not r.kind then return end
    for k,b in pairs(bounds) do if r[k]==nil then r[k]=b[3] end end
    return r
end

local function uint(n)
    return type(n)=='number' and n>=0 and n<=2147483647 and math.tointeger(n)~=nil
end
local function off(b) return b==false or b==0 end
local function round(n,d) return (2*n+d)//(2*d) end

-- Bake the exact cells touched by a segment between cell centres, including
-- both neighbours at every corner crossing. Bounds are three cells per axis.
local paths={}
local function path(x,y)
    local key=x*16+y
    if paths[key] then return paths[key] end
    local sx,sy=x<0 and -1 or 1,y<0 and -1 or 1
    local w,h=math.abs(x),math.abs(y)
    local i,j,cells=0,0,{}
    local function add(a,b)
        cells[#cells+1]=a*sx
        cells[#cells+1]=b*sy
    end
    while i<w or j<h do
        local d=(2*i+1)*h-(2*j+1)*w
        if d==0 then add(i+1,j);add(i,j+1) end
        if d<=0 then i=i+1 end
        if d>=0 then j=j+1 end
        add(i,j)
    end
    paths[key]=cells
    return cells
end

local function trajectory(r,opacity,wind)
    local base=round(r.alpha*opacity,255)
    local poses={}
    for drift=-8,8 do
        local frames={}
        poses[drift]=frames
        for age=0,r.life-1 do
            local x=round((wind*16+drift)*age,r.life)
            local y=round(-16*r.rise*age,r.life)
            local cx,cy=(x+8)//16,(y+8)//16
            local dx,dy=x-16*cx,y-16*cy
            local nx,ny=cx+(dx<0 and -1 or 1),cy+(dy<0 and -1 or 1)
            frames[age]={x=cx,y=cy,dx=dx,dy=dy,alpha=round(base*(r.life-age),r.life),
                center=path(cx,cy),horizontal=dx~=0 and path(nx,cy),
                vertical=dy~=0 and path(cx,ny),corner=dx~=0 and dy~=0 and path(nx,ny)}
        end
    end
    return poses
end

local function clip(visible,x,y,p)
    local function clear(cells)
        if not cells then return false end
        for i=1,#cells,2 do
            if not visible(x+cells[i],y+cells[i+1]) then return false end
        end
        return true
    end
    if not clear(p.center) then return end
    local h,v=clear(p.horizontal),clear(p.vertical)
    return (h and 0 or 1) | (v and 0 or 2) | (h and v and clear(p.corner) and 0 or 4)
end

local function collect(host,plans,v)
    local blocks,lists,cache={},{},{}
    local function visible(x,y)
        if x<v.x1 or x>v.x2 or y<v.y1 or y>v.y2 then return false end
        local id=x*65536+y
        if cache[id]==nil then
            local block=blocks[x//16*4096+y//16]
            cache[id]=block and off(block.designation[x%16][y%16].hidden) or false
        end
        return cache[id]
    end
    for bx=v.x1//16,v.x2//16 do
        for by=v.y1//16,v.y2//16 do
            local block=host.tile_block(bx*16,by*16,v.z)
            local k=bx*4096+by
            blocks[k]=block
            local list=block and block.flows
            if list and #list>0 then lists[#lists+1]={list=list,size=#list,k=k} end
        end
    end
    -- Small lists first. Split the remaining inspection allowance among
    -- dense blocks so a single overloaded block cannot starve its neighbours.
    table.sort(lists,function(a,b)
        if a.size~=b.size then return a.size<b.size end
        return a.k<b.k
    end)
    local sources,order={},{}
    local function read(f,k)
        local r=plans[f.type]
        if not r or not off(f.flags.DEAD) then return end
        local p,level=f.pos,f.density
        if not uint(level) or level==0 or p.z~=v.z then return end
        local x,y=p.x,p.y
        if not uint(x) or not uint(y) or x//16*4096+y//16~=k or not visible(x,y) then return end
        local id=x*65536+y
        local old=sources[id]
        if old then
            if level>old.level or level==old.level and r.order<old.r.order then
                old.r,old.level=r,level
            end
        else
            local seed=((x*73856093) ~ (y*19349663) ~ (v.z*83492791)) & 0x7fffffff
            sources[id]={x=x,y=y,seed=seed,r=r,level=level}
            order[#order+1]=(seed<<32) | id
        end
    end
    local left=MAX_FLOWS
    for i,b in ipairs(lists) do
        local quota=left//(#lists-i+1)
        for _,f in ipairs(b.list) do
            pcall(read,f,b.k)
            left,quota=left-1,quota-1
            if quota==0 then break end
        end
    end
    table.sort(order)
    -- Check shelter only for outdoor wind. Legacy numeric rules retain
    -- their visibility-only paths and never need an exposure field.
    local sky={}
    local function outside(x,y)
        if not visible(x,y) then return false end
        local id=x*65536+y
        if sky[id]==nil then
            local block=blocks[x//16*4096+y//16]
            local b=block.designation[x%16][y%16].outside
            sky[id]=b==true or b==1
        end
        return sky[id]
    end
    return sources,order,visible,outside
end

local function project(host,clock,plans,count,layer,v,last,sample)
    local tick=clock()
    local w,h,d=host.dimensions()
    if not uint(tick) or not uint(w) or not uint(h) or not uint(d) or w>65536 or h>65536
        or not uint(v.x1) or not uint(v.x2) or not uint(v.y1) or not uint(v.y2) or not uint(v.z)
        or v.x1>v.x2 or v.y1>v.y2 or v.x2>=w or v.y2>=h or v.z>=d
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536
        or (v.x2//16-v.x1//16+1)*(v.y2//16-v.y1//16+1)>1024 then return {} end
    local sources,order,visible,outside=collect(host,plans,v)
    local wind=sample and #order>0 and sample() or 0
    local current,edits,n,attempts={},{},0,0
    -- In a busy view offer each source one particle before adding more.
    -- Selection is stable in map space and independent of DF vector order.
    for i=0,count-1 do
        for _,key in ipairs(order) do
            local cell=key & 0xffffffff
            local s=sources[cell]
            local r,seed=s.r,s.seed
            if i<r.count then
                local age=(tick+seed+i*r.life//r.count)%r.life
                local blown=r.by_wind and wind~=0 and outside(s.x,s.y)
                local poses=r.frames or r.by_wind[blown and wind or 0]
                local p=poses[(seed//17+i*7)%17-8][age]
                local cut=p.alpha>0 and clip(blown and outside or visible,s.x,s.y,p)
                if cut then
                    local id='s'..cell..'.'..i
                    local prev=last[id]
                    if prev and prev.p==p and prev.z==v.z and prev.cut==cut then current[id]=prev
                    else
                        current[id]={p=p,z=v.z,cut=cut}
                        edits[#edits+1]={id=id,x=s.x+p.x,y=s.y+p.y,z=v.z,atlas='art',
                            layer=layer,index=r.index,opacity=p.alpha,dx=p.dx,dy=p.dy,
                            cut=cut,trail_age=(8-i)/8}
                    end
                    n=n+1
                end
                attempts=attempts+1
                if n==MAX_PARTICLES or attempts==MAX_ATTEMPTS then return current,edits end
            end
        end
    end
    return current,edits
end

function compile(spec)
    local lines,keys,plans,count,sample=spec.lines or {},{},{},0
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for i,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        local ok,k=pcall(function()
            local id=df.flow_type[r.kind]
            if uint(id) and df.flow_type[id]==r.kind then return id end
        end)
        if not ok or not k then return nil,'unknown_rule',key end
        if plans[k] then return nil,'duplicate_condition',key end
        r.index,r.order=spec.rules[key],i
        if r.wind=='auto' then
            sample=sample or reqscript(root..'ascii-v1/wind').sample
            r.by_wind={}
            for speed=-2,2 do r.by_wind[speed]=trajectory(r,spec.opacity or 255,speed) end
        else r.frames=trajectory(r,spec.opacity or 255,r.wind) end
        plans[k],count=r,math.max(count,r.count)
    end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time').tick
    local layer,last=spec.layer or 0,{}
    return function(v)
        local ok,current,edits=pcall(project,host,clock,plans,count,layer,v,last,sample)
        if not ok then current,edits={},nil end
        local removed={}
        for id in pairs(last) do if not current[id] then removed[#removed+1]=id end end
        last=current
        if (edits and #edits>0) or #removed>0 then return edits or {},removed end
    end
end
