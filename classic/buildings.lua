--@ module=true
-- Whole-building art. Only scalar atlas indices and a z level survive a frame.
local host=reqscript('internal/anvilweave/hosts')
local buildings=reqscript('internal/anvilweave/host-buildings')
local LIMIT=32768

local function integer(n,lo,hi)
    return type(n)=='number' and math.tointeger(n) and n>=lo and n<=hi
end

local function building_type(name)
    if name=='any' then return name end
    if name=='Stockpile' or name=='Civzone' then return end
    local enum=df.building_type
    local kind=enum[name]
    if integer(kind,0,65535) and enum[kind]==name then return kind end
end

local subtype_enums={Workshop='workshop_type',Furnace='furnace_type',Construction='construction_type'}
local stages={complete=true,planned=true,building=true,unfinished=true,any=true}
local families={WOOD='WOOD',STONE='IS_STONE',METAL='IS_METAL',GLASS='IS_GLASS',CLAY='FIRED_MAT'}

-- Material tokens in a rule use dots so the first colon always separates
-- the predicate from its value. Accept both spellings used by DFHack.
local function canonical(token)
    return (token:gsub(':','.'):gsub('^PLANT_MAT%.','PLANT.'):gsub('^CREATURE_MAT%.','CREATURE.'))
end

local function parse(spec,key)
    local name,body=key:match('^building%.([%a][%w_]*)%[([^%[%]]+)%]$')
    if not name then return end
    local kind=building_type(name)
    if not kind then return end
    local c={count=0}
    for pair in (body..','):gmatch('(.-),') do
        local field,value=pair:match('^(%a+):([%w_%.%-]+)$')
        if not field or c[field]~=nil then return end
        if field~='size' then
            if spec.format~=5 and spec.format~=6 and spec.format~=7 and spec.format~=8 and spec.format~=9 and spec.format~=10 then return end
            if field=='subtype' then
                local enum=subtype_enums[name] and df[subtype_enums[name]]
                if not enum then return end
                local code=value:match('^Custom%.([%w_%-]+)$')
                if code and name=='Construction' then return end
                local token=code and 'Custom' or value
                local id=enum[token]
                if not integer(id,0,65535) or enum[id]~=token then return end
                value,c.code=id,code
            elseif field=='stage' then
                if not stages[value] then
                    if value~='0' and not value:match('^[1-9]%d*$') then return end
                    value=tonumber(value)
                    if not integer(value,0,65535) then return end
                end
            elseif field=='material' then
                if not families[value] and not (value:match('^[A-Z][A-Z0-9_]*%.[A-Z0-9_%-]+$')
                    or value:match('^[A-Z][A-Z0-9_]*%.[A-Z0-9_%-]+%.[A-Z0-9_%-]+$')) then return end
                value=canonical(value)
            elseif field=='state' then
                if value~='working' and value~='idle' then return end
            elseif field=='power' then
                if spec.format~=6 and spec.format~=7 and spec.format~=8 and spec.format~=9 and spec.format~=10 or (value~='active' and value~='inactive') then return end
            else return end
            if field~='stage' or value~='any' then c.count=c.count+1 end
        end
        c[field]=value
    end
    if not c.size or ((c.state or c.power) and c.stage and c.stage~='complete') then return end
    local w,h=c.size:match('^([1-9]%d?)x([1-9]%d?)$')
    w,h=tonumber(w),tonumber(h)
    if not w or w>32 or h>32 then return end
    -- The manifest also checks each frame against the actual PNG height.
    -- A private animation selector uses the same stride as the physical atlas.
    local index,columns=spec.rules[key],spec.columns
    if not integer(index,0,65535) or index%columns+w>columns
        or index+(h-1)*columns+w>65536 then return end
    c.index=spec.selectors and spec.selectors[key] or index
    local signature=table.concat({name,c.size,c.subtype or '',c.code or '',c.stage or '',
        c.material or '',c.state or '',c.power or ''},'/')
    c.stage=c.stage or 'complete'
    return w*64+h,kind,c,signature
end

-- Only request additional adapters when a visible candidate needs them.
-- The values cached below are script modules, never native objects.
local jobs,units,items
local function work_state(b)
    if #b.jobs==0 then return 'idle' end
    jobs=jobs or reqscript('internal/anvilweave/host-jobs')
    units=units or reqscript('internal/anvilweave/host-units')
    local working=false
    for _,j in ipairs(b.jobs) do
        local kind=df.job_type[jobs.kind(j)]
        if not kind or kind=='DestroyBuilding' or kind=='ConstructBuilding' then return end
        -- A queued order or a worker walking to the shop is not production.
        local suspended=j.flags.suspend
        if (suspended==false or suspended==0) and j.completion_timer>0 then
            local u=jobs.worker(j)
            if u and units.assigned(u,j) then
                local p=u.pos
                if p.z==b.z and p.x>=b.x1 and p.x<=b.x2 and p.y>=b.y1 and p.y<=b.y2
                    and buildings.contains(b,p.x,p.y) then working=true end
            end
        end
    end
    if working then return 'working' end
end

local function flag(value)
    if value==true or value==1 then return true end
    if value==false or value==0 then return false end
end

-- A shaft can span many visible buildings. Index each referenced network
-- once per scan and discard the index on return, even at a paused tick.
local function network(id,networks)
    local m=df.machine.find(id)
    if not m or m.id~=id then return end
    local on,frozen=flag(m.flags.active),flag(m.flags.frozen)
    local supply,demand=m.cur_power,m.min_power
    if on==nil or frozen==nil or not integer(supply,0,2147483647)
        or not integer(demand,0,2147483647) then return end
    local nodes=m.components
    local n=#nodes
    if n<1 or n>networks.remaining then return end
    networks.remaining=networks.remaining-n
    local members={}
    local count=0
    for _,node in ipairs(nodes) do
        local bid=node.building_id
        if not integer(bid,0,2147483647) or members[bid] or count>=n then return end
        members[bid]=true
        count=count+1
    end
    if count~=n then return end
    return {members=members,active=on and not frozen and supply>0 and supply>=demand}
end

-- Resolve transmission only. A manual pumping job, a spinning generator,
-- or a missing link by itself does not establish a network power state.
local function power(b,cache)
    local info=b.machine
    if not info then return end
    local id=info.machine_id
    if not integer(id,0,2147483647) then return end
    local frozen=flag(info.flags.frozen)
    if frozen==nil then return end
    local disengaged=false
    if cache.kind=='GearAssembly' then
        disengaged=flag(b.gear_flags.disengaged)
        if disengaged==nil then return end
    end
    local networks=cache.networks
    if networks[id]==nil then
        networks[id]=false
        networks[id]=network(id,networks) or false
    end
    local n=networks[id]
    if not n or not n.members[b.id] then return end
    return n.active and not frozen and not disengaged and 'active' or 'inactive'
end

local function custom_code(b)
    local i=buildings.custom(b)
    local defs=df.global.world.raws.buildings.all
    if integer(i,0,#defs-1) then return defs[i].code end
end

local function material(b)
    local t,i=b.mat_type,b.mat_index
    if not integer(t,0,32767) or not integer(i,-1,2147483647) then return end
    items=items or reqscript('internal/anvilweave/host-items')
    local decoded=items.decode(t,i)
    if not decoded then return end
    local m=decoded.material
    local token=items.material_token(t,i)
    if not token or token=='NONE' then return end
    local result={[canonical(token)]=true}
    for family,flag in pairs(families) do
        if family=='CLAY' then
            for _,product in ipairs(m.reaction_product and m.reaction_product.id or {}) do
                if product==flag then result.CLAY=true;break end
            end
        else
            local bit=m.flags[flag]
            if bit==true or bit==1 then result[family]=true end
        end
    end
    return result
end

local function stage(b)
    if buildings.stages then
        local n,max=buildings.stages(b)
        if not integer(max,0,65535) or not integer(n,0,max) then return end
        return {[n]=true,complete=n==max,planned=n==0 and max>0,
            building=n>0 and n<max,unfinished=n<max}
    end
    if buildings.complete(b) then return {complete=true} end
end

-- Read each host fact once per visible building per scan. Unsupported
-- optional fields must not suppress a less specific matching asset.
local readers={stage=stage,subtype=buildings.subtype,code=custom_code,state=work_state,
    material=material,power=power}
local function fact(cache,key,b)
    if cache[key]==nil then
        local ok,value=pcall(readers[key],b,cache)
        cache[key]=ok and value or false
    end
    return cache[key]
end

local function choose(rows,cache,b)
    if not rows then return end
    for _,c in ipairs(rows) do
        local s=c.stage~='any' and fact(cache,'stage',b)
        if (c.stage=='any' or (s and s[c.stage]))
            and (not c.subtype or c.subtype==fact(cache,'subtype',b))
            and (not c.code or c.code==fact(cache,'code',b))
            and (not c.state or c.state==fact(cache,'state',b))
            and (not c.power or c.power==fact(cache,'power',b)) then
            local mat=c.material and fact(cache,'material',b)
            if not c.material or (mat and mat[c.material]) then return c.index end
        end
    end
end

local function resolve(b,types,w,h,z,networks)
    if b.z~=z or not buildings.is_actual(b) then return end
    local x1,y1,x2,y2=b.x1,b.y1,b.x2,b.y2
    if not integer(x1,0,w-1) or not integer(y1,0,h-1)
        or not integer(x2,x1,w-1) or not integer(y2,y1,h-1) then return end
    local dx,dy=x2-x1+1,y2-y1+1
    if dx>32 or dy>32 then return end
    local choices=types[dx*64+dy]
    if not choices then return end
    local kind=buildings.kind(b)
    if not integer(kind,0,65535) then return end
    local name=df.building_type[kind]
    if not name or name=='Stockpile' or name=='Civzone' then return end
    if not choices[kind] and not choices.any then return end
    local cache={kind=name,networks=networks}
    local index=choose(choices[kind],cache,b) or choose(choices.any,cache,b)
    if index then
        return {index=index,x1=x1,y1=y1,x2=x2,y2=y2}
    end
end

-- No block building list on DF 53.18. Use the occupancy map to limit the
-- host's spatial lookups to revealed candidates. A bounding box alone does
-- not prove ownership (holes in farms, bridges and other shaped buildings).
local function scan(view,types,columns,opacity)
    local cells={}
    if opacity==0 then return cells end
    local w,h,depth=host.dimensions()
    local z=view.z
    if not integer(z,0,math.min(32767,depth-1)) then return cells end
    local left,top=math.max(0,view.x1),math.max(0,view.y1)
    local right,bottom=math.min(w-1,32767,view.x2),math.min(h-1,32767,view.y2)
    if right<left or bottom<top then return cells end
    assert((right-left+1)*(bottom-top+1)<=LIMIT*4,'building_scan_limit')
    local found,count,networks={},0,{remaining=LIMIT}
    for bx=left-left%16,right,16 do
        for by=top-top%16,bottom,16 do
            local block=host.tile_block(bx,by,z)
            if block then
                local lo,hi=math.max(top,by),math.min(bottom,by+15)
                for x=math.max(left,bx),math.min(right,bx+15) do
                    local flags=block.designation[x-bx]
                    local occupancy
                    for y=lo,hi do
                        local hidden=flags[y-by].hidden
                        if hidden==false or hidden==0 then
                            occupancy=occupancy or block.occupancy[x-bx]
                            if occupancy[y-by].building>0 then
                                local b=buildings.at(x,y,z)
                                if b and integer(b.id,0,2147483647) then
                                    local asset=found[b.id]
                                    if asset==nil then
                                        asset=resolve(b,types,w,h,z,networks) or false
                                        found[b.id]=asset
                                    end
                                    if asset and x>=asset.x1 and x<=asset.x2
                                        and y>=asset.y1 and y<=asset.y2 and buildings.contains(b,x,y) then
                                        count=count+1
                                        assert(count<=LIMIT,'building_limit')
                                        cells[x*32768+y]=asset.index+(y-asset.y1)*columns+x-asset.x1
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return cells
end

function compile(spec)
    local columns,lines=spec.columns,spec.lines or {}
    local types,keys,seen={},{},{}
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for order,key in ipairs(keys) do
        if (spec.format~=4 and spec.format~=5 and spec.format~=6 and spec.format~=7 and spec.format~=8 and spec.format~=9 and spec.format~=10) or not integer(columns,1,2048) then
            return nil,'unknown_rule',key
        end
        local ok,size,kind,c,sig=pcall(parse,spec,key)
        if not ok or not size then return nil,'unknown_rule',key end
        if seen[sig] then return nil,'duplicate_condition',key end
        seen[sig]=true
        types[size]=types[size] or {}
        local group=types[size]
        group[kind]=group[kind] or {}
        c.order=order
        table.insert(group[kind],c)
    end
    for _,group in pairs(types) do
        for _,rows in pairs(group) do
            table.sort(rows,function(a,b)
                if a.count~=b.count then return a.count>b.count end
                return a.order<b.order
            end)
        end
    end
    local layer,opacity=spec.layer or 0,spec.opacity or 255
    local last,level={}
    return function(view)
        local cells=scan(view,types,columns,opacity)
        local changes,removed={},{}
        for id,index in pairs(cells) do
            if last[id]~=index or level~=view.z then
                changes[#changes+1]={id=id,x=id//32768,y=id%32768,z=view.z,
                    atlas='art',index=index,layer=layer,opacity=opacity}
            end
        end
        for id in pairs(last) do
            if not cells[id] then removed[#removed+1]=id end
        end
        last,level=cells,view.z
        if #changes>0 or #removed>0 then return changes,removed end
    end
end
