--@ module=true
-- AWX2 private item evidence. Only the digest and canonical body cross machines.
local hash=reqscript('internal/anvilweave/sha256').digest
local site=reqscript('internal/anvilweave/host-site')
local wire=reqscript('internal/anvilweave/wire')
local cargo=reqscript('internal/anvilweave/cargo')
local hold_key='anvilweave.cargo/v1/holds'

function encode(r,unmarked)
    local rows={}
    for i,t in ipairs(r.items) do
        local p=t.pos
        rows[i]=table.concat({t.id,p.x,p.y,p.z,t.mark},',')
    end
    local generation=unmarked and 1 or assert(cargo.parse(r.body)).catalogGeneration
    local prefix=generation>1 and ('C'..generation..':') or ''
    return table.concat({prefix..r.body,r.done,r.pending,r.failed,table.concat(rows,';')},'|')
end

function decode(r,extra)
    local marker=extra:match('^C([1-9]%d*):')
    if marker then
        if tonumber(marker)>cargo.CATALOG_GENERATION then return nil,'ledger_catalog_newer' end
        extra=extra:sub(#marker+3)
    end
    local body,n,u,f,list=extra:match('^([^|]+)|([0-8])|([01])|([0-8])|([^|]*)$')
    local m=cargo.parse(body)
    if not m or m.digest~=r.manifest or marker and tonumber(marker)~=m.catalogGeneration then return end
    r.cargo,r.body,r.done,r.pending,r.failed,r.items=true,body,tonumber(n),tonumber(u),tonumber(f),{}
    if list~='' then
        local seen={}
        for v in (list..';'):gmatch('([^;]*);') do
            local id,x,y,z,h=v:match('^(%d+),(%d+),(%d+),(%d+),([0-9a-f]+)$')
            if not wire.hex(h) then return end
            id,x,y,z=tonumber(id),tonumber(x),tonumber(y),tonumber(z)
            if id>2147483647 or x>32767 or y>32767 or z>32767 then return end
            if r.role=='source' or #r.items<r.done then
                if seen[id] then return end
                seen[id]=true
            end
            table.insert(r.items,{id=id,pos={x=x,y=y,z=z},mark=h})
        end
    end
    local count=#r.items
    if count~=m.objects and not (count==0 and (r.state=='granted' or r.state=='frozen')) then return end
    if r.done+r.pending>count or r.failed>m.objects then return end
    if r.state=='debited' or r.state=='credited' or r.state=='released' or
            r.state=='complete' or r.state=='confirmed' then
        if r.done~=m.objects or r.pending~=0 then return end
    end
    -- Only the generation-2 preview omitted its marker. Return the exact
    -- receipt payload to the local replay loop, never to the wire parser.
    if not marker and m.catalogGeneration==2 then return true,nil,extra end
    return true
end

-- One site record swaps the whole set. It also protects local/AWX1 callers
-- when the player later starts the game without the optional adapter.
local function snapshot(here)
    local data=site.read(hold_key)
    if data==nil then return {},{} end
    assert(type(data)=='table' and data.version==1 and data.fortress==here and type(data.orders)=='table')
    local orders,held={},{}
    for delivery,s in pairs(data.orders) do
        assert(wire.hex(delivery) and type(s)=='string' and #s>0 and #s<=88)
        local count=0
        for token in (s..','):gmatch('([^,]*),') do
            local id=tonumber(token)
            count=count+1
            assert(math.type(id)=='integer' and id>=0 and id<=2147483647 and tostring(id)==token
                and not held[id] and count<=8)
            held[id]=delivery
        end
        orders[delivery]=s
    end
    return orders,held
end
function holds(here)
    local ok,_,held=pcall(snapshot,here)
    if ok then return held end
    return nil,'corrupt_record'
end
local function ids(r)
    local out={}
    for i,t in ipairs(r.items) do out[i]=t.id end
    return table.concat(out,',')
end
function owns(r)
    local ok,orders=pcall(snapshot,r.source)
    return ok and orders[r.delivery]==ids(r)
end
function reserve(r,release)
    local ok,orders,held=pcall(snapshot,r.source)
    if not ok then return nil,'corrupt_record' end
    local value
    if not release then
        value=ids(r)
        for _,item in ipairs(r.items) do
            if held[item.id] and held[item.id]~=r.delivery then return nil,'reserved' end
        end
    end
    if orders[r.delivery]==value then return true end
    orders[r.delivery]=value
    local wrote,result=pcall(site.write,hold_key,{version=1,fortress=r.source,orders=orders})
    local valid,check=pcall(snapshot,r.source)
    if not wrote or result==false or not valid or check[r.delivery]~=value then return nil,'write_failed' end
    return true
end
local function key(r) return 'anvilweave.cargo/v1/'..wire.mapping(r) end
function stamped(r)
    local ok,row=pcall(site.read,key(r))
    if ok and row==nil then return false end
    -- A grant without a local log has no item evidence. An existing site
    -- record must block re-import even when the installation was rolled back.
    if ok and type(row)=='table' and row.version==1 and r.items then
        local preview=r.previewProof
        local expected=hash(wire.mapping(r)..'/'..encode(r,preview~=nil))
        if row.proof==expected and (preview==nil or preview==expected) then return true end
    end
    return nil,'corrupt_record'
end
function stamp(r)
    -- Historical receipts are read-only, including when the site rolled back.
    if r.previewProof~=nil then return nil,'operation_conflict' end
    local ok,value=pcall(site.write,key(r),{version=1,proof=hash(wire.mapping(r)..'/'..encode(r))})
    if not ok or value==false or not stamped(r) then return nil,'write_failed' end
    return true
end
