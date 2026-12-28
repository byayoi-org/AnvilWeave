--@ module=true
-- Visible ground only. Never modify the plant, unit or powder amounts.
local root='internal/anvilweave/'
local passes={grass=0,step=1,snow=2}
local defaults={grass=160,step=200,snow=220}
local grass={GRASS_LIGHT=true,GRASS_DARK=true,GRASS_DRY=true}
local ground={FLOOR=true,PEBBLES=true,BOULDER=true,RAMP=true,STAIR_UP=true,
    STAIR_DOWN=true,STAIR_UPDOWN=true,BROOK_BED=true}
local airborne={Jump=true,Climb=true,HoldTerrain=true,ReleaseTerrain=true}
local LIFE,MAX_STEPS,LIMIT=12,2048,32768
local function off(v) return v==false or v==0 end
local function uint(n) return type(n)=='number' and n>=0 and math.tointeger(n)~=nil end

function parse(key)
    local body=type(key)=='string' and key:match('^meadow%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and passes[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or defaults[r.kind];return r end
end

local function enum(t,name)
    local n=t and t[name]
    if uint(n) and (t[n]==nil or t[n]==name) then return n end
end
local function powders(block,c)
    local spatter=enum(df.block_square_event_type,'material_spatter')
    local water=enum(df.builtin_mats,'WATER')
    local powder=enum(df.matter_state,'Powder')
    local events=block.block_events
    if not spatter or not water or not powder or not events or #events>(c.remaining or 8192) then return end
    c.remaining=(c.remaining or 8192)-#events
    local amounts={}
    for _,e in ipairs(events) do
        local kind=e:getType()
        if not uint(kind) then return end
        if kind==spatter and (e.mat_type==nil or e.mat_type==water and e.mat_state==nil) then return end
        if kind==spatter and e.mat_type==water and e.mat_state==powder then
            if not e.amount or #amounts>=4 then return end
            amounts[#amounts+1]=e.amount
        end
    end
    return amounts
end
local function deposits(b,c)
    if c[b]==nil then
        local ok,list=pcall(powders,b,c)
        c[b]=ok and list or false
    end
    return c[b]
end
local function sum(list,i,j)
    if not list then return end
    local total=0
    for _,m in ipairs(list) do
        local col=m[i]
        local n=col and col[j]
        if not uint(n) or n>255 then return end
        total=total+n
    end
    return total
end

-- Grove uses the same physical deposit on visible dry canopy cells.
-- The optional block cache must be discarded before leaving the callback.
function snow(block,i,j,cache)
    if not block or not uint(i) or not uint(j) or i>15 or j>15 then return end
    local col=block.designation and block.designation[i]
    local d=col and col[j]
    if d and off(d.hidden) and d.flow_size==0 then
        return sum(deposits(block,cache or {}),i,j)
    end
end
function snow_alpha(amount,base)
    if not uint(amount) or amount==0 then return 0 end
    return ((base or defaults.snow)*math.min(4,(amount+31)//32)+2)//4
end

-- Material and shape identify the displayed grass tile, even when the
-- grass block events include several empty or unrelated plant species.
local function classify(tt,types)
    if tt==nil then return end
    if types[tt]==nil then
        local a=df.tiletype.attrs[tt]
        local shape=a and df.tiletype_shape[a.shape]
        local green=(shape=='FLOOR' or shape=='RAMP') and df.tiletype_material and grass[df.tiletype_material[a.material]]
        types[tt]=green and 2 or ground[shape] and 1 or false
    end
    return types[tt]
end

-- Only a dry, visible ground tile can be either endpoint of a step.
local function collect(host,v,rules)
    local w,h,d=host.dimensions()
    local x1,y1,x2,y2,z=v.x1,v.y1,v.x2,v.y2,v.z
    if not (uint(w) and uint(h) and uint(d) and uint(x1) and uint(y1) and uint(x2) and uint(y2) and uint(z))
        or w>65536 or h>65536 or d>65536 or x2>=w or y2>=h or z>=d or x2<x1 or y2<y1
        or (x2-x1+1)*(y2-y1+1)>65536 or (x2//16-x1//16+1)*(y2//16-y1//16+1)>1024 then return end
    local lawn,cover,feet,types,c={},{},{},{},{}
    for bx=x1//16,x2//16 do
        for by=y1//16,y2//16 do
            local b=host.tile_block(bx*16,by*16,z)
            if b and b.designation and b.tiletype then
                local list=(rules.snow or rules.step) and deposits(b,c)
                if rules.grass or rules.step or list and #list>0 then
                    local ya,yb=math.max(y1,by*16),math.min(y2,by*16+15)
                    for x=math.max(x1,bx*16),math.min(x2,bx*16+15) do
                        local i=x%16
                        local dc,tc=b.designation[i],b.tiletype[i]
                        for y=ya,yb do
                            local j=y%16
                            local f=dc and dc[j]
                            if f and off(f.hidden) and f.flow_size==0 then
                                local kind=classify(tc and tc[j],types)
                                if kind then
                                    local k=(x<<16)|y
                                    if kind==2 and rules.grass then lawn[#lawn+1]=k end
                                    local n=sum(list,i,j)
                                    if n==0 and rules.step then feet[k]=kind end
                                    if n and n>0 and rules.snow then cover[k]=snow_alpha(n,rules.snow.opacity) end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return lawn,cover,feet
end

local function tracks(host,z,feet,previous,site,tick)
    if not uint(site) or not uint(tick) then return end
    local roster=df.global.world.units.active
    if #roster>32768 then return end
    local units,steps={},{}
    local function observe(u)
        local x,y,level=host.unit_position(u)
        if level~=z or not uint(x) or not uint(y) or x>65535 or y>65535 or not uint(u.id) then return end
        local k=(x<<16)|y
        if not feet[k] or host.is_active(u)~=true or host.is_alive(u)~=true
            or not off(u.flags1.caged) or not off(u.flags1.projectile) or not off(u.flags1.rider)
            or not off(u.flags2.swimming) or not off(u.flags3.ghostly)
            or dfhack.units.isVisible(u)~=true or #u.actions>128 then return end
        for _,a in ipairs(u.actions) do
            local action=df.unit_action_type[a.type]
            if not action or airborne[action] then return end
        end
        if units[u.id]~=nil then units[u.id]=false else units[u.id]=k end
    end
    for _,u in ipairs(roster) do pcall(observe,u) end
    if previous and previous.z==z and previous.site==site and tick>=previous.tick then
        local dt=tick-previous.tick
        for k,born in pairs(previous.steps) do
            if feet[k]==2 and tick-born<LIFE then steps[k]=born end
        end
        if dt>0 and dt<=4 then
            for id,k in pairs(units) do
                local old=previous.units[id]
                if k and old and k~=old and feet[old] and feet[k]==2
                    and math.abs((k>>16)-(old>>16))<=1 and math.abs((k&65535)-(old&65535))<=1 then
                    steps[k]=tick
                end
            end
        end
        local order={}
        for k in pairs(steps) do order[#order+1]=k end
        if #order>MAX_STEPS then
            table.sort(order,function(a,b)
                if steps[a]==steps[b] then return a<b end
                return steps[a]>steps[b]
            end)
            for i=MAX_STEPS+1,#order do steps[order[i]]=nil end
        end
    end
    return {tick=tick,z=z,site=site,units=units,steps=steps}
end

function compile(spec)
    local rules,by_pass,keys,lines={},{},{},spec.lines or {}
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
        r.index=spec.rules[key]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind],by_pass[passes[r.kind]]=r,r
    end
    local host=reqscript(root..'hosts')
    local site=rules.step and reqscript(root..'host-site')
    local clock=rules.step and reqscript(root..'host-time')
    local last,previous={},nil
    local function read_steps(z,feet)
        return tracks(host,z,feet,previous,site.id(),clock.tick())
    end
    local function project(v)
        local lawn,cover,feet=collect(host,v,rules)
        if not lawn then return {} end
        local state
        if rules.step and rules.step.opacity>0 then
            local ok,result=pcall(read_steps,v.z,feet)
            if ok then state=result end
        end
        local plane,current,count=v.z<<32,{},0
        local function draw(k,pass,alpha)
            if alpha>0 then
                current[(pass<<48)|plane|k]=alpha
                count=count+1
            end
        end
        local steps=state and state.steps or {}
        for k,t in pairs(steps) do
            draw(k,1,(rules.step.opacity*(LIFE-(state.tick-t))+LIFE//2)//LIFE)
        end
        -- On giant views drop an entire lower-priority plane, never a
        -- rectangular strip determined by block traversal order.
        local covered=0
        for _ in pairs(cover) do covered=covered+1 end
        if count+covered<=LIMIT then
            for k,a in pairs(cover) do draw(k,2,a) end
        end
        if count+#lawn<=LIMIT then
            for _,k in ipairs(lawn) do
                local age=steps[k] and state.tick-steps[k] or LIFE
                draw(k,0,(rules.grass.opacity*age+LIFE//2)//LIFE)
            end
        end
        return current,state
    end
    return function(v)
        local ok,current,state=pcall(project,v)
        if not ok then current,state={},nil end
        local edits,removed={},{}
        for id,alpha in pairs(current) do
            if last[id]~=alpha then
                local pass=id>>48
                edits[#edits+1]={id='m'..id,x=(id>>16)&65535,y=id&65535,z=(id>>32)&65535,
                    atlas='art',layer=spec.layer or 0,index=by_pass[pass].index,opacity=alpha,
                    meadow_pass=pass,variant_id=tostring(id&0xffffffff)}
            end
        end
        for id in pairs(last) do if not current[id] then removed[#removed+1]='m'..id end end
        last,previous=current,state
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
