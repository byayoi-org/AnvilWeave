--@ module=true
-- All time and position measurements are native observations. Fruit colour
-- and the direction of a falling tree are visual conventions, not inventory
-- or simulation facts. No raw objects are carried between callbacks.
local root='internal/anvilweave/'
local kinds={tree=true,trunk=true,join=true,root=true,fungus=true,bud=true,
    ripe=true,pick=true,fall=true,stump=true}
local function uint(x) return type(x)=='number' and x>=0 and math.tointeger(x)~=nil end
local function key(x,y) return x*65536+y end
local function inside(v,x,y) return x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 end

function parse(text)
    local body=type(text)=='string' and text:match('^arbor%[([^%[%]]+)%]$')
    if not body then return end
    local s={}
    for item in (body..','):gmatch('(.-),') do
        local k,v=item:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or s[k]~=nil then return end
        if k=='kind' and kinds[v] then s.kind=v
        elseif k=='species' and #v<=48 and v:match('^[A-Z][A-Z0-9_]*$') then s.species=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then s.alpha=tonumber(v)
        elseif k=='mask' and (v=='0' or v:match('^[1-9]%d?$') and tonumber(v)<=15) then s.mask=tonumber(v)
        elseif k=='side' and (v=='left' or v=='right') then s.side=v
        elseif k=='phase' and v:match('^[1-5]$') then s.phase=tonumber(v)
        else return end
    end
    if not s.kind or (s.kind=='join')~=(s.mask~=nil)
        or (s.kind=='fall')~=(s.phase~=nil) or (s.kind=='fall')~=(s.side~=nil) then return end
    return s
end

local function selector(kind,mask,side,phase)
    return kind..'/'..(mask or '')..'/'..(side or '')..'/'..(phase or '')
end
local function index_rules(spec)
    local rules,lines,keys={},spec.lines or {},{}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local l,r=lines[a] or 0,lines[b] or 0
        if l==r then return a<b end
        return l<r
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if not r or spec.format~=10 then return nil,'unknown_rule',k end
        local w=r.kind=='tree' and 5 or r.kind=='fall' and 10
        if w and (not uint(spec.columns) or spec.columns<w) then return nil,'rectangle_bounds',k end
        local id=selector(r.kind,r.mask,r.side,r.phase)
        local raw=r.species or '*'
        local by=rules[id] or {}
        if by[raw] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*(r.alpha or 255)+127)//255
        by[raw]=r
        rules[id]=by
    end
    return rules
end

local YEAR=403200
local function colour(first,last,year)
    if not uint(year) or year>=YEAR then return end
    if first==-1 and last==-1 then return 'ripe' end
    if not uint(first) or not uint(last) or first>=YEAR or last>=YEAR then return end
    local width=(last-first)%YEAR
    local elapsed=(year-first)%YEAR
    if elapsed<=width then return 2*elapsed>=width and 'ripe' or 'bud' end
end
local function fruit(material,year)
    local raw=df.global.world.raws.plants.all[material]
    local list=raw and raw.growths
    if not list or #list>128 then return false end
    local info
    for idx,g in ipairs(list) do
        if g.id=='FRUIT' or g.id=='NUT' then
            info=info or {types={}}
            info.types[idx]=g.mat_type
            if info.stage~='ripe' then info.stage=colour(g.timing_1,g.timing_2,year) or info.stage end
        end
    end
    return info or false
end

-- Only inspect blocks containing a fruiting shrub with an item on it.
-- A dropped fruit takes precedence over the cosmetic growth marker.
local function drops(host,items,x,y,z)
    local b=host.tile_block(x,y,z)
    if not b or not b.items or #b.items>2048 then return false end
    local seen={}
    for _,id in ipairs(b.items) do
        local i=items.live(items.find(id))
        if i and i.flags.on_ground and items.kind(i)==df.item_type.PLANT_GROWTH then
            local pos=i.pos
            if pos.z==z then
                local k=key(pos.x,pos.y)
                local a=seen[k] or {}
                a[#a+1]={material=items.material_index(i),sub=items.subtype(i),mat=items.material_type(i)}
                seen[k]=a
            end
        end
    end
    return seen
end
local function has_drop(p,info,v,cache,host,items)
    if not p.items then return false end
    local k=key(p.x//16,p.y//16)
    if cache[k]==nil then
        local ok,seen=pcall(drops,host,items,p.x,p.y,v.z)
        cache[k]=ok and seen or false
    end
    if not cache[k] then return true end -- uncertain inventory: yield the cell
    local a=cache[k][key(p.x,p.y)]
    if a then
        for _,obj in ipairs(a) do
            if obj.material==p.material and info.types[obj.sub]==obj.mat then return true end
        end
    end
    return false
end

local function adjacent(a,b)
    return b and a.rx==b.rx and a.ry==b.ry and a.rz==b.rz and a.id==b.id
end
local function mask(plants,p)
    local k=key(p.x,p.y)
    return (adjacent(p,plants[k-1]) and 1 or 0)+(adjacent(p,plants[k+65536]) and 2 or 0)
        +(adjacent(p,plants[k+1]) and 4 or 0)+(adjacent(p,plants[k-65536]) and 8 or 0)
end

-- Keep short-lived evidence only while the same place remains visible.
-- A designation or a worker walking away is insufficient. Observe an
-- actual axe job, then a tree-to-open-ground change on that same square.
local function advance(prior,tasks,plants,open,v,tick)
    local nextstate={z=v.z,tick=tick,armed={},falls={}}
    if not uint(tick) then return nextstate end
    local function clear(k,p) return inside(v,p.x,p.y) and open[k] and not plants[k] end
    if prior and prior.z==v.z and uint(prior.tick) and tick>=prior.tick and tick-prior.tick<=3 then
        for k,p in pairs(prior.falls) do
            if clear(k,p) and tick-p.start<10 then nextstate.falls[k]=p end
        end
        for k,p in pairs(prior.armed) do
            if tick-p.start<=3 and inside(v,p.x,p.y) then
                local at=plants[k]
                if at and at.kind=='tree' and at.id==p.id then
                    nextstate.armed[k]=p
                elseif clear(k,p) and tick>p.start then
                    nextstate.falls[k]={x=p.x,y=p.y,id=p.id,start=tick,side=p.side}
                end
            end
        end
    end
    for _,j in ipairs(tasks) do
        local k=key(j.x,j.y)
        local p=plants[k]
        if j.action=='FellTree' and p and p.kind=='tree' then
            local side=j.worker_x>j.x and 'left' or 'right'
            nextstate.armed[k]={x=j.x,y=j.y,id=p.id,start=tick,side=side}
        end
    end
    return nextstate
end

function compile(spec)
    local rules,why,bad=index_rules(spec)
    if not rules then return nil,why,bad end
    local sample=reqscript(root..'ascii-v1/canopy').arborSnapshot
    local clock=reqscript(root..'host-time')
    local host,items=reqscript(root..'hosts'),reqscript(root..'host-items')
    local last,prior={}
    local function choose(kind,p,bits,side,phase)
        local a=rules[selector(kind,bits,side,phase)]
        return a and (a[p.id] or a['*'])
    end
    local function project(v)
        local tick,year=clock.tick(),clock.year_tick()
        local open,plants,trees,limit,tasks=sample(v)
        if not open then prior=nil;return {} end
        local rows,cache,inventory={},{},{}
        local function growth(p)
            if cache[p.material]==nil then
                local ok,value=pcall(fruit,p.material,year)
                cache[p.material]=ok and value or false
            end
            return cache[p.material]
        end
        local function paint(r,pass,x,y,offset,own)
            if not r or r.opacity==0 or not inside(v,x,y) then return end
            local k=key(x,y)
            if not own and not open[k] then return end
            local id=(pass<<48)|(v.z<<32)|k
            if rows[id] then return end
            local index=r.index+offset
            rows[id]={id='a'..id,x=x,y=y,z=v.z,atlas='art',layer=spec.layer or 0,
                opacity=pass==8 and r.opacity or math.min(r.opacity,limit[k] or 255),
                index=index,selector=index,arbor_pass=pass}
            return true
        end
        for _,p in pairs(plants) do
            local x,y=p.x,p.y
            if inside(v,x,y) then
                if p.kind=='root' then paint(choose('root',p),0,x,y,0,true)
                elseif p.kind=='shrub' or p.kind=='sapling' or p.kind=='tree' then
                    if p.below then paint(choose('fungus',p),0,x,y,0,true)
                    elseif p.kind=='shrub' then
                        local g=growth(p)
                        if g and g.stage and not has_drop(p,g,v,inventory,host,items) then
                            paint(choose(g.stage,p),0,x,y,0,true)
                        end
                    end
                elseif p.kind=='trunk' then paint(choose('trunk',p),1,x,y,0,true)
                elseif p.kind~='wood' then paint(choose('join',p,mask(plants,p)),1,x,y,0,true) end
            end
        end
        for _,p in ipairs(trees) do
            local tree=not p.below and inside(v,p.x,p.y) and choose('tree',p)
            if tree then
                for j=0,4 do for i=-2,2 do
                    local x,y=p.x+i,p.y+j-4
                    if paint(tree,j+2,x,y,j*spec.columns+i+2,i==0 and j==4) and i==0 and j==2 then
                        local g=growth(p)
                        if g and g.stage then paint(choose(g.stage,p),7,x,y,0,true) end
                    end
                end end
            end
        end
        for _,j in ipairs(tasks) do
            local p=plants[key(j.x,j.y)]
            if j.action=='GatherPlants' and p and not p.below and
                (p.kind=='tree' or p.kind=='shrub') and growth(p) then
                paint(choose('pick',p),8,j.x,j.y,0,true)
            end
        end
        prior=advance(prior,tasks,plants,open,v,tick)
        local sorted={}
        for k in pairs(prior.falls) do sorted[#sorted+1]=k end
        table.sort(sorted)
        for _,k in ipairs(sorted) do
            local p=prior.falls[k]
            local r=choose('fall',p,nil,p.side,1+(tick-p.start)//2)
            paint(choose('stump',p),9,p.x,p.y,0)
            if r then
                local x0=p.x-(p.side=='left' and 7 or 2)
                for j=0,5 do for i=0,9 do
                    paint(r,10,x0+i,p.y-4+j,j*spec.columns+i)
                end end
            end
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then prior=nil;rows={} end
        local edits,removed={},{}
        for id,r in pairs(rows) do
            local old=last[id]
            if not old or old.selector~=r.selector or old.opacity~=r.opacity then edits[#edits+1]=r end
        end
        for id,r in pairs(last) do if not rows[id] then removed[#removed+1]=r.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
