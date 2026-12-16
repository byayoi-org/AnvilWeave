-- AWX2 preflight, pagination, local selection and strict wire decoding, Lua 5.3.
-- The mock offers no inventory mutation or persistence functions.
local copper,iron='INORGANIC:COPPER','INORGANIC:IRON'
local stone,ruby,oak='INORGANIC:GRANITE','INORGANIC:RUBY','PLANT:OAK:WOOD'
local root='mod/anvilweave/scripts_modinstalled/'
local cache,host={},{}
cache['internal/anvilweave/host-delivery']=host
function reqscript(name)
    if not cache[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(root..name..'.lua','t',env))()
        cache[name]=env
    end
    return cache[name]
end
local cargo=reqscript('internal/anvilweave/cargo')
local base='2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
local digest='6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da'
local inventory,missing,checked,bad_tile={},nil,0,nil
local function add(id,token,why)
    inventory[id]={id=id,material=token,pos={x=id%40,y=5,z=1},fingerprint=token..'/'..id,reason=why}
end
function host.material(token)
    if token==missing then return nil,'material_unavailable' end
    if missing=='host' then return nil,'unsupported_host' end
    return true
end
function host.bars(token)
    local ids={}
    for k,r in pairs(inventory) do
        if r.material==token then ids[#ids+1]=k end
    end
    table.sort(ids,function(a,b) return a>b end)
    return ids
end
function host.inspect(id,export,token)
    assert(export==true)
    checked=checked+1
    local r=inventory[id]
    if not r then return nil,'missing' end
    if r.material~=token then return nil,'unsupported_item' end
    if token==missing then return nil,'material_unavailable' end
    if r.reason then return nil,r.reason end
    return r
end
function host.destination(t)
    if t.x==bad_tile then return nil,'invalid_destination' end
    return true
end
local function refused(expected,value,code,why,detail)
    assert(value==nil and expected==code and type(why)=='string' and #why>0 and
        type(detail)=='table' and detail.next and detail.stage,
        ('expected %s, got %s / %s'):format(expected,tostring(code),tostring(why)))
    return detail
end
local function bar(mat,n) return {type='BAR',material=mat,objects=n} end
local function lines() return {bar(iron,1),bar(copper,2),bar(iron,2)} end
local function positions()
    local t={}
    for i=1,5 do t[i]={x=i,y=2,z=7} end
    return t
end
local function single(n) return cargo.plan({bar(iron,n)}) end

-- No host lookups while parsing a canonical body. Zero inventory can still
-- express demand. Duplicate requests merge but duplicate wire lines do not.
local m=assert(cargo.parse(base))
assert(m.format==2 and m.objects==5 and m.body==base and m.digest==digest)
assert(m.lines[1].material==copper and m.lines[1].objects==2 and m.lines[2].objects==3)
assert(m.lines[2].unitsPerObject==1 and m.lines[2].dimensionPerObject==150 and
    m.lines[2].quality==0 and m.lines[2].wear==0)
local p=assert(cargo.plan(lines()))
assert(not p.ok and #p.selection==0 and p.lines[1].missing==2 and p.lines[2].missing==3)
assert(p.manifest.digest==digest and cargo.plan(m.lines).manifest.digest==digest)
local all=assert(cargo.plan({
    {type='WOOD',material=oak,objects=1},bar(iron,1),{type='ROUGH',material=ruby,objects=1},
    {type='BOULDER',material=stone,objects=3},bar(copper,2)})).manifest
assert(all.objects==8 and #all.lines==5 and all.lines[3].dimensionPerObject==1)
assert(all.body=='2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/1/1/150/0/0;'..
    'BOULDER/INORGANIC:GRANITE/3/1/1/0/0;ROUGH/INORGANIC:RUBY/1/1/1/0/0;WOOD/PLANT:OAK:WOOD/1/1/1/0/0')
assert(cargo.parse(all.body).digest==all.digest)
assert(single(8).manifest.objects==8 and single(1).manifest.objects==1)
for _,bad in ipairs{0,-1,1.5,1.0,math.maxinteger,math.huge,0/0,'3',9,false,{}} do
    refused('invalid_quantity',single(bad))
end
refused('invalid_quantity',cargo.plan({}))
refused('invalid_quantity',cargo.plan({bar(iron,8),bar(copper,1)}))
refused('invalid_quantity',cargo.plan({bar(iron,1),bar(iron,1),bar(iron,1),bar(iron,1),bar(iron,1),bar(iron,1)}))
refused('invalid_quantity',cargo.plan({[1]=bar(iron,1),[3]=bar(iron,2)}))
refused('invalid_quantity',cargo.plan({[math.maxinteger]=bar(iron,1)}))
local malicious=setmetatable({}, {__metatable=false,__len=function() error('must not run') end})
refused('invalid_quantity',cargo.plan(malicious))
refused('invalid_manifest',cargo.plan({malicious}))
refused('unsupported_item',cargo.plan({{type='BLOCKS',material=stone,objects=1}}))
refused('material_unavailable',cargo.plan({bar(stone,1)}))
for k,v in pairs{item_id=82,quality=1,wear=1,dimensionPerObject=1,unitsPerObject=2,price=false} do
    local bad=bar(iron,1)
    bad[k]=v
    assert(refused('invalid_manifest',cargo.plan({bar(copper,1),bad})).line==2)
end
local function encoded(mat,n) return 'BAR/'..mat..'/'..n..'/1/150/0/0' end
for _,invalid in ipairs{false,{},'',m.lines,'2;','3;',' '..base,base..'\n',base..';',base..'\0',
    '2;'..encoded(iron,3)..';'..encoded(copper,2),'2;'..encoded(iron,1)..';'..encoded(iron,2),
    '2;'..encoded(iron,'1.5'),base..'/1',base:gsub('/150/','/0150/'),base:gsub('/0/0','/1/0'),
    '2;'..string.rep('!',511),'{"objects":1,"objects":3}'} do
    refused('invalid_manifest',cargo.parse(invalid))
end
for _,n in ipairs{'0','9','03','999999999999999999999999999'} do
    refused('invalid_quantity',cargo.parse('2;'..encoded(iron,n)))
end
assert(refused('invalid_quantity',cargo.parse('2;'..encoded(copper,6)..';'..encoded(iron,3))).line==2)
assert(checked==0)
print('PASS AWX2 canonical manifest, empty demand, 5 profiles, 8-object boundary, invalid syntax and overflow')

add(91,copper);add(1,copper);add(8,iron);add(9,iron);add(4,iron)
add(18,copper,'busy');add(6,iron,'embargo');add(2,iron,'owned')
local held={[91]=true}
local plan=assert(cargo.plan(lines(),held))
assert(not plan.ok and plan.lines[1].missing==1 and plan.lines[2].missing==0)
assert(plan.lines[1].available==1 and plan.lines[1].total==3 and #plan.selection==4 and held[91])
local full=assert(cargo.plan(lines(),{}))
assert(full.ok and table.concat(full.selection,',')=='1,91,4,8,9')
local sel={91,1,9,8,4}
local bound=assert(cargo.select_items(base,sel))
assert(sel[1]==91 and sel[3]==9 and bound.items[1].id==1 and bound.items[5].id==9)
assert(bound.items[2].line==1 and bound.items[3].line==2 and bound.items[2].material==copper)
bound.items[1].pos.x=400
assert(inventory[1].pos.x==1)
local d=refused('reserved',cargo.select_items(base,sel,held))
assert(d.line==1 and d.index==1 and held[91] and not held[1])
refused('duplicate_item',cargo.select_items(base,{1,91,4,9,1}))
refused('invalid_request',cargo.select_items(base,{1,91,4,9}))
refused('invalid_request',cargo.select_items(base,{1,91,4,9,8,5}))
refused('invalid_request',cargo.select_items(base,{1,91,4,-1,8}))
refused('busy',cargo.select_items(base,{1,18,4,8,9}))
refused('unsupported_item',cargo.select_items(base,{4,91,1,8,9}))
local r=cargo.stock({type='BAR'},nil,held)
assert(r.available==4 and r.total==8 and #r.lines==12 and #r.items==8 and not r.next_cursor)
assert(r.items[2].reason=='owned' and r.items[4].reason=='embargo' and r.items[8].reason=='reserved')
assert(cargo.stock({material=iron}).available==3)
for _,f in ipairs{false,3,malicious,{pos={}}, {material='unknown'}, {type='BAR',material=ruby}} do
    refused('invalid_request',cargo.stock(f))
end
for _,cursor in ipairs{-1,false,0.5,'2',2147483648} do refused('invalid_request',cargo.stock(nil,cursor)) end
print('PASS AWX2 deterministic selection, shortage, reservations, duplicate IDs, swapped material and export guards')

local tiles=positions()
local receipt=assert(cargo.check(base,tiles))
assert(receipt.ok and #receipt.lines==2 and receipt.lines[2].ok and #receipt.positions==5)
receipt.positions[1].x=74
assert(tiles[1].x==1)
tiles[5]=nil
d=refused('invalid_destination',cargo.check(base,tiles))
assert(d.line==2 and d.index==5 and d.missing==1 and d.lines[1].ok and not d.lines[2].ok)
tiles[5]=tiles[1]
refused('invalid_destination',cargo.check(base,tiles))
tiles[5]={x=5,y=2,z=7,player='denied'}
refused('invalid_destination',cargo.check(base,tiles))
bad_tile=4
assert(refused('invalid_destination',cargo.check(base,positions())).index==4)
bad_tile=nil
missing=iron
d=refused('material_unavailable',cargo.check(base,positions()))
assert(d.line==2 and d.index==3 and d.missing==3 and d.lines[1].ok)
local caps={}
local catalog=assert(cargo.catalog())
assert(#catalog==30)
for _,row in ipairs(catalog) do
    if row.material==copper then caps[1]=row elseif row.material==iron then caps[2]=row end
    assert(row.history and row.catalogGeneration and cargo.parse('2;'..row.type..'/'..row.material..'/1/1/'..row.dimensionPerObject..'/0/0'))
end
assert(caps[1].recognize and caps[1].send and caps[1].receive and caps[2].reason=='material_unavailable')
assert(not caps[2].recognize and not caps[2].send and not caps[2].receive)
caps[1].material='forged'
local fresh={}
for _,row in ipairs(cargo.catalog()) do fresh[row.material]=row end
assert(fresh[copper] and not fresh.forged)
assert(cargo.plan(lines()).lines[2].reason=='material_unavailable')
assert(cargo.stock({material=iron}).lines[1].reason=='material_unavailable')
missing='host'
refused('unsupported_host',cargo.check(base,positions()))
missing=nil
local inspect=host.inspect
host.inspect=function() error('private path') end
local status,code,why,detail=cargo.stock()
refused('host_error',status,code,why,detail)
assert(not why:find('private'))
host.inspect=inspect
print('PASS AWX2 destination capacity and recheck, detached data, unknown host and RAW mismatch')

-- Aggregate all matches, keep the returned page bounded and globally ordered
-- even when alternating materials share the same ID range.
inventory={}
for i=0,128 do add(i,i%2==0 and iron or copper) end
local chunks=0
function host.inspect_many(token,ids,export)
    assert(#ids<=64 and export)
    chunks=chunks+1
    local rows={}
    for i,id in ipairs(ids) do
        local obj=host.inspect(id,export,token)
        rows[i]={id=id,eligible=obj~=nil}
    end
    return rows
end
local page1=assert(cargo.stock())
assert(#page1.items==64 and page1.next_cursor==63 and page1.items[1].id==0)
assert(page1.available==129 and chunks==3)
local page2=assert(cargo.stock(nil,page1.next_cursor))
assert(#page2.items==64 and page2.next_cursor==127 and page2.items[1].id==64)
local page3=assert(cargo.stock(nil,page2.next_cursor))
assert(#page3.items==1 and page3.items[1].id==128 and page3.next_cursor==nil)
assert(#cargo.stock(nil,128).items==0)
assert(cargo.stock({material=copper}).next_cursor==nil)
assert(table.concat(cargo.plan(lines()).selection,',')=='1,3,0,2,4')
host.bars=function() return {1,1} end
refused('unverified',cargo.stock())
print('PASS AWX2 64-object global ID pagination, cross-material ordering and inventory duplicate guard')

-- Simulated inventory only. Build sorted material indices before measuring.
-- Include full-filter counts, inspection chunks and page merging. DFHack's
-- native item enumeration and cross-language calls are outside this sample.
inventory={}
local tokens={}
for i,row in ipairs(assert(cargo.catalog())) do tokens[i]=row.material end
local by_material,locks={},{}
for _,token in ipairs(tokens) do by_material[token]={} end
for i=1,60000 do
    local token=tokens[(i-1)%30+1]
    local rank=math.floor((i-1)/30)
    add(i,token,rank%10==0 and 'busy' or nil)
    if rank%10==1 then locks[i]=true end
    table.insert(by_material[token],i)
end
function host.bars(token) return by_material[token] or {} end
chunks,checked=0,0
local elapsed={}
for pass=1,3 do
    local start=os.clock()
    local warehouse=assert(cargo.stock(nil,nil,locks))
    elapsed[pass]=('%.2f'):format((os.clock()-start)*1000)
    assert(warehouse.total==60000 and warehouse.available==48000 and #warehouse.lines==30)
    assert(#warehouse.items==64 and warehouse.next_cursor==64)
    for _,line in ipairs(warehouse.lines) do assert(line.total==2000 and line.available==1600) end
    assert(checked==60000*pass and chunks==30*math.ceil(2000/64)*pass)
end
print('PASS AWX2 simulated 60000 items, 48000 eligible, 30 materials, 64 returned, three scans ms '..
    table.concat(elapsed,' / '))

local ticks=4294967290
local clock=reqscript('internal/anvilweave/host-time')
clock.milliseconds=function()
    local t=ticks
    ticks=(ticks+500)%4294967296
    return t
end
assert(select(2,cargo.stock())=='scan_timeout')
assert(select(2,cargo.plan({{type='BAR',material=iron,objects=1}}))=='scan_timeout')
print('PASS AWX2 cooperative stock and selection deadline includes tick wrap')
