--@ module=true
-- Format 10 weather channel. DF exposes a column-major 5x5 weather field.
-- Project it proportionally over the map as a visual convention. No native
-- pointer, DF object or tile visibility decision is retained between calls.
local root='internal/anvilweave/'
local limits={density={1,100,12},wind={-2,2,0},life={2,16,8},
              alpha={1,255,180},track={1,4,1},delay={0,14,0}}
local MAX_PARTICLES,MAX_CELLS=2048,65536

function parse(key)
    local body=type(key)=='string' and key:match('^weather%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9%-]+)$')
        if not k or r[k]~=nil then return end
        if k=='kind' then
            if v~='rain' and v~='snow' then return end
        elseif k~='wind' or v~='auto' then
            local b=limits[k]
            if not b or not v:match('^%-?%d+$') then return end
            local n=tonumber(v)
            if not n or tostring(n)~=v or n<b[1] or n>b[2] then return end
            v=n
        end
        r[k]=v
    end
    if not r.kind then return end
    for k,b in pairs(limits) do if r[k]==nil then r[k]=b[3] end end
    if r.delay+r.life>16 then return end
    return r
end

local function valid(n)
    return type(n)=='number' and n>=0 and math.tointeger(n)~=nil
end

-- Keep a stable identity at the world anchor even when crossing cells.
-- Use nearest-cell offsets so at most four clipped fragments are submitted.
local function trajectory(r,wind)
    local snow=r.kind=='snow'
    local path={}
    for i=0,r.life-1 do
        local u=i/r.life
        local x=math.floor(16*wind*u+(snow and 8*math.sin(2*math.pi*u) or 0)+.5)
        local y=math.floor((snow and 32 or 48)*u+.5)
        local cx,cy=(x+8)//16,(y+8)//16
        path[i+r.delay]={x=cx,y=cy,dx=x-cx*16,dy=y-cy*16}
    end
    return path
end

local function forecast(plans)
    local grid,types=df.global.current_weather,df.weather_type
    local rain,snow=types.Rain,types.Snow
    if not grid or not valid(rain) or not valid(snow) or rain==snow then return end
    local cells,mask,active={},0,false
    for x=0,4 do
        local column=grid[x]
        for y=0,4 do
            local value=column and column[y]
            local p=value==rain and plans.rain or value==snow and plans.snow or nil
            if p and p.max_density>0 then
                cells[x*5+y]=p
                mask=mask | ((p==plans.rain and 1 or 2) << ((x*5+y)*2))
                active=true
            end
        end
    end
    if active then return cells,mask end
end

-- Reuse a sparse list of possible emitters across ticks, including pauses.
-- In dense weather a coprime stride distributes the capped budget over the
-- whole viewport rather than filling its north-west corner first.
local function sources(cache,cells,mask,v,w,h)
    if cache.mask==mask and cache.w==w and cache.h==h and cache.z==v.z
        and cache.x1==v.x1 and cache.x2==v.x2 and cache.y1==v.y1 and cache.y2==v.y2 then
        return cache.list
    end
    local list={}
    local width,height=v.x2-v.x1+1,v.y2-v.y1+1
    local size=width*height
    local ys={}
    for y=v.y1,v.y2 do ys[y]=y*5//h end
    for i=0,size-1 do
        -- 104729 is prime and larger than the maximum view.
        local n=(i*104729)%size
        local x,y=v.x1+n%width,v.y1+n//width
        local p=cells[(x*5//w)*5+ys[y]]
        if p then
            local seed=((x*73856093) ~ (y*19349663) ~ (v.z*83492791)) & 0x7fffffff
            if seed%100<p.max_density then
                list[#list+1]={x=x,y=y,plan=p,seed=seed}
            end
        end
    end
    cache.mask,cache.w,cache.h,cache.z=mask,w,h,v.z
    cache.x1,cache.x2,cache.y1,cache.y2=v.x1,v.x2,v.y1,v.y2
    cache.list=list
    return list
end

local function exposure(host,v,w,h,cells)
    local blocks,sky={},{}
    return function(x,y,plan)
        if x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return false end
        local i=x*65536+y
        if sky[i]==nil then
            local p=cells[(x*5//w)*5+y*5//h]
            if not p then sky[i]=false;return false end
            local bi=x//16*4096+y//16
            local block=blocks[bi]
            if block==nil then
                block=host.tile_block(x,y,v.z) or false
                blocks[bi]=block
            end
            local d=block and block.designation[x%16][y%16]
            sky[i]=d and (d.hidden==false or d.hidden==0) and (d.outside==true or d.outside==1) and p or false
        end
        return sky[i]==plan
    end
end

local function clipped(sky,p,x,y,dx,dy)
    local u,v=x+(dx<0 and -1 or 1),y+(dy<0 and -1 or 1)
    local horizontal=dx~=0 and sky(u,y,p)
    local vertical=dy~=0 and sky(x,v,p)
    return (horizontal and 0 or 1) | (vertical and 0 or 2)
        | (horizontal and vertical and sky(u,v,p) and 0 or 4)
end

local function project(host,clock,plans,cache,layer,v,last,sample)
    local cells,mask=forecast(plans)
    if not cells then return {} end
    local tick=clock()
    if not valid(tick) or tick>2147483647 then return {} end
    local w,h,depth=host.dimensions()
    if not valid(w) or not valid(h) or not valid(depth) or w>65536 or h>65536
        or not valid(v.x1) or not valid(v.y1) or not valid(v.z) or not valid(v.x2) or not valid(v.y2)
        or v.x2>=w or v.y2>=h or v.z>=depth or v.x2<v.x1 or v.y2<v.y1
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>MAX_CELLS then return {} end
    local list=sources(cache,cells,mask,v,w,h)
    local sky=exposure(host,v,w,h,cells)
    local wind=sample and sample()
    local current,edits,n={},{},0
    for _,a in ipairs(list) do
        local p,seed=a.plan,a.seed
        local age=(tick+seed//100)%p.period
        if sky(a.x,a.y,p) then
            for _,r in ipairs(p.rules) do
                local offset=(r.path or r.paths[wind])[age]
                if offset and seed%100<r.density then
                    local x,y=a.x+offset.x,a.y+offset.y
                    if sky(x,y,p) then
                        local dx,dy=offset.dx,offset.dy
                        local cut=clipped(sky,p,x,y,dx,dy)
                        local id='w'..r.order..'.'..(a.x*65536+a.y)
                        local prev=last[id]
                        if prev and prev.x==x and prev.y==y and prev.z==v.z and prev.offset==offset
                            and prev.cut==cut then current[id]=prev
                        else
                            current[id]={x=x,y=y,z=v.z,offset=offset,cut=cut}
                            edits[#edits+1]={id=id,x=x,y=y,z=v.z,dx=dx,dy=dy,cut=cut,
                                index=r.index,atlas='art',opacity=r.opacity,layer=layer,fx_track=r.track}
                        end
                        n=n+1
                        if n>=MAX_PARTICLES then return current,edits end
                    end
                end
            end
        end
    end
    return current,edits
end

function compile(spec)
    local lines,keys=spec.lines or {},{}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    local plans,sample={}
    for i,key in ipairs(keys) do
        local r=parse(key)
        if not r or spec.format~=10 then return nil,'unknown_rule',key end
        local p=plans[r.kind] or {rules={},seen={},period=0,max_density=0}
        if p.seen[r.track] then return nil,'duplicate_condition',key end
        p.seen[r.track]=true
        r.index,r.order=spec.rules[key],i
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        if r.wind=='auto' then
            sample=sample or reqscript(root..'ascii-v1/wind').sample
            r.paths={}
            for speed=-2,2 do r.paths[speed]=trajectory(r,speed) end
        else r.path=trajectory(r,r.wind) end
        p.period=math.max(p.period,r.delay+r.life)
        if r.opacity>0 then
            p.max_density=math.max(p.max_density,r.density)
            p.rules[#p.rules+1]=r
        end
        plans[r.kind]=p
    end
    for _,p in pairs(plans) do table.sort(p.rules,function(a,b)return a.track<b.track end) end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time').tick
    local layer=spec.layer or 0
    local last,cache={},{}
    return function(view)
        local ok,current,edits=pcall(project,host,clock,plans,cache,layer,view,last,sample)
        if not ok then current,edits={},nil end
        local removed={}
        for id in pairs(last) do if not current[id] then removed[#removed+1]=id end end
        last=current
        if (edits and #edits>0) or #removed>0 then return edits or {},removed end
    end
end
