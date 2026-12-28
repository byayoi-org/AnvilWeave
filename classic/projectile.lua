--@ module=true
-- Format 10. Only live item flights contribute sprites. Never project a
-- target line or infer a hit from a shot, a disappearance or a shared tile.
local root='internal/anvilweave/'
local angles={e=0,se=45,s=90,sw=135,w=180,nw=-135,n=-90,ne=-45}

-- No native accesses while reading a manifest. An ammo subtype implicitly
-- limits a rule to AMMO, so the two spellings have the same signature.
function parse(key)
    if key=='projectile' then return {} end
    local body=type(key)=='string' and key:match('^projectile%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([%w_]+)$')
        if not k or r[k] then return end
        if k=='item' then
            if not v:match('^[A-Z][A-Z0-9_]*$') then return end
        elseif k=='ammo' then
            if not v:match('^ITEM_AMMO_[A-Z0-9_]+$') then return end
        elseif k=='dir' then
            if v~='auto' and not angles[v] then return end
        elseif k=='trail' then
            if not v:match('^[1-4]$') then return end
            v=tonumber(v)
        else return end
        r[k]=v
    end
    if r.ammo then
        if r.item and r.item~='AMMO' then return end
        r.item='AMMO'
    end
    return r
end

local function uint(n)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=2147483647
end
local function off(value) return value==false or value==0 end
local function visible(host,v,x,y,z)
    if z~=v.z or not uint(x) or not uint(y) or x<v.x1 or x>v.x2 or y<v.y1 or y>v.y2 then return false end
    local block=host.tile_block(x,y,z)
    return block and off(block.designation[x%16][y%16].hidden)
end

local function signature(item,ammo,dir)
    return (item or '')..':'..(ammo or '')..':'..(dir or '')
end

local function kind(token)
    local id=df.item_type[token]
    return uint(id) and df.item_type[id]==token
end

local function subtype(items,item,ty)
    local i=items.subtype(item)
    if not uint(i) or i>=items.subtype_count(ty) then return end
    local def=items.subtype_def(ty,i)
    return def and def.id
end

-- Eight sectors for one native step. Inspect only the source tile of a
-- visible step. A target coordinate or firer location can be behind fog.
local function direction(host,v,p,x,y,old)
    local prev=p.prev_pos
    if not prev or prev.z~=v.z then return end
    local dx,dy=x-prev.x,y-prev.y
    if dx==0 and dy==0 then
        if old and old.x==x and old.y==y then return old.dir end
    elseif math.abs(dx)<=1 and math.abs(dy)<=1 and visible(host,v,prev.x,prev.y,prev.z) then
        return (dy<0 and 'n' or dy>0 and 's' or '')..(dx<0 and 'w' or dx>0 and 'e' or '')
    end
end

-- The caller protects each host observation. This table contains no live
-- DF references, including when the renderer pauses for many frames.
local function observe(host,items,v,p,history,tick,need_ammo)
    if not p or not df.proj_itemst:is_instance(p) then return end
    local f=p.flags
    if not off(f.has_hit_ground) or not off(f.to_be_deleted) or not off(f.item_link_deleted)
        or not (p.firer or uint(p.bow_id)) or not uint(p.id) then return end
    local pos=p.cur_pos
    local x,y,z=pos.x,pos.y,pos.z
    if not visible(host,v,x,y,z) then return end
    local item=p.item
    if not item or not uint(item.id) then return end
    local flags=item.flags
    if not off(flags.hidden) or not off(flags.removed) or not off(flags.garbage_collect)
        or not off(flags.in_inventory) or not off(flags.on_ground) then return end
    local ty=items.kind(item)
    local token=df.item_type[ty]
    if not uint(ty) or not token then return end
    local ammo
    if need_ammo and token=='AMMO' then
        local ok,value=pcall(subtype,items,item,ty)
        if ok then ammo=value end
    end
    local old=history[p.id]
    if old and (not tick or not old.tick or old.tick>tick or tick-old.tick>1 or old.z~=z
            or old.item~=item.id or old.token~=token or old.ammo~=ammo
            or math.abs(old.x-x)>1 or math.abs(old.y-y)>1
            or old.tick==tick and (old.x~=x or old.y~=y)) then old=nil end
    local dir=direction(host,v,p,x,y,old)
    if old and (old.x~=x or old.y~=y) and (not dir or old.x~=p.prev_pos.x or old.y~=p.prev_pos.y) then
        old=nil
    end
    return {id=p.id,item=item.id,token=token,ammo=ammo,x=x,y=y,z=z,dir=dir,tick=tick},old
end

local function choose(rules,p)
    -- Resolve an exact ammo subtype before the item type, then the fallback.
    -- Within one tier a hand-drawn direction wins over automatic rotation.
    local function lookup(item,ammo)
        return p.dir and (rules[signature(item,ammo,p.dir)] or rules[signature(item,ammo,'auto')])
            or rules[signature(item,ammo)]
    end
    return p.ammo and lookup(p.token,p.ammo) or lookup(p.token) or lookup()
end

-- One projectile per cell in this channel. Real tips win over all trails.
-- For simultaneous arrivals the lower native ID wins, regardless of list order.
local function claim(cells,p,age)
    local key=p.x*65536+p.y
    local prev=cells[key]
    if not prev or age<prev.age or age==prev.age and p.id<prev.p.id then
        cells[key]={p=p,age=age}
    end
end

local function sample(host,v,cells,s,old,r)
    s.index=r.index
    s.angle=r.dir=='auto' and angles[s.dir] or 0
    claim(cells,s,0)
    if not old or not r.trail or not old.index then return end
    -- Retain only visible positions we actually drew. Duplicate presentations
    -- in the same simulation tick neither grow nor brighten the trail.
    local trace={}
    local function append(p)
        local age=s.tick-p.tick
        if age>r.trail or not visible(host,v,p.x,p.y,p.z) then return false end
        if p.x~=s.x or p.y~=s.y then
            trace[#trace+1]=p
            claim(cells,p,age)
        end
        return true
    end
    local previous=old.trace
    old.trace=nil
    if append(old) then
        for _,p in ipairs(previous or {}) do if not append(p) then break end end
    end
    s.trace=trace
end

local function scan(host,items,v,rules,history,tick,need_ammo)
    local cells,current,seen={},{},{}
    local node=df.global.world.projectiles.all.next
    local n=0
    while node do
        -- 4,096 tips plus four samples each stay under the 32,768 row cap.
        n=n+1
        if n>4096 or seen[node] then return {},{} end
        seen[node]=true
        local ok,s,old=pcall(observe,host,items,v,node.item,history,tick,need_ammo)
        if ok and s then
            if current[s.id] then return {},{} end
            current[s.id]=s
            local rule=choose(rules,s)
            if rule then
                s.trail=rule.trail
                sample(host,v,cells,s,old,rule)
            end
        end
        node=node.next
    end
    return cells,current
end

function compile(spec)
    local lines,rules,keys=spec.lines or {},{},{}
    local layer,opacity=spec.layer or 0,spec.opacity or 255
    local need_ammo=false
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for _,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        if r.item then
            local ok,valid=pcall(kind,r.item)
            if not ok or not valid then return nil,'unknown_rule',key end
        end
        local sig=signature(r.item,r.ammo,r.dir)
        if rules[sig] then return nil,'duplicate_condition',key end
        rules[sig]=r
        r.index=spec.rules[key]
        if r.ammo then need_ammo=true end
    end
    local host=reqscript(root..'hosts')
    local items=reqscript(root..'host-items')
    local clock=reqscript(root..'host-time').tick
    local history,last={},{}
    return function(view)
        local ok,tick=pcall(clock)
        if not ok or not uint(tick) then tick=nil end
        local good,cells,current=pcall(scan,host,items,view,rules,history,tick,need_ammo)
        if not good then cells,current={},{} end
        local draw,changed,removed={},{},{}
        for _,c in pairs(cells) do
            local p,age=c.p,c.age
            local owner='p'..p.id
            local id=age==0 and owner or owner..'.t'..age
            local alpha=opacity
            if age>0 then
                local n=current[p.id].trail
                alpha=math.floor(opacity*(n+1-age)/(2*(n+1))+.5)
            end
            if alpha>0 then
                local prev=last[id]
                if not prev or prev.x~=p.x or prev.y~=p.y or prev.z~=p.z or prev.index~=p.index
                        or prev.angle~=p.angle or prev.alpha~=alpha then
                    local warp
                    if p.angle~=0 then
                        warp={w=1,h=1,px=8,py=8,x=8,y=8,angle=p.angle,scale=100}
                    end
                    changed[#changed+1]={id=id,x=p.x,y=p.y,z=p.z,atlas='art',index=p.index,
                        layer=layer,opacity=alpha,warp=warp,variant_id=owner,trail_age=age>0 and age or nil}
                    draw[id]={x=p.x,y=p.y,z=p.z,index=p.index,angle=p.angle,alpha=alpha}
                else draw[id]=prev end
            end
        end
        for id in pairs(last) do if not draw[id] then removed[#removed+1]=id end end
        history,last=current,draw
        if #changed>0 or #removed>0 then return changed,removed end
    end
end
