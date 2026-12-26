--@ module=true
-- Data-pack terrain selectors. Neighborhood data is local to a single region
-- request, including the one-tile border shared by all active planes.
local host=reqscript('internal/anvilweave/hosts')
local shapes={
    FLOOR='floor',WALL='wall',RAMP='ramp',STAIR_UP='stairs',STAIR_DOWN='stairs',
    STAIR_UPDOWN='stairs',SAPLING='tree',SHRUB='shrub',BOULDER='boulder',
    PEBBLES='pebbles',EMPTY='open',
}
local floors={
    GRASS_LIGHT='grass',GRASS_DARK='grass',GRASS_DRY='grass',GRASS_DEAD='grass',
    SOIL='soil',STONE='stone',
}
local aliases={building=true,water=true,magma=true}
local seasons={spring=true,summer=true,autumn=true,winter=true}
local directions={n=1,e=2,s=4,w=8}
local corners={ne={3,16},se={6,32},sw={12,64},nw={9,128}}
local eight={mask8=true,blob=true,inner=true,outer=true}
local max_mask={mask=15,mask8=255,blob=46}
for _,alias in pairs(shapes) do aliases[alias]=true end
for _,alias in pairs(floors) do aliases[alias]=true end

local function lookup(enum,token)
    local n=enum[token]
    if type(n)=='number' and n>=0 and enum[n]==token then return n end
end

local function number(enum,token)
    if not enum or not token or not token:match('^%a[%w_]*$') then return end
    local ok,n=pcall(lookup,enum,token)
    if ok then return n end
end

local function selector(names,base)
    if aliases[base] then return 'alias',base end
    local kind,token=base:match('^(%a+)%.(.+)$')
    local n=number(names[kind],token)
    if n then return kind,n end
end

-- Parse once when the catalog is scanned. Keep an explicit list of supported
-- facts, never an expression evaluator or user-specified field access.
local function decimal(value,lo,hi)
    if value~='0' and not value:match('^[1-9]%d*$') then return end
    local n=tonumber(value)
    if n>=lo and n<=hi then return n end
end

local function condition(names,body,advanced,modern)
    local c={count=0,low=0,high=7,plane=0}
    local seen={}
    for part in (body..','):gmatch('([^,]*),') do
        local key,value=part:match('^(%w+):(.+)$')
        if not key or seen[key] then return end
        seen[key]=true
        if key~='plane' and key~='alpha' and key~='repeat' then c.count=c.count+1 end
        if key=='material' or key=='shape' then
            c[key]=number(names[key],value)
            if not c[key] then return end
        elseif key=='depth' then
            local lo,hi=value:match('^([0-7])%-([0-7])$')
            if value:match('^[0-7]$') then lo,hi=value,value end
            if not lo or lo>hi then return end
            c.low,c.high=tonumber(lo),tonumber(hi)
        elseif key=='outside' or key=='building' then
            if value~='yes' and value~='no' then return end
            c[key]=value=='yes'
        elseif advanced and key=='season' and seasons[value] then
            c.season=value
        elseif advanced and key=='near' and aliases[value] then
            c.near=value
        elseif modern and key=='plane' then
            c.plane=decimal(value,1,3)
            if not c.plane then return end
        elseif modern and key=='alpha' then
            c.alpha=decimal(value,1,255)
            if not c.alpha then return end
        elseif modern and key=='repeat' then
            local w,h=value:match('^(%d+)x(%d+)$')
            if not w then return end
            c.width,c.height=decimal(w,1,32),decimal(h,1,32)
            if not c.width or not c.height then return end
        elseif (advanced and (key=='mask' or key=='side' or key=='edge')) or
            (modern and eight[key]) then
            if c.mode then return end
            c.mode=key
            if max_mask[key] then
                c.bits=decimal(value,0,max_mask[key])
                if not c.bits then return end
            elseif key=='inner' or key=='outer' then
                if not corners[value] then return end
                c.bits=value
            elseif key=='edge' and value=='any' then c.bits=15
            else
                c.bits=directions[value]
                if not c.bits then return end
            end
        else return end
    end
    return c
end

-- Canonicalize condition order and singleton depth ranges. A selector and
-- its exact shape spelling (e.g. floor and shape.FLOOR) describe one rule.
local function signature(c,names)
    local kind,n=c.kind,c.value
    local shape,material=c.shape,c.material
    if kind=='shape' then
        if shape and shape~=n then return end
        shape,kind=n,'any'
    elseif kind=='material' then
        if material and material~=n then return end
        material,kind=n,'any'
    elseif kind=='alias' then
        if n=='water' or n=='magma' then
            if c.high==0 then return end
        elseif n=='building' then
            if c.building==false then return end
        elseif n=='stone' or n=='soil' or n=='grass' then
            if shape and shape~=names.shape.FLOOR then return end
            if material and floors[names.material[material]]~=n then return end
            shape=names.shape.FLOOR
            if n~='grass' then material=names.material[n:upper()] end
            if material then kind='any' end
        elseif n~='tree' then
            if shape and shapes[names.shape[shape]]~=n then return end
            if n~='stairs' then shape=names.shape[n=='open' and 'EMPTY' or n:upper()] end
            if shape then kind='any' end
        end
    end
    -- The subject tests may be equivalent even when the neighbor tests
    -- are different (e.g. stone vs. floor[material:STONE]).
    return table.concat({kind,kind=='any' and '' or n,shape or '*',material or '*',
        c.low,c.high,tostring(c.outside),tostring(c.building),c.season or '*',
        c.target or '*',c.mode or '*',c.bits or '*',c.plane},'/')
end

local function neighbor_key(c,names)
    if c.near then return c.near end
    if c.kind=='alias' then return c.value end
    if c.kind=='shape' then
        local alias=shapes[names.shape[c.value]]
        if alias and alias~='tree' and alias~='stairs' then return alias end
    end
    return c.kind..'.'..c.value
end

-- Gate diagonals to remove isolated point contacts, then number the 47
-- possible canonical masks in ascending mask order. All tables contain
-- integer masks only and can be shared by compiled packs.
local blob_index={}
do
    local index=0
    for mask=0,255 do
        local canonical=mask
        for _,c in pairs(corners) do
            if mask & c[1]~=c[1] then canonical=canonical & ~c[2] end
        end
        if canonical==mask then
            blob_index[mask]=index
            index=index+1
        else blob_index[mask]=blob_index[canonical] end
    end
end

local function accepts(c,mask)
    if c.mode=='mask' then return mask==c.bits end
    if c.mode=='side' then return mask & c.bits~=0 end
    if c.mode=='edge' then return mask & c.bits~=c.bits end
    if c.mode=='blob' then return blob_index[mask]==c.bits end
    if c.mode=='inner' then
        local pair=corners[c.bits]
        return mask & pair[1]==pair[1] and mask & pair[2]==0
    end
    if c.mode=='outer' then return mask & corners[c.bits][1]==0 end
    return mask~=0 -- bare near
end

local function masks_for(c)
    if c.mode=='mask8' then return {c.bits} end
    local list={}
    for n=0,c.diagonal and 255 or 15 do
        if accepts(c,n) then list[#list+1]=n end
    end
    return list
end

-- A one-cell halo is read directly from the map, independent of which
-- regions are visible or loaded. Keep block references local to this call.
local function neighborhood(r,block,facts)
    local w,h=host.dimensions()
    local blocks,cells={},{}
    local function cell(i,j)
        local id=(i+1)*18+j+2
        local f=cells[id]
        if f~=nil then return f end
        cells[id]=false
        local x,y=r.x1+i,r.y1+j
        if x<0 or y<0 or not w or not h or x>=w or y>=h then return false end
        local b=block
        if i<0 or i>15 or j<0 or j>15 then
            local key=(i<0 and 8 or i>15 and 2 or 0)+(j<0 and 1 or j>15 and 4 or 0)
            b=blocks[key]
            if b==nil then
                b=host.tile_block(x,y,r.z) or false
                blocks[key]=b
            end
            if not b then return false end
        end
        i,j=x%16,y%16
        local d=b.designation[i][j]
        if d.hidden~=false and d.hidden~=0 then return false end
        f=facts(b.tiletype[i][j],d,b.occupancy[i][j].building>0)
        cells[id]=f
        return f
    end
    return function(plan,i,j)
        local n,e,s,w=cell(i,j-1),cell(i+1,j),cell(i,j+1),cell(i-1,j)
        for _,entry in ipairs(plan) do
            local k=entry.target
            local mask=(n and n[k] and 1 or 0)+(e and e[k] and 2 or 0)
                +(s and s[k] and 4 or 0)+(w and w[k] and 8 or 0)
            if entry.diagonal then
                local ne,se,sw,nw=cell(i+1,j-1),cell(i+1,j+1),cell(i-1,j+1),cell(i-1,j-1)
                mask=mask+(ne and ne[k] and 16 or 0)+(se and se[k] and 32 or 0)
                    +(sw and sw[k] and 64 or 0)+(nw and nw[k] and 128 or 0)
            end
            local index=entry[mask]
            if index then return index end
        end
        return plan.fallback
    end
end

-- Cache plain Lua facts only. Shape, material and tile selectors test
-- the same underlying tile as in the center, with no recursive conditions.
local function fact_lookup(names)
    local cache={}
    return function(tt,d,built)
        local fluid=0
        if d.flow_size>0 then
            local flag=d.liquid_type
            if flag==true or flag==1 then fluid=2
            elseif flag==false or flag==0 then fluid=1 end
        end
        local key=tt*8+fluid+(built and 4 or 0)
        local f=cache[key]
        if f then return f end
        local attrs=names.tile.attrs[tt]
        local shape,mat=attrs.shape,attrs.material
        local s,m=names.shape[shape],names.material[mat]
        f={shape=shape,material=mat,water=fluid==1,magma=fluid==2,building=built,
            ['tile.'..tt]=true,['shape.'..shape]=true,['material.'..mat]=true}
        local a=shapes[s]
        local b=m=='TREE' and 'tree' or s=='FLOOR' and floors[m]
        if a then f[a]=true end
        if b then f[b]=true end
        cache[key]=f
        return f
    end
end

-- Compile each matching run of rules with one neighbor target into a
-- 16- or 256-entry table. Keep separate runs in priority order, so overlapping
-- selectors still honor specificity and then the original line number.
local function plan_for(rules,f,flow,outside,season)
    local plan,entry
    for _,c in ipairs(rules) do
        if f[c.subject] and (not c.shape or c.shape==f.shape)
            and (not c.material or c.material==f.material)
            and flow>=c.low and flow<=c.high
            and (c.outside==nil or c.outside==outside)
            and (c.building==nil or c.building==f.building)
            and (not c.season or c.season==season) then
            if not c.target then
                if not plan then return c.index end
                plan.fallback=c.index
                return plan
            end
            if not entry or entry.target~=c.target or entry.diagonal~=c.diagonal then
                entry={target=c.target,diagonal=c.diagonal}
                plan=plan or {}
                plan[#plan+1]=entry
            end
            for _,mask in ipairs(c.masks) do
                if not entry[mask] then entry[mask]=c.index end
            end
        end
    end
    return plan or false
end

local function conditional_lookup(rules,facts)
    table.sort(rules,function(a,b)
        if a.count~=b.count then return a.count>b.count end
        return a.order<b.order
    end)
    -- Cache positive and negative matches by observed facts. Repeated cells
    -- of a given type and state never walk the rule list a second time.
    local cache,last_season,count={},nil,0
    return function(tt,d,built,season,neighbors,i,j)
        if last_season~=season then cache,last_season,count={},season,0 end
        local flow=d.flow_size
        local liquid=flow>0 and d.liquid_type
        local magma=liquid==true or liquid==1
        local outside=d.outside==true or d.outside==1
        local key=tt*64+flow+(magma and 8 or 0)+(outside and 16 or 0)+(built and 32 or 0)
        local hit=cache[key]
        if hit==nil then
            if count>=1024 then cache,count={},0 end
            hit=plan_for(rules,facts(tt,d,built),flow,outside,season)
            count=count+1
            cache[key]=hit
        end
        if type(hit)=='table' and not hit.tile then return neighbors(hit,i,j) end
        return hit
    end
end

-- Pattern indices can be logical until the wrap stage. Keep the atlas stride
-- even across the 16x16 region boundary. No information is stored per tile.
local function emit(rows,x,y,z,index,layer,opacity)
    if type(index)=='table' then
        local style=index
        index=style.tile
        opacity=style.alpha or opacity
        if style.width then
            index=index+(y%style.height)*style.columns+x%style.width
        end
    end
    if opacity>0 then
        rows[#rows+1]={x=x,y=y,z=z,atlas='art',index=index,layer=layer,opacity=opacity}
    end
end

function compile(spec)
    if type(spec)~='table' or type(spec.rules)~='table' then return nil,'argument' end
    local names={tile=df.tiletype,shape=df.tiletype_shape,material=df.tiletype_material}
    local exact={tile={},shape={},material={}}
    local simple,lines={},spec.lines or {}
    local keys,planes,seen={},{[0]={}},{}
    local modern=(spec.format or 1)>=4
    local advanced=modern or spec.format==3
    local limit=modern and 512 or advanced and 256 or 64
    local layer,opacity=spec.layer or 0,spec.opacity or 255
    local seasonal,adjacent,visible=false,false,opacity>0
    local total=0
    for key in pairs(spec.rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for order,key in ipairs(keys) do
        local index=spec.rules[key]
        local base,body=key:match('^([^%[%]]+)%[([^%[%]]*)%]$')
        if not base and key:find('[%[%]]') then return nil,'invalid_condition',key end
        local kind,n=selector(names,base or key)
        if not kind then return nil,'unknown_rule',key end
        if body then
            if total>=limit then return nil,'conditional_limit',key end
            local c=condition(names,body,advanced,modern)
            if not c or layer+c.plane>32767 then return nil,'invalid_condition',key end
            if c.width and (math.type(spec.columns)~='integer' or spec.columns<c.width or
                (spec.effects and spec.effects[key])) then return nil,'invalid_repeat',key end
            if c.alpha or c.width then
                index={tile=index,alpha=c.alpha,width=c.width,height=c.height,columns=spec.columns}
                if c.alpha then visible=true end
            end
            c.kind,c.value,c.index,c.order=kind,n,index,order
            c.subject=kind=='alias' and n or kind..'.'..n
            if c.season then seasonal=true end
            if c.near or c.mode then
                adjacent=true
                c.target=neighbor_key(c,names)
                c.diagonal=eight[c.mode]
                c.masks=masks_for(c)
            end
            local sig=signature(c,names)
            if not sig then return nil,'invalid_condition',key end
            if seen[sig] then return nil,'duplicate_condition',key end
            seen[sig]=true
            local rules=planes[c.plane] or {}
            planes[c.plane]=rules
            rules[#rules+1]=c
            total=total+1
        elseif kind=='alias' then simple[n]=index
        else exact[kind][n]=index end
    end
    local facts=total>0 and fact_lookup(names)
    local match=#planes[0]>0 and conditional_lookup(planes[0],facts)
    local overlays={}
    for plane=1,3 do
        if planes[plane] then
            overlays[#overlays+1]={layer=layer+plane,match=conditional_lookup(planes[plane],facts)}
        end
    end
    local terrain=seasonal and reqscript('internal/anvilweave/ascii-v1/terrain')

    -- Cache only the static enum decision. Liquid, building and visibility
    -- are read again on every rebuild, and no native block survives a call.
    local cache=exact.tile
    local function resolve(tt)
        local attrs=names.tile.attrs[tt]
        local shape,mat=attrs.shape,attrs.material
        local index=exact.shape[shape] or exact.material[mat]
        if not index then
            local s,m=names.shape[shape],names.material[mat]
            if m=='TREE' then index=simple.tree
            elseif s=='FLOOR' then index=simple[floors[m]] end
            index=index or simple[shapes[s]]
        end
        cache[tt]=index or false
        return index
    end

    return function(r)
        local rows={}
        if not visible then return rows end
        local x,y,z=r.x1,r.y1,r.z
        local block=assert(host.tile_block(x,y,z),'terrain_unavailable')
        local neighbors=adjacent and neighborhood(r,block,facts)
        local season=terrain and terrain.season()
        for i=0,r.x2-x do
            local designations=block.designation[i]
            local tiles,occupancy
            for j=0,r.y2-y do
                local d=designations[j]
                local hidden=d.hidden
                if hidden==false or hidden==0 then
                    local index,built
                    if facts then
                        occupancy=occupancy or block.occupancy[i]
                        tiles=tiles or block.tiletype[i]
                        built=occupancy[j].building>0
                        if match then index=match(tiles[j],d,built,season,neighbors,i,j) end
                    end
                    if not index and simple.building then
                        occupancy=occupancy or block.occupancy[i]
                        if occupancy[j].building>0 then index=simple.building end
                    end
                    if not index and (simple.water or simple.magma) and d.flow_size>0 then
                        local kind=d.liquid_type
                        if kind==true or kind==1 then index=simple.magma
                        elseif kind==false or kind==0 then index=simple.water end
                    end
                    if not index then
                        tiles=tiles or block.tiletype[i]
                        local tt=tiles[j]
                        index=cache[tt]
                        if index==nil then index=resolve(tt) end
                    end
                    if index then emit(rows,x+i,y+j,z,index,layer,opacity) end
                    for l=1,#overlays do
                        local overlay=overlays[l]
                        local top=overlay.match(tiles[j],d,built,season,neighbors,i,j)
                        if top then emit(rows,x+i,y+j,z,top,overlay.layer,opacity) end
                    end
                end
            end
        end
        return rows
    end
end
