--@ module=true
-- Opt-in format 10 forest. Store only scalar observations between samples.
local root='internal/anvilweave/'
local whole={tree=true,damaged=true,dead=true,burning=true}
local single={crown=true,scar=true,flame=true,ember=true,
    fruit=true,pile=true,heap=true,nut=true,nuts=true,cache=true,drop=true}
local tiers={FRUIT={'fruit','pile','heap'},NUT={'nut','nuts','cache'}}
local wave={0,1,2,1,0,-1,-2,-1}
local function uint(x) return type(x)=='number' and x>=0 and math.tointeger(x)~=nil end
local function key(x,y) return x*65536+y end
local function sign(n) return n<0 and -1 or n>0 and 1 or 0 end
local function inside(v,x,y) return x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 end

function parse(text)
    local body=type(text)=='string' and text:match('^forest%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or r[k]~=nil then return end
        if k=='kind' and (whole[v] or single[v]) then r.kind=v
        elseif k=='species' and #v<=48 and v:match('^[A-Z][A-Z0-9_]*$') then r.species=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then return r end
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
        if whole[r.kind] and (not uint(spec.columns) or spec.columns<5) then return nil,'rectangle_bounds',k end
        local id=r.species or '*'
        local by=rules[r.kind] or {}
        if by[id] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*(r.alpha or 255)+127)//255
        r.track=spec.tracks and spec.tracks[k]
        by[id]=r
        rules[r.kind]=by
    end
    return rules
end

-- Only active fire events on already identified tree cells can add flames.
local function flames(plants,v)
    local fires=df.global.world.event.fires
    if not fires or #fires>32768 then return end
    for _,f in ipairs(fires) do
        local a=f.pos
        if a and a.z==v.z and f.timer>0 and inside(v,a.x,a.y) then
            local p=plants[key(a.x,a.y)]
            if p then p.burning=true end
        end
    end
end

-- Inspect visible item-bearing blocks only. A missing or oversized block
-- invalidates the baseline rather than creating a false landing next tick.
local function inventory(host,items,observed,v,open,limit)
    local found,visited={},{}
    local total=0
    local function collect(obj)
        if not obj or not obj.flags.on_ground or items.kind(obj)~=df.item_type.PLANT_GROWTH then return end
        local a=obj.pos
        if not a or a.z~=v.z or not inside(v,a.x,a.y) then return end
        local k=key(a.x,a.y)
        if not open[k] or limit[k]==0 then return end
        local m,s=items.material_index(obj),items.subtype(obj)
        local list=df.global.world.raws.plants.all
        local raw=uint(m) and m<#list and list[m]
        local g=raw and uint(s) and s<#raw.growths and raw.growths[s]
        if not g or not tiers[g.id] or items.material_type(obj)~=g.mat_type then return end
        local n=items.quantity(obj)
        if not uint(n) or n<1 or n>2147483647 then return end
        local cell=found[k]
        if cell and cell.kind~=g.id and cell.kind=='FRUIT' then return end
        if not cell or cell.kind~=g.id then
            cell={x=a.x,y=a.y,kind=g.id,count=0,max=0,by={}}
            found[k]=cell
        end
        local count=(cell.by[raw.id] or 0)+n
        cell.by[raw.id]=count
        cell.count=cell.count+n
        if count>cell.max or count==cell.max and raw.id<cell.id then
            cell.max,cell.id=count,raw.id
        end
    end
    for _,p in pairs(observed.blocks) do
        local b=host.tile_block(p.x,p.y,v.z)
        if not b or not b.items or #b.items>2048 then return end
        total=total+#b.items
        if total>16384 then return end
        for _,id in ipairs(b.items) do
            if not visited[id] then
                visited[id]=true
                collect(items.live(items.find(id)))
            end
        end
    end
    return found
end

local function exposed(p,outside)
    if p.below then return false end
    for x=math.max(0,p.x-1),math.min(65535,p.x+1) do
        for y=math.max(0,p.y-1),math.min(65535,p.y+1) do
            if outside[key(x,y)] then return true end
        end
    end
end

function compile(spec)
    local rules,why,bad=index_rules(spec)
    if not rules then return nil,why,bad end
    local sample=reqscript(root..'ascii-v1/canopy').forestSnapshot
    local clock,wind=reqscript(root..'host-time'),reqscript(root..'ascii-v1/wind')
    local host,items=reqscript(root..'hosts'),reqscript(root..'host-items')
    local ground=rules.drop
    for _,list in pairs(tiers) do
        for _,name in ipairs(list) do ground=ground or rules[name] end
    end
    local last,prior={}
    local function choose(kind,p)
        local a=rules[kind]
        return a and (a[p.id] or a['*'])
    end
    local function project(v)
        local tick=clock.tick()
        local observed={blocks={},outside={}}
        local open,plants,trees,limit,tasks=sample(v,observed)
        if not open then prior=nil;return {} end
        local rows={}
        local function paint(r,pass,x,y,own,shift,offset,owner)
            if not r or r.opacity==0 or not inside(v,x,y) then return end
            local k=key(x,y)
            if limit[k]==0 or not own and not open[k] then return end
            local id=(pass<<48)|(v.z<<32)|k
            if rows[id] then return end
            local index=r.index+(offset or 0)
            rows[id]={id='f'..id,x=x,y=y,z=v.z,atlas='art',layer=spec.layer or 0,
                opacity=math.min(r.opacity,limit[k] or 255),edge_opacity=r.opacity,
                index=index,selector=index,dx=shift or 0,dy=0,cut=0,forest_pass=pass,owner=owner}
        end
        pcall(flames,plants,v)
        for _,j in ipairs(tasks) do
            local p=plants[key(j.x,j.y)]
            if j.action=='FellTree' and p and p.kind=='tree' then p.axe=true end
        end
        local w=wind.sample()
        for _,p in ipairs(trees) do
            local kind=p.burning and 'burning' or p.dead and 'dead' or p.axe and 'damaged' or 'tree'
            local tree=choose(kind,p) or choose('tree',p)
            if tree then
                local b=0
                if not p.dead and not p.burning and uint(tick) and exposed(p,observed.outside) then
                    b=math.max(-3,math.min(3,w+wave[1+(tick-p.x//6-p.y//8)%8]))
                end
                local owner=key(p.x,p.y)
                for j=0,4 do
                    local dx=j<2 and b or j<4 and sign(b) or 0
                    for i=-2,2 do
                        paint(tree,j,p.x+i,p.y+j-4,i==0 and j==4,2*dx,j*spec.columns+i+2,owner)
                    end
                end
            end
            if kind=='damaged' then paint(choose('scar',p),6,p.x,p.y,true) end
        end
        -- Clip at walls, footprint boundaries and opposing neighbouring
        -- crowns so renderer insertion order never chooses the seam.
        for id,r in pairs(rows) do
            if r.dx~=0 then
                local dir=sign(r.dx)
                local k=key(r.x+dir,r.y)
                local peer=rows[id+dir*65536]
                if not open[k] or limit[k]==0 or peer and peer.owner~=r.owner then
                    r.cut=1
                else r.edge_opacity=math.min(r.edge_opacity,limit[k] or 255) end
            end
        end
        for _,p in pairs(plants) do
            local kind=p.kind
            if kind=='branch' or kind=='twig' or kind=='cap' or kind=='crown' then
                paint(choose('crown',p),5,p.x,p.y,true)
            end
            if p.burning and kind~='sapling' and kind~='shrub' then
                paint(choose('flame',p),7,p.x,p.y,true)
                paint(choose('ember',p),8,p.x,p.y-1)
            end
        end
        if ground then
            local ok,found=pcall(inventory,host,items,observed,v,open,limit)
            if not ok or not found then prior=nil;return rows end
            local old=prior and prior.z==v.z and uint(prior.tick) and uint(tick)
                and tick>=prior.tick and tick-prior.tick<=3 and prior
            local state={tick=tick,z=v.z,cells=found,open=open}
            for k,p in pairs(found) do
                local names=tiers[p.kind]
                local n=p.count>=5 and 3 or p.count>=2 and 2 or 1
                local r=choose(names[n],p) or choose(names[1],p)
                paint(r,9,p.x,p.y)
                if old and old.open[k] then
                    local prev=old.cells[k]
                    if not prev or prev.kind==p.kind and prev.count<p.count then p.start=tick
                    elseif prev.id==p.id and prev.kind==p.kind and prev.count==p.count then p.start=prev.start end
                end
                if p.start then
                    local drop=choose('drop',p)
                    local seq=drop and drop.track
                    local age=tick-p.start
                    if age<(seq and #seq.frames*seq.ticks or 8) then
                        local off=seq and seq.frames[1+age//seq.ticks]-seq.frames[1] or 0
                        paint(drop,10,p.x,p.y-1,false,0,off)
                    else p.start=nil end
                end
                p.by=nil
            end
            for k,n in pairs(limit) do if n==0 then open[k]=nil end end
            prior=state
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then prior=nil;rows={} end
        local edits,removed={},{}
        for id,r in pairs(rows) do
            local old=last[id]
            if not old or old.selector~=r.selector or old.dx~=r.dx or old.cut~=r.cut
                or old.opacity~=r.opacity or old.edge_opacity~=r.edge_opacity then edits[#edits+1]=r end
        end
        for id,r in pairs(last) do if not rows[id] then removed[#removed+1]=r.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
