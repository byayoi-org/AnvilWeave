--@ module=true
-- Art-directed water optics. The north shore projects its silhouette south
-- across contiguous water. No screen reads and no under-map sampling.
local alpha={reflection=158,refraction=130}
local rise={WALL=3,TRUNK_BRANCH=3,BRANCH=3,FORTIFICATION=3,RAMP=2,SHRUB=2,
    SAPLING=2,BOULDER=2,TWIG=2,STAIR_UP=2,FLOOR=1,PEBBLES=1,BROOK_BED=1}
local bottom={FLOOR=true,BOULDER=true,PEBBLES=true,RAMP=true,STAIR_UP=true,BROOK_BED=true}
local function uint(x) return type(x)=='number' and x>=0 and math.tointeger(x) end
local function off(x) return x==0 or x==false end
function parse(key)
    local body=type(key)=='string' and key:match('^optics%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for kv in (body..','):gmatch('(.-),') do
        local k,v=kv:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and alpha[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or alpha[r.kind];return r end
end

local function scan(host,v,rules)
    local w,h,d=host.dimensions()
    if not uint(w) or not uint(h) or not uint(d) or w>65536 or h>65536 or d>65536
        or not uint(v.x1) or not uint(v.x2) or not uint(v.y1) or not uint(v.y2) or not uint(v.z)
        or v.z>=d or v.x2>=w or v.y2>=h or v.x2<v.x1 or v.y2<v.y1
        or (v.x2-v.x1+1)*(v.y2-v.y1+1)>65536 then return {} end
    local top=rules.reflection and math.max(v.y1-3,0) or v.y1
    if (v.x2//16-v.x1//16+1)*(v.y2//16-top//16+1)>1024 then return {} end
    local current,cache,shapes={},{},{}
    local function shape(block,i,j)
        local col=block.tiletype and block.tiletype[i]
        local tt=col and col[j]
        if not uint(tt) or tt>65535 then return end
        if shapes[tt]==nil then
            local a=df.tiletype.attrs[tt]
            shapes[tt]=a and uint(a.shape) and df.tiletype_shape[a.shape] or false
        end
        return shapes[tt]
    end
    local reflect,refract=rules.reflection,rules.refraction
    local z=v.z
    local function put(r,x,y,n)
        if r and n>0 and r.count<2048 then
            local id=(r.pass<<48)|(z<<32)|(x<<16)|y
            current[id]=n
            r.count=r.count+1
        end
    end
    -- Walk each column once. Missing blocks, magma and unobserved tiles
    -- break the projected silhouette, even above the first viewport row.
    for x=v.x1,v.x2 do
        local i=x%16
        local reach,run=0,0
        for by=top//16,v.y2//16 do
            local k=(x//16)*4096+by
            if cache[k]==nil then cache[k]=host.tile_block(x-i,by*16,z) or false end
            local block=cache[k]
            local col=block and block.designation and block.designation[i]
            if not col then reach=0
            else
                for y=math.max(top,by*16),math.min(v.y2,by*16+15) do
                    local j=y%16
                    local f=col[j]
                    local n=f and off(f.hidden) and f.flow_size
                    if n==0 and reflect then
                        reach,run=rise[shape(block,i,j)] or 0,0
                    elseif uint(n) and n>0 and n<=7 and off(f.liquid_type) then
                        run=run+1
                        if y>=v.y1 then
                            if run<=reach then put(reflect,x,y,(reflect.opacity*(4-run)+1)//3) end
                            if refract and n<=4 and bottom[shape(block,i,j)] then
                                put(refract,x,y,(refract.opacity*(6-n)+2)//5)
                            end
                        end
                    else reach=0 end
                end
            end
        end
    end
    return current
end

function compile(spec)
    local rules,keys,lines={},{},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local i,j=lines[a] or 0,lines[b] or 0
        if i==j then return a<b end
        return i<j
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if spec.format~=10 or not r then return nil,'unknown_rule',k end
        if rules[r.kind] then return nil,'duplicate_condition',k end
        r.index,r.pass=spec.rules[k],r.kind=='reflection' and 1 or 0
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host=reqscript('internal/anvilweave/hosts')
    local layer,previous=spec.layer or 0,{}
    return function(v)
        for _,r in pairs(rules) do r.count=0 end
        local ok,current=pcall(scan,host,v,rules)
        if not ok then current={} end
        local edits,removed={},{}
        for id,n in pairs(current) do
            if previous[id]~=n then
                local pass=id>>48
                local r=pass==1 and rules.reflection or rules.refraction
                edits[#edits+1]={id='o'..id,atlas='art',x=(id>>16)&65535,y=id&65535,z=v.z,
                    layer=layer,index=r.index,opacity=n,optics_pass=pass}
            end
        end
        for id in pairs(previous) do if not current[id] then removed[#removed+1]='o'..id end end
        previous=current
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
