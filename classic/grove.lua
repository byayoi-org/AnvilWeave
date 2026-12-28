--@ module=true
-- Single-z illustrations anchored to verified living tree bases. No mutation
-- or retained DF references. Each neighbour of a moving tile is clipped again
-- by the current UI/visibility mask in the common fragment projector.
local root='internal/anvilweave/'
local parts={'nw','n','ne','w','center','e','sw','trunk','se'}
local defaults={shrub=230,shadow=104,leaf=230,petal=238,frost=220}
for _,name in ipairs(parts) do defaults[name]=255 end
local floor={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true}
local wave={0,1,2,1,0,-1,-2,-1}
local function sign(x) return x==0 and 0 or x<0 and -1 or 1 end
local function uint(n) return type(n)=='number' and n>=0 and math.tointeger(n)~=nil end
local function key(x,y) return x*65536+y end

function parse(key)
    local body=type(key)=='string' and key:match('^grove%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and defaults[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or defaults[r.kind];return r end
end

local function classify(tt,types)
    if tt==nil then return end
    if types[tt]==nil then
        local a=df.tiletype.attrs[tt]
        local shape=a and df.tiletype_shape[a.shape]
        types[tt]=floor[shape] and 1 or (shape=='SHRUB' or shape=='SAPLING') and 2
            or shape=='WALL' and df.tiletype_material[a.material]=='TREE' and 3 or false
    end
    return types[tt]
end
local function base_height(host,x,y,z)
    local p=host.plant_at(x,y,z)
    if not p or not p.pos or p.pos.x~=x or p.pos.y~=y or p.pos.z~=z then return end
    local h=p.tree_info and p.tree_info.body_height
    if uint(h) and h>0 then return h end
end
local function inspect(host,v)
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.x2)
        and uint(v.y1) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
        or v.x2>=w or v.y2>=h or v.z>=d or v.x2<v.x1 or v.y2<v.y1
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
    local x1,x2=math.max(0,v.x1-3),math.min(w-1,v.x2+3)
    local y1,y2=math.max(0,v.y1-3),math.min(h-1,v.y2+3)
    if (x2//16-x1//16+1)*(y2//16-y1//16+1)>1024 then return end
    local open,sun,trees,shrubs,types={},{},{},{},{}
    local checked=0
    for bx=x1//16,x2//16 do for by=y1//16,y2//16 do
        local b=host.tile_block(bx*16,by*16,v.z)
        if b and b.designation and b.tiletype then
            local lo,hi=math.max(by*16,y1),math.min(by*16+15,y2)
            for x=math.max(bx*16,x1),math.min(bx*16+15,x2) do
                local dc,tc=b.designation[x%16],b.tiletype[x%16]
                for y=lo,hi do
                    local f=dc and dc[y%16]
                    if f and (f.hidden==false or f.hidden==0) and f.flow_size==0 then
                        local kind=classify(tc and tc[y%16],types)
                        if kind==3 and checked<2048 and #trees<512 then
                            checked=checked+1
                            local ok,height=pcall(base_height,host,x,y,v.z)
                            if ok and height then trees[#trees+1]={x=x,y=y,height=height} end
                        elseif kind==1 or kind==2 then
                            local k=key(x,y)
                            open[k]=true
                            sun[k]=f.outside==true or f.outside==1
                            if kind==2 and #shrubs<2048 then shrubs[#shrubs+1]=k end
                        end
                    end
                end
            end
        end
    end end
    -- Painter order must not depend on block boundaries or Lua hash order.
    table.sort(trees,function(a,b) return key(a.x,a.y)<key(b.x,b.y) end)
    return open,sun,trees,shrubs
end

local function daylight(t)
    local d=t%1200
    if d<300 or d>=900 then return 0,0 end
    if d<400 then return -1,3 end
    if d<520 then return -1,2 end
    if d<680 then return 0,1 end
    return 1,d<800 and 2 or 3
end

function compile(spec)
    local rules,keys,lines={},{},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local i,j=lines[a] or 0,lines[b] or 0
        if i==j then return a<b end
        return i<j
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if spec.format~=10 or not r then return nil,'unknown_rule',k end
        if rules[r.kind] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time')
    local meadow=reqscript(root..'ascii-v1/meadow')
    local wind=reqscript(root..'ascii-v1/wind')
    local last={}
    local function project(v)
        local open,sun,trees,shrubs=inspect(host,v)
        if not open then return {} end
        local tick,year=clock.tick(),clock.year_tick()
        local speed=wind.sample()
        local bend=uint(tick) and math.max(-3,math.min(3,speed+wave[1+tick%8])) or 0
        local offsets={2*bend,2*sign(bend),0}
        local rows,cache={},{}
        local function allowed(x,y)
            return x>=0 and y>=0 and x<65536 and y<65536 and open[key(x,y)]
        end
        local function powder(x,y)
            return meadow.snow(host.tile_block(x,y,v.z),x%16,y%16,cache) or 0
        end
        local function draw(name,pass,x,y,dx,dy,a)
            local r=rules[name]
            if not r or x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return end
            local id=(pass<<48)|(v.z<<32)|key(x,y)
            a=a or r.opacity
            if rows[id] or a<=0 then return end
            local cut=0
            if dx~=0 and not allowed(x+sign(dx),y) then cut=cut|1 end
            if dy~=0 and not allowed(x,y+sign(dy)) then cut=cut|2 end
            if dx~=0 and dy~=0 and (cut~=0 or not allowed(x+sign(dx),y+sign(dy))) then cut=cut|4 end
            rows[id]={id='v'..id,x=x,y=y,z=v.z,index=r.index,atlas='art',layer=spec.layer or 0,
                opacity=a,dx=dx,dy=dy,cut=cut,grove_pass=pass,variant_id=tostring(key(x,y))}
            return true
        end
        if rules.shrub then
            for _,k in ipairs(shrubs) do draw('shrub',1,k>>16,k&65535,offsets[2],0) end
        end
        local dir,length=0,0
        if uint(year) then dir,length=daylight(year) end
        local season=uint(year) and year//100800%4
        local fall=season==0 and 'petal' or season==2 and 'leaf'
        for _,tree in ipairs(trees) do
            local x,y=tree.x,tree.y
            if rules.shadow then
                for i=1,math.min(length,tree.height) do
                    local u,w=x+dir*i,y+i
                    if not allowed(u,w) or not sun[key(u,w)] then break end
                    draw('shadow',0,u,w,0,0,rules.shadow.opacity-20*(i-1))
                end
            end
            local snow=powder(x,y)
            for i,name in ipairs(parts) do
                local j=(i-1)//3
                local u,w=x+(i-1)%3-1,y-2+j
                if (i==8 or allowed(u,w)) and draw(name,2+j,u,w,offsets[j+1],0)
                        and i==2 and rules.frost then
                    local amount=math.max(snow,powder(u,w))
                    draw('frost',5,u,w,offsets[1],0,meadow.snow_alpha(amount,rules.frost.opacity))
                end
            end
            if rules[fall] and uint(tick) and snow==0 then
                local group=(x+y)%2
                local age=(tick+group*8)%24
                if age<16 then
                    local dx,dy=2*age*speed,4*age
                    local u,w=x+dx//16,y-2+dy//16
                    if allowed(u,w) then draw(fall,6+group,u,w,dx%16,dy%16) end
                end
            end
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then rows={} end
        local edits,removed={},{}
        for id,r in pairs(rows) do
            local old=last[id]
            if not old or old.index~=r.index or old.dx~=r.dx or old.dy~=r.dy
                    or old.cut~=r.cut or old.opacity~=r.opacity then edits[#edits+1]=r end
        end
        for id,r in pairs(last) do if not rows[id] then removed[#removed+1]=r.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
