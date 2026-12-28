--@ module=true
-- Format 10 interior surfaces and 3x3 shops. Only scalar stamps survive a projection.
local function set(words)
    local out={}
    for word in words:gmatch('%S+') do out[word]=true end
    return out
end
local materials=set('wood metal stone soil ice gem')
local footprints=set('Stockpile FarmPlot Bridge RoadPaved RoadDirt')
local fronts=set('TradeDepot Workshop Furnace Bridge FarmPlot RoadPaved RoadDirt')
local uses=set('sleep eat rest drink')
local fields={footprint='type',facade='type',use='action',style='type',value='tier',wall='material',floor='material',seam='mask',border='mask',threshold='mask',
    trim='tier',shop='type',serving='group',meal='action'}
local choices={material=materials,tier=set('1 2 3'),group=set('food drink both'),action=set('eat drink')}
local opacity={style=125,value=215,footprint=150,floor=80,seam=140,border=180,threshold=210,trim=200}
local room=set('Bedroom DiningHall Dormitory Office Tomb Barracks MeetingHall')
local furniture=set('Chair Bed Table Cabinet Box Door Statue Bookcase DisplayFurniture Weaponrack Armorstand Coffin WindowGlass WindowGem Hatch TractionBench Slab NestBox Instrument')
local food=set('FOOD MEAT FISH EGG CHEESE PLANT PLANT_GROWTH')
local actions={Eat='eat',Drink='drink',DrinkItem='drink'}
local terrain={STONE='stone',FEATURE='stone',MINERAL='stone',LAVA_STONE='stone',FROZEN_LIQUID='ice',
    SOIL='soil',GRASS_LIGHT='soil',GRASS_DARK='soil',GRASS_DRY='soil',GRASS_DEAD='soil'}
local function uint(n) return type(n)=='number' and math.tointeger(n) and n>=0 end
local function on(f) return f==true or f==1 end
local function off(f) return f==false or f==0 end
local function key(x,y) return x*65536+y end
local function inside(v,x,y) return x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 end
local function adjacent(k,i)
    if i==1 then return k%65536>0 and k-1 or -1 end
    if i==2 then return k+65536 end
    if i==3 then return k%65536<65535 and k+1 or -1 end
    return k-65536
end

function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^decor%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
    end
    local field=fields[r.kind]
    if not field or not r[field] then return end
    for k in pairs(r) do
        if k~='kind' and k~='alpha' and k~=field and not (r.kind=='shop' and k=='state')
            and not (r.kind=='facade' and k=='size') and not (r.kind=='footprint' and k=='mask') then return end
    end
    if r.kind=='style' then
        if not room[r.type] then return end
    elseif r.kind=='use' then
        if not uses[r.action] then return end
    elseif r.kind=='footprint' then
        if not footprints[r.type] or not r.mask or tostring(tonumber(r.mask))~=r.mask or
            not uint(tonumber(r.mask)) or tonumber(r.mask)>15 then return end
        r.key=r.type..'/'..r.mask
    elseif r.kind=='facade' then
        if not fronts[r.type] or not r.size then return end
        local w,h=r.size:match('^([1-9]%d?)x([1-9]%d?)$')
        if not w or tonumber(w)>32 or tonumber(h)>32 then return end
        r.w,r.h=tonumber(w),tonumber(h)
        r.key=r.type..'/'..r.size
    elseif field=='mask' then
        if not r.mask:match('^[1-9]%d?$') or tonumber(r.mask)>15 then return end
    elseif field=='type' then
        if #r.type>80 or not r.type:match('^[A-Z][a-zA-Z0-9_]*$')
            or r.state~='rest' and r.state~='working' then return end
    elseif not choices[field][r[field]] then return end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or opacity[r.kind] or 255
    if r.alpha>255 then return end
    r.animated=r.state=='working' or r.kind=='use'
    r.key=r.key or r.mask and tonumber(r.mask) or r[field]..(r.state and '/'..r.state or '')
    return r
end

local function index(spec)
    local out,names,lines={},{},spec.lines or {}
    for name in pairs(spec.rules) do names[#names+1]=name end
    table.sort(names,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,name in ipairs(names) do
        local r=parse(name)
        if not r or spec.format~=10 then return nil,'unknown_rule',name end
        local n=spec.rules[name]
        if r.kind=='shop' or r.kind=='facade' then
            local c,w,h=spec.columns,r.w or 3,r.h or 3
            if not uint(c) or c<w or c>65536 or not uint(n) or n%c+w>c or n+(h-1)*c+w-1>65535 then
                return nil,'rectangle_bounds',name
            end
        end
        local list=out[r.kind] or {}
        if list[r.key] then return nil,'duplicate_condition',name end
        list[r.key]={index=spec.selectors and spec.selectors[name] or n,
            opacity=((spec.opacity or 255)*r.alpha+127)//255}
        out[r.kind]=list
    end
    return out
end

local function construction(items,cache,x,y,z)
    local c=df.construction.find{x=x,y=y,z=z}
    if not c or c.pos.x~=x or c.pos.y~=y or c.pos.z~=z then return end
    local t,i=c.mat_type,c.mat_index
    if not uint(t) or not uint(i+1) then return end
    local id=t..'/'..i
    if cache[id]==nil then
        local info=items.decode(t,i)
        local f=info and info.material and info.material.flags
        cache[id]=f and (on(f.WOOD) and 'wood' or on(f.IS_METAL) and 'metal'
            or (on(f.IS_GEM) or on(f.IS_GLASS)) and 'gem' or on(f.IS_STONE) and 'stone') or false
    end
    return cache[id] or nil
end

-- Sample just the visible plane, plus a one-cell halo for four-neighbour masks.
-- The geometry map includes occupied cells so furniture cannot move a border.
local function survey(host,items,buildings,area,z,r)
    local shape,mat,outside,clear,objects,fire={},{},{},{},{},{}
    local cache,finishes,ground={},{},{}
    local checks=0
    local fires=df.global.world.event.fires
    if not fires or #fires>65536 then return end
    for _,f in ipairs(fires) do
        local p=f.pos
        if f.timer>0 and p.z==z and inside(area,p.x,p.y) then fire[key(p.x,p.y)]=true end
    end
    for bx=area.x1//16,area.x2//16 do for by=area.y1//16,area.y2//16 do
        local b=host.tile_block(16*bx,16*by,z)
        if b then
            local lo,hi=math.max(area.y1,16*by),math.min(area.y2,16*by+15)
            for x=math.max(area.x1,16*bx),math.min(area.x2,16*bx+15) do
                local ds,os,ts=b.designation[x%16],b.occupancy[x%16],b.tiletype[x%16]
                for y=lo,hi do
                    local j,k=y%16,key(x,y)
                    local d,o=ds[j],os[j]
                    if d and o and off(d.hidden) and d.flow_size==0 and not fire[k] then
                        local tt=ts[j]
                        local info=cache[tt]
                        if info==nil then
                            local a=df.tiletype.attrs[tt]
                            local s=a and df.tiletype_shape[a.shape]
                            local m=a and df.tiletype_material[a.material]
                            info=(s=='FLOOR' or s=='WALL') and (m=='CONSTRUCTION' or terrain[m])
                                and {kind=s=='WALL' and 'wall' or 'floor',material=terrain[m],built=m=='CONSTRUCTION'} or false
                            cache[tt]=info
                        end
                        if info then
                            shape[k]=info.kind
                            if on(d.outside) then outside[k]=true elseif off(d.outside) then outside[k]=false end
                            if info.built then
                                local ok,m=pcall(construction,items,finishes,x,y,z)
                                if ok then mat[k]=m end
                            else mat[k]=info.material end
                            if o.building==0 and off(o.item) then
                                clear[k]=info.built and 'built' or 'natural'
                            elseif o.building>0 and (r.shop or r.serving or r.meal or r.use or r.footprint or r.facade) then
                                ground[k]=not off(o.item)
                                checks=checks+1
                                if checks>4096 then return end
                                local bld=buildings.at(x,y,z)
                                if bld and buildings.contains(bld,x,y) then objects[k]=bld end
                            end
                        end
                    end
                end
            end
        end
    end end
    return shape,mat,outside,clear,objects,ground
end

local function visible(i,items)
    return i and items.live(i) and uint(i.id) and off(i.flags.hidden)
        and off(i.flags.spider_web) and off(i.flags.on_ground)
end

-- Derived decoration tier, not the game's room value. Inspect the whole zone
-- to keep its border stable while panning. Skip hidden furnishings and TEMP contents.
local function tier(zone,items,buildings,host,budget)
    local list=zone.contained_buildings
    if not list or #list>1024 or #list>budget.left then return end
    budget.left=budget.left-#list
    local best=-1
    for _,b in ipairs(list) do
        local x,y=b.centerx,b.centery
        if b.z==zone.z and x>=zone.x1 and x<=zone.x2 and y>=zone.y1 and y<=zone.y2
            and furniture[df.building_type[buildings.kind(b)]] and buildings.contains(zone,x,y)
            and buildings.is_actual(b) and buildings.complete(b) then
            local block=host.tile_block(x,y,b.z)
            if block and off(block.designation[x%16][y%16].hidden) and buildings.at(x,y,b.z)==b then
                local held=b.contained_items
                if not held or #held>256 or #held>budget.left then return end
                budget.left=budget.left-#held
                for _,rec in ipairs(held) do
                    local i=rec.item
                    if rec.use_mode==df.building_item_role_type.PERM and visible(i,items)
                        and dfhack.items.getHolderBuilding(i)==b then
                        local q=items.quality(i)
                        if uint(q) and q<=6 then best=math.max(best,q) end
                    end
                end
            end
        end
    end
    if best>=0 then return best>=4 and '3' or best>=1 and '2' or '1' end
end
-- DF stores the last evaluated total on a location, not on each attached zone.
-- Never copy a location's total into a private room or fabricate an appraisal.
local function values()
    local site=dfhack.world.getCurrentSite()
    local settings=df.global.plotinfo.main.custom_difficulty
    if not site or not uint(site.id) or #site.buildings>8192 then return end
    local info={}
    for _,loc in ipairs(site.buildings) do
        if uint(loc.id) and loc.site_id==site.id then
            local name=df.abstract_building_type[loc:getType()]
            local lo,hi
            if name=='TEMPLE' then lo,hi=settings.temple_value,settings.temple_complex_value
            elseif name=='GUILDHALL' then lo,hi=settings.guildhall_value,settings.grand_guildhall_value end
            if info[loc.id]~=nil then info[loc.id]=false
            elseif uint(lo) and lo>0 and uint(hi) and hi>lo then
                local v=loc.contents and loc.contents.location_value
                info[loc.id]=uint(v) and {scope='location',source='location_value',location_id=loc.id,
                    site_id=site.id,kind=name,value=v,lower=lo,upper=hi,tier=v>=hi and 3 or v>=lo and 2 or 1} or false
            else info[loc.id]=false end
        end
    end
    return info
end

local function linked(zone,info)
    local ref=info and info[zone.location_id]
    if ref and ref.site_id==zone.site_id and df.civzone_type[zone.type]=='MeetingHall' then return ref end
end

-- Snapshot only. The result has no DF references and is never persisted.
function room_value(id)
    if not uint(id) or id>2147483647 then return nil,'invalid_zone' end
    local zones=df.global.world.buildings.other.ACTIVITY_ZONE
    if not zones or #zones>8192 then return nil,'unavailable' end
    local zone
    for _,b in ipairs(zones) do
        if b.id==id then
            if zone or not on(b.spec_sub_flag.active) then return nil,'invalid_zone' end
            zone=b
        end
    end
    if not zone then return nil,'invalid_zone' end
    if not uint(zone.location_id) then return nil,'unavailable' end
    local record=linked(zone,values())
    if not record then return nil,'unavailable' end
    record.zone_id=id
    return record
end

local function regions(host,items,buildings,area,shape,trim,worth)
    local zones=df.global.world.buildings.other.ACTIVITY_ZONE
    local ids,tiers,style,grades={},{},{},{}
    if not zones or #zones>8192 then return ids,tiers,style,grades end
    local info
    if worth then
        local ok,data=pcall(values)
        if ok then info=data end
    end
    local count,budget=0,{left=8192}
    for _,b in ipairs(zones) do
        if b.z==area.z and on(b.spec_sub_flag.active) and uint(b.id) and room[df.civzone_type[b.type]]
            and b.x1<=area.x2 and b.y1<=area.y2 and b.x2>=area.x1 and b.y2>=area.y1 then
            local x1,x2=math.max(area.x1,b.x1),math.min(area.x2,b.x2)
            local y1,y2=math.max(area.y1,b.y1),math.min(area.y2,b.y2)
            count=count+(x2-x1+1)*(y2-y1+1)
            if count>65536 then return {},{},{},{} end
            style[b.id]=df.civzone_type[b.type]
            local record=linked(b,info)
            if record then grades[b.id]=tostring(record.tier) end
            if trim then
                local ok,n=pcall(tier,b,items,buildings,host,budget)
                if ok then tiers[b.id]=n end
            end
            for x=x1,x2 do for y=y1,y2 do
                local k=key(x,y)
                if shape[k] and buildings.contains(b,x,y) then
                    if ids[k]==nil then ids[k]=b.id elseif ids[k]~=b.id then ids[k]=false end
                end
            end end
        end
    end
    return ids,tiers,style,grades
end

local function masks(k,kind,shape,mat,outside,ids)
    local s,b,t=0,0,0
    for i=1,4 do
        local n=adjacent(k,i)
        local other,bit=shape[n],1<<(i-1)
        if other then
            if other~=kind or mat[k] and mat[n] and mat[n]~=mat[k] then s=s|bit end
            if kind=='floor' then
                if ids[k] and ids[n]~=false and (other=='wall' or ids[n]~=ids[k]) then b=b|bit end
                if outside[k]==false and other=='floor' and outside[n] then t=t|bit end
            end
        end
    end
    return s,b,t
end

local function foodgroup(i,items)
    local name=df.item_type[items.kind(i)]
    if name=='DRINK' then return 'drink' end
    if food[name] then return 'food' end
end

local function serving(b,items,budget)
    local held=b.contained_items
    if not held or #held>256 or #held>budget.left then return end
    budget.left=budget.left-#held
    local group,ids=nil,{}
    for _,rec in ipairs(held) do
        if rec.use_mode==df.building_item_role_type.TEMP then
            local i=rec.item
            if not visible(i,items) or ids[i.id] or dfhack.items.getHolderBuilding(i)~=b then return end
            local name=foodgroup(i,items)
            if name then
                group=group and group~=name and 'both' or name
                ids[i.id]=name
            end
        end
    end
    return group,ids
end

local function activity(b,jobs,units,buildings)
    if not b.jobs or #b.jobs>256 then return end
    local working=false
    for _,j in ipairs(b.jobs) do
        local name=df.job_type[jobs.kind(j)]
        if not name or name=='ConstructBuilding' or name=='DestroyBuilding' or jobs.holder(j)~=b then return end
        local u=jobs.worker(j)
        if u then
            if not units.assigned(u,j) then return end
            local pos=u.pos
            if off(j.flags.suspend) and off(j.flags.item_lost) and j.completion_timer>0
                and pos.z==b.z and inside(b,pos.x,pos.y) and buildings.contains(b,pos.x,pos.y) then working=true end
        end
    end
    return working and 'working' or 'rest'
end

-- A positive Eat/Drink timer alone is insufficient. Require a live, physical
-- matching reagent carried by the diner or actually kept on a nearby table.
local function dining(u,k,z,plates,host,items,jobs,units)
    local j=units.current_job(u)
    local action=j and actions[df.job_type[jobs.kind(j)]]
    if not action or not host.is_citizen(u) or jobs.worker(j)~=u or not units.assigned(u,j)
        or not off(j.flags.suspend) or not off(j.flags.item_lost) or not (j.completion_timer>0)
        or j.pos.x~=k//65536 or j.pos.y~=k%65536 or j.pos.z~=z or not j.items or #j.items>256 then return end
    local target=action=='eat' and 'food' or 'drink'
    for _,rec in ipairs(j.items) do
        local i=rec.item
        if rec.role==df.job_role_type.Reagent and visible(i,items) and foodgroup(i,items)==target then
            if on(i.flags.in_inventory) and items.holder(i)==u then return action end
            for n=0,4 do
                local ids=plates[n==0 and k or adjacent(k,n)]
                if ids and ids[i.id]==target then return action end
            end
        end
    end
end

local function in_bed(u,x,y,z,jobs,units,host)
    local j=units.current_job(u)
    if not j or not on(u.flags1.on_ground) then return end
    local kind=df.job_type[jobs.kind(j)]
    if (kind=='Sleep' or kind=='Rest') and host.is_citizen(u) and jobs.worker(j)==u and units.assigned(u,j)
        and off(j.flags.suspend) and off(j.flags.item_lost) and j.completion_timer>0
        and j.pos.x==x and j.pos.y==y and j.pos.z==z then
        return kind=='Sleep' and 'sleep' or 'rest'
    end
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local root='internal/anvilweave/'
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local items=reqscript(root..'host-items')
    local units,jobs
    if r.shop or r.meal or r.use then units=reqscript(root..'host-units');jobs=reqscript(root..'host-jobs') end
    local last={}
    local function project(v)
        local w,h,d=host.dimensions()
        if not (uint(w) and uint(h) and uint(d) and uint(v.x1) and uint(v.y1)
            and uint(v.x2) and uint(v.y2) and uint(v.z)) or w>65536 or h>65536 or d>65536
            or v.x2>=w or v.y2>=h or v.z>=d or v.x1>v.x2 or v.y1>v.y2
            or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return end
        local area={x1=math.max(0,v.x1-1),y1=math.max(0,v.y1-1),x2=math.min(w-1,v.x2+1),
            y2=math.min(h-1,v.y2+1),z=v.z}
        local shape,mat,outside,clear,objects,ground=survey(host,items,buildings,area,v.z,r)
        if not shape then return end
        local ids,tiers,style,grades={},{},{},{}
        if r.floor or r.border or r.trim or r.threshold or r.seam or r.style or r.value then
            local ok,a,b,c,d=pcall(regions,host,items,buildings,area,shape,r.trim,r.value)
            if ok then ids,tiers,style,grades=a,b,c,d end
        end
        local plates,budget,shops,fixtures,shapes={},{left=8192},{},{},{}
        for k,b in pairs(objects) do
            local name=df.building_type[buildings.kind(b)]
            if b.z==v.z and (buildings.is_actual(b) or name=='Stockpile') and buildings.complete(b) then
                if (r.footprint and footprints[name] or r.facade and fronts[name]) and uint(b.id) then
                    local w,h=b.x2-b.x1+1,b.y2-b.y1+1
                    if w>0 and h>0 then
                        shapes[k]=name
                        local rule=r.facade and r.facade[name..'/'..w..'x'..h]
                        if rule then shops[b.id]=rule end
                    end
                end
                if r.use and (name=='Chair' or name=='Bed') and b.centerx==k//65536 and b.centery==k%65536 then
                    fixtures[k]=name
                end
                if name=='Table' and (r.serving or r.meal or r.use) and b.centerx==k//65536 and b.centery==k%65536 then
                    local ok,group,refs=pcall(serving,b,items,budget)
                    if ok and group then refs.group=group;plates[k]=refs end
                elseif r.shop and (name=='Workshop' or name=='Furnace') and b.x2-b.x1==2 and b.y2-b.y1==2
                    and inside(v,k//65536,k%65536) and shops[b.id]==nil then
                    local ok,state=pcall(activity,b,jobs,units,buildings)
                    local sub=name=='Workshop' and df.workshop_type[buildings.subtype(b)] or name
                    local pick
                    if ok and state then
                        if state=='working' then
                            pick=sub and r.shop[sub..'/working'] or r.shop[name..'/working']
                        end
                        pick=pick or sub and r.shop[sub..'/rest'] or r.shop[name..'/rest']
                    end
                    shops[b.id]=pick or false
                end
            end
        end
        local active=df.global.world.units.active
        if not active or #active>32768 then return end
        local faded,meals={},{}
        local function protect(u)
            local x,y,z=host.unit_position(u)
            if z~=v.z or not inside(v,x,y) or not off(u.flags1.caged) or not host.is_alive(u)
                or not host.is_active(u) or not dfhack.units.isVisible(u) then return end
            local k=key(x,y)
            if not shape[k] then return end
            faded[k]=true
            if r.meal or r.use then
                local action=dining(u,k,z,plates,host,items,jobs,units)
                local rule
                if action then
                    rule=fixtures[k]=='Chair' and r.use and r.use[action] or r.meal and r.meal[action]
                elseif fixtures[k]=='Bed' then
                    rule=r.use[in_bed(u,x,y,z,jobs,units,host)]
                end
                if rule then
                    if meals[k]==nil then meals[k]=rule elseif meals[k]~=rule then meals[k]=false end
                end
            end
        end
        for _,u in ipairs(active) do pcall(protect,u) end
        local stamps,added,n={},{},0
        local function paint(k,pass,rule,offset)
            if not rule or rule.opacity==0 then return end
            n=n+1
            if n>32768 then error('decor_capacity') end
            local id=(pass<<48)|(v.z<<32)|k
            local index=rule.index+(offset or 0)
            local a=faded[k] and pass~=7 and math.min(60,rule.opacity) or rule.opacity
            local stamp=(index<<8)|a
            stamps[id]=stamp
            if last[id]~=stamp then
                added[#added+1]={id='d'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',
                    index=index,layer=spec.layer or 0,decor_pass=pass,opacity=a}
            end
        end
        for k,kind in pairs(shape) do
            local x,y=k//65536,k%65536
            if inside(v,x,y) then
                if kind=='wall' or clear[k] and (clear[k]=='built' or outside[k]==false or ids[k]) then
                    paint(k,0,r[kind] and r[kind][mat[k]])
                    if kind=='floor' and r.style and ids[k] then paint(k,8,r.style[style[ids[k]]]) end
                    if r.seam or r.border or r.threshold or r.trim or r.value then
                        local s,b,t=masks(k,kind,shape,mat,outside,ids)
                        paint(k,1,r.seam and r.seam[s])
                        paint(k,2,r.border and r.border[b])
                        paint(k,3,r.threshold and r.threshold[t])
                        if b>0 then
                            local grade=grades[ids[k]]
                            if grade and r.value then paint(k,4,r.value[grade])
                            elseif r.trim then paint(k,4,r.trim[tiers[ids[k]]]) end
                        end
                    end
                end
                local b=objects[k]
                if b and shops[b.id] then
                    paint(k,5,shops[b.id],(y-b.y1)*spec.columns+x-b.x1)
                elseif r.footprint and shapes[k] and footprints[shapes[k]] and not ground[k] then
                    local mask=0
                    for i=1,4 do
                        local n=adjacent(k,i)
                        if shapes[n] and objects[n].id==b.id then mask=mask|(1<<(i-1)) end
                    end
                    paint(k,5,r.footprint[shapes[k]..'/'..mask])
                end
                if plates[k] and r.serving then paint(k,6,r.serving[plates[k].group]) end
                if meals[k] then paint(k,7,meals[k]) end
            end
        end
        return stamps,added
    end
    return function(v)
        local ok,now,added=pcall(project,v)
        if not ok or not now then now,added={},{} end
        local removed={}
        for id in pairs(last) do if not now[id] then removed[#removed+1]='d'..id end end
        last=now
        if #added>0 or #removed>0 then return added,removed end
    end
end
