--@ module=true
-- Format 10. All decisions use the current visible map. No dormant growth,
-- stockpile designation, item quality or contamination is written back.
local root='internal/anvilweave/'
local groups={wood=true,stone=true,bar=true,cloth=true,gear=true,food=true,
    plant=true,gem=true,other=true,mixed=true}
local mats={wood=true,stone=true,iron=true,copper=true,gold=true,glass=true,
    cloth=true,other=true,mixed=true}
local stages={a='ash',o='soil',s='shrub',p='sapling',r='tree'}
local stage_names={ash=true,soil=true,sparse=true,lush=true,shrub=true,sapling=true,tree=true}
local priority={blood=4,mud=3,vomit=2,other=1}
local land={g=true,f=true,o=true,a=true,s=true,p=true}
local function number(s,lo,hi)
    local n=s and #s<=3 and s:match('^%d+$') and tonumber(s)
    if n and n>=lo and n<=hi and tostring(n)==s then return n end
end

function parse(text)
    local body=type(text)=='string' and text:match('^habitat%[([^%[%]]+)%]$')
    if not body then return end
    local r={}
    for pair in (body..','):gmatch('(.-),') do
        local k,v=pair:match('^([a-z]+):([a-z0-9]+)$')
        if not k or k=='key' or r[k] then return end
        r[k]=v
    end
    local kind=r.kind
    local allowed
    if kind=='zone' then
        allowed={mask=true}
        r.key=number(r.mask,0,15)
    elseif kind=='load' then
        allowed={tier=true}
        r.key=number(r.tier,0,3)
    elseif kind=='stage' then
        allowed={stage=true}
        if stage_names[r.stage] then r.key=r.stage end
    elseif kind=='stain' then
        allowed={fluid=true,tier=true}
        if priority[r.fluid] and number(r.tier,1,3) then r.key=r.fluid..r.tier end
    elseif kind=='item' then
        allowed={group=true,material=true,quality=true,tier=true}
        if mats[r.material] and number(r.quality,0,6) and number(r.tier,1,3)
            and (not r.group or groups[r.group]) then
            r.key=(r.group or '')..'/'..r.material..r.quality..r.tier
        end
    else return end
    if not r.key then return end
    for k in pairs(r) do
        if k~='kind' and k~='alpha' and k~='key' and not allowed[k] then return end
    end
    r.alpha=number(r.alpha or '255',1,255)
    if r.alpha then return r end
end

local function rules(spec)
    local result,keys,lines={},{},spec.lines or {}
    for k in pairs(spec.rules) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or 0,lines[b] or 0
        if x==y then return a<b end
        return x<y
    end)
    for _,k in ipairs(keys) do
        local r=parse(k)
        if not r or spec.format~=10 then return nil,'unknown_rule',k end
        local list=result[r.kind] or {}
        if list[r.key] then return nil,'duplicate_condition',k end
        list[r.key]={index=spec.rules[k],opacity=((spec.opacity or 255)*r.alpha+127)//255}
        result[r.kind]=list
    end
    return result
end

local function residue(token)
    if not token then return end
    if token:match(':BLOOD$') or token:match(':ICHOR$') then return 'blood' end
    if token=='MUD' then return 'mud' end
    if token=='VOMIT' then return 'vomit' end
    -- Do not draw water, snow or an unidentified material as grime.
    if token=='GRIME' or token=='FILTH_B' or token=='FILTH_Y'
        or token:match(':PUS$') or token:match(':SLIME$') then return 'other' end
end

local function deposits(items,r,v,cells,blocks)
    local grass,stains={},{}
    local types=df.block_square_event_type
    local total,planes=0,0
    for _,b in ipairs(blocks) do
        local events=b.block.block_events
        if events then
            total=total+#events
            if total>16384 then return end
            local x0,y0=b.bx*16,b.by*16
            for _,e in ipairs(events) do
                local kind=e:getType()
                local cover=r.stage and kind==types.grass
                local fluid=r.stain and kind==types.material_spatter
                    and residue(items.material_token(e.mat_type,e.mat_index))
                if cover or fluid then
                    planes=planes+1
                    if planes>2048 then return end
                    local amounts=e.amount
                    for x=math.max(x0,v.x1),math.min(x0+15,v.x2) do
                        local col=amounts[x-x0]
                        for y=math.max(y0,v.y1),math.min(y0+15,v.y2) do
                            local k=x*65536+y
                            local c=cells[k]
                            if cover and c=='g' then
                                local n=col[y-y0]
                                if n>(grass[k] or 0) then grass[k]=n end
                            elseif fluid and land[c] then
                                local n=col[y-y0]
                                local prev=stains[k]
                                if n>0 and (not prev or n>prev.n or
                                    n==prev.n and priority[fluid]>priority[prev.fluid]) then
                                    stains[k]={n=n,fluid=fluid}
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return grass,stains
end

local metals={['INORGANIC:IRON']='iron',['INORGANIC:COPPER']='copper',['INORGANIC:GOLD']='gold'}
local function material(items,i,name)
    if name=='CLOTH' or name=='THREAD' then return 'cloth' end
    if name=='WOOD' then return 'wood' end
    local t,m=items.material_type(i),items.material_index(i)
    local token=items.material_token(t,m) or ''
    if metals[token] then return metals[token] end
    if token:match('^GLASS_') then return 'glass' end
    if token:match(':WOOD$') then return 'wood' end
    if t==0 then
        local info=items.decode(t,m)
        if info and info.material.flags.IS_STONE then return 'stone' end
    end
    return 'other'
end

local function level(n)
    return n>=5 and 3 or n>=2 and 2 or n>=1 and 1 or 0
end
local function mask(zones,k,id)
    return (k%65536>0 and zones[k-1]==id and 1 or 0)
        +(zones[k+65536]==id and 2 or 0)
        +(k%65536<65535 and zones[k+1]==id and 4 or 0)
        +(zones[k-65536]==id and 8 or 0)
end

function compile(spec)
    local r,reason,key=rules(spec)
    if not r then return nil,reason,key end
    local host,buildings=reqscript(root..'hosts'),reqscript(root..'host-buildings')
    local items=reqscript(root..'host-items')
    local wild=reqscript(root..'ascii-v1/wild')
    local function collect(out,k,i,name,group,n)
        local q=r.item and items.quality(i) or 0
        if type(q)~='number' or not math.tointeger(q) or q<0 or q>6 then q=0 end
        local mat=r.item and material(items,i,name) or 'other'
        local p=out[k]
        if not p then
            out[k]={n=n,name=name,group=group,mat=mat,q=q}
        else
            if p.mat~=mat or p.name~=name then p.mat='mixed' end
            if p.group~=group then p.group='mixed' end
            p.n,p.q=p.n+n,math.min(p.q,q)
        end
    end
    local last={}
    local function project(v)
        local zones={}
        local cells,fire,fade,blocks=wild.survey(host,buildings,v,zones)
        if not cells then return {} end
        for k in pairs(fire) do cells[k]=nil;zones[k]=nil end
        local grass,stains
        if r.stage or r.stain then
            local ok,a,b=pcall(deposits,items,r,v,cells,blocks)
            if ok then grass,stains=a,b end
        end
        local piles
        if r.item or r.load then
            local ok,groups=pcall(wild.ground_items,items,v,cells,blocks,collect)
            if ok then piles=groups end
        end
        local rows={}
        local function paint(pass,k,rule)
            if not rule or rule.opacity==0 then return end
            local id=(pass<<48)|(v.z<<32)|k
            rows[id]={id='h'..id,x=k//65536,y=k%65536,z=v.z,atlas='art',
                layer=spec.layer or 0,index=rule.index,selector=rule.index,habitat_pass=pass,
                opacity=math.min(fade[k] or 255,rule.opacity)}
        end
        if r.stage then
            for k,c in pairs(cells) do
                local stage=stages[c]
                if c=='g' and grass then stage=(grass[k] or 0)>=50 and 'lush' or 'sparse' end
                if stage then paint(0,k,r.stage[stage]) end
            end
        end
        if r.zone or r.load then
            for k,id in pairs(zones) do
                if r.zone then paint(1,k,r.zone[mask(zones,k,id)]) end
                if r.load and piles then paint(4,k,r.load[level(piles[k] and piles[k].n or 0)]) end
            end
        end
        if stains then
            for k,p in pairs(stains) do
                paint(2,k,r.stain[p.fluid..(p.n>=50 and 3 or p.n>=10 and 2 or 1)])
            end
        end
        if r.item and piles then
            for k,p in pairs(piles) do
                local suffix='/'..p.mat..p.q..level(p.n)
                paint(3,k,r.item[p.group..suffix] or r.item[suffix])
            end
        end
        return rows
    end
    return function(v)
        local ok,rows=pcall(project,v)
        if not ok then rows={} end
        local edits,removed={},{}
        for id,row in pairs(rows) do
            local old=last[id]
            if not old or row.index~=old.index or row.opacity~=old.opacity then edits[#edits+1]=row end
        end
        for id,row in pairs(last) do if not rows[id] then removed[#removed+1]=row.id end end
        last=rows
        if #edits>0 or #removed>0 then return edits,removed end
    end
end
