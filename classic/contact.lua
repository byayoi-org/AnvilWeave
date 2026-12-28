--@ module=true
-- Surface responses. Steam and fire are independent observations; contact
-- alone never authorizes a simulation change or implies a reaction in DF.
local zorder={shade=0,firewater=1,steam=2}
local limit=4096
local function uint(n)
    return type(n)=='number' and math.tointeger(n) and n>=0
end
local function off(v) return v==false or v==0 end
function parse(key)
    local body=type(key)=='string' and key:match('^contact%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or r[k] then return end
        if k=='kind' and zorder[v] then r.kind=v
        elseif k=='alpha' and v:match('^[1-9]%d?%d?$') and tonumber(v)<=255 then r.alpha=tonumber(v)
        else return end
    end
    if r.kind then r.alpha=r.alpha or 160;return r end
end

-- A one-cell halo makes neighbours consistent over tile, block and viewport
-- boundaries. Each entry is a local number. No DF references are retained.
local function collect(host,v,rules)
    local w,h,depth=host.dimensions()
    local x1,y1,x2,y2,z=v.x1,v.y1,v.x2,v.y2,v.z
    if not (uint(w) and uint(h) and uint(depth) and uint(x1) and uint(y1)
            and uint(x2) and uint(y2) and uint(z)) or w>65536 or h>65536 or depth>65536
        or z>=depth or x2>=w or y2>=h or x2<x1 or y2<y1 or (x2-x1+1)*(y2-y1+1)>65536 then return {} end
    local left,right=math.max(0,x1-1),math.min(x2+1,w-1)
    local top,bottom=math.max(0,y1-1),math.min(y2+1,h-1)
    if (right//16-left//16+1)*(bottom//16-top//16+1)>1024 then return {} end
    local pitch=x2-x1+3
    local dry,wet,fire,steam,known={},{},{},{},{}
    local need_water=rules.firewater or rules.steam
    local function mark(dst,p,bx,by)
        if not dst or not p or p.z~=z then return end
        local x,y=p.x,p.y
        if not uint(x) or not uint(y) or x<left or x>right or y<top or y>bottom then return end
        if bx and (x//16~=bx or y//16~=by) then return end
        local id=(y-y1+1)*pitch+(x-x1+1)
        if known[id] then dst[id]=true end
    end
    local function flow(f,bx,by)
        if not f or not f.flags or not off(f.flags.DEAD) or not uint(f.density) or f.density==0 then return end
        local kind=uint(f.type) and df.flow_type[f.type]
        if kind=='Fire' or kind=='Dragonfire' then mark(fire,f.pos,bx,by)
        elseif kind=='Steam' then mark(steam,f.pos,bx,by) end
    end
    local remain=8192
    for bx=left//16,right//16 do
        for by=top//16,bottom//16 do
            local b=host.tile_block(bx*16,by*16,z)
            if b then
                local ya,yb=math.max(top,by*16),math.min(bottom,by*16+15)
                for x=math.max(left,bx*16),math.min(right,bx*16+15) do
                    local col=b.designation[x%16]
                    for y=ya,yb do
                        local d=col[y%16]
                        if off(d.hidden) then
                            local id=(y-y1+1)*pitch+(x-x1+1)
                            local exposure=d.outside
                            known[id]=(exposure==true or exposure==1) and 2 or 1
                            if x>=x1 and x<=x2 and y>=y1 and y<=y2 then
                                if rules.shade and off(exposure) then dry[#dry+1]=id end
                                if need_water then
                                    local n=d.flow_size
                                    if uint(n) and n>0 and n<=7 and off(d.liquid_type) then wet[#wet+1]=id end
                                end
                            end
                        end
                    end
                end
                local list=need_water and b.flows
                if list and #list<=remain then
                    remain=remain-#list
                    for _,f in ipairs(list) do pcall(flow,f,bx,by) end
                end
            end
        end
    end
    if rules.firewater then
        pcall(function()
            local list=df.global.world.event.fires
            if list and #list<=8192 then
                for _,f in ipairs(list) do
                    if uint(f.timer) and f.timer>0 then mark(fire,f.pos) end
                end
            end
        end)
    end
    local function adjacent(map,id,test)
        return map[id-1]==test or map[id+1]==test or map[id-pitch]==test or map[id+pitch]==test
    end
    local current,n={},0
    local function add(r,id)
        local x,y=x1+id%pitch-1,y1+id//pitch-1
        local key=(r.pass<<48)|(z<<32)|(x<<16)|y
        current[key]=r
        n=n+1
    end
    -- Rare interactions have priority over a coastline of shadow.
    for _,id in ipairs(wet) do
        if rules.firewater and (fire[id] or adjacent(fire,id,true)) then add(rules.firewater,id) end
        if n==limit then return current end
        if rules.steam and (steam[id] or adjacent(steam,id,true)) then add(rules.steam,id) end
        if n==limit then return current end
    end
    for _,id in ipairs(dry) do
        if adjacent(known,id,2) then add(rules.shade,id) end
        if n==limit then break end
    end
    return current
end

function compile(spec)
    local keys,rules,lines={}, {},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x~=y then return x<y end
        return a<b
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if spec.format~=10 or not r then return nil,'unknown_rule',k end
        if rules[r.kind] then return nil,'duplicate_condition',k end
        r.pass,r.index=zorder[r.kind],spec.rules[k]
        r.opacity=((spec.opacity or 255)*r.alpha+127)//255
        rules[r.kind]=r
    end
    local host=reqscript('internal/anvilweave/hosts')
    local layer,last=spec.layer or 0,{}
    return function(v)
        local ok,current=pcall(collect,host,v,rules)
        if not ok then current={} end
        local edits,removed={},{}
        for id,r in pairs(current) do
            if not last[id] then
                edits[#edits+1]={id='c'..id,x=(id>>16)&65535,y=id&65535,z=(id>>32)&65535,
                    index=r.index,atlas='art',layer=layer,opacity=r.opacity,contact_pass=r.pass}
            end
        end
        for id in pairs(last) do if not current[id] then removed[#removed+1]='c'..id end end
        last=current
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
