--@ module=true
-- Data-pack overlays for visible liquids, waterfall mist and deposited snow.
-- No inference from the season, neighbouring tiles or a weather forecast.
local kinds={water=true,magma=true,puddle=true,waterfall=true,snow=true}
local MAX_CELLS,MAX_ROWS,MAX_RECORDS=65536,8192,8192

function parse(key)
    local body=type(key)=='string' and key:match('^surface%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k]~=nil then return end
        if k=='kind' then
            if not kinds[v] then return end
        elseif k=='alpha' then
            if not v:match('^[1-9]%d?%d?$') or tonumber(v)>255 then return end
            v=tonumber(v)
        else return end
        r[k]=v
    end
    if not r.kind then return end
    r.alpha=r.alpha or 180
    return r
end

local function uint(n)
    return type(n)=='number' and n>=0 and math.tointeger(n)~=nil
end
local function off(v) return v==0 or v==false end

-- Optional DF types are looked up by name. If a host lacks one cue, the
-- other selectors can still work. Never match an absent enum to a nil field.
local function enum(group,name)
    local ok,value=pcall(function()
        local values=df[group]
        local n=values[name]
        if uint(n) and (values[n]==nil or values[n]==name) then return n end
    end)
    if ok then return value end
end

-- DF names its MIST_WATERFALL flow Mist. Steam and MagmaMist are separate.
local function mark_mist(mask,f,kind,x1,y1,x2,y2,z)
    if not f or f.type~=kind or not f.flags or not off(f.flags.DEAD) then return end
    local d,p=f.density,f.pos
    if not (p and p.z==z and uint(d) and d>0 and d<=32767) then return end
    local x,y=p.x,p.y
    if uint(x) and uint(y) and x>=x1 and x<=x2 and y>=y1 and y<=y2 then
        mask[(x%16)*16+y%16]=true
    end
end

local function snow_amount(event,c)
    if event:getType()==c.spatter and event.mat_type==c.water and event.mat_state==c.powder then
        return event.amount
    end
end

-- Only local arrays for this block. Skip oversized vectors rather than
-- walking an unbounded list. A pathological pile of duplicate events cannot
-- multiply the per-tile cost beyond four amount checks.
local function cues(block,c,x1,y1,x2,y2,z)
    local mist,snow
    local flows=c.mist and block.flows
    if flows and #flows>0 and #flows<=c.flows_left then
        c.flows_left=c.flows_left-#flows
        mist={}
        for _,f in ipairs(flows) do pcall(mark_mist,mist,f,c.mist,x1,y1,x2,y2,z) end
        if not next(mist) then mist=nil end
    end
    local events=c.spatter and block.block_events
    if events and #events>0 and #events<=c.events_left then
        c.events_left=c.events_left-#events
        for _,event in ipairs(events) do
            local ok,amount=pcall(snow_amount,event,c)
            if ok and amount then
                snow=snow or {}
                snow[#snow+1]=amount
                if #snow==4 then break end
            end
        end
    end
    return mist,snow
end

local function deposited(snow,i,j)
    for n=1,#snow do
        local column=snow[n][i]
        local amount=column and column[j]
        if uint(amount) and amount>0 and amount<=255 then return true end
    end
end

local function scan(host,v,r)
    local w,h,depth=host.dimensions()
    if not uint(w) or not uint(h) or not uint(depth) or w>65536 or h>65536 or depth>65536
        or not uint(v.x1) or not uint(v.x2) or not uint(v.y1) or not uint(v.y2) or not uint(v.z)
        or v.x1>v.x2 or v.y1>v.y2 or v.x2>=w or v.y2>=h or v.z>=depth
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>MAX_CELLS then return end
    local c={flows_left=MAX_RECORDS,events_left=MAX_RECORDS}
    if r.waterfall then c.mist=enum('flow_type','Mist') end
    if r.snow then
        c.water,c.powder=enum('builtin_mats','WATER'),enum('matter_state','Powder')
        if c.water and c.powder then c.spatter=enum('block_square_event_type','material_spatter') end
    end
    local liquid=r.water or r.puddle or r.magma
    if not (liquid or c.mist or c.spatter) then return end
    local z=v.z
    local plane=z<<32
    for bx=v.x1//16,v.x2//16 do
        local x1,x2=math.max(v.x1,bx*16),math.min(v.x2,bx*16+15)
        for by=v.y1//16,v.y2//16 do
            local y1,y2=math.max(v.y1,by*16),math.min(v.y2,by*16+15)
            local block=host.tile_block(x1,y1,z)
            if block and block.designation then
                local mist,snow=cues(block,c,x1,y1,x2,y2,z)
                if liquid or mist or snow then
                    local data=block.designation
                    for x=x1,x2 do
                        local i=x%16
                        local column=data[i]
                        for y=y1,y2 do
                            local j=y%16
                            local d=column and column[j]
                            if d and off(d.hidden) then
                                local pick
                                if mist and mist[i*16+j] then
                                    pick=r.waterfall
                                else
                                    local n=d.flow_size
                                    if n==0 then
                                        if snow and deposited(snow,i,j) then pick=r.snow end
                                    elseif liquid and uint(n) and n<=7 then
                                        local t=d.liquid_type
                                        if off(t) then pick=n==1 and r.puddle or r.water
                                        elseif t==1 or t==true then pick=r.magma end
                                    end
                                end
                                if pick and pick.opacity>0 then
                                    local list=pick.cells
                                    list[#list+1]=plane | (x<<16) | y
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- Give rare kinds their full share first. In a flooded viewport keep the
-- lowest world-coordinate hash buckets. Only ties at the cutoff depend on
-- iteration order. Moving one tile does not reshuffle an entire lake.
local function bucket(p)
    local h=(((p>>16)&65535)*73856093) ~ ((p&65535)*19349663) ~ ((p>>32)*83492791)
    return (h ~ (h>>12)) & 1023
end

local function reserve(current,r,count)
    local list=r.cells
    if count==#list then
        for _,p in ipairs(list) do current[p]=r end
        return
    end
    local histogram={}
    for _,p in ipairs(list) do
        local n=bucket(p)
        histogram[n]=(histogram[n] or 0)+1
    end
    local cutoff=0
    while count>(histogram[cutoff] or 0) do
        count=count-(histogram[cutoff] or 0)
        cutoff=cutoff+1
    end
    for _,p in ipairs(list) do
        local n=bucket(p)
        if n<cutoff then current[p]=r
        elseif n==cutoff and count>0 then current[p]=r;count=count-1 end
    end
end

local function rare_first(a,b)
    if #a.cells==#b.cells then return a.kind<b.kind end
    return #a.cells<#b.cells
end

function compile(spec)
    local lines,keys=spec.lines or {},{}
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    local seen,rules,active={},{},{}
    for _,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        if seen[r.kind] then return nil,'duplicate_condition',key end
        seen[r.kind]=true
        r.index=spec.rules[key]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
        if r.opacity>0 then active[#active+1]=r end
    end
    local host=reqscript('internal/anvilweave/hosts')
    local layer,last=spec.layer or 0,{}
    return function(v)
        -- Even while paused the user can reveal, hide or drain a tile.
        -- Scan into fresh lists before committing anything. Failure clears
        -- stale overlays. Native objects never outlive this callback.
        for _,r in ipairs(active) do r.cells={} end
        local current,edits,removed={},{},{}
        if #active>0 and pcall(scan,host,v,rules) then
            table.sort(active,rare_first)
            local free=MAX_ROWS
            for i,r in ipairs(active) do
                local n=math.min(#r.cells,free//(#active-i+1))
                reserve(current,r,n)
                free=free-n
            end
        end
        for _,r in ipairs(active) do r.cells=nil end
        for p,r in pairs(current) do
            if last[p]~=r then
                edits[#edits+1]={id='s'..p,x=(p>>16)&65535,y=p&65535,z=p>>32,
                    atlas='art',index=r.index,opacity=r.opacity,layer=layer}
            end
        end
        for p in pairs(last) do if not current[p] then removed[#removed+1]='s'..p end end
        last=current
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
