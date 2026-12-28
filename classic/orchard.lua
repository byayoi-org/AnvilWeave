--@ module=true
-- A tree is a single map-plane illustration. Position, species and form
-- come from revealed native plants. Growth windows are seasonal cues,
-- not a count of harvestable items or a prediction of yield.
local root='internal/anvilweave/'
local seasons={'spring','summer','autumn','winter'}
local kinds={tree=255,young=255,sapling=230,bloom=255,fruit=255}
local flowering={FLOWER=true,FLOWERS=true,POLLEN_CATKINS=true,SEED_CATKINS=true}
local fruiting={FRUIT=true,FRUITS=true,NUT=true,NUTS=true}
local ground={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true,SHRUB=true}
local wave={0,1,2,1,0,-1,-2,-1}
local function uint(n) return type(n)=='number' and n>=0 and math.tointeger(n)~=nil end
local function species(id)
    return type(id)=='string' and #id<=48 and id:match('^[A-Z][A-Z0-9_]*$')
end
local function key(x,y) return x*65536+y end
local function off(v) return v==false or v==0 end
local function sign(x) return x<0 and -1 or x>0 and 1 or 0 end

function parse(text)
    local body=type(text)=='string' and text:match('^orchard%[([^%[%]]+)%]$')
    if not body then return end
    local s={}
    for item in (body..','):gmatch('(.-),') do
        local k,v=item:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or s[k]~=nil then return end
        if k=='kind' and kinds[v] then s.kind=v
        elseif k=='species' and species(v) then s.species=v
        elseif k=='season' and (v=='spring' or v=='summer' or v=='autumn' or v=='winter') then s.season=v
        elseif k=='stage' and (v=='young' or v=='mature') then s.stage=v
        elseif k=='density' and (v=='sparse' or v=='dense') then s.density=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then s.alpha=tonumber(v)
        else return end
    end
    if not s.kind or (s.stage or s.density) and s.kind~='tree' then return end
    s.alpha=s.alpha or kinds[s.kind]
    return s
end

-- Match an explicit species first, then season, stage and density.
-- A four-bit mask bounds lookup even for very large third-party atlases.
local function selector(kind,id,season,stage,density,mask)
    return table.concat({kind,mask&8~=0 and id or '',mask&4~=0 and season or '',
        mask&2~=0 and stage or '',mask&1~=0 and density or ''},'/')
end
local function index_rules(spec)
    local keys,lines,rules={ },spec.lines or {},{}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local l,r=lines[a] or 0,lines[b] or 0
        if l==r then return a<b end
        return l<r
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if not r or spec.format~=10 then return nil,'unknown_rule',k end
        if r.kind=='tree' and (not uint(spec.columns) or spec.columns<3) then return nil,'rectangle_bounds',k end
        local id=selector(r.kind,r.species,r.season,r.stage,r.density,15)
        if rules[id] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[id]=r
    end
    return rules
end

local function active(start,finish,year)
    if not year then return false end
    if start==-1 and finish==-1 then return true end
    if not uint(start) or not uint(finish) or start>=403200 or finish>=403200 then return false end
    if start>finish then return year>=start or year<=finish end
    return year>=start and year<=finish
end
local function growth(raw,year)
    local list=raw.growths
    if not list or #list>128 then return end
    local result
    for _,g in ipairs(list) do
        if active(g.timing_1,g.timing_2,year) then
            if flowering[g.id] then return 'bloom' end
            if fruiting[g.id] then result='fruit' end
        end
    end
    return result
end

local function identify(host,x,y,z,sapling,cache,year)
    local p=host.plant_at(x,y,z)
    local pos=p and p.pos
    if not pos or pos.x~=x or pos.y~=y or pos.z~=z then return end
    local info=p.tree_info
    if sapling and info or not sapling and (not info or not uint(info.body_height) or info.body_height==0) then return end
    local material=p.material
    local data=cache[material]
    if not data then
        local list=df.global.world.raws.plants.all
        if not uint(material) or material>=#list then return end
        local raw=list[material]
        if not raw then return end
        local ok,kind=pcall(growth,raw,year)
        data={id=species(raw.id),max=raw.max_trunk_height,growth=ok and kind}
        cache[material]=data
    end
    local stage
    if info then
        local h=info.local_trunk_height
        if uint(h) and h>0 and uint(data.max) and data.max>0 then
            stage=2*h<=data.max and 'young' or 'mature'
        end
    end
    return {x=x,y=y,id=data.id,stage=stage,growth=data.growth}
end
local function classify(tt,types)
    if tt==nil then return end
    if types[tt]==nil then
        local a=df.tiletype.attrs[tt]
        local s=a and df.tiletype_shape[a.shape]
        types[tt]=s=='SAPLING' and 2 or ground[s] and 1 or
            s=='WALL' and df.tiletype_material[a.material]=='TREE' and 3 or false
    end
    return types[tt]
end
local function occupied(buildings,x,y,z)
    local b=buildings.at(x,y,z)
    return b and buildings.contains(b,x,y)
end
local function inspect(host,v,year)
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.x2)
        and uint(v.y1) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
        or v.x2>=w or v.y2>=h or v.z>=d or v.x2<v.x1 or v.y2<v.y1
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
    -- Two tiles of illustration, another two for the density kernel.
    local x1,x2=math.max(0,v.x1-4),math.min(w-1,v.x2+4)
    local y1,y2=math.max(0,v.y1-4),math.min(h-1,v.y2+4)
    if (x2//16-x1//16+1)*(y2//16-y1//16+1)>1024 then return end
    local open,roots,trees,sprouts,limit,cache,types={},{},{},{},{},{},{}
    local checked,building_checks=0,0
    local buildings=reqscript(root..'host-buildings')
    for bx=x1//16,x2//16 do for by=y1//16,y2//16 do
        local b=host.tile_block(bx*16,by*16,v.z)
        if b and b.designation and b.tiletype then
            local lo,hi=math.max(by*16,y1),math.min(by*16+15,y2)
            for x=math.max(bx*16,x1),math.min(bx*16+15,x2) do
                local dc,tc=b.designation[x%16],b.tiletype[x%16]
                local oc=b.occupancy and b.occupancy[x%16]
                for y=lo,hi do
                    local j=y%16
                    local f=dc and dc[j]
                    if f and off(f.hidden) and f.flow_size==0 then
                        local k=key(x,y)
                        local kind=classify(tc and tc[j],types)
                        if kind==1 or kind==2 then open[k]=true end
                        if kind and oc and oc[j] and oc[j].building>0 then
                            building_checks=building_checks+1
                            if building_checks>4096 then return end
                            if occupied(buildings,x,y,v.z) then limit[k]=96 end
                        end
                        if kind==2 or kind==3 then
                            checked=checked+1
                            if checked>4096 then return end
                            local ok,p=pcall(identify,host,x,y,v.z,kind==2,cache,year)
                            if ok and p then
                                if kind==2 then sprouts[#sprouts+1]=p
                                else
                                    trees[#trees+1]=p
                                    roots[k]=true
                                end
                            end
                        end
                    end
                end
            end
        end
    end end
    if #trees>1024 then return end
    -- Ignore unrevealed units, including creatures hidden by the game on
    -- revealed terrain. Never infer a unit from occupancy alone.
    local units=df.global.world.units.active
    if not units or #units>32768 then return end
    local function protect(u)
        local x,y,z=host.unit_position(u)
        if z==v.z and uint(x) and uint(y) and x>=x1 and x<=x2 and y>=y1 and y<=y2
            and (open[key(x,y)] or roots[key(x,y)]) and off(u.flags1.caged)
            and host.is_active(u)==true and host.is_alive(u)==true and dfhack.units.isVisible(u)==true then
            limit[key(x,y)]=60
        end
    end
    for _,u in ipairs(units) do pcall(protect,u) end
    table.sort(trees,function(a,b) return key(a.x,a.y)<key(b.x,b.y) end)
    return open,roots,trees,sprouts,limit
end
local function dense(roots,x,y)
    local n=0
    for i=math.max(0,x-2),math.min(65535,x+2) do
        for j=math.max(0,y-2),math.min(65535,y+2) do
            if roots[key(i,j)] then
                n=n+1
                if n==3 then return 'dense' end
            end
        end
    end
    return 'sparse'
end

function compile(spec)
    local rules,why,bad=index_rules(spec)
    if not rules then return nil,why,bad end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time')
    local wind=reqscript(root..'ascii-v1/wind')
    local last={}
    local function project(v)
        local tick,year=clock.tick(),clock.year_tick()
        if not uint(year) or year>=403200 then year=nil end
        local open,roots,trees,sprouts,limit=inspect(host,v,year)
        if not open then return {} end
        local season=year and seasons[1+year//100800]
        local bend=uint(tick) and math.max(-3,math.min(3,wind.sample()+wave[1+tick%8])) or 0
        local dx={2*bend,2*sign(bend),0}
        local rows,cache={},{}
        local function select_rule(kind,p,stage,density)
            local id=selector(kind,p.id,season,stage,density,15)
            if cache[id]==nil then
                cache[id]=false
                for mask=15,0,-1 do
                    local r=rules[selector(kind,p.id,season,stage,density,mask)]
                    if r then cache[id]=r;break end
                end
            end
            return cache[id]
        end
        local function paint(r,pass,x,y,shift,offset,thin,own)
            if not r or x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return end
            local k=key(x,y)
            if not own and not open[k] then return end
            local id=(pass<<48)|(v.z<<32)|k
            local a=thin and (r.opacity*160+127)//255 or r.opacity
            if rows[id] or a==0 then return end
            local nx=x+sign(shift)
            local cut=shift~=0 and (nx<0 or nx>65535 or not open[key(nx,y)]) and 1 or 0
            rows[id]={id='o'..id,x=x,y=y,z=v.z,atlas='art',layer=spec.layer or 0,
                opacity=math.min(a,limit[k] or 255),edge_opacity=math.min(a,limit[key(nx,y)] or 255),
                index=r.index+offset,dx=shift,dy=0,cut=cut,orchard_pass=pass}
            return true
        end
        for _,p in ipairs(sprouts) do
            paint(select_rule('sapling',p),0,p.x,p.y,dx[2],0)
        end
        for _,p in ipairs(trees) do
            local x,y=p.x,p.y
            local density=dense(roots,x,y)
            local tree=select_rule('tree',p,p.stage,density)
            local small=p.stage=='young' and select_rule('young',p)
            if small and not (tree and tree.stage) then
                paint(small,2,x,y-1,dx[2],0)
                if tree then paint(tree,3,x,y,0,2*spec.columns+1,false,true) end
            elseif tree then
                for j=0,2 do for i=-1,1 do
                    local drawn=paint(tree,j+1,x+i,y+j-2,dx[j+1],j*spec.columns+i+1,
                        i~=0 and density=='dense',i==0 and j==2)
                    if drawn and j==1 and i==0 and p.stage=='mature' and p.growth then
                        paint(select_rule(p.growth,p),4,x,y-1,dx[2],0)
                    end
                end end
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
            if not old or old.index~=r.index or old.dx~=r.dx or old.cut~=r.cut
                or old.opacity~=r.opacity or old.edge_opacity~=r.edge_opacity then edits[#edits+1]=r end
        end
        for id,r in pairs(last) do if not rows[id] then removed[#removed+1]=r.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
