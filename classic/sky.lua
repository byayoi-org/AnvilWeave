--@ module=true
-- Local sky tint on revealed outdoor tiles. The 1200-tick art clock has
-- the same phase boundaries as light.lua; no weather or DF light writes.
local root='internal/anvilweave/'
local names={dawn=true,day=true,dusk=true,night=true}
local transitions={{250,'night','dawn'},{350,'dawn','day'},
    {850,'day','dusk'},{950,'dusk','night'}}
local function natural(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end

function parse(key)
    local body=type(key)=='string' and key:match('^sky%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for part in (body..','):gmatch('(.-),') do
        local k,v=part:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and names[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or 48;return r end
end

local function blend(t)
    t=t%1200
    for _,v in ipairs(transitions) do
        local x=t-v[1]
        if x<=-25 then return v[2],50 end
        if x<25 then return v[2],25-x,v[3],25+x end
    end
    return 'night',50
end

-- The sky is cosmetic. Never leave a sharp partial strip on oversized
-- views. If two layers cannot fit, retain a single full phase instead.
local function outdoor(host,v)
    local w,h,depth=host.dimensions()
    local x1,y1,x2,y2,z=v.x1,v.y1,v.x2,v.y2,v.z
    if not (natural(w) and natural(h) and natural(depth) and natural(x1) and natural(y1)
        and natural(x2) and natural(y2) and natural(z)) or w>65536 or h>65536 or z>=depth
        or x2>=w or y2>=h or x2<x1 or y2<y1 or (x2-x1+1)*(y2-y1+1)>65536 then return end
    local list={}
    for bx=x1//16,x2//16 do
        for by=y1//16,y2//16 do
            local b=host.tile_block(bx*16,by*16,z)
            if b then
                local ya,yb=math.max(y1,by*16),math.min(y2,by*16+15)
                for x=math.max(x1,bx*16),math.min(x2,bx*16+15) do
                    local col=b.designation[x%16]
                    for y=ya,yb do
                        local d=col[y%16]
                        local hidden=d.hidden
                        if hidden==false or hidden==0 then
                            local outside=d.outside
                            if outside==true or outside==1 then
                                if #list==32768 then return end
                                list[#list+1]=x*65536+y
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

function compile(spec)
    local rules,keys={},{}
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    local lines=spec.lines or {}
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,key in ipairs(keys) do
        local r=parse(key)
        if spec.format~=10 or not r then return nil,'unknown_rule',key end
        if rules[r.kind] then return nil,'duplicate_condition',key end
        r.index=spec.rules[key]
        r.alpha=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host=reqscript(root..'hosts')
    local clock=reqscript(root..'host-time').year_tick
    local layer=spec.layer or 0
    local last,z,alpha={},nil,{}
    local function project(v)
        local t=clock()
        if not natural(t) then return {} end
        local a,u,b,w=blend(t)
        if not rules[a] and not rules[b] then return {} end
        local cells=outdoor(host,v)
        if not cells then return {} end
        if b and #cells>16384 then a,u,b=(w>=u and b or a),50,nil end
        local current,edits={},{}
        local function add(r,weight,pass)
            if not r then return end
            local opacity=(r.alpha*weight+25)//50
            if opacity==0 then return end
            alpha[layer+0.28125+pass/32]=opacity
            for _,key in ipairs(cells) do
                local id=key*2+pass
                current[id]=r
                if z~=v.z or last[id]~=r then
                    edits[#edits+1]={id=id<=2147483647 and id or tostring(id),atlas='art',
                        index=r.index,variant_id=tostring(key),x=key//65536,y=key%65536,z=v.z,layer=layer,sky_pass=pass}
                end
            end
        end
        add(rules[a],u,0)
        if b then add(rules[b],w,1) end
        return current,edits
    end
    local function delta(v)
        alpha={}
        local ok,current,edits=pcall(project,v)
        if not ok then current,edits={},nil end
        local removed={}
        for id in pairs(last) do
            if not current[id] then removed[#removed+1]=id<=2147483647 and id or tostring(id) end
        end
        last,z=current,v.z
        if (edits and #edits>0) or #removed>0 then return edits or {},removed end
    end
    -- Fade once per projected plane, after frame remapping, without touching
    -- the spatial index or creating a tile update per cell every game tick.
    local source,painted,old
    local function tint(layers)
        if source==layers and old[layer+0.28125]==alpha[layer+0.28125]
            and old[layer+0.3125]==alpha[layer+0.3125] then return painted end
        local out={}
        for k,bytes in pairs(layers) do
            local a=alpha[k]
            if not a or #bytes%12~=0 then return nil,'sky_mask' end
            -- Escape the percent byte in the Lua replacement string.
            out[k]=bytes:gsub('(...........).','%1'..(a==37 and '%%' or string.char(a)))
        end
        source,painted,old=layers,out,alpha
        return out
    end
    return delta,nil,nil,nil,tint
end
