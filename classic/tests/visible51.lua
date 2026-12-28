-- Real streaming decoder, survey, seam-free compositor and coroutine queue.
-- A one-tick fake clock forces yields in the middle of individual cells.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={['anvilweave-ascii']={}}
local ticks=0
local function module(path)
    local name=path:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module,dfhack={getTickCount=function()
        ticks=ticks+1
        return ticks
    end}},{__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local canvas,geo,layers,brush=module('canvas'),module('rebind'),module('layers'),module('brush')
local origin={x=100,y=200,z=7}
local tower={x=2,y=3,z=1,width=7,height=6,levels={
    {'#######','#ooooo#','#ooooo#','#ooooo#','#ooooo#','#######'},
    {'.......','..#####','..#ooo#','..#ooo#','..#####','.......'}}}
local layout={buildings={tower}}
local view={x=105,y=206,z=9,w=2,h=2}
local id,box=canvas.visibleRoom(layout,origin,view)
assert(id=='0:1' and box.x==1 and box.y==2 and box.w==2 and box.h==2)
assert(not canvas.visibleRoom(layout,origin,{x=102,y=203,z=9,w=2,h=4})) -- padding
assert(not canvas.visibleRoom(layout,origin,{x=102,y=203,z=8,w=7,h=1})) -- wall only
assert(not canvas.visibleRoom(layout,origin,{x=100,y=200,z=7,w=20,h=20})) -- wrong z
assert(not canvas.visibleRoom(layout,origin,nil) and not canvas.visibleRoom(layout,nil,view))
assert(not canvas.visibleRoom(layout,origin,{x=105,y=206,z=9,w=0,h=2}))
print('PASS camera clipping, padded upper storey, missing view and floor-only scoring')

local positions={}
local art={}
local function key(i,x,y,face) return ('%d:0:%dx%d:%s'):format(i,x,y,face or 'floor') end
for i=0,1 do
    for x=1,14 do for y=1,2 do
        for _,face in ipairs{'floor','roof'} do
            local k=key(i,x,y,face)
            local pixels=brush.encode(string.char(i,x,y,255):rep(96))
            art[k]=pixels
            positions[#positions+1]=('["%s","%s"]'):format(k,pixels)
        end
    end end
end
local list='['..table.concat(positions,',')..']'
local function building(x)
    return ('{"x":%d,"y":0,"z":0,"width":16,"height":4,"levels":[["################","#oooooooooooooo#","#oooooooooooooo#","################"]]}'):format(x)
end
local bytes=([=[{"format":"aw-fort-project-1","layout":{"format":"aw-fort-1","width":64,"height":4,"depth":1,
"anchor":{"site":"1234567890abcdef","x":100,"y":200,"z":7},"buildings":[%s,%s]},
"base":{"id":"aw_studio","theme":"vault","trim":true,"flags":true,"color":"#cc5533"},
"zones":[],"tiles":%s,"layers":[{"tiles":%s,"visible":true,"opacity":100},
{"tiles":[],"visible":true,"opacity":100},{"tiles":[],"visible":true,"opacity":100}]}]=])
    :format(building(0),building(30),list,list)
layout=assert(module('stream').decode(bytes)).layout
local native={x1=112,y1=200,x2=144,y2=203,z=7}
assert(canvas.visibleRoom(layout,origin,native)=='1:0')
assert(canvas.visibleRoom(layout,origin,{x=100,y=200,z=7,w=46,h=4})=='0:0')
assert(canvas.visibleRoom(layout,origin,{x=100,y=200,z=7,w=60,h=4})=='1:0')
native.x1,native.x2=140,142
id,box=canvas.visibleRoom(layout,origin,native)
assert(id=='1:0' and box.x==10 and box.w==3)
local calls={}
local composite=layers.composite
layers.composite=function(e,k,...)
    calls[#calls+1]=k
    return composite(e,k,...)
end
local function same(a,b)
    if type(a)~='table' then assert(a==b);return end
    for k,v in pairs(a) do same(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local function load(input,layout,room,area,silent)
    calls={}
    local previews={}
    local function reveal(k,data,n,total)
        assert(total==112 and n==#previews+1 and calls[n]==k and art[k]==data)
        previews[n]=k
    end
    local doc,why,stats=geo.load_bytes(input,layout,function()end,not silent and reveal or nil,room,area)
    return doc,why,stats,previews
end
local old,_,_,base=load(bytes,layout)
assert(old and #base==112 and base[1]==key(0,1,1) and base[29]==key(0,1,1,'roof'))
local doc,_,stats,preview=load(bytes..' ',layout,id,box)
same(doc,old)
assert(not stats.verified_hit and #preview==112)
for i=1,6 do
    local x,y=10+(i-1)//2,(i-1)%2+1
    assert(preview[i]==key(1,x,y) and preview[28+i]==key(1,x,y,'roof'))
end
assert(preview[7]==key(1,1,1) and preview[57]==key(0,1,1))
local warm,_,hit,empty=load(bytes..' ',layout,'0:0')
assert(hit.verified_hit and #calls==0 and #empty==0)
same(warm,old)
assert(load(bytes..'  ',layout,id,nil,true) and calls[1]==key(1,1,1))
local unscoped,_,_,order=load(bytes..'   ',layout,'99:0',box)
same(unscoped,old);same(order,base)
local swapped=module('stream').decode(bytes).layout
swapped.buildings[1],swapped.buildings[2]=swapped.buildings[2],swapped.buildings[1]
local moved,_,_,hidden=load(bytes,swapped,'0:0',box)
assert(moved and #hidden==0 and calls[1]==key(1,10,1))
same(moved,assert(geo.migrate(old,swapped)))
local stale=bytes:gsub(art[key(1,10,1)],art[key(0,1,1)],1)
local bad,why,_,shown=load(stale,layout,id,box)
assert(not bad and why=='invalid_project' and #shown==0 and calls[1]==key(1,10,1))
print('PASS 112 exact validation and preview keys, visible area first, both faces, fallback, warm, remap and stale rejection')

local room={id='0:0',u=0,v=0,z=0,w=16,h=4}
local other={id='1:0',u=30,v=0,z=0,w=16,h=4}
local e={layers=layers.open(doc),s=room,page='paint',roof=true,origin=origin,
    byId={['0:0']=room,['1:0']=other},board={left=10,top=1,sx=16,sy=24,w=48,h=48}}
local function start()
    calls={}
    canvas.refresh(e)
    assert(e.paintJob.total==112)
    canvas.advance(e,1)
    assert(#calls==1 and e.paintJob and not e.complete)
end
local function drain()
    for i=1,1000 do
        if not e.paintJob then break end
        canvas.advance(e,1)
    end
    assert(e.complete and not e.todo and #calls==112)
    local seen={}
    for _,k in ipairs(calls) do assert(not seen[k]);seen[k]=true end
    same(art,e.artCache)
end
start()
assert(calls[1]==key(0,10,1,'roof'))
-- Change page and viewport while a cell is in progress.
e.page,e.priorityView='direct',native
drain()
assert(calls[2]==key(1,10,1) and calls[7]==key(1,12,2))
e.zoom={x=141,y=202,z=7}
start();assert(calls[1]==key(1,11,2));drain()
e.page,e.zoom,e.roof,e.x,e.y='effects',nil,false,14,2
start();assert(calls[1]==key(0,10,1));drain()
e.page,e.priorityView='map',{x=140,y=201,z=7,w=2,h=1}
start();assert(calls[1]==key(1,10,1))
local cancelled=e.paintJob
e.priorityView=nil
start();assert(cancelled.reason=='cancelled' and calls[1]==key(0,10,1));drain() -- lexical order
print('PASS board, camera movement during a yielded cell, zoom, effects, map page and cancelled queue; no skipped or repeated keys')

