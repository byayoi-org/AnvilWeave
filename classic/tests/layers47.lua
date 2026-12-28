-- No game required. Optionally pass DFHack's json/internal.lua as argv[1].
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={}
local function module(id)
    local name=id:match('[^/]+$')
    if not modules[name] then
        local env=setmetatable({reqscript=module},{__index=_G})
        assert(loadfile(dir..'/../'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local layers,brush,geo,work=module('layers'),module('brush'),module('rebind'),module('workbench')
local function layout(x)
    local w,h=50-x,26
    local walls=('#'):rep(w)
    local rows={walls}
    for i=2,h-1 do rows[i]='#'..('o'):rep(w-2)..'#' end
    rows[h]=walls
    return {format='aw-fort-1',width=w,height=h,depth=1,
        buildings={{x=0,y=0,z=0,width=w,height=h,levels={rows}}},
        anchor={site='1234567890abcdef',x=x,y=32,z=4}}
end
local doc={format='aw-fort-project-1',layout=layout(20),zones={},tiles={},
    base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
local e={layers=layers.open(doc),layer=1,shared={},count=0,roof=false,tool='Mask',
    s={id='0:0',x=0,y=0,w=30,h=26,rows=doc.layout.buildings[1].levels[1]}}
local function select(i)
    e.layer=i;e.tiles=e.layers[i].tiles;e.count=0
    for _ in pairs(e.tiles) do e.count=e.count+1 end
    return e.layers[i]
end
local function current() return e.layers[e.layer] end
local function edit(op,val)
    local before=e.layers
    local result,n=layers.edit(e,op,val)
    assert(result and e.layers==before and result~=before,n)
    e.layers=result;select(n)
    return before
end
local function reject(op,val,reason)
    local result,why=layers.edit(e,op,val)
    assert(not result and why==reason,why)
end
local function tile(r,g,b,a)
    return brush.encode(string.char(r,g,b,a):rep(96))
end
local key='0:0:1x1:floor'
local nextkey='0:0:2x1:floor'
local function art()
    return layers.composite(e,key)
end
local function channels()
    return brush.pixels(art()):byte(1,4)
end
local function roundtrip()
    assert(layers.write(e,doc))
    assert(geo.validated_project(doc))
    local copy=doc
    if arg[1] then
        local json=assert(loadfile(arg[1]))()
        copy=json:decode(json:encode(doc))
        assert(geo.validated_project(copy))
    end
    assert(layers.composite({layers=layers.open(copy)},key)==art())
end
select(1)
local old=tile(100,155,240,200)
current().tiles[key]=old
roundtrip()
assert(not doc.stack and not doc.layers)
reject('clip',true,'clip_base')
for _,op in ipairs{'brightness','contrast','saturation','warmth','strength','effect','clip','seam','rough','effects_enabled'} do
    reject(op,{},'invalid_effect')
end
for _,op in ipairs{'brightness','contrast','saturation','warmth'} do
    reject(op,101,'invalid_effect')
    reject(op,1.5,'invalid_effect')
    edit(op,-100)
    roundtrip()
    edit(op,100)
    roundtrip()
    edit(op,0)
    assert(art()==old and current().tiles[key]==old)
end
reject('effect','unknown','invalid_effect')
reject('seam',4,'invalid_effect')
reject('strength',-1,'invalid_effect')
edit('saturation',-100)
local r,g,b,a=channels()
assert(r==g and r==b and a==200)
edit('brightness',20)
assert(channels()==r+51)
edit('warmth',-25)
assert(channels()==r+51-16)
edit('contrast',-100)
assert(art()==tile(163,179,195,200))
edit('effects_enabled',false)
assert(art()==old)
roundtrip()
edit('effects_enabled',true)
assert(art()==tile(163,179,195,200))
edit('effects_reset')
roundtrip()
assert(art()==old and not doc.stack)
local function dot(x,y)
    local i=x+8*y
    return brush.encode(('\0'):rep(i*4)..string.char(120,60,10,255)..('\0'):rep((95-i)*4))
end
local function read(x,y)
    local start=(y*8+x)*4+1
    return brush.pixels(art()):sub(start,start+3)
end
local original=dot(0,0)
e.tiles[key]=original
edit('effect','outline')
assert(read(1,0)==string.char(22,26,36,255))
assert(read(7,0):byte(4)==0 and read(1,1):byte(4)==0 and read(0,11):byte(4)==0)
edit('effect','glow')
assert(read(1,0)==string.char(255,219,119,43))
edit('effect','shadow')
assert(read(1,1)==string.char(22,26,36,191))
edit('effect','emboss')
assert(read(1,1):byte(4)==0)
edit('effect','outline')
edit('strength',50)
assert(read(1,0):byte(4)==128 and e.tiles[key]==original)
edit('strength',0)
assert(art()==original)
edit('effects_reset')
e.tiles[key]=old
select(2)
local cover=tile(188,65,130,255)
e.tiles[key]=cover
local before=edit('clip',true)
assert(art()==tile(188,65,130,200))
local undo=assert(work.apply(e,{{e,'layers',before}}))
assert(art()==cover)
assert(work.apply(e,undo))
assert(art()==tile(188,65,130,200))
e.layers[1].visible=false
assert(not art())
e.layers[1].visible=true
e.layers[1].mask[key]=string.char(128):rep(96)
assert(art()==tile(188,65,130,100))
e.layers[1].mask[key]=nil
e.layers[1].opacity=50
assert(art()==tile(188,65,130,100))
e.layers[1].opacity=100
edit('mask',{key=key,value=128})
assert(art()==tile(144,110,185,200))
edit('mask_clear')
-- Independent normalized-channel calculation on a partly transparent base.
local cases=0
for _,blend in ipairs{'normal','multiply','screen','overlay'} do
    if current().blend~=blend then edit('blend',blend) end
    for _,base in ipairs{0,10,127,128,190,255} do
        for _,top in ipairs{0,50,135,255} do
            for _,coverage in ipairs{0,126,255} do
                for _,alpha in ipairs{0,7,120,255} do
                    e.layers[1].tiles[key]=tile(base,base,base,coverage)
                    current().tiles[key]=tile(top,top,top,alpha)
                    local x,y=base/255,top/255
                    local f=({normal=y,multiply=x*y,screen=1-(1-x)*(1-y),
                        overlay=x<.5 and 2*x*y or 1-2*(1-x)*(1-y)})[blend]
                    local v=coverage==0 and base or math.floor(f*alpha+x*(255-alpha)+.50000001)
                    assert(art()==tile(v,v,v,coverage))
                    cases=cases+1
                end
            end
        end
    end
end
e.layers[1].tiles[key]=old
current().tiles[key]=cover
edit('blend','normal')
edit('warmth',50)
edit('effect','outline')
edit('strength',80)
edit('rough',true)
edit('duplicate')
assert(current().clip and current().warmth==50 and current().effect=='outline' and current().strength==80)
assert(current().rough and current().tiles~=e.layers[2].tiles)
assert(art()==tile(220,65,98,200))
current().locked=true
for _,op in ipairs{'clip','effects_reset','seam','effect','brightness','rough'} do reject(op,nil,'locked_layer') end
current().locked=false
select(2)
reject('down',nil,'clip_base')
select(1)
reject('delete',nil,'clip_base')
reject('up',nil,'clip_base')
roundtrip()
local plane=doc.stack[2]
for k,v in pairs{strength=101,brightness=101,warmth=-101,contrast=-110,saturation=.5,clip=1,effect='typo',effects_disabled=2,seam=4,rough=2} do
    local backup=plane[k]
    plane[k]=v
    assert(not geo.validated_project(doc) and not geo.migrate(doc,layout(19)))
    plane[k]=backup
end
doc.stack[1].clip=true
assert(not geo.validated_project(doc))
doc.stack[1].clip=nil
doc.stack[3].warmth=-50
assert(not geo.validated_project(doc) and not geo.migrate(doc,layout(21)))
doc.stack[3].warmth=50
local moved=assert(geo.migrate(doc,layout(19)))
assert(moved.stack[3].clip and moved.stack[3].warmth==50 and moved.stack[3].rough)
assert(layers.composite({layers=layers.open(moved)},nextkey)==art())
-- A seam must be recomputed when the left neighbor disappears on resize.
-- Deliberately simple substitute isolates the migration behavior.
modules.seams={tile=function(p,k,raw)
    local x=tonumber(k:match(':(%d+)x'))
    if p.tiles['0:0:'..(x-1)..'x1:floor'] then return cover end
    return raw
end}
e.layers={current()}
select(1)
e.tiles[nextkey]=tile(25,65,11,255)
edit('seam',3)
roundtrip()
assert(doc.tiles[2][2]==cover)
local smaller=assert(geo.migrate(doc,layout(21)))
assert(geo.validated_project(smaller))
assert(#smaller.tiles==1 and smaller.tiles[1][1]==key and smaller.tiles[1][2]==e.tiles[nextkey])
assert(smaller.stack[1].seam==3)
print('PASS adjustments, four effects, '..cases..' clipped blends, copy, alpha, cache, JSON, guarded updates, seam reflow')

