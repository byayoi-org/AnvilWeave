--@ module=true
-- Format 10. Native room assignments, visible fixtures and items are sampled
-- synchronously. No location/building pointer survives a projection.
local function set(names)
    local out={}
    for name in names:gmatch('%S+') do out[name]=true end
    return out
end
local furniture=set('Chair Bed Table Cabinet Box Door Statue Bookcase DisplayFurniture Weaponrack Armorstand Coffin WindowGlass WindowGem Hatch TractionBench Slab NestBox Instrument')
local rooms=set('Bedroom DiningHall Dormitory Office Tomb Barracks MeetingArea Hospital Tavern Temple Library Guildhall')
local locations={INN_TAVERN='Tavern',TAVERN='Tavern',TEMPLE='Temple',GUILDHALL='Guildhall',HOSPITAL='Hospital',LIBRARY='Library'}
local face={Bed='Cabinet',Chair='Table'}
local states=set('idle queued assigned working suspended blocked')
local materials=set('wood stone metal glass gem bone clay cloth')
local inputs=set('food wood stone metal other mixed')
local outputs=set('food drink craft other mixed')
local fields={zone='type',base='type',station='type',facing='type',gate='type',join='type',
              finish='material',work='state',input='group',output='group',lamp='type',shade='tier',glow='tier'}
local second={gate='state',facing='dir',join='mask'}
local valid={zone=rooms,base=furniture,join=furniture,lamp=furniture,facing=face,gate={Door=true,Hatch=true},
             work=states,input=inputs,output=outputs,finish=materials,
             shade={['1']=true,['2']=true},glow={['1']=true,['2']=true,['3']=true}}
local defaults={zone=95,glow={['1']=70,['2']=120,['3']=170},shade={['1']=80,['2']=140}}
local function uint(n) return type(n)=='number' and math.tointeger(n) and n>=0 end
local function on(v) return v==true or v==1 end
local function off(v) return v==false or v==0 end
local function key(x,y) return x*65536+y end
local function inside(v,x,y) return x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 end
local dirs={'N','E','S','W'}
local steps={-1,65536,1,-65536}
local function step(k,i)
    if (i==1 and k%65536==0) or (i==3 and k%65536==65535) then return -1 end
    return k+steps[i]
end

function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^rooms%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for word in (body..','):gmatch('(.-),') do
        local k,v=word:match('^([a-z]+):([a-zA-Z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
    end
    local kind=r.kind
    local a,b=fields[kind],second[kind]
    if not a or not r[a] or b and not r[b] then return end
    for k in pairs(r) do if k~='kind' and k~='alpha' and k~=a and k~=b then return end end
    if kind=='station' then
        if #r.type>80 or not r.type:match('^[A-Z][a-zA-Z0-9_]*$') then return end
    elseif not valid[kind][r[a]] then return end
    if r.dir and not r.dir:match('^[NESW]$')
        or r.mask and not (r.mask=='0' or r.mask:match('^[1-9]%d?$') and tonumber(r.mask)<16)
        or kind=='gate' and r.state~='open' and r.state~='closed' then return end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or (r.tier and defaults[kind][r.tier]) or defaults[kind] or 255
    if r.alpha>255 then return end
    r.animated=kind=='work' and r.state=='working'
    r.key=r[a]..(b and '/'..r[b] or '')
    return r
end

local function index(spec)
    local rules,keys,lines={},{},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,name in ipairs(keys) do
        local r=parse(name)
        if not r or spec.format~=10 then return nil,'unknown_rule',name end
        local by=rules[r.kind] or {}
        if by[r.key] then return nil,'duplicate_condition',name end
        by[r.key]={index=spec.rules[name],opacity=((spec.opacity or 255)*r.alpha+127)//255}
        rules[r.kind]=by
    end
    return rules
end

local function location_map()
    local site=dfhack.world.getCurrentSite()
    if not site or not uint(site.id) or #site.buildings>16384 then return end
    local list={}
    for _,b in ipairs(site.buildings) do
        if uint(b.id) and b.site_id==site.id then
            local name=locations[df.abstract_building_type[b:getType()]]
            if list[b.id]~=nil then list[b.id]=false else list[b.id]=name or false end
        end
    end
    return list,site.id
end

-- A meeting hall is not necessarily a tavern. Verify the current site's
-- location link. Ignore bounding-box holes and suppress ambiguous overlaps.
local function zones(buildings,v,floor)
    local list=df.global.world.buildings.other.ACTIVITY_ZONE
    if not list or #list>8192 then return end
    local result,count={},0
    local ids,site_id
    for _,b in ipairs(list) do
        if b.z==v.z and on(b.spec_sub_flag.active) and b.x1<=v.x2 and b.y1<=v.y2
            and b.x2>=v.x1 and b.y2>=v.y1 then
            local name=df.civzone_type[b.type]
            if name=='MeetingHall' then name='MeetingArea' end
            if uint(b.location_id) then
                if ids==nil then
                    local ok,map,id=pcall(location_map)
                    ids,site_id=ok and map or {},id
                end
                if site_id and site_id==b.site_id then name=ids[b.location_id] or name end
            end
            if rooms[name] then
                local x1,x2=math.max(b.x1,v.x1),math.min(b.x2,v.x2)
                local y1,y2=math.max(b.y1,v.y1),math.min(b.y2,v.y2)
                count=count+(x2-x1+1)*(y2-y1+1)
                if count>65536 then return end
                for x=x1,x2 do for y=y1,y2 do
                    local k=key(x,y)
                    if floor[k] and buildings.contains(b,x,y) then
                        if result[k]==nil then result[k]=name
                        elseif result[k]~=name then result[k]=false end
                    end
                end end
            end
        end
    end
    return result
end

local function material(items,t,i)
    if not uint(t) or t>32767 or not uint(i+1) or i>2147483647 then return end
    local decoded=items.decode(t,i)
    if not decoded or not decoded.material then return end
    local m=decoded.material
    local f=m.flags
    if on(f.WOOD) then return 'wood' end
    if on(f.IS_METAL) then return 'metal' end
    if on(f.IS_GLASS) then return 'glass' end
    if on(f.IS_GEM) then return 'gem' end
    if m.reaction_product and #m.reaction_product.id<=256 then
        for _,token in ipairs(m.reaction_product.id) do
            if token=='FIRED_MAT' then return 'clay' end
        end
    end
    if on(f.IS_STONE) then return 'stone' end
    if on(f.BONE) then return 'bone' end
    if on(f.SILK) or on(f.YARN) or on(f.THREAD_PLANT) then return 'cloth' end
end

local order={'suspended','blocked','queued','assigned','working'}
local function inspect_jobs(b,buildings,jobs,units,need_refs,budget)
    if not b.jobs or #b.jobs>256 then return end
    local best,refs=0,{}
    for _,j in ipairs(b.jobs) do
        local kind=df.job_type[jobs.kind(j)]
        if not kind or kind=='ConstructBuilding' or kind=='DestroyBuilding' or jobs.holder(j)~=b then return end
        local u=jobs.worker(j)
        if u and not units.assigned(u,j) then return end
        local rank
        if on(j.flags.suspend) then rank=1
        elseif on(j.flags.item_lost) then rank=2
        elseif not u then rank=3
        else
            local p=u.pos
            local onsite=p.z==b.z and p.x>=b.x1 and p.x<=b.x2 and p.y>=b.y1 and p.y<=b.y2
                and buildings.contains(b,p.x,p.y)
            rank=onsite and j.completion_timer>0 and 5 or 4
        end
        best=math.max(best,rank)
        if need_refs and refs then
            if not j.items or #j.items>256 or #j.items>budget.left then refs=nil
            else
                budget.left=budget.left-#j.items
                for _,ref in ipairs(j.items) do
                    local i=ref.item
                    if not i or not uint(i.id) then refs=nil;break end
                    local role=ref.role==df.job_role_type.Reagent and 'input' or 'other'
                    if refs[i.id] and refs[i.id]~=role then refs=nil;break end
                    refs[i.id]=role
                end
            end
        end
    end
    return order[best] or 'idle',refs
end

local food=set('FOOD DRINK MEAT PLANT FISH FISH_RAW EGG CHEESE PLANT_GROWTH SEEDS POWDER_MISC LIQUID_MISC')
local craft=set('FIGURINE CROWN RING AMULET BRACELET EARRING SCEPTER TOTEM GOBLET')
local finished=set('BED TABLE CHAIR CABINET BOX STATUE DOOR HATCH_COVER BOOKCASE WEAPON ARMOR HELM SHIELD GLOVES SHOES PANTS TOOL TRAPCOMP AMMO INSTRUMENT BLOCKS BAR CLOTH')
local skip=set('CORPSE CORPSEPIECE REMAINS VERMIN')
local function reagent(items,i,name)
    if food[name] then return 'food' end
    if name=='WOOD' then return 'wood' end
    if name=='BOULDER' or name=='ROCK' then return 'stone' end
    if name=='BAR' or name=='BLOCKS' then
        local m=material(items,items.material_type(i),items.material_index(i))
        if m=='metal' or m=='wood' or m=='stone' then return m end
    end
    return 'other'
end
local function product(name)
    if name=='FOOD' then return 'food' end
    if name=='DRINK' then return 'drink' end
    if craft[name] then return 'craft' end
    if finished[name] then return 'other' end
end
local function combine(g,c)
    if g and c and g~=c then return 'mixed' end
    return g or c
end

-- Only physically present TEMP items count. "output" describes a finished
-- object currently held here, never its provenance, recipe, or production rate.
local function contents(b,items,refs,budget)
    local list=b.contained_items
    if not refs or not list or #list>256 or #list>budget.left then return end
    budget.left=budget.left-#list
    local input,output,seen=nil,nil,{}
    for _,entry in ipairs(list) do
        if entry.use_mode==df.building_item_role_type.TEMP then
            local i=items.live(entry.item)
            if not i or not uint(i.id) or seen[i.id] or on(i.flags.hidden) or on(i.flags.on_ground)
                or on(i.flags.spider_web) or dfhack.items.getHolderBuilding(i)~=b then return end
            seen[i.id]=true
            local name=df.item_type[items.kind(i)]
            if not name or skip[name] then return end
            if refs[i.id]=='input' then input=combine(input,reagent(items,i,name))
            -- An unreferenced finished item may already be marked in_job for hauling.
            elseif not refs[i.id] then output=combine(output,product(name)) end
        end
    end
    return input,output
end

local function choose(r,k,kind,sites,gate)
    if gate and r.gate and r.gate[kind..'/'..gate] then return r.gate[kind..'/'..gate] end
    local target,dir,mask=face[kind],nil,0
    if r.join or r.facing and target then
        for i=1,4 do
            local other=sites[step(k,i)]
            if other==kind then mask=mask|(1<<(i-1)) end
            if target and target==other then
                if dir==nil then dir=dirs[i] else dir=false end
            end
        end
        if dir and r.facing and r.facing[kind..'/'..dir] then return r.facing[kind..'/'..dir] end
        if r.join and r.join[kind..'/'..mask] then return r.join[kind..'/'..mask] end
    end
    return r.base and r.base[kind]
end

-- Nearest-light propagation on the same interior floor. No brightness is
-- accumulated, so iteration order and coincident lights cannot cause flicker.
local function lighting(lamps,indoors)
    local levels={}
    for tier=3,1,-1 do
        local next_ring={}
        for k in pairs(lamps) do
            for i=1,4 do
                local n=step(k,i)
                if indoors[n] and not levels[n] then
                    levels[n]=tostring(tier)
                    next_ring[n]=true
                end
            end
        end
        lamps=next_ring
    end
    return levels
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local root='internal/anvilweave/'
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local wild=reqscript(root..'ascii-v1/wild')
    local items,jobs,units
    local need_refs=r.input or r.output
    if need_refs or r.finish then items=reqscript(root..'host-items') end
    if r.work or need_refs then jobs=reqscript(root..'host-jobs');units=reqscript(root..'host-units') end
    local last={}
    local function project(v)
        local w,h,d=host.dimensions()
        if not uint(v.x1) or not uint(v.x2) or not uint(v.y1) or not uint(v.y2) or not uint(v.z)
            or v.x2>=w or v.y2>=h or v.z>=d or v.x1>v.x2 or v.y1>v.y2 then return {} end
        -- Observe a clipped halo even when a neighbouring tile is off screen.
        local pad=r.glow and 3 or (r.shade or r.join or r.facing) and 1 or 0
        local area={x1=math.max(0,v.x1-pad),x2=math.min(w-1,v.x2+pad),
                    y1=math.max(0,v.y1-pad),y2=math.min(h-1,v.y2+pad),z=v.z}
        local centers={}
        local cells,fire,fade,blocks=wild.survey(host,buildings,area,{},centers)
        if not cells then return {} end
        local rows,sites,lamps,floor,indoors={},{},{},{},{}
        local budget={left=8192}
        local function paint(k,pass,rule)
            if not rule or rule.opacity==0 or not inside(v,k//65536,k%65536) then return end
            local id=(pass<<48)|(v.z<<32)|k
            rows[id]={id='r'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',index=rule.index,
                selector=rule.index,layer=spec.layer or 0,rooms_pass=pass,
                opacity=math.min(fade[k] or 255,rule.opacity)}
        end
        local function discover(k,id)
            local b=buildings.find(id)
            if not b or b.id~=id or b.z~=v.z or b.centerx~=k//65536 or b.centery~=k%65536
                or not buildings.is_actual(b) or not buildings.complete(b) then return end
            local kind=df.building_type[buildings.kind(b)]
            if furniture[kind] or kind=='Workshop' or kind=='Furnace' then sites[k]=kind end
        end
        for k,id in pairs(centers) do if not fire[k] then pcall(discover,k,id) end end
        if r.zone or r.glow or r.shade or r.lamp then
            for _,info in ipairs(blocks) do
                local b=info.block
                for x=math.max(area.x1,info.bx*16),math.min(area.x2,info.bx*16+15) do
                    local occ,ds=b.occupancy[x%16],b.designation[x%16]
                    for y=math.max(area.y1,info.by*16),math.min(area.y2,info.by*16+15) do
                        local k=key(x,y)
                        if not fire[k] and cells[k] then
                            local o=occ[y%16]
                            local interior=off(ds[y%16].outside)
                            if r.lamp and r.lamp[sites[k]] and interior then
                                lamps[k]=true
                                paint(k,8,r.lamp[sites[k]])
                            elseif o.building==0 and off(o.item)
                                and (cells[k]=='f' or cells[k]=='g' or cells[k]=='o') then
                                floor[k]=true
                                if interior then indoors[k]=true end
                            end
                        end
                    end
                end
            end
        end
        if r.zone then
            local ok,map=pcall(zones,buildings,v,floor)
            if ok and map then
                for k,name in pairs(map) do paint(k,0,r.zone[name]) end
            end
        end
        if r.shade then
            for k in pairs(indoors) do
                local n,w=step(k,1),step(k,4)
                local heavy=(sites[n] and sites[w]) or sites[n-65536]
                if heavy or sites[n] or sites[w] then paint(k,1,r.shade[heavy and '2' or '1']) end
            end
        end
        if r.glow and next(lamps) then
            for k,tier in pairs(lighting(lamps,indoors)) do paint(k,2,r.glow[tier]) end
        end
        local finishes={}
        local function decorate(k,kind)
            local b=buildings.find(centers[k])
            if not b then return end
            if kind=='Workshop' or kind=='Furnace' then
                if r.station then
                    local sub=kind=='Workshop' and df.workshop_type[buildings.subtype(b)]
                    paint(k,3,r.station[sub] or r.station[kind])
                end
                if jobs then
                    local ok,state,refs=pcall(inspect_jobs,b,buildings,jobs,units,need_refs,budget)
                    if ok and state then
                        paint(k,5,r.work and r.work[state])
                        if need_refs then
                            local good,a,c=pcall(contents,b,items,refs,budget)
                            if good then
                                paint(k,6,r.input and r.input[a])
                                paint(k,7,r.output and r.output[c])
                            end
                        end
                    end
                end
            else
                local gate
                if r.gate and (kind=='Door' or kind=='Hatch') then
                    local ok,closed=pcall(function() return b.door_flags.closed end)
                    if ok then gate=on(closed) and 'closed' or off(closed) and 'open' end
                end
                paint(k,3,choose(r,k,kind,sites,gate))
            end
            if r.finish then
                local t,i=b.mat_type,b.mat_index
                local id=t..'/'..i
                if finishes[id]==nil then finishes[id]=material(items,t,i) or false end
                paint(k,4,r.finish[finishes[id]])
            end
        end
        for k,kind in pairs(sites) do
            if inside(v,k//65536,k%65536) then pcall(decorate,k,kind) end
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then rows={} end
        local added,removed={},{}
        for id,row in pairs(rows) do
            local prev=last[id]
            if not prev or prev.index~=row.index or prev.opacity~=row.opacity then added[#added+1]=row end
        end
        for id,row in pairs(last) do if not rows[id] then removed[#removed+1]=row.id end end
        last=rows
        if #added>0 or #removed>0 then return added,removed end
    end
end
