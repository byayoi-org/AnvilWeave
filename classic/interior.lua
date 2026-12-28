--@ module=true
-- Read-only, format 10. Physical contents and work assignments are sampled
-- synchronously. Nothing in the renderer retains a native pointer or raw index.
local function set(s)
    local out={}
    for k in s:gmatch('%S+') do out[k]=true end
    return out
end
local fixtures=set('Chair Bed Table Cabinet Box Door Coffin Statue Bookcase DisplayFurniture Weaponrack Armorstand TractionBench Slab NestBox Instrument')
local displays=set('DisplayFurniture Weaponrack Armorstand Bookcase Cabinet Box Table')
local states=set('idle queued assigned working suspended blocked')
local groups=set('weapon armor ammo book gem craft food drink other mixed')
local food=set('FOOD DRINK MEAT PLANT FISH FISH_RAW EGG CHEESE PLANT_GROWTH SEEDS POWDER_MISC LIQUID_MISC')
local shells=set('BARREL BIN BOX BAG BUCKET FLASK BACKPACK QUIVER TOOL')
local hidden=set('CORPSE CORPSEPIECE REMAINS VERMIN')
local category={WEAPON='weapon',AMMO='ammo',BOOK='book',DRINK='drink'}
for k in pairs(food) do category[k]=category[k] or 'food' end
for label,names in pairs{armor='ARMOR SHOES PANTS SHIELD HELM GLOVES',gem='SMALLGEM ROUGH GEM',
    craft='FIGURINE CROWN RING AMULET BRACELET EARRING SCEPTER TOTEM'} do
    for k in names:gmatch('%S+') do category[k]=label end
end
local function token(s)
    return type(s)=='string' and #s<=80 and s:match('^[A-Z][A-Z0-9_]*$')
end
local function uint(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end
local function key(kind,sub,source)
    return kind..(sub and '/s/'..sub or source and '/m/'..source or '')
end
local fields={fixture='type',station='type',production='state',exhibit='group',food='type',pantry='type'}
function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^interior%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for part in (body..','):gmatch('(.-),') do
        local k,v=part:match('^([a-z]+):([a-zA-Z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
    end
    local kind=r.kind
    local field=fields[kind]
    if not field or not r[field] then return end
    local item=kind=='food' or kind=='pantry'
    for k in pairs(r) do
        if k~='kind' and k~=field and k~='alpha'
            and not (item and (k=='subtype' or k=='source')) then return end
    end
    if kind=='fixture' and not fixtures[r.type] or kind=='production' and not states[r.state]
        or kind=='exhibit' and not groups[r.group] then return end
    if kind=='station' and (#r.type>80 or not r.type:match('^[A-Z][a-zA-Z0-9_]*$')) then return end
    if item then
        if r.subtype and r.source or r.subtype and not token(r.subtype) or r.source and not token(r.source)
            or not food[r.type] and not (r.type=='MIXED' and not r.source and not r.subtype) then return end
    end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or 255
    if r.alpha>255 then return end
    r.key=key(r[field],r.subtype,r.source)
    return r
end

local function index(spec)
    local rules,keys,lines={},{},spec.lines or {}
    for name in pairs(spec.rules) do keys[#keys+1]=name end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,name in ipairs(keys) do
        local rule=parse(name)
        if not rule or spec.format~=10 then return nil,'unknown_rule',name end
        local by=rules[rule.kind] or {}
        if by[rule.key] then return nil,'duplicate_condition',name end
        by[rule.key]={index=spec.rules[name],opacity=((spec.opacity or 255)*rule.alpha+127)//255}
        rules[rule.kind]=by
    end
    return rules
end

-- A positive countdown by itself does not confirm that a worker has arrived.
local levels={'suspended','blocked','queued','assigned','working'}
local function activity(b,buildings,jobs,units)
    if not b.jobs or #b.jobs>256 then return end
    if #b.jobs==0 then return 'idle' end
    local best=0
    for _,j in ipairs(b.jobs) do
        local kind=df.job_type[jobs.kind(j)]
        if not kind or kind=='ConstructBuilding' or kind=='DestroyBuilding' or jobs.holder(j)~=b then return end
        local u=jobs.worker(j)
        if u and not units.assigned(u,j) then return end
        local rank
        if j.flags.suspend then rank=1
        elseif j.flags.item_lost then rank=2
        elseif not u then rank=3
        else
            local p=u.pos
            local onsite=p.z==b.z and p.x>=b.x1 and p.x<=b.x2 and p.y>=b.y1 and p.y<=b.y2
                and buildings.contains(b,p.x,p.y)
            rank=onsite and j.completion_timer>0 and 5 or 4
        end
        best=math.max(best,rank)
    end
    return levels[best]
end
local function visible(items,i)
    return i and items.live(i) and uint(i.id) and not i.flags.on_ground and not i.flags.hidden
        and not i.flags.spider_web and not hidden[df.item_type[items.kind(i)]]
end
local function exhibit(b,items)
    if not b.contained_items or #b.contained_items>256 then return end
    local group,seen=nil,{}
    for _,entry in ipairs(b.contained_items) do
        -- Structural PERM parts and pending assignments are never exhibits.
        if entry.use_mode==df.building_item_role_type.TEMP then
            local i=entry.item
            if not visible(items,i) or seen[i.id] or dfhack.items.getHolderBuilding(i)~=b then return end
            seen[i.id]=true
            local name=df.item_type[items.kind(i)]
            if not name then return end
            local c=category[name] or 'other'
            group=group and group~=c and 'mixed' or c
        end
    end
    return group
end
local function subtype(items,i)
    local t,n=items.kind(i),items.subtype(i)
    if uint(n) and n<items.subtype_count(t) then
        local d=items.subtype_def(t,n)
        return d and token(d.id) or nil
    end
end
local function origin(items,i)
    local mat=items.material_token(items.material_type(i),items.material_index(i))
    local family,id=mat:match('^([A-Z_]+):([A-Z0-9_]+):')
    if family=='PLANT_MAT' then family='PLANT' end
    if family=='CREATURE_MAT' then family='CREATURE' end
    if family=='PLANT' or family=='CREATURE' then return token(id),family end
end
local function merge(items,p,i,name)
    if not food[name] then p.invalid=true;return end
    local ok,sub=pcall(subtype,items,i)
    if not ok then sub=nil end
    local valid,src,family=pcall(origin,items,i)
    if not valid then src,family=nil,nil end
    if not p.kind then
        p.kind,p.sub,p.src,p.family=name,sub,src,family
    elseif p.kind~=name or p.sub~=sub or p.src~=src or p.family~=family then
        p.mixed=true
    end
end
local function select_rule(by,p)
    if not by or not p.kind or p.invalid then return end
    if p.mixed then return by.MIXED end
    return p.sub and by[key(p.kind,p.sub)] or p.src and by[key(p.kind,nil,p.src)]
        or p.family and by[key(p.kind,nil,p.family)] or by[p.kind]
end
local function inside(items,parent,budget,by)
    local list=dfhack.items.getContainedItems(parent)
    if not list or #list==0 or #list>256 or #list>budget.left then return end
    budget.left=budget.left-#list
    local p,seen={},{[parent.id]=true}
    for _,i in ipairs(list) do
        if not visible(items,i) or seen[i.id] or not i.flags.in_inventory or items.container(i)~=parent
            or not uint(items.quantity(i)) or items.quantity(i)==0 then return end
        if i.flags.container and #dfhack.items.getContainedItems(i)>0 then return end
        seen[i.id]=true
        merge(items,p,i,df.item_type[items.kind(i)])
        if p.invalid then return end
    end
    return select_rule(by,p)
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local root='internal/anvilweave/'
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local items,wild=reqscript(root..'host-items'),reqscript(root..'ascii-v1/wild')
    local jobs,units
    if r.production then jobs=reqscript(root..'host-jobs');units=reqscript(root..'host-units') end
    local last={}
    local function collect(out,k,i,name)
        local p=out[k]
        if not p then
            p={shell=shells[name] and i or nil}
            out[k]=p
        else p.shell=nil end
        if r.food and not p.invalid then merge(items,p,i,name) end
    end
    local function project(v)
        local centers={}
        local cells,fire,fade,blocks=wild.survey(host,buildings,v,{},centers)
        if not cells then return {} end
        local rows={}
        local function paint(k,pass,rule)
            if not rule or rule.opacity==0 then return end
            local id=(pass<<48)|(v.z<<32)|k
            rows[id]={id='i'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',index=rule.index,
                selector=rule.index,layer=spec.layer or 0,interior_pass=pass,
                opacity=math.min(fade[k] or 255,rule.opacity)}
        end
        local function site(k,id)
            local b=buildings.find(id)
            if not b or b.z~=v.z or b.centerx~=k//65536 or b.centery~=k%65536
                or not buildings.is_actual(b) or not buildings.complete(b) then return end
            local kind=df.building_type[buildings.kind(b)]
            if kind=='Workshop' or kind=='Furnace' then
                if r.station then
                    local sub=kind=='Workshop' and df.workshop_type[buildings.subtype(b)]
                    paint(k,0,r.station[sub] or r.station[kind])
                end
                if r.production then paint(k,1,r.production[activity(b,buildings,jobs,units)]) end
            elseif fixtures[kind] then
                paint(k,0,r.fixture and r.fixture[kind])
                if r.exhibit and displays[kind] then paint(k,1,r.exhibit[exhibit(b,items)]) end
            end
        end
        for k,id in pairs(centers) do
            cells[k]=nil
            if not fire[k] and (r.fixture or r.station or r.production or r.exhibit) then pcall(site,k,id) end
        end
        if not r.food and not r.pantry then return rows end
        for k in pairs(fire) do cells[k]=nil end
        local ok,piles=pcall(wild.ground_items,items,v,cells,blocks,collect)
        if not ok or not piles then return rows end
        local budget={left=8192}
        for k,p in pairs(piles) do
            if p.shell and r.pantry and budget.left>0 then
                local good,badge=pcall(inside,items,p.shell,budget,r.pantry)
                if good then paint(k,2,badge) end
            else paint(k,2,select_rule(r.food,p)) end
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
