--@ module=true
-- Format 10. Native fire and live smoke establish visual evidence. Nothing
-- here starts a fire, grows a plant, moves inventory or changes map cells.
local root='internal/anvilweave/'
local alpha={front=255,blaze=255,smoke=195,plume=130,ash=180,sprout=255,
    char=255,newgrass=205,grass=150,sapling=255,shrub=255,litter=135,
    stack=255,spark=220,cinder=170}
local timed={blaze=true,smoke=true,plume=true,ash=true,sprout=true,spark=true,cinder=true}
local groups={wood='WOOD',stone='BOULDER ROCK BLOCKS',bar='BAR',cloth='CLOTH THREAD SKIN_TANNED',
    gear='WEAPON ARMOR SHOES HELM GLOVES PANTS SHIELD AMMO TOOL',
    food='MEAT FISH FISH_RAW EGG FOOD CHEESE DRINK PLANT_GROWTH',plant='SEEDS PLANT',
    gem='ROUGH GEM SMALLGEM',other='',mixed=''}
local category={}
for name,words in pairs(groups) do
    for k in words:gmatch('%S+') do category[k]=name end
end
local skip={CORPSE=true,CORPSEPIECE=true,REMAINS=true,VERMIN=true}
local soft={RoadDirt=true,RoadPaved=true,FarmPlot=true,Stockpile=true}
local floor={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true}
local land={o=true,g=true,f=true,p=true,s=true,a=true}
local base={p='sapling',s='shrub',d='char'}
local function key(x,y) return x*65536+y end
local function uint(n) return type(n)=='number' and n>=0 and math.tointeger(n)~=nil end
local function off(v) return v==false or v==0 end
local function inside(v,x,y) return x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 end

function parse(text)
    local body=type(text)=='string' and text:match('^wild%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k]~=nil then return end
        if k=='kind' and alpha[v] then r.kind=v
        elseif k=='group' and groups[v] then r.group=v
        elseif k=='tier' and v:match('^[123]$') then r.tier=tonumber(v)
        elseif k=='mask' and (v=='0' or v:match('^[1-9]%d?$') and tonumber(v)<16) then r.mask=tonumber(v)
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if not r.kind or (r.kind=='front')~=(r.mask~=nil)
        or (r.kind=='stack')~=(r.tier~=nil) or (r.kind=='stack')~=(r.group~=nil) then return end
    r.alpha=r.alpha or alpha[r.kind]
    r.animated=timed[r.kind]
    return r
end

local function index_rules(spec)
    local keys,lines,rules={},spec.lines or {},{front={},stack={}}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if not r or spec.format~=10 then return nil,'unknown_rule',k end
        local list,id=rules,r.kind
        if r.mask then list,id=rules.front,r.mask end
        if r.group then
            rules.stack[r.group]=rules.stack[r.group] or {}
            list,id=rules.stack[r.group],r.tier
        end
        if list[id] then return nil,'duplicate_condition',k end
        r.index=spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        r.track=spec.tracks and spec.tracks[k]
        list[id]=r
    end
    return rules
end

local function terrain(tt,detail)
    local name=df.tiletype[tt]
    if not name then return false end
    if name=='Fire' then return 'b' end
    if name:match('^BurningTree') then return 'burning' end
    if name:match('^TreeDead') then return 'd' end
    if name:match('^Ashes') then return 'a' end
    if name=='Sapling' then return 'p' end
    if name=='Shrub' then return 's' end
    local a=df.tiletype.attrs[tt]
    local shape,mat=df.tiletype_shape[a.shape],df.tiletype_material[a.material]
    if detail and name:match('^TreeTrunk') then return 'r' end
    if mat=='TREE' or name:match('^TreeCap') then return 't' end
    if not floor[shape] then return false end
    if detail and mat=='SOIL' then return 'o' end
    if mat=='GRASS_LIGHT' or mat=='GRASS_DARK' then return 'g' end
    return 'f'
end

local function inspect(host,buildings,v,zones,centers)
    local w,h,d=host.dimensions()
    if not (uint(w) and uint(h) and uint(d) and uint(v.z) and uint(v.x1) and uint(v.x2)
        and uint(v.y1) and uint(v.y2)) or w>65536 or h>65536 or d>65536
        or v.x2>=w or v.y2>=h or v.z>=d or v.x1>v.x2 or v.y1>v.y2
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536
        or (v.x2//16-v.x1//16+1)*(v.y2//16-v.y1//16+1)>1024 then return end
    local cells,fire,fade,blocks,cache={},{},{},{},{}
    local checks=0
    for bx=v.x1//16,v.x2//16 do for by=v.y1//16,v.y2//16 do
        local b=host.tile_block(16*bx,16*by,v.z)
        if b and b.designation and b.occupancy and b.tiletype then
            local info={block=b,bx=bx,by=by}
            local lo,hi=math.max(v.y1,16*by),math.min(v.y2,16*by+15)
            for x=math.max(v.x1,16*bx),math.min(v.x2,16*bx+15) do
                local ds,ts,os=b.designation[x%16],b.tiletype[x%16],b.occupancy[x%16]
                for y=lo,hi do
                    local j=y%16
                    local f,o=ds[j],os[j]
                    if f and o and off(f.hidden) and f.flow_size==0 then
                        local tt=ts[j]
                        if cache[tt]==nil then cache[tt]=terrain(tt,zones) end
                        local kind=cache[tt]
                        local k=key(x,y)
                        if kind and o.building>0 then
                            checks=checks+1
                            if checks>4096 then return end
                            local obj=buildings.at(x,y,v.z)
                            local name=obj and buildings.contains(obj,x,y) and df.building_type[buildings.kind(obj)]
                            if zones and name=='Stockpile' and land[kind] and uint(obj.id) then
                                zones[k]=obj.id
                            elseif centers and name and not soft[name] and land[kind]
                                and obj.centerx==x and obj.centery==y and uint(obj.id) then
                                -- Retain only the ID. A caller requesting centers removes
                                -- these cells from ground piles before inspecting inventory.
                                centers[k]=obj.id
                            elseif soft[name] then fade[k]=80
                            else kind=nil end
                        end
                        if kind then
                            if kind=='burning' or kind=='b' then fire[k]=true end
                            cells[k]=kind=='burning' and 't' or kind
                            if land[kind] and not off(o.item) then info.items=true end
                            info.visible=true
                        end
                    end
                end
            end
            if info.visible then blocks[#blocks+1]=info end
        end
    end end
    local units=df.global.world.units.active
    if not units or #units>32768 then return end
    local function protect(u)
        local x,y,z=host.unit_position(u)
        if z==v.z and uint(x) and uint(y) and inside(v,x,y) and cells[key(x,y)]
            and off(u.flags1.caged) and host.is_active(u) and host.is_alive(u)
            and dfhack.units.isVisible(u) then fade[key(x,y)]=60 end
    end
    for _,u in ipairs(units) do pcall(protect,u) end
    return cells,fire,fade,blocks
end

local function events(v,cells,fire)
    local list=df.global.world.event.fires
    if not list or #list>32768 then return end
    for _,f in ipairs(list) do
        local p=f.pos
        if p and p.z==v.z and f.timer>0 and inside(v,p.x,p.y) then
            local k=key(p.x,p.y)
            if cells[k] then fire[k]=true end
        end
    end
end

local function smoke(v,cells,blocks)
    local out,total={},0
    for _,row in ipairs(blocks) do
        local list=row.block.flows
        if list then
            total=total+#list
            if total>8192 then return end
            for _,f in ipairs(list) do
                local p=f.pos
                if f.type==df.flow_type.Smoke and off(f.flags.DEAD) and f.density>0 and p.z==v.z
                    and p.x//16==row.bx and p.y//16==row.by and inside(v,p.x,p.y) then
                    local k=key(p.x,p.y)
                    if cells[k] then out[k]=math.max(out[k] or 0,f.density) end
                end
            end
        end
    end
    return out
end

-- A cell summary never merges or owns the underlying items. Nested
-- containers, hidden items, webs and remains do not contribute.
local function inventory(items,v,cells,blocks,fruit_layer,collect)
    local out,seen,total={},{},0
    local function add(i)
        if not i or not i.flags.on_ground or i.flags.hidden or i.flags.spider_web then return end
        local p=i.pos
        if p.z~=v.z or not inside(v,p.x,p.y) then return end
        local k=key(p.x,p.y)
        if not land[cells[k]] then return end
        local name=df.item_type[items.kind(i)]
        if not name or skip[name] then return end
        local group=category[name] or 'other'
        if not collect and name=='PLANT_GROWTH' then
            local plants=df.global.world.raws.plants.all
            local m,s=items.material_index(i),items.subtype(i)
            local raw=uint(m) and m<#plants and plants[m]
            local g=raw and uint(s) and s<#raw.growths and raw.growths[s]
            if not g or items.material_type(i)~=g.mat_type then return end
            if g.id=='LEAVES' then group='litter'
            elseif fruit_layer and (g.id=='FRUIT' or g.id=='NUT') then
                local by=fruit_layer[g.id:lower()]
                if by and (by['*'] or by[raw.id]) then return end
            end
        end
        local n=items.quantity(i)
        if not uint(n) or n<1 or n>2147483647 then return end
        if collect then return collect(out,k,i,name,group,n) end
        local old=out[k]
        if not old or old.group=='litter' then out[k]={group=group,n=n}
        elseif group~='litter' then
            if old.group~=group then old.group='mixed' end
            old.n=old.n+n
        end
    end
    for _,row in ipairs(blocks) do
        if row.items then
            local ids=row.block.items
            if not ids or #ids>2048 then return end
            total=total+#ids
            if total>16384 then return end
            for _,id in ipairs(ids) do
                if not seen[id] then
                    seen[id]=true
                    add(items.live(items.find(id)))
                end
            end
        end
    end
    return out
end

-- Share the same bounds, item liveness checks and occlusion with habitat.
-- Return only synchronous observations. No native pointers are retained.
function survey(host,buildings,v,zones,centers)
    local cells,fire,fade,blocks=inspect(host,buildings,v,zones,centers)
    if cells then pcall(events,v,cells,fire) end
    return cells,fire,fade,blocks
end
function ground_items(items,v,cells,blocks,collect)
    return inventory(items,v,cells,blocks,nil,collect)
end

local function neighbours(fire,k)
    local m,n=0,0
    if k%65536>0 and fire[k-1] then m,n=1,1 end
    if fire[k+65536] then m,n=m+2,n+1 end
    if k%65536<65535 and fire[k+1] then m,n=m+4,n+1 end
    if fire[k-65536] then m,n=m+8,n+1 end
    return m,n
end

function compile(spec)
    local r,why,bad=index_rules(spec)
    if not r then return nil,why,bad end
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local clock,wind=reqscript(root..'host-time'),reqscript(root..'ascii-v1/wind')
    local items=reqscript(root..'host-items')
    local last,prior={}
    local function project(v)
        local cells,fire,fade,blocks=inspect(host,buildings,v)
        if not cells then prior=nil;return {} end
        pcall(events,v,cells,fire)
        local tick=clock.tick()
        local prev=prior and prior.z==v.z and uint(tick) and uint(prior.tick)
            and tick>=prior.tick and tick-prior.tick<=3 and prior
        local current={z=v.z,tick=tick,ashes={},growth={}}
        local rows={}
        local function paint(rule,pass,k,offset)
            if not rule or rule.opacity==0 then return end
            local id=(pass<<48)|(v.z<<32)|k
            local index=rule.index+(offset or 0)
            rows[id]={id='w'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',
                layer=spec.layer or 0,index=index,selector=index,wild_pass=pass,
                opacity=math.min(fade[k] or 255,rule.opacity)}
        end
        for k,c in pairs(cells) do
            if not fire[k] then
                if c=='a' then
                    current.ashes[k]=true
                    paint(r.ash,1,k)
                    if neighbours(fire,k)>0 then paint(r.cinder,6,k) end
                elseif c=='g' then
                    -- Only a witnessed ashes -> living grass transition
                    -- starts recovery. A saved or newly visible lawn is static.
                    local start=prev and (prev.ashes[k] and tick or prev.growth[k])
                    local age=start and tick-start
                    if age and age<32 then current.growth[k]=start end
                    paint(current.growth[k] and r.newgrass or r.grass,0,k)
                    if age and r.sprout then
                        local seq=r.sprout.track
                        if age<math.min(32,seq and seq.ticks*#seq.frames or 8) then
                            local off=seq and seq.frames[1+age//seq.ticks]-seq.frames[1] or 0
                            paint(r.sprout,2,k,off)
                        end
                    end
                elseif base[c] then paint(r[base[c]],0,k) end
            end
        end
        prior=current
        if r.litter or next(r.stack) then
            local ok,piles=pcall(inventory,items,v,cells,blocks,spec.fruit_layer)
            if ok and piles then
                for k,p in pairs(piles) do
                    if not fire[k] then
                        if p.group=='litter' then paint(r.litter,3,k)
                        else
                            local by=r.stack[p.group] or r.stack.other
                            local tier=p.n>=5 and 3 or p.n>=2 and 2 or 1
                            if by then paint(by[tier] or by[1],3,k) end
                        end
                    end
                end
            end
        end
        local w=wind.sample()
        local dir=w<0 and -65536 or w>0 and 65536 or 0
        for k in pairs(fire) do
            local mask,n=neighbours(fire,k)
            paint(r.front[mask],4,k)
            paint(r.blaze,5,k)
            if n>=2 and dir~=0 and k%65536>0 and cells[k-1] and cells[k+dir]
                and cells[k+dir-1] and not fire[k+dir-1] then paint(r.spark,7,k+dir-1) end
        end
        if r.smoke or r.plume then
            local ok,list=pcall(smoke,v,cells,blocks)
            if ok and list then
                for k,density in pairs(list) do
                    paint(density>=50 and r.plume or r.smoke,8,k)
                end
            end
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then prior=nil;rows={} end
        local edits,removed={},{}
        for id,row in pairs(rows) do
            local old=last[id]
            if not old or old.selector~=row.selector or old.opacity~=row.opacity then edits[#edits+1]=row end
        end
        for id,row in pairs(last) do if not rows[id] then removed[#removed+1]=row.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
