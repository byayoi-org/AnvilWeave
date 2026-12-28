--@ module=true
-- Format 10, visible ground inventory and stockpile declarations only.
-- Only scalar summaries survive a projection. No world-specific indices are
-- stored in artist rules or reused when another save loads.
local root='internal/anvilweave/'
local function set(words)
    local values={}
    for s in words:gmatch('%S+') do values[s]=true end
    return values
end
local flags={'animals','food','furniture','corpses','refuse','stone','ammo','coins',
    'bars_blocks','gems','finished_goods','leather','cloth','wood','weapons','armor','sheet'}
local classes={empty=true,mixed=true}
for _,k in ipairs(flags) do classes[k]=true end
local badges=set('empty food drink seed wood stone metal gem gear cloth mixed other nested')
local containers=set('BARREL BIN BOX BAG BUCKET FLASK BACKPACK QUIVER TOOL')
local skip=set('CORPSE CORPSEPIECE REMAINS VERMIN')
local gems=set('ROUGH SMALLGEM GEM')
local category={}
for name,words in pairs{food='FOOD MEAT FISH FISH_RAW EGG CHEESE PLANT PLANT_GROWTH',
    drink='DRINK',seed='SEEDS',wood='WOOD',stone='BOULDER BLOCKS ROCK',metal='BAR',
    gem='ROUGH SMALLGEM GEM',gear='WEAPON ARMOR SHOES HELM GLOVES PANTS SHIELD AMMO TOOL',
    cloth='CLOTH THREAD SKIN_TANNED'} do
    for k in words:gmatch('%S+') do category[k]=name end
end
local function token(s)
    return type(s)=='string' and #s<=80 and s:match('^[A-Z][A-Z0-9_]*$')
end
local function uint(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end

function parse(text)
    local body=type(text)=='string' and #text<=128 and text:match('^goods%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for p in (body..','):gmatch('(.-),') do
        local k,v=p:match('^([a-z]+):([A-Za-z0-9_]+)$')
        if not k or r[k] then return end
        r[k]=v
    end
    local kind=r.kind
    local id
    if kind=='item' and token(r.type) then
        if r.subtype and r.mineral then return end
        if r.subtype and not token(r.subtype) or r.mineral and not token(r.mineral) then return end
        id=r.type..(r.subtype and '/s/'..r.subtype or r.mineral and '/m/'..r.mineral or '')
    elseif kind=='family' and (r.family=='gem' or r.family=='ore') then id=r.family
    elseif kind=='zone' and classes[r.class] then id=r.class
    elseif kind=='inside' and badges[r.content] then id=r.content
    elseif kind=='fill' and (r.tier or ''):match('^[123]$') then id=tonumber(r.tier)
    elseif kind=='wear' and (r.level or ''):match('^[123]$') then id=tonumber(r.level)
    elseif kind=='rot' then id='rotten'
    else return end
    local fields={zone='class',inside='content',family='family',wear='level',fill='tier'}
    for k in pairs(r) do
        if k~='kind' and k~='alpha' and k~=fields[kind]
            and not (kind=='item' and (k=='type' or k=='subtype' or k=='mineral')) then return end
    end
    if r.alpha and not r.alpha:match('^[1-9]%d?%d?$') then return end
    r.alpha=tonumber(r.alpha) or 255
    if r.alpha>255 then return end
    r.key=id
    return r
end

local function index(spec)
    local result,keys,lines={},{},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,k in ipairs(keys) do
        local rule=parse(k)
        if not rule or spec.format~=10 then return nil,'unknown_rule',k end
        local by=result[rule.kind] or {}
        if by[rule.key] then return nil,'duplicate_condition',k end
        by[rule.key]={index=spec.rules[k],opacity=((spec.opacity or 255)*rule.alpha+127)//255}
        result[rule.kind]=by
    end
    return result
end

local function stockpile(buildings,id)
    local b=buildings.find(id)
    if not b or df.building_type[buildings.kind(b)]~='Stockpile' then return end
    local f=b.settings.flags
    local active
    for _,k in ipairs(flags) do
        if f[k] then
            if active then return 'mixed' end
            active=k
        end
    end
    return active or 'empty'
end

local function subtype(items,i)
    local n=items.subtype(i)
    if not uint(n) then return end
    local t=items.kind(i)
    if n>=items.subtype_count(t) then return end
    local def=items.subtype_def(t,n)
    return def and token(def.id) or nil
end

local function inorganic(items,i,kind)
    if items.material_type(i)~=0 then return end
    local n=items.material_index(i)
    if not uint(n) then return end
    local m=items.decode(0,n)
    local raw=m and m.inorganic
    if not raw then return end
    local mineral=token(raw.id)
    local family
    if kind=='BOULDER' and raw.flags.METAL_ORE then family='ore'
    elseif gems[kind] and m.material.flags.IS_GEM then family='gem' end
    return mineral,family
end

-- Fail closed on missing, stale or contradictory containment information.
-- In particular an unknown container must never acquire an empty badge.
local function contents(items,i,kind,budget)
    local children=dfhack.items.getContainedItems
    if not children or not containers[kind] then return end
    local seen={[i.id]=true}
    local entries,total,category_seen,nested=0,0
    local function visit(parent,depth)
        local list=children(parent)
        if not list or #list>256 or (depth>4 and #list>0) then return false end
        for _,child in ipairs(list) do
            entries=entries+1
            budget.left=budget.left-1
            if entries>256 or budget.left<0 or not items.live(child) or not uint(child.id)
                or seen[child.id] or child.flags.hidden or child.flags.on_ground or child.flags.spider_web
                or not child.flags.in_inventory or items.container(child)~=parent then return false end
            seen[child.id]=true
            local name=df.item_type[items.kind(child)]
            local count=items.quantity(child)
            if not name or skip[name] or not uint(count) or count<1 or count>2147483647 then return false end
            total=total+count
            local group=category[name] or 'other'
            if not category_seen then category_seen=group
            elseif category_seen~=group then category_seen='mixed' end
            if depth>1 then nested=true end
            if child.flags.container and not visit(child,depth+1) then return false end
        end
        return true
    end
    if not visit(i,1) or kind=='TOOL' and entries==0 then return end
    return nested and 'nested' or category_seen or 'empty',total
end

function compile(spec)
    local r,why,bad=index(spec)
    if not r then return nil,why,bad end
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local items=reqscript(root..'host-items')
    local wild=reqscript(root..'ascii-v1/wild')
    local last={}
    local function collect(result,k,i,kind)
        local ok,sub=pcall(subtype,items,i)
        if not ok then sub=nil end
        local valid,mat,family=pcall(inorganic,items,i,kind)
        if not valid then mat,family=nil,nil end
        local wear=r.wear and items.wear(i) or 0
        if not uint(wear) or wear>3 then wear=0 end
        local p=result[k]
        if p then
            -- Several separate objects on a tile do not have a common interior.
            p.single=nil
            if p.kind~=kind or p.sub~=sub or p.mat~=mat then
                p.kind,p.sub,p.mat,p.family='MIXED',nil,nil,nil
            end
            p.wear=math.max(p.wear,wear)
            p.rot=p.rot or i.flags.rotten
        else
            result[k]={kind=kind,sub=sub,mat=mat,family=family,wear=wear,rot=i.flags.rotten,single=i}
        end
    end
    local function project(v)
        local zones={}
        local cells,fire,fade,blocks=wild.survey(host,buildings,v,zones)
        if not cells then return {} end
        for k in pairs(fire) do cells[k]=nil;zones[k]=nil end
        local rows={}
        local function paint(pass,k,rule)
            if not rule or rule.opacity==0 then return end
            local id=(pass<<48)|(v.z<<32)|k
            rows[id]={id='g'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',index=rule.index,
                selector=rule.index,layer=spec.layer or 0,goods_pass=pass,
                opacity=math.min(fade[k] or 255,rule.opacity)}
        end
        if r.zone then
            local by_id={}
            for k,id in pairs(zones) do
                if by_id[id]==nil then
                    local ok,name=pcall(stockpile,buildings,id)
                    by_id[id]=ok and name or false
                end
                paint(0,k,r.zone[by_id[id]])
            end
        end
        if not (r.item or r.family or r.inside or r.fill or r.wear or r.rot) then return rows end
        local ok,piles=pcall(wild.ground_items,items,v,cells,blocks,collect)
        if not ok or not piles then return rows end
        local budget={left=8192}
        local by=r.item or {}
        for k,p in pairs(piles) do
            local name=p.kind
            local base=p.sub and by[name..'/s/'..p.sub] or p.mat and by[name..'/m/'..p.mat]
                or r.family and r.family[p.family] or by[name] or by.OTHER
            paint(1,k,base)
            if p.single and (r.inside or r.fill) and containers[name] and budget.left>0 then
                local good,content,n=pcall(contents,items,p.single,name,budget)
                if good and content then
                    paint(2,k,r.inside and r.inside[content])
                    if n>0 and r.fill then paint(3,k,r.fill[n>=5 and 3 or n>=2 and 2 or 1]) end
                end
            end
            if r.wear then paint(4,k,r.wear[p.wear]) end
            if r.rot and p.rot then paint(5,k,r.rot.rotten) end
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
