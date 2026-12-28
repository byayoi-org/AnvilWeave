-- In-memory snapshots. Optional arguments: DFHack json/internal.lua and
-- an existing project to compare against the standalone stream decoder.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local codec=arg[1] and assert(loadfile(arg[1]))()
local mods={}
local function module(path)
    local name=path:match('[^/]+$')
    if mods[name] then return mods[name] end
    local m=setmetatable({reqscript=module,io={},require=function()error('unexpected codec')end},{__index=_G})
    mods[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local folio,layers,brush,geo=module('folio'),module('layers'),module('brush'),module('rebind')
local function equal(a,b)
    if type(a)~='table' then assert(a==b);return end
    assert(type(b)=='table')
    for k,v in pairs(a) do equal(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function run(fn,input)
    local last,count=0,0
    local function check(phase,n,total)
        assert(phase=='partition' and n>=last and n<=total)
        last,count=n,count+1
        coroutine.yield()
    end
    local job=coroutine.create(function()return fn(input,check)end)
    repeat
        local ok,value,why=coroutine.resume(job)
        assert(ok,value)
        if coroutine.status(job)=='dead' then
            assert(value,why)
            assert(count>=2 and last>0)
            return value,count
        end
    until false
end
local function art(i)
    return brush.encode(string.char(i%256,i//256,42,255):rep(96))
end
local function room(x)
    local level={('#'):rep(34)}
    for y=2,17 do level[y]='#'..('o'):rep(32)..'#' end
    level[18]=level[1]
    return {x=x,y=0,z=0,width=34,height=18,levels={level,level}}
end
local function doc()
    return {format='aw-fort-project-1',layout={format='aw-fort-1',width=80,height=18,depth=2,
        anchor={site='0123456789abcdef',x=1,y=2,z=3},buildings={room(0),room(40)}},
        base={id='aw_studio',theme='vault',color='#123456',trim=true,flags=false},
        stamp=art(111),zones={{'0:0','grove'}},tiles={}}
end
local function roundtrip(d)
    local parts,n=run(folio.split,d)
    local copy,m=run(folio.join,parts)
    equal(d,copy)
    equal(parts,assert(folio.split(copy)))
    local rebound=assert(geo.migrate(copy,d.layout))
    equal(d,assert(layers.write({layers=layers.open(rebound,true)},doc())))
    return parts,n,m
end
local e={layers=layers.open(doc())}
local empty=roundtrip(doc())
assert(next(empty)=='meta' and next(empty,'meta')==nil)
local p,q=e.layers[1],e.layers[2]
local k='0:0:7x7:floor'
p.tiles[k]=art(1)
p.tiles['0:0:8x7:floor']=art(2)
p.tiles['0:0:10x8:roof']=art(3)
p.tiles['0:1:2x2:floor']=art(4)
p.tiles['1:0:2x2:floor']=art(5)
local flat=assert(layers.write(e,doc()))
local parts=roundtrip(flat)
assert(parts['r0-0-0-0'] and parts['r0-0-1-0'] and parts['r0-0-1-1'])
assert(parts['r0-1-0-0'] and parts['r1-0-0-0'])
assert(folio.priority('r0-0-1-1','0:0') and folio.priority('r511-3-15-15','511:3'))
for _,id in ipairs{'meta','r0-1-0-0','r00-0-0-0','r0-0-16-0','r0-0-0-0/','../r0-0-0-0'} do
    assert(not folio.priority(id,'0:0'))
end
q.tiles[k]=art(32)
local legacy=assert(layers.write(e,doc()))
assert(legacy.layers)
roundtrip(legacy)
q.mask[k]=string.rep('\23',96)
q.mask['1:1:9x9:floor']=string.rep('\42',96)
q.name='A"\\'..utf8.char(0x754c,0x1f340)
q.visible=false
local custom=assert(layers.write(e,doc()))
assert(custom.stack)
local old=roundtrip(custom)
assert(old['r1-1-1-1'])
q.tiles[k]=art(33)
local new=roundtrip(assert(layers.write(e,doc())))
for id,s in pairs(old) do assert((new[id]~=s)==(id=='r0-0-0-0')) end
if codec then
    for _,s in pairs(new) do equal(codec:decode(s),assert(module('stream').decode(s))) end
end
print('PASS flat, legacy, stack, mask-only, Unicode, room and level priority, single-shard edit')

local function bad(fn,arg,why)
    local v,err=fn(arg)
    assert(v==nil and err==(why or 'invalid_project'))
end
local function corrupt(id,v)
    local saved=parts[id]
    parts[id]=v
    bad(folio.join,parts)
    parts[id]=saved
end
local id='r0-0-0-0'
corrupt('meta',nil)
corrupt('meta','{}')
corrupt('meta',parts.meta:gsub('"version":1','"version":2'))
corrupt(id,nil)
corrupt('../illegal',parts[id])
corrupt('r0-0-0-1',parts[id])
corrupt(id,'[]')
corrupt(id,parts[id]..'!')
corrupt(id,parts[id]:gsub('7x7','8x7'))
corrupt(id,parts[id]:gsub('%[0,','[9,'))
corrupt(id,parts[id]:gsub('floor",".', 'floor","!'))
bad(folio.join,{meta=('x'):rep(33554433)},'project_too_large')
for _,key in ipairs{'00:0:1x2:floor','512:0:1x2:floor','0:4:1x2:floor','0:0:128x0:roof',
    '0:0:1x128:floor','0:0:01x1:floor','0:0:0x1:door','0:0:0x0:floor/..'} do
    local d=doc()
    d.tiles={{key,art(0)}}
    bad(folio.split,d)
end
local d=doc()
d.base.id='\237\160\128'
bad(folio.split,d)
d=doc()
d.tiles={{k,art(0)},{k,art(1)}}
bad(folio.split,d)
d.tiles[2][1]='0:0:7x6:floor'
local duplicate=assert(folio.split(d))
duplicate[id]=duplicate[id]:gsub('7x6','7x7')
bad(folio.join,duplicate)
d.tiles={x=true}
bad(folio.split,d)
custom.stack[2].mask[1][2]=('g'):rep(192)
bad(folio.split,custom)
custom.layers=legacy.layers
bad(folio.split,custom)
print('PASS missing, extra, misplaced, duplicate, malformed and oversized entries')

local big={layers={}}
for i=1,8 do
    local plane={tiles={},mask={},visible=i==1,opacity=100}
    for n=0,511 do
        local key=('0:0:%dx%d:floor'):format(1+n%32,1+n//32)
        plane.tiles[key]=art(i*512+n)
        plane.mask[key]=string.char(255):rep(96)
    end
    big.layers[i]=plane
end
local full=assert(layers.write(big,doc()))
local packed,splits,joins=roundtrip(full)
assert(splits>=512 and joins>=512)
local bytes=0
for _,s in pairs(packed) do bytes=bytes+#s end
-- Add 1536 distinct positions to the 512 already shared by every plane.
for _,room in ipairs{'0:1','1:0','1:1'} do
    for n=0,511 do
        local key=('%s:%dx%d:floor'):format(room,1+n%32,1+n//32)
        full.tiles[#full.tiles+1]={key,art(0)}
    end
end
assert(folio.split(full))
-- The 4096-position envelope also counts mask-only locations.
for _,room in ipairs{'0:0','0:1','1:0','1:1'} do
    for n=0,511 do
        local key=('%s:%dx%d:roof'):format(room,1+n%32,1+n//32)
        full.tiles[#full.tiles+1]={key,art(0)}
    end
end
assert(folio.split(full))
full.stack[8].mask[1][1]='1:1:0x1:wall'
bad(folio.split,full)
print(('PASS 512 cells, 8 layers and masks, %d bytes, %d split / %d join checkpoints'):format(bytes,splits,joins))
if arg[2] then
    local f=assert(io.open(arg[2],'rb'))
    local s=f:read('*a')
    f:close()
    local original=assert(module('stream').decode(s))
    local rebuilt=run(folio.join,run(folio.split,original))
    equal(original,rebuilt)
    if codec then equal(codec:decode(s),rebuilt) end
    assert(geo.migrate(rebuilt,rebuilt.layout))
    print(('PASS real project, %d bytes'):format(#s))
end
