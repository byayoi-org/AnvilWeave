-- Game-independent cross-layer tests. Optionally pass DFHack's json/internal.lua.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={}
local function module(path)
    local name=path:match('[^/]+$')
    if modules[name] then return modules[name] end
    local m=setmetatable({reqscript=module},{__index=_G})
    modules[name]=m
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local layers,geo,brush,work=module('layers'),module('rebind'),module('brush'),module('workbench')
local function layout(off)
    local width=35-off
    local full=('#'):rep(width)
    local rows={full}
    for i=2,17 do rows[i]='#'..('o'):rep(width-2)..'#' end
    rows[18]=full
    return {format='aw-fort-1',width=width,height=18,depth=1,
        buildings={{x=0,y=0,z=0,width=width,height=18,levels={rows}}},
        anchor={site='1234567890abcdef',x=off,y=32,z=4}}
end
local function key(x,y) return '0:0:'..x..'x'..y..':floor' end
local function tile(r,g,b,a)
    return brush.encode(string.char(r,g,b,a or 255):rep(96))
end
local function at(data,x,y)
    local i=4*(8*y+x)
    return brush.pixels(data):sub(i+1,i+4)
end
local function doc()
    return {format='aw-fort-project-1',layout=layout(1),zones={},tiles={},
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
end
local e={layers=layers.open(doc()),layer=2}
local k,n=key(2,4),key(3,4)
local red,blue=tile(255,0,0),tile(0,0,255)
local function sample()return layers.composite(e,k) end
local function transition(mode)
    local list=assert(layers.edit(e,'transition',mode))
    return assert(work.apply(e,{{e,'layers',list}}))
end
local back=e.layers[1]
back.tiles[k],e.layers[2].tiles[k]=red,blue
assert(not layers.edit(e,'transition','unknown'))
local undo=transition('soft')
local upper=e.layers[2]
local function channel(x,y)
    return at(sample(),x,y):byte(1)
end
local soft=sample()
assert(channel(0,5)==128 and channel(1,5)==64 and channel(2,5)==0)
assert(channel(7,5)==128 and channel(6,5)==64)
assert(upper.tiles[k]==blue and back.tiles[k]==red)
upper.tiles['0:1:3x4:floor']=blue
upper.tiles['1:0:3x4:floor']=blue
upper.tiles['0:0:3x4:wall']=blue
assert(sample()==soft)
upper.tiles['0:1:3x4:floor'],upper.tiles['1:0:3x4:floor'],upper.tiles['0:0:3x4:wall']=nil,nil,nil
upper.tiles[n]=blue
assert(channel(7,5)==0)
upper.mask[n]=string.char(128):rep(96)
assert(channel(7,5)==64)
upper.mask_disabled=true
assert(channel(7,5)==0)
upper.mask_disabled=nil
upper.mask[n]=layers.mask_value(0)
assert(sample()==soft)
upper.mask[n]=nil
upper.tiles[n]=tile(1,48,99,0)
assert(sample()==soft)
upper.tiles[n]=nil
local redo=assert(work.apply(e,undo))
assert(sample()==blue)
assert(work.apply(e,redo) and sample()==soft)
back.tiles[k]=tile(20,20,20,0)
assert(sample()==blue)
back.tiles[k]=red
back.visible=false
assert(sample()==blue)
back.visible=true
upper.mask[k]=layers.mask_value(0)
assert(sample()==red)
upper.mask[k]=nil
for x=1,3 do for y=3,5 do upper.tiles[key(x,y)]=blue end end
assert(sample()==blue)
upper.tiles[key(3,5)]=nil
assert(channel(7,11)==64 and channel(7,5)==0)
upper.tiles[key(3,5)]=blue
assert(sample()==blue)
upper.tiles[key(1,4)]=nil
assert(channel(0,7)==128)
upper.seam=3
assert(channel(2,7)==42 and channel(3,7)==0)
upper.seam=nil
transition('height')
local high=sample()
assert(channel(0,7)>128)
transition('grain')
local grain=sample()
assert(grain~=high and grain~=soft and sample()==grain)
local snapshot=doc()
assert(layers.write(e,snapshot) and geo.validated_project(snapshot))
assert(snapshot.stack[2].transition=='grain')
if arg[1] then
    local json=assert(loadfile(arg[1]))()
    snapshot=json:decode(json:encode(snapshot))
    assert(geo.validated_project(snapshot))
end
snapshot.stack[2].transition='bad'
assert(not geo.validated_project(snapshot))
snapshot.stack[2].transition='off'
assert(not geo.migrate(snapshot,layout(2)))
snapshot.stack[2].transition='grain'
local changed=assert(geo.migrate(snapshot,layout(2)))
assert(geo.validated_project(changed))
local copy={layers=layers.open(changed)}
assert(changed.stack[2].transition=='grain' and layers.composite(copy,key(1,4))~=grain)
local dup=assert(layers.edit(e,'duplicate'))
assert(dup[3].transition=='grain')
local tests=0
e={layers=layers.open(doc()),layer=2}
back,upper=e.layers[1],e.layers[2]
for _,mode in ipairs{'soft','grain','height'} do
    for _,blend in ipairs{'normal','screen','overlay','multiply'} do
        upper.blend=blend
        for _,clipped in ipairs{true,false} do
            upper.clip=clipped
            for _,a in ipairs{0,60,255} do
                back.tiles[k]=tile(120,40,71,a)
                for _,b in ipairs{0,127,255} do
                    upper.tiles[k]=tile(40,55,221,b)
                    for _,mask in ipairs{0,50,255} do
                        upper.mask[k]=layers.mask_value(mask)
                        upper.transition=nil
                        local original=sample()
                        upper.transition=mode
                        local colored=sample()
                        assert(layers.mask_value(brush.pixels(original))==layers.mask_value(brush.pixels(colored)))
                        assert(at(original,3,5)==at(colored,3,5))
                        if a*b*mask==0 then assert(colored==original) end
                        tests=tests+1
                    end
                end
            end
        end
    end
end
print('PASS 3 material transitions, partial neighbors, mask edges, diagonal, isolated room and Z, undo, disk migration, alpha cases',tests)
-- 512 positions x 8 planes. Verify no decoding on a warm redraw, a
-- neighbor invalidation on edit and reuse on opaque overdraw.
local original=brush.pixels
local decodes=0
brush.pixels=function(art)
    decodes=decodes+1
    return original(art)
end
local keys={}
local planes={}
for i=1,8 do
    local layer={visible=true,opacity=i==1 and 100 or 70,mask={},tiles={},locked=false,
        transition=i>1 and 'soft' or nil,seam=2,blend=({'normal','multiply','screen','overlay'})[(i-1)%4+1]}
    for y=1,16 do for x=1,32 do
        local k=key(x,y)
        if i==1 then keys[#keys+1]=k end
        layer.tiles[k]=tile((i*31+x)%256,(y*5+x*3)%256,(x*11+y*13+i)%256)
    end end
    planes[i]=layer
end
local full={layers=planes}
assert(layers.count(full)==512)
local cold={}
for i,k in ipairs(keys) do cold[i]=assert(layers.composite(full,k)) end
local first=decodes
for _,i in ipairs{1,2} do
    for j,k in ipairs(keys) do assert(layers.composite(full,k)==cold[j]) end
end
assert(first==decodes,'warm redraw decoded old art')
planes[8].tiles[key(2,2)]=nil
local affected=0
for j,k in ipairs(keys) do
    if layers.composite(full,k)~=cold[j] then affected=affected+1 end
end
assert(affected>=2 and affected<=9 and decodes-first<80)
local overdraw={layers={}}
for i=1,8 do
    overdraw.layers[i]={tiles=planes[i].tiles,visible=true,opacity=100}
end
decodes=0
for _,k in ipairs(keys) do
    assert(layers.composite(overdraw,k)==(planes[8].tiles[k] or planes[7].tiles[k]))
end
assert(decodes<=512)
print('PASS dense 512 x 8, warm redraw zero decodes, edited cells changed',affected,'overdraw decodes',decodes)
-- Exercise eviction with shared lower/upper maps and a full history of
-- varying masks. Changing a previously evicted input cannot resurrect
-- an output from another combination or rebuild every cached entry.
local probe={layers=layers.open(doc())}
local base,high=probe.layers[1],probe.layers[2]
high.opacity,high.blend=80,'multiply'
for i=1,9000 do
    base.tiles[k]=tile(40+(i//100)%80,127,13)
    high.tiles[k]=tile(i%255,52,77,(i//256)%253+1)
    high.mask[k]=layers.mask_value(i%5*50+50)
    local result=layers.composite(probe,k)
    if i%49==0 or i>8995 then
        assert(result==layers.composite({layers=probe.layers},k))
    end
end
base.tiles[k],high.tiles[k]=red,blue
high.mask[k]=nil
high.opacity,high.blend=100,'normal'
assert(layers.composite(probe,k)==blue)
high.seam=1
high.transition='height'
for i=1,600 do
    local p=key(i%32+1,i//32+1)
    base.tiles[p],high.tiles[p]=red,blue
    high.brightness=10
    assert(layers.composite(probe,p))
    base.tiles[p],high.tiles[p]=nil,nil
end
base.tiles[k],high.tiles[k]=red,blue
assert(layers.composite(probe,k)==layers.composite({layers=layers.open(assert(layers.write(probe,{})))},k))
print('PASS bounded cache turnover, 9000 blends and 600 seam locations')

