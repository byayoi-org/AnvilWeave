--@ module=true
-- Format 10. Draw from the water side only. The shoreline halo and the
-- downward column are sampled again on each call, including paused edits.
local cardinal={north='n',northeast='ne',east='e',southeast='se',
    south='s',southwest='sw',west='w',northwest='nw',down='down'}
local directions={}
for _,dir in pairs(cardinal) do directions[dir]=true end
local shore={FLOOR=true,BOULDER=true,PEBBLES=true,WALL=true,FORTIFICATION=true,
    RAMP=true,STAIR_UP=true,SAPLING=true,SHRUB=true}
local passes={current=0,drop=1,bank=2}
local limits={alpha=255,mask=15,height=4}
local MAX_ROWS,MAX_CELLS=8192,65536

function parse(key)
    local body=type(key)=='string' and key:match('^river%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if limits[k] then
            if not v:match('^[1-9]%d?%d?$') or tonumber(v)>limits[k] then return end
            v=tonumber(v)
        elseif k=='dir' then
            if not directions[v] then return end
        elseif k~='kind' or not passes[v] then return end
        r[k]=v
    end
    if (r.kind=='current' and r.dir and not r.mask and not r.height)
        or (r.kind=='bank' and r.mask and not r.dir and not r.height)
        or (r.kind=='drop' and r.height and not r.dir and not r.mask) then
        r.alpha=r.alpha or 220
        return r
    end
end

local function uint(x)
    return type(x)=='number' and x>=0 and math.tointeger(x)~=nil
end
local function off(x) return x==0 or x==false end
local function water(d)
    if not d or not off(d.hidden) then return end
    local n=d.flow_size
    if uint(n) and n>0 and n<=7 and off(d.liquid_type) then return n end
end

-- The two enums have different ordinals. A temporary zero means north
-- only while its timer is active. Never substitute permanent flow for an
-- unknown active direction, or use stale temporary bits when it expires.
local function read_direction(b,i,j)
    local column=b.liquid_flow and b.liquid_flow[i]
    local f=column and column[j]
    local t=f and f.temp_flow_timer
    if not uint(t) or t>7 then return end
    local values,code
    if t>0 then values,code=df.tile_liquid_temp_flow_dir,f.temp_dir
    else values,code=df.tile_liquid_flow_dir,f.perm_flow_dir end
    if not values or not uint(code) or code>(t>0 and 7 or 15) then return end
    local name=values[code]
    if name and (values[name]==nil or values[name]==code) and not (t>0 and name=='down') then
        return cardinal[name]
    end
end
local function direction(b,i,j)
    local ok,value=pcall(read_direction,b,i,j)
    if ok then return value end
end

local function read_shape(tile)
    local attr=df.tiletype.attrs[tile]
    if attr and uint(attr.shape) then return df.tiletype_shape[attr.shape] end
end

local function scan(host,v,rules)
    local w,h,depth=host.dimensions()
    if not uint(w) or not uint(h) or not uint(depth) or w>65536 or h>65536 or depth>65536
        or not uint(v.z) or not uint(v.x1) or not uint(v.x2) or not uint(v.y1) or not uint(v.y2)
        or v.x1>v.x2 or v.y1>v.y2 or v.x2>=w or v.y2>=h or v.z>=depth
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>MAX_CELLS
        or (v.x2//16-v.x1//16+1)*(v.y2//16-v.y1//16+1)>1024 then return end
    local z=v.z
    local cache,shapes,banks={},{},{}
    local function block(x,y,level)
        local k=(level<<24) | ((x//16)<<12) | (y//16)
        if cache[k]==nil then cache[k]=host.tile_block(x,y,level) or false end
        return cache[k]
    end
    local function shape(b,i,j)
        local col=b.tiletype and b.tiletype[i]
        local tile=col and col[j]
        if not uint(tile) or tile>65535 then return end
        if shapes[tile]==nil then
            local ok,value=pcall(read_shape,tile)
            shapes[tile]=ok and value or false
        end
        return shapes[tile]
    end
    local function bank(x,y)
        if x<0 or x>=w or y<0 or y>=h then return false end
        local p=(x<<16) | y
        if banks[p]==nil then
            local b=block(x,y,z)
            local col=b and b.designation and b.designation[x%16]
            local d=col and col[y%16]
            banks[p]=d and off(d.hidden) and d.flow_size==0 and shore[shape(b,x%16,y%16)] or false
        end
        return banks[p]
    end
    local function mask(x,y)
        return (bank(x,y-1) and 1 or 0) | (bank(x+1,y) and 2 or 0)
            | (bank(x,y+1) and 4 or 0) | (bank(x-1,y) and 8 or 0)
    end
    -- Height means the observed downward run, capped at four steps.
    -- A down flag is explicit. Otherwise a partial water column across
    -- an open edge is a geometric cue only, never a velocity measurement.
    -- Exclude full/full columns and Mist-only sites such as spray drift.
    local function height(x,y,b,n,dir)
        local i,j=x%16,y%16
        local steps=0
        while steps<4 and z>steps do
            if dir~='down' then
                local s=shape(b,i,j)
                if s~='EMPTY' and s~='RAMP_TOP' then break end
            end
            local lower=block(x,y,z-steps-1)
            local col=lower and lower.designation and lower.designation[i]
            local amount=water(col and col[j])
            if not amount or (dir~='down' and n==7 and amount==7) then break end
            steps=steps+1
            b,n=lower,amount
            if steps<4 and z>steps then dir=direction(b,i,j) end
        end
        return steps
    end
    local plane=z<<32
    local function add(r,key)
        if r and r.cells then r.cells[#r.cells+1]=key | (r.pass<<48) end
    end
    local current,drop,edge=rules.current,rules.drop,rules.bank
    for bx=v.x1//16,v.x2//16 do
        local x1,x2=math.max(v.x1,bx*16),math.min(v.x2,bx*16+15)
        for by=v.y1//16,v.y2//16 do
            local y1,y2=math.max(v.y1,by*16),math.min(v.y2,by*16+15)
            local b=block(x1,y1,z)
            local d=b and b.designation
            if d then
                for x=x1,x2 do
                    local i=x%16
                    local col=d[i]
                    for y=y1,y2 do
                        local j=y%16
                        local n=water(col and col[j])
                        if n then
                            local key=plane | (x<<16) | y
                            local dir=(current or drop) and direction(b,i,j)
                            if current then add(current[dir],key) end
                            if drop then add(drop[height(x,y,b,n,dir)],key) end
                            if edge then add(edge[mask(x,y)],key) end
                        end
                    end
                end
            end
        end
    end
end

-- Each selector gets a share of the channel. Keep sparse signals intact
-- first, then thin dense currents by map position instead of camera order.
local function bucket(p)
    local hash=(((p>>16)&65535)*73856093) ~ ((p&65535)*19349663) ~ (((p>>32)&65535)*83492791)
    return (hash ~ (hash>>12)) & 1023
end
local function collect(out,r,quota)
    if #r.cells<=quota then
        for _,p in ipairs(r.cells) do out[p]=r end
        return #r.cells
    end
    local sizes={}
    for _,p in ipairs(r.cells) do
        local i=bucket(p)
        sizes[i]=(sizes[i] or 0)+1
    end
    local threshold,left=0,quota
    while left>(sizes[threshold] or 0) do
        left=left-(sizes[threshold] or 0)
        threshold=threshold+1
    end
    for _,p in ipairs(r.cells) do
        local i=bucket(p)
        if i<threshold then out[p]=r
        elseif i==threshold and left>0 then out[p]=r;left=left-1 end
    end
    return quota
end
local function by_size(a,b)
    if #a.cells==#b.cells then return a.order<b.order end
    return #a.cells<#b.cells
end

function compile(spec)
    local keys,lines={},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    local rules,active={},{}
    for order,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        local set=rules[r.kind] or {}
        local selector=r.dir or r.height or r.mask
        if set[selector] then return nil,'duplicate_condition',key end
        set[selector],rules[r.kind]=r,set
        r.index,r.order,r.pass=spec.rules[key],order,passes[r.kind]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        if r.opacity>0 then active[#active+1]=r end
    end
    local host=reqscript('internal/anvilweave/hosts')
    local last,layer={},spec.layer or 0
    return function(v)
        local current,edits,removed={},{},{}
        for _,r in ipairs(active) do r.cells={} end
        if #active>0 and pcall(scan,host,v,rules) then
            table.sort(active,by_size)
            local left=MAX_ROWS
            for i,r in ipairs(active) do
                left=left-collect(current,r,left//(#active-i+1))
            end
        end
        for _,r in ipairs(active) do r.cells=nil end
        for p,r in pairs(current) do
            if last[p]~=r then
                edits[#edits+1]={id='r'..p,x=(p>>16)&65535,y=p&65535,z=(p>>32)&65535,
                    atlas='art',index=r.index,layer=layer,opacity=r.opacity,river_pass=r.pass}
            end
        end
        for p in pairs(last) do if not current[p] then removed[#removed+1]='r'..p end end
        last=current
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
