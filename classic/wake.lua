--@ module=true
-- One provider per activated pack. Only numbers survive between callbacks.
-- A wake is evidence of a short step into shallow water, not an inferred job.
local root='internal/anvilweave/'
local passes={ripple=0,wade=1,splash=2}
local opacity={ripple=160,wade=176,splash=220}
local ground={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true}
local airborne={Jump=true,Climb=true,HoldTerrain=true,ReleaseTerrain=true}
local MAX_WAKES,MAX_WADERS=128,2048
local function uint(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end
local function off(x) return x==false or x==0 end

function parse(key)
    local body=type(key)=='string' and key:match('^wake%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for part in (body..','):gmatch('(.-),') do
        local k,v=part:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and passes[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or opacity[r.kind];return r end
end

-- Four-connected water path distance, not a geometric ring that can jump
-- a bank, a dry corner, a hidden cell or the boundary of the current view.
local function ring(origin,radius,depth,put)
    local seen,front={[origin]=true},{origin}
    for i=1,radius do
        local next_front={}
        for _,k in ipairs(front) do
            for _,step in ipairs{1,-1,65536,-65536} do
                local p=k+step
                if not seen[p] and depth(p)>0 then
                    seen[p]=true
                    next_front[#next_front+1]=p
                end
            end
        end
        front=next_front
    end
    for _,k in ipairs(front) do put(k) end
end

local function scan(host,v,site,tick,rules,previous)
    local w,h,d=host.dimensions()
    local x1,y1,x2,y2,z=v.x1,v.y1,v.x2,v.y2,v.z
    if not (uint(site) and uint(tick) and uint(w) and uint(h) and uint(d)
            and uint(x1) and uint(y1) and uint(x2) and uint(y2) and uint(z))
        or w>65536 or h>65536 or d>65536 or x2>=w or y2>=h or z>=d
        or x2<x1 or y2<y1 or (x2-x1+1)*(y2-y1+1)>65536 then return {} end
    local roster=df.global.world.units.active
    if #roster>32768 then return {} end
    local blocks,values={},{}
    local function tile(x,y)
        local k=(x>>4)<<12 | (y>>4)
        if blocks[k]==nil then blocks[k]=host.tile_block(x,y,z) or false end
        return blocks[k]
    end
    local function depth(k)
        if values[k]~=nil then return values[k] end
        local x,y=k>>16,k&65535
        if x<x1 or x>x2 or y<y1 or y>y2 then return -1 end
        local b=tile(x,y)
        local flags=b and b.designation[x%16][y%16]
        local n=flags and off(flags.hidden) and flags.flow_size
        if not uint(n) or n>7 or n>0 and not off(flags.liquid_type) then n=-1 end
        values[k]=n
        return n
    end
    local units,standing={},{}
    local function observe(u)
        local x,y,level=host.unit_position(u)
        if level~=z or not uint(x) or not uint(y) or x<x1 or x>x2 or y<y1 or y>y2
            or not uint(u.id) or host.is_active(u)~=true or host.is_alive(u)~=true
            or not off(u.flags1.caged) or not off(u.flags1.projectile) or not off(u.flags1.rider)
            or not off(u.flags2.swimming) or not off(u.flags3.ghostly)
            or dfhack.units.isVisible(u)~=true then return end
        local k=(x<<16)|y
        local n=depth(k)
        if n<0 or n>3 then return end
        local tt=tile(x,y).tiletype[x%16][y%16]
        if not ground[df.tiletype_shape[df.tiletype.attrs[tt].shape]] or #u.actions>128 then return end
        for _,a in ipairs(u.actions) do
            local action=df.unit_action_type[a.type]
            if not action or airborne[action] then return end
        end
        if units[u.id]~=nil then units[u.id]=false else units[u.id]=k end
        if n>0 then standing[k]=true end
    end
    for _,u in ipairs(roster) do pcall(observe,u) end
    local current,wakes={},{}
    local plane=z<<32
    local function draw(k,r)
        current[(r.pass<<48)|plane|k]=r
    end
    if rules.wade then
        local order={}
        for k in pairs(standing) do order[#order+1]=k end
        table.sort(order)
        for i=1,math.min(#order,MAX_WADERS) do draw(order[i],rules.wade) end
    end
    if previous and previous.z==z and previous.site==site and tick>=previous.tick
        and (rules.ripple or rules.splash) then
        local dt=tick-previous.tick
        local life=rules.ripple and 8 or 3
        for k,born in pairs(previous.wakes) do
            if tick-born<life and depth(k)>0 then wakes[k]=born end
        end
        if dt>0 and dt<=4 then
            for id,k in pairs(units) do
                local old=previous.units[id]
                if k and standing[k] and old and k~=old and depth(old)>=0
                    and math.abs((k>>16)-(old>>16))<=1 and math.abs((k&65535)-(old&65535))<=1 then
                    wakes[k]=tick
                end
            end
        end
        local order={}
        for k in pairs(wakes) do order[#order+1]=k end
        table.sort(order,function(a,b)
            if wakes[a]==wakes[b] then return a<b end
            return wakes[a]>wakes[b]
        end)
        local function ripple(k) draw(k,rules.ripple) end
        for i,k in ipairs(order) do
            if i>MAX_WAKES then wakes[k]=nil
            else
                local age=tick-wakes[k]
                if rules.splash and age<3 then draw(k,rules.splash) end
                if rules.ripple then ring(k,age//2,depth,ripple) end
            end
        end
    end
    return current,{site=site,z=z,tick=tick,units=units,wakes=wakes}
end

function compile(spec)
    local rules,keys,lines={},{},spec.lines or {}
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local i,j=lines[a] or 0,lines[b] or 0
        if i==j then return a<b end
        return i<j
    end)
    for _,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        if rules[r.kind] then return nil,'duplicate_condition',key end
        r.pass,r.index=passes[r.kind],spec.rules[key]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time')
    local site=reqscript(root..'host-site')
    local last,previous={},nil
    local function read(v) return scan(host,v,site.id(),clock.tick(),rules,previous) end
    return function(v)
        local ok,current,state=pcall(read,v)
        if not ok then current={} end
        local edits,removed={},{}
        for k,r in pairs(current) do
            if not last[k] and r.opacity>0 then
                edits[#edits+1]={id='w'..k,x=(k>>16)&65535,y=k&65535,z=(k>>32)&65535,
                    layer=spec.layer or 0,index=r.index,atlas='art',opacity=r.opacity,wake_pass=r.pass}
            end
        end
        for k,r in pairs(last) do
            if not current[k] and r.opacity>0 then removed[#removed+1]='w'..k end
        end
        last,previous=current,state
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
