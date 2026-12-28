--@ module=true
-- Native tree slices and illustrated root plane. Keep only value snapshots
-- across callbacks. The profile walk is opt-in and never runs per frame.
local root='internal/anvilweave/'
local seasons={'spring','summer','autumn','winter'}
local kinds={tree=255,trunk=255,branch=255,crown=255,twig=255,shrub=230,
    vine=220,sapling=230,harvest=255,fell=255}
local slices={trunk=true,branch=true,crown=true,twig=true}
-- A stylistic fallback, not a claim about native growth habits.
local vines={CUCUMBER=true,SWEET_POTATO=true,LESSER_YAM=true,WHITE_YAM=true,
    GRAPE=true,HOPS=true,MELON=true,WATERMELON=true,PUMPKIN=true,SQUASH=true}
local work={GatherPlants='harvest',HarvestPlants='harvest',FellTree='fell'}
local ground={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true,SHRUB=true,SAPLING=true}
local wave={0,1,2,1,0,-1,-2,-1}
local function uint(n) return type(n)=='number' and n>=0 and math.tointeger(n)~=nil end
local function species(id)
    return type(id)=='string' and #id<=48 and id:match('^[A-Z][A-Z0-9_]*$')
end
local function key(x,y) return x*65536+y end
local function off(v) return v==false or v==0 end
local function sign(x) return x<0 and -1 or x>0 and 1 or 0 end

function parse(text)
    local body=type(text)=='string' and text:match('^canopy%[([^%[%]]+)%]$')
    if not body then return end
    local s={}
    for item in (body..','):gmatch('(.-),') do
        local k,v=item:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or s[k]~=nil then return end
        if k=='kind' and kinds[v] then s.kind=v
        elseif k=='species' and species(v) then s.species=v
        elseif k=='season' and (v=='spring' or v=='summer' or v=='autumn' or v=='winter') then s.season=v
        elseif (k=='alpha' or k=='level') and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then s[k]=tonumber(v)
        else return end
    end
    if not s.kind or s.level and not slices[s.kind] then return end
    s.alpha=s.alpha or kinds[s.kind]
    return s
end

local function selector(kind,id,level,season,mask)
    return table.concat({kind,mask&4~=0 and id or '',mask&2~=0 and level or '',
        mask&1~=0 and season or ''},'/')
end
local function index_rules(spec)
    local keys,lines,rules={},spec.lines or {},{}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local l,r=lines[a] or 0,lines[b] or 0
        if l==r then return a<b end
        return l<r
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if not r or spec.format~=10 then return nil,'unknown_rule',k end
        if r.kind=='tree' and (not uint(spec.columns) or spec.columns<5) then return nil,'rectangle_bounds',k end
        local id=selector(r.kind,r.species,r.level,r.season,7)
        if rules[id] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[id]=r
    end
    return rules
end

local function classify(tt,types)
    if tt==nil then return end
    if types[tt]==nil then
        local a=df.tiletype.attrs[tt]
        local s=a and df.tiletype_shape[a.shape]
        local n=df.tiletype[tt]
        local k
        if types.forest and n and (n:match('^BurningTree') or n:match('^TreeDead') or n:match('^TreeCap')) then
            k=n:find('Trunk') and 'trunk' or n:match('^TreeCap') and 'cap' or 'wood'
        elseif a and df.tiletype_material[a.material]=='TREE' then
            k=n:match('^TreeTrunk') and 'trunk' or n=='TreeBranches' and 'crown'
                or n:match('^TreeBranch') and 'branch' or n=='TreeTwigs' and 'twig' or 'wood'
        elseif types.arbor and (n=='TreeRoots' or n=='TreeRootSloping') then k='root'
        elseif types.arbor and n and n:match('^TreeCap') then k='cap'
        elseif n=='Shrub' then k='shrub'
        elseif n=='Sapling' then k='sapling'
        elseif ground[s] then k='open' end
        types[tt]=k or false
    end
    return types[tt]
end
local function visible(host,x,y,z,types)
    local b=host.tile_block(x,y,z)
    if not b then return end
    local d=b.designation[x%16][y%16]
    if not d or not off(d.hidden) then return end
    return classify(b.tiletype[x%16][y%16],types)
end
local function same(a,x,y,z)
    return a and a.x==x and a.y==y and a.z==z
end
local function identify(host,x,y,z,kind,types,cache)
    local p=host.plant_at(x,y,z)
    local a=p and p.pos
    if not a then return end
    local m=p.material
    if not uint(m) then return end
    if not cache[m] then
        local list=df.global.world.raws.plants.all
        if m>=#list or not list[m] then return end
        cache[m]=species(list[m].id)
    end
    local id=cache[m]
    if not id then return end
    if kind=='shrub' or kind=='sapling' then
        if p.tree_info or not same(a,x,y,z) then return end
    else
        local t=p.tree_info
        if not t or not uint(t.body_height) or t.body_height<1 or t.body_height>256
            or not uint(a.z) then return end
        if kind=='root' then
            if not uint(t.roots_depth) or z>=a.z or a.z-z>t.roots_depth then return end
        elseif a.z>z or z-a.z>=t.body_height then return end
        if same(a,x,y,z) then
            if types.forest and kind~='trunk' then return end
            kind='tree'
        else
            local w,h,d=host.dimensions()
            if a.z>=d or not uint(a.x) or a.x>=w or not uint(a.y) or a.y>=h
                or visible(host,a.x,a.y,a.z,types)~='trunk' then return end
        end
    end
    local row={x=x,y=y,id=id,kind=kind,level=z-a.z}
    if types.arbor then row.rx,row.ry,row.rz,row.material=a.x,a.y,a.z,m end
    if types.forest and p.tree_info then
        row.dead=p.damage_flags.dead or false
    end
    return row,p
end

local function measure(x,y,z)
    local host=reqscript(root..'hosts')
    local w,h,d=host.dimensions()
    if not uint(x) or not uint(y) or not uint(z) or x>=w or y>=h or z>=d then return nil,'bounds' end
    local types={}
    local k=visible(host,x,y,z,types)
    if not slices[k] then return nil,'no_visible_tree' end
    local tree,p=identify(host,x,y,z,k,types,{})
    if not tree then return nil,'unknown_owner' end
    local a,t=p.pos,p.tree_info
    local sx,sy,n=t.dim_x,t.dim_y,t.body_height
    if not uint(sx) or not uint(sy) or sx>255 or sy>255 or sx%2~=1 or sy%2~=1
        or sx*sy*n>8192 then return nil,'profile_bounds' end
    local r={x=a.x,y=a.y,z=a.z,species=tree.id,capacity=n,complete=true,levels={},observed_height=0}
    for level=0,n-1 do
        local zz=a.z+level
        local row={z=zz,count=0,complete=true}
        r.levels[level+1]=row
        if zz>=d then row.complete=false
        else
            for xx=math.max(0,a.x-sx//2),math.min(w-1,a.x+sx//2) do
                for yy=math.max(0,a.y-sy//2),math.min(h-1,a.y+sy//2) do
                    local kind=visible(host,xx,yy,zz,types)
                    if kind==nil then row.complete=false
                    elseif slices[kind] or kind=='wood' then
                        local q=host.plant_at(xx,yy,zz)
                        if not q or not q.pos or not q.tree_info then row.complete=false
                        elseif same(q.pos,a.x,a.y,a.z) then
                            row.count=row.count+1
                            r.observed_height=level+1
                        end
                    end
                end
            end
        end
        if not row.complete then r.complete=false end
    end
    if r.complete then r.height=r.observed_height end
    return r
end
function profile(x,y,z)
    local ok,result,why=pcall(measure,x,y,z)
    if not ok then return nil,'unsupported' end
    return result,why
end

local function activity(jobs,u,x,y,z,dry)
    local j=u.job and u.job.current_job
    local kind=j and work[df.job_type[jobs.kind(j)]]
    if not kind then return end
    local a=j.pos
    if a.z~=z or math.abs(a.x-x)>1 or math.abs(a.y-y)>1 or not uint(a.x) or not uint(a.y)
        or not dry[key(a.x,a.y)] then return end
    local worker=jobs.worker(j)
    if not worker or worker.id~=u.id or not u.actions or #u.actions>256 then return end
    for _,action in ipairs(u.actions) do
        local n=df.unit_action_type[action.type]
        if n=='Job' or n=='Job2' then
            return {x=a.x,y=a.y,kind=kind,worker_x=x,action=df.job_type[jobs.kind(j)]}
        end
    end
end

local soft={RoadDirt=true,RoadPaved=true,FarmPlot=true,Stockpile=true}
local function inspect(host,v,arbor,forest)
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.x2)
        and uint(v.y1) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
        or v.x2>=w or v.y2>=h or v.z>=d or v.x2<v.x1 or v.y2<v.y1
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
    local x1,x2,y1,y2=v.x1,v.x2,v.y1,v.y2
    if arbor then
        x1,x2=math.max(0,x1-1),math.min(w-1,x2+1)
        y1,y2=math.max(0,y1-1),math.min(h-1,y2+1)
    end
    if (x2//16-x1//16+1)*(y2//16-y1//16+1)>1024 then return end
    local open,dry,plants,roots,limit,cache,types,tasks={},{},{},{},{},{},{},{}
    types.arbor,types.forest=arbor,forest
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
                    if f and off(f.hidden) and f.flow_size==0 and tc and tc[j] then
                        local k=key(x,y)
                        local kind=classify(tc[j],types)
                        dry[k]=true
                        if forest and not off(f.outside) then forest.outside[k]=true end
                        if forest and oc and oc[j] and not off(oc[j].item) then
                            forest.blocks[key(bx,by)]={x=x,y=y}
                        end
                        if kind=='open' or kind=='shrub' or kind=='sapling' then open[k]=true end
                        if kind and oc and oc[j] and oc[j].building>0 then
                            building_checks=building_checks+1
                            if building_checks>4096 then return end
                            local obj=buildings.at(x,y,v.z)
                            if obj and buildings.contains(obj,x,y) then
                                if forest then
                                    local name=df.building_type[buildings.kind(obj)]
                                    limit[k]=soft[name] and 80 or 0
                                else limit[k]=96 end
                            elseif forest then limit[k]=0 end
                        end
                        if kind and kind~='open' then
                            checked=checked+1
                            if checked>4096 then return end
                            local ok,p=pcall(identify,host,x,y,v.z,kind,types,cache)
                            if ok and p then
                                if arbor then
                                    p.below=f.subterranean==true or f.subterranean==1
                                    p.items=oc and oc[j] and not off(oc[j].item)
                                end
                                if forest then
                                    p.below=not off(f.subterranean)
                                    p.burning=df.tiletype[tc[j]]:match('^BurningTree')~=nil
                                    p.dead=p.dead==true or p.dead==1 or df.tiletype[tc[j]]:find('Dead')~=nil
                                end
                                plants[k]=p
                                if p.kind=='tree' then roots[#roots+1]=p end
                            end
                        end
                    end
                end
            end
        end
    end end
    if #roots>1024 then return end
    local jobs=reqscript(root..'host-jobs')
    local units=df.global.world.units.active
    if not units or #units>32768 then return end
    local function protect(u)
        local x,y,z=host.unit_position(u)
        if z==v.z and uint(x) and uint(y) and x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2
            and dry[key(x,y)] and off(u.flags1.caged) and host.is_active(u)==true
            and host.is_alive(u)==true and dfhack.units.isVisible(u)==true then
            limit[key(x,y)]=math.min(60,limit[key(x,y)] or 255)
            local job=activity(jobs,u,x,y,z,dry)
            if job and job.x>=v.x1 and job.x<=v.x2 and job.y>=v.y1 and job.y<=v.y2 then
                local target=plants[key(job.x,job.y)]
                job.id=target and target.id
                tasks[#tasks+1]=job
            end
        end
    end
    for _,u in ipairs(units) do pcall(protect,u) end
    table.sort(roots,function(a,b)
        if forest then return key(a.y,a.x)<key(b.y,b.x) end
        return key(a.x,a.y)<key(b.x,b.y)
    end)
    return open,plants,roots,limit,tasks
end

-- Extended observation for the arbor provider. Returned values never hold
-- native references. One tile of neighbours permits edge-stable joins.
function arborSnapshot(v)
    return inspect(reqscript(root..'hosts'),v,true)
end

function forestSnapshot(v,observed)
    return inspect(reqscript(root..'hosts'),v,false,observed)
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
        local open,plants,roots,limit,tasks=inspect(host,v)
        if not open then return {} end
        local season=uint(year) and year<403200 and seasons[1+year//100800] or nil
        local bend=uint(tick) and math.max(-3,math.min(3,wind.sample()+wave[1+tick%8])) or 0
        local dx={2*bend,2*bend,2*sign(bend),2*sign(bend),0}
        local rows,cache={},{}
        local function select_rule(kind,p)
            local id=selector(kind,p.id,p.level,season,7)
            if cache[id]==nil then
                cache[id]=false
                for mask=7,0,-1 do
                    local r=rules[selector(kind,p.id,p.level,season,mask)]
                    if r then cache[id]=r;break end
                end
            end
            return cache[id]
        end
        local function paint(r,pass,x,y,shift,offset,own)
            if not r or x<v.x1 or y<v.y1 or x>v.x2 or y>v.y2 then return end
            local k=key(x,y)
            if not own and not open[k] then return end
            local id=(pass<<48)|(v.z<<32)|k
            local a=r.opacity
            if rows[id] or a==0 then return end
            local nx=x+sign(shift)
            local cut=shift~=0 and (nx<v.x1 or nx>v.x2 or not open[key(nx,y)]) and 1 or 0
            local index=r.index+offset
            rows[id]={id='c'..id,x=x,y=y,z=v.z,atlas='art',layer=spec.layer or 0,
                opacity=pass>=7 and a or math.min(a,limit[k] or 255),edge_opacity=math.min(a,limit[key(nx,y)] or 255),
                index=index,selector=index,dx=shift,dy=0,cut=cut,canopy_pass=pass}
        end
        for _,p in pairs(plants) do
            if p.kind=='shrub' or p.kind=='sapling' then
                local vine=p.kind=='shrub' and select_rule('vine',p)
                local r=vine and (vine.species or vines[p.id]) and vine or select_rule(p.kind,p)
                paint(r,0,p.x,p.y,0,0,true)
            elseif slices[p.kind] then
                paint(select_rule(p.kind,p),1,p.x,p.y,0,0,true)
            end
        end
        for _,p in ipairs(roots) do
            local tree=select_rule('tree',p)
            if tree then
                for j=0,4 do for i=-2,2 do
                    paint(tree,j+2,p.x+i,p.y+j-4,dx[j+1],j*spec.columns+i+2,i==0 and j==4)
                end end
            end
        end
        for _,p in ipairs(tasks) do
            paint(select_rule(p.kind,p),p.kind=='fell' and 8 or 7,p.x,p.y,0,0,true)
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then rows={} end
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
