--@ module=true
-- AWX2 data only. The manifest contains no local IDs, tile coordinates or permissions.
local digest=reqscript('internal/anvilweave/sha256').digest
local host=reqscript('internal/anvilweave/host-delivery')
local timer=reqscript('internal/anvilweave/host-time')
SCAN_MS=500
local MAX_LINES,MAX_OBJECTS,MAX_BODY,PAGE=5,8,512,64
-- Explicit order avoids depending on the host's locale when signing a manifest.
-- Append-only historical dictionary. Never derive it from the current world's RAWs.
CATALOG_GENERATION=2
local profiles={
    {type='BAR',material='INORGANIC:BRASS',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:BRONZE',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:COPPER',dimension=150,generation=1},
    {type='BAR',material='INORGANIC:GOLD',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:IRON',dimension=150,generation=1},
    {type='BAR',material='INORGANIC:LEAD',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:NICKEL',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:PLATINUM',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:SILVER',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:STEEL',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:TIN',dimension=150,generation=2},
    {type='BAR',material='INORGANIC:ZINC',dimension=150,generation=2},
    {type='BOULDER',material='INORGANIC:BASALT',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:GALENA',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:GRANITE',dimension=1,generation=1},
    {type='BOULDER',material='INORGANIC:HEMATITE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:LIMESTONE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:LIMONITE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:MAGNETITE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:MALACHITE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:MARBLE',dimension=1,generation=2},
    {type='BOULDER',material='INORGANIC:SLATE',dimension=1,generation=2},
    {type='ROUGH',material='INORGANIC:EMERALD',dimension=1,generation=2},
    {type='ROUGH',material='INORGANIC:RUBY',dimension=1,generation=1},
    {type='ROUGH',material='INORGANIC:SAPPHIRE',dimension=1,generation=2},
    {type='WOOD',material='PLANT:BIRCH:WOOD',dimension=1,generation=2},
    {type='WOOD',material='PLANT:MAPLE:WOOD',dimension=1,generation=2},
    {type='WOOD',material='PLANT:OAK:WOOD',dimension=1,generation=1},
    {type='WOOD',material='PLANT:PINE:WOOD',dimension=1,generation=2},
    {type='WOOD',material='PLANT:WILLOW:WOOD',dimension=1,generation=2},
}
local messages={
    scan_timeout='Inventory scan exceeded its budget. Filter by material and retry.',
    invalid_manifest='Expected a canonical AWX2 manifest with supported specifications.',
    invalid_quantity='Use 1 to 5 lines and 1 to 8 individual objects in total.',
    unsupported_item='This item type is not supported for cargo.',
    material_unavailable='This material and type cannot be verified here.',
    unsupported_host='Cargo has not been verified on this host.',
    invalid_destination='Choose one distinct safe local ground tile per object.',
    invalid_request='Check the filter, cursor or local item selection.',
    duplicate_item='Select each physical object only once.',
    reserved='This item is already reserved.',
    unverified='The local inventory could not be verified.',
    host_error='The local host check failed.',
}
local errtag={}
local function reject(code,line,index,missing,rows)
    error({tag=errtag,code=code or 'unverified',line=line,index=index,missing=missing,lines=rows},0)
end
local function protect(stage,fn)
    return function(...)
        local ok,result=pcall(fn,...)
        if ok then return result end
        if type(result)~='table' or rawget(result,'tag')~=errtag then result={code='host_error'} end
        local code=result.code
        return nil,code,messages[code] or ('Cargo check failed ('..code..').'),
            {stage=stage,line=result.line,index=result.index,missing=result.missing,
                lines=result.lines,next='Correct the request and repeat preflight.'}
    end
end
local function plain(t) return type(t)=='table' and getmetatable(t)==nil end
local function shape(t,fields)
    if not plain(t) then return false end
    for k in pairs(t) do if not fields[k] then return false end end
    return true
end
local function id(n) return math.type(n)=='integer' and n>=0 and n<=2147483647 end
-- Avoid # on sparse tables, including an enormous index with no preceding elements.
local function length(t,limit,code)
    if not plain(t) then reject(code) end
    local count,last=0,0
    for k in pairs(t) do
        count=count+1
        if not id(k) or k==0 or k>limit or count>limit then reject(code) end
        if k>last then last=k end
    end
    if count~=last then reject(code) end
    return count
end
local function profile(kind,material,line)
    local known=false
    for _,p in ipairs(profiles) do
        if p.type==kind then
            known=true
            if p.material==material then return p end
        end
    end
    reject(known and 'material_unavailable' or 'unsupported_item',line)
end
local function manifest(totals,count)
    local fields,lines,generation={'2'},{},1
    for _,p in ipairs(profiles) do
        local n=totals[p]
        if n then
            generation=math.max(generation,p.generation)
            lines[#lines+1]={type=p.type,material=p.material,objects=n,unitsPerObject=1,
                dimensionPerObject=p.dimension,quality=0,wear=0}
            fields[#fields+1]=table.concat({p.type,p.material,n,1,p.dimension,0,0},'/')
        end
    end
    local body=table.concat(fields,';')
    if #body>MAX_BODY then reject('invalid_manifest') end
    return {format=2,catalogGeneration=generation,body=body,digest=digest(body),lines=lines,objects=count}
end
local keys={type=true,material=true,objects=true,unitsPerObject=true,dimensionPerObject=true,
    quality=true,wear=true}
local function optional(n,value) return n==nil or math.type(n)=='integer' and n==value end
local function normalize(lines)
    local n=length(lines,MAX_LINES,'invalid_quantity')
    if n==0 then reject('invalid_quantity') end
    local totals,count={},0
    for i,line in ipairs(lines) do
        if not shape(line,keys) then reject('invalid_manifest',i) end
        local p=profile(line.type,line.material,i)
        local qty=line.objects
        if math.type(qty)~='integer' or qty<1 or qty>MAX_OBJECTS-count then
            reject('invalid_quantity',i)
        end
        if not (optional(line.unitsPerObject,1) and optional(line.dimensionPerObject,p.dimension)
            and optional(line.quality,0) and optional(line.wear,0)) then reject('invalid_manifest',i) end
        totals[p]=(totals[p] or 0)+qty
        count=count+qty
    end
    return manifest(totals,count)
end
local function parse_body(body)
    if type(body)~='string' or #body>MAX_BODY or body:sub(1,2)~='2;' then reject('invalid_manifest') end
    local totals,count,i,last={},0,0,0
    for s in (body:sub(3)..';'):gmatch('([^;]*);') do
        i=i+1
        if i>MAX_LINES then reject('invalid_quantity',i) end
        local kind,mat,n,units,dim,q,w=s:match('^([A-Z]+)/([A-Z0-9_:]+)/(%d+)/(%d+)/(%d+)/(%d+)/(%d+)$')
        if not kind then reject('invalid_manifest',i) end
        local p=profile(kind,mat,i)
        if #n~=1 or n=='0' or tonumber(n)>MAX_OBJECTS-count then reject('invalid_quantity',i) end
        if units~='1' or dim~=tostring(p.dimension) or q~='0' or w~='0' then reject('invalid_manifest',i) end
        -- Reject duplicates and unsorted wire input instead of silently normalizing it.
        repeat last=last+1 until last>#profiles or profiles[last]==p
        if last>#profiles then reject('invalid_manifest',i) end
        totals[p]=tonumber(n)
        count=count+totals[p]
    end
    local result=manifest(totals,count)
    if result.body~=body then reject('invalid_manifest') end
    return result
end
parse=protect('parse',parse_body)

catalog=protect('catalog',function()
    local rows={}
    for i,p in ipairs(profiles) do
        local ok,why=host.material(p.material)
        rows[i]={catalogGeneration=p.generation,history=true,type=p.type,material=p.material,dimensionPerObject=p.dimension,
            unitsPerObject=1,quality=0,wear=0,recognize=ok==true,send=ok==true,receive=ok==true}
        if ok~=true then rows[i].reason=why or 'material_unavailable' end
    end
    return rows
end)

local function summary(line)
    return {type=line.type,material=line.material,objects=line.objects,total=0,available=0}
end
-- Cooperative, on-demand budget. Native calls cannot be preempted.
local function budget()
    local ok,start=pcall(timer.milliseconds)
    if not ok or type(start)~='number' then return function() end end
    return function(i)
        if (timer.milliseconds()-start)%4294967296>=SCAN_MS then reject('scan_timeout',i) end
    end
end
local function ids_for(token,seen,i,check_time)
    local ok,why=host.material(token)
    if ok~=true then return nil,why or 'material_unavailable' end
    local ids,code=host.bars(token,function() check_time(i) end,seen.index)
    check_time(i)
    if not ids then reject(code,i) end
    local sorted=true
    for k,v in ipairs(ids) do
        if not id(v) or seen[v] then reject('unverified',i,k) end
        seen[v]=true
        if k>1 and v<ids[k-1] then sorted=false end
    end
    if not sorted then
        ids=table.move(ids,1,#ids,1,{})
        table.sort(ids)
    end
    return ids
end
local function batch(token,ids,first)
    local block=table.move(ids,first,math.min(first+PAGE-1,#ids),1,{})
    if host.inspect_many then
        local rows,why=host.inspect_many(token,block,true)
        if not rows or #rows~=#block then reject(why or 'unverified') end
        return rows
    end
    local rows={}
    for j,v in ipairs(block) do
        local item,why=host.inspect(v,true,token)
        if item and item.id~=v then reject('unverified') end
        rows[j]={id=v,eligible=not not item,reason=why}
    end
    return rows
end
-- Totals cover the whole filter. Keep only one page plus a lookahead per
-- material, or the requested number of candidate IDs for a local plan.
local function scan(line,held,seen,i,check_time,page,cursor,selection)
    local row=summary(line)
    local ids,why=ids_for(line.material,seen,i,check_time)
    if not ids then row.reason=why;return row end
    row.total=#ids
    local retained=0
    for first=1,#ids,PAGE do
        local block=batch(line.material,ids,first)
        check_time(i)
        for j=1,#block do
            local v,found=ids[first+j-1],block[j]
            if not found or found.id~=v or type(found.eligible)~='boolean' then reject('unverified',i) end
            local reason
            if held and held[v] then reason='reserved'
            elseif not found.eligible then reason=found.reason or 'unverified' end
            if not reason then
                row.available=row.available+1
                if selection and row.available<=line.objects then selection[#selection+1]=v end
            end
            if page and v>cursor and retained<=PAGE then
                retained=retained+1
                page[#page+1]={id=v,type=line.type,material=line.material,eligible=not reason,reason=reason}
            end
        end
    end
    return row
end
stock=protect('stock',function(filter,cursor,held)
    if filter==nil then filter={} end
    if not shape(filter,{type=true,material=true}) or cursor~=nil and not id(cursor) then
        reject('invalid_request')
    end
    local check_time=budget()
    local out,seen={items={},lines={},total=0,available=0},{index=not filter.material and {} or nil}
    for i,p in ipairs(profiles) do
        if (filter.type==nil or filter.type==p.type) and (filter.material==nil or filter.material==p.material) then
            local row=scan(p,held,seen,i,check_time,out.items,cursor or -1)
            table.insert(out.lines,row)
            out.total=out.total+row.total
            out.available=out.available+row.available
        end
    end
    check_time(#out.lines)
    if #out.lines==0 then reject('invalid_request') end
    table.sort(out.items,function(a,b) return a.id<b.id end)
    if #out.items>PAGE then
        for i=#out.items,PAGE+1,-1 do out.items[i]=nil end
        out.next_cursor=out.items[PAGE].id
    end
    return out
end)
plan=protect('plan',function(lines,held)
    local m=normalize(lines)
    local check_time=budget()
    local out,seen={manifest=m,ok=true,lines={},selection={}},{index=#m.lines>1 and {} or nil}
    for i,line in ipairs(m.lines) do
        local row=scan(line,held,seen,i,check_time,nil,nil,out.selection)
        row.missing=math.max(0,line.objects-row.available)
        if row.missing>0 then row.reason=row.reason or 'shortage';out.ok=false end
        out.lines[i]=row
    end
    return out
end)

local function valid_tile(t)
    return shape(t,{x=true,y=true,z=true}) and id(t.x) and id(t.y) and id(t.z)
        and t.x<=32767 and t.y<=32767 and t.z<=32767
end
local function copy_tile(t) return {x=t.x,y=t.y,z=t.z} end
local function destination_key(t)
    return t.x..'/'..t.y..'/'..t.z
end

check=protect('check',function(body,positions)
    local m=parse_body(body)
    local n=length(positions,MAX_OBJECTS,'invalid_destination')
    if n>m.objects then reject('invalid_destination',nil,m.objects+1) end
    local out={ok=true,manifest=m,lines={},positions={}}
    local used,first,index={},nil,0
    for i,line in ipairs(m.lines) do
        local valid,why=host.material(line.material)
        local row={type=line.type,material=line.material,objects=line.objects,ok=true,missing=0}
        out.lines[i]=row
        for _=1,line.objects do
            index=index+1
            local t=positions[index]
            local code
            if valid~=true then code=why or 'material_unavailable'
            elseif not valid_tile(t) or used[destination_key(t)] then code='invalid_destination'
            else
                local dest=copy_tile(t)
                local safe,reason=host.destination(dest)
                if safe~=true then code=reason or 'invalid_destination'
                else
                    used[destination_key(t)]=true
                    out.positions[index]=dest
                end
            end
            if code then
                row.ok=false
                row.reason=row.reason or code
                row.missing=row.missing+1
                first=first or {line=i,index=index,reason=code}
            end
        end
    end
    if first then reject(first.reason,first.line,first.index,out.lines[first.line].missing,out.lines) end
    return out
end)

-- A manual selection is a flat ID array in manifest order. Keep the material
-- boundaries fixed and sort only inside each row. Do all checks before binding.
select_items=protect('select',function(body,selection,held)
    local m=parse_body(body)
    local n=length(selection,MAX_OBJECTS,'invalid_request')
    if n>m.objects then reject('invalid_request',nil,m.objects+1) end
    local result,seen,index={manifest=m,items={}},{},0
    for i,line in ipairs(m.lines) do
        local group={}
        for j=1,line.objects do
            index=index+1
            local v=selection[index]
            if not id(v) then reject('invalid_request',i,index,index>n and m.objects-n or nil) end
            if seen[v] then reject('duplicate_item',i,index) end
            if held and held[v] then reject('reserved',i,index) end
            seen[v],group[j]=true,v
        end
        table.sort(group)
        for _,v in ipairs(group) do
            result.items[#result.items+1]={id=v,line=i,material=line.material}
        end
    end
    for k,r in ipairs(result.items) do
        local item,why=host.inspect(r.id,true,r.material)
        if not item then reject(why,r.line,k) end
        if item.id~=r.id or not valid_tile(item.pos) or type(item.fingerprint)~='string' or
            #item.fingerprint==0 then reject('unverified',r.line,k) end
        r.pos,r.fingerprint=copy_tile(item.pos),item.fingerprint
    end
    return result
end)
