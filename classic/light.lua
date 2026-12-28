--@ module=true
-- Format 10. Tint only revealed terrain. A day phase is a visual convention
-- based on the DF calendar. The game's light flag denotes sun exposure.
local root='internal/anvilweave/'
local zones={outside=true,inside=true,lit=true,dark=true,underground=true,magma=true,glow=true}
local times={dawn=true,day=true,dusk=true,night=true}

function parse(key)
    local body=type(key)=='string' and key:match('^light%[([^%[%]]+)%]$')
    if not body then return end
    local rule={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or rule[k] then return end
        if k=='zone' then
            if not zones[v] then return end
        elseif k=='time' then
            if not times[v] then return end
        elseif k=='alpha' then
            if not v:match('^%d+$') then return end
            v=tonumber(v)
            if not v or v<1 or v>255 then return end
        else return end
        rule[k]=v
    end
    if not rule.zone then return end
    rule.alpha=rule.alpha or 64
    return rule
end

local clock
local function year_tick()
    clock=clock or reqscript(root..'host-time').year_tick
    return clock()
end

function phase()
    local ok,t=pcall(year_tick)
    if not ok or type(t)~='number' or not math.tointeger(t) or t<0 then return end
    local day=t%1200
    if day<250 or day>=950 then return 'night' end
    if day<350 then return 'dawn' end
    if day<850 then return 'day' end
    return 'dusk'
end

local function on(value) return value==true or value==1 end
local function off(value) return value==false or value==0 end
local function magma(d)
    local depth=d.flow_size
    if depth==0 then return false end
    if type(depth)=='number' and math.tointeger(depth) and depth>0 and depth<=7 then
        local kind=d.liquid_type
        if on(kind) then return true end
        if off(kind) then return false end
    end
    return nil
end

-- Four narrow strips, even on the last partial block of a map. This keeps
-- glow identical on either side of a 16x16 boundary. Hidden or missing
-- neighbours supply no light. Neither diagonal nor distant cells are read.
local function halo(host,r,hot,w,h,mapw,maph)
    local function strip(x,y,dx,dy,count,key,stride)
        local block=host.tile_block(x,y,r.z)
        if not block then return end
        local a,b=x%16,y%16
        for i=0,count-1 do
            local d=block.designation[a+i*dx][b+i*dy]
            if off(d.hidden) and magma(d) then hot[key+i*stride]=true end
        end
    end
    if r.x1>0 then strip(r.x1-1,r.y1,0,1,h,-18,1) end
    if r.x2+1<mapw then strip(r.x2+1,r.y1,0,1,h,w*18,1) end
    if r.y1>0 then strip(r.x1,r.y1-1,1,0,w,-1,18) end
    if r.y2+1<maph then strip(r.x1,r.y2+1,1,0,w,h,18) end
end

local function ambient(plan,d)
    if plan.underground and on(d.subterranean) then return plan.underground end
    if plan.lit or plan.dark then
        local sun=d.light
        if plan.lit and on(sun) then return plan.lit end
        if plan.dark and off(sun) then return plan.dark end
    end
    if plan.outside or plan.inside then
        local sky=d.outside
        if plan.outside and on(sky) then return plan.outside end
        if plan.inside and off(sky) then return plan.inside end
    end
    return 0
end

local function coord(n)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=32767
end

-- The custom stream watcher accepts at most 256 bytes. One byte identifies
-- the winning rule at a cell (at most 7 zones * 5 time choices). Reusing
-- the same sprite at different opacities still invalidates that cell.
local function sample(host,r,plan)
    if not next(plan) then return '' end
    if type(r)~='table' or r.size~=16 then return end
    local x,y,z=r.x1,r.y1,r.z
    if not (coord(x) and coord(y) and coord(z) and coord(r.x2) and coord(r.y2))
        or x%16~=0 or y%16~=0 then return end
    local w,h=r.x2-x+1,r.y2-y+1
    if w<1 or w>16 or h<1 or h>16 then return end
    local mapw,maph,depth=host.dimensions()
    if r.x2>=mapw or r.y2>=maph or z>=depth then return end
    local block=host.tile_block(x,y,z)
    if not block then return '' end
    local codes,hot={},plan.glow and {}
    local need_halo=false
    for i=0,w-1 do
        local column=block.designation[i]
        for j=0,h-1 do
            local d=column[j]
            local k=i*18+j
            local code=0
            if off(d.hidden) then
                local source
                if plan.magma or hot then source=magma(d) end
                code=source and plan.magma or ambient(plan,d)
                if hot then
                    if source==false then need_halo=true
                    else hot[k]=source or false end
                end
            elseif hot then hot[k]=false end
            codes[i*h+j+1]=code
        end
    end
    if need_halo then
        -- Each column occupies 18 slots: two extra cells hold the border.
        -- true = magma, false = hidden/unknown, nil = eligible non-magma.
        halo(host,r,hot,w,h,mapw,maph)
        for i=0,w-1 do
            for j=0,h-1 do
                local k=i*18+j
                if hot[k]==nil and (hot[k-18] or hot[k+18] or hot[k-1] or hot[k+1]) then
                    codes[i*h+j+1]=plan.glow
                end
            end
        end
    end
    return string.char(table.unpack(codes))
end

function compile(spec)
    local lines,keys,rules=spec.lines or {},{},{}
    local plans={base={},dawn={},day={},dusk={},night={}}
    local timed=false
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for i,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        local plan=plans[r.time or 'base']
        if plan[r.zone] then return nil,'duplicate_condition',key end
        if r.time then timed=true end
        plan[r.zone]=i
        rules[i]={index=spec.rules[key],opacity=((spec.opacity or 255)*r.alpha+127)//255}
    end
    for time in pairs(times) do
        local plan=plans[time]
        for zone,code in pairs(plans.base) do plan[zone]=plan[zone] or code end
    end
    local host=reqscript(root..'hosts')
    local layer=spec.layer or 0
    local function watch(r)
        local plan=timed and plans[phase()] or plans.base
        return sample(host,r,plan)
    end
    local function provide(r)
        local token=assert(watch(r),'lighting_unavailable')
        local rows={}
        if #token==0 then return rows end
        local h=r.y2-r.y1+1
        for k=0,#token-1 do
            local rule=rules[token:byte(k+1)]
            if rule and rule.opacity>0 then
                rows[#rows+1]={x=r.x1+k//h,y=r.y1+k%h,z=r.z,
                    atlas='art',index=rule.index,layer=layer,opacity=rule.opacity}
            end
        end
        return rows
    end
    return provide,nil,nil,watch
end
