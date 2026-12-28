-- Real workbench/editor modules, synthetic 64 x 65 room. No saves or game.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local mods={['anvilweave-ascii']={},follow={},collection={},shelf={},pigment={},onsite={},vault={}}
local Editor={ATTRS=function()end}
local queries={}
local function module(path)
    local name=path:match('[^/]+$')
    if not mods[name] then
        local m=setmetatable({reqscript=function(dep)
            local k=name..'/'..dep:match('[^/]+$')
            queries[k]=(queries[k] or 0)+1
            return module(dep)
        end,dfhack={getTickCount=function()return 0 end},
            defclass=function()return Editor end,require=function()return {} end},{__index=_G})
        mods[name]=m
        assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    end
    return mods[name]
end
local canvas,layers,brush,work=module('canvas'),module('layers'),module('brush'),module('workbench')
module('studio')
local region=module('regional')
local function key(x,y) return '0:0:'..x..'x'..y..':floor' end
local a=brush.encode(('\090\070\000\255'):rep(96))
local b=brush.encode(('\000\160\150\255'):rep(96))
local s={id='0:0',x=0,y=0,w=64,h=65,rows={}}
for i=1,64 do s.rows[i]=('o'):rep(64) end
s.rows[65]=('#'):rep(64)
local e=setmetatable({capacity=4096,layer=1,history={},future={},doc={tiles={}},zones={},shared={},
    ink=a,s=s,sliced=true,tool='Fill',page='paint'},{__index=Editor})
e.layers=layers.open(e.doc)
e:activate(1)
canvas.prime(e,e.doc)
local function wait()
    for _=1,10000 do
        if not e.paintJob then assert(e.complete);return end
        canvas.advance(e,2)
    end
    error('timeout')
end
local rows=assert(work.begin(e,'tile',1,1,false,function()end))
assert(#rows==4096)
e:change(rows);wait()
local function check(n)
    assert(e:usedSpace()==n and layers.count(e)==n and e.count==n)
end
check(4096)
local count,scans=layers.count,0
layers.count=function(...) scans=scans+1;return count(...) end
e.ink,e.tool=b,'Paint'
e.layers[1].seam=2
work.begin(e,'tile',3,7,false)
work.move(e,60,7)
e:finish();wait()
assert(e.lastPaint.tiles==60*3)
for y=6,8 do for x=0,63 do
    assert(e.artCache[key(x,y)]==layers.composite(e,key(x,y)))
end end
e:restore(false);wait();e:restore(true);wait()
work.begin(e,'tile',4,7,true);work.move(e,31,7);e:finish();wait()
assert(e:usedSpace()==4068 and e.count==4068)
local k=key(4,7)
local undo=assert(work.apply(e,{{e.tiles,k,b},{e.tiles,k,a}}))
assert(e.count==4069 and e:usedSpace()==4069 and e.tiles[k]==a)
assert(work.apply(e,undo))
assert(e.count==4068 and e:usedSpace()==4068 and not e.tiles[k])
e:restore(false);wait()
assert(e:usedSpace()==4096 and scans==0)
layers.count=count
work.begin(e,'tile',31,63,false);work.move(e,31,64);e:finish();wait()
assert(e.message=='too_many_tiles' and e.tiles[key(31,63)]==a)
check(4096)
local top=e.layers[2]
local mask=layers.mask_value(128)
e:change({{top.mask,key(1,1),mask},{top.tiles,key(1,1),b}});wait()
check(4096)
e:change({{e.tiles,key(1,1),nil}});wait()
assert(e.count==4095 and e:usedSpace()==4096)
local wall='0:0:0x64:wall'
e:change({{top.mask,wall,mask}})
assert(e.message=='too_many_tiles' and not top.mask[wall] and e:usedSpace()==4096)
e:change({{top.mask,key(1,1),nil},{top.tiles,key(1,1),nil},{e.tiles,wall,b}});wait()
check(4096)
e:restore(false);wait()
assert(not e.tiles[wall] and e:usedSpace()==4096)
print('PASS 4096 flood, atomic 4097 rejection, 8 regions and diagonal halo, no union rescans on local strokes and undo')
local plane={tiles={},mask={},opacity=100,visible=true}
local flat={}
for y=0,63 do for x=0,63 do
    local k=key(x,y)
    plane.tiles[#plane.tiles+1]={k,a}
    plane.mask[#plane.mask+1]={k,('80'):rep(96)}
    flat[k]=b
end end
local doc={stack={plane}}
local lazy={capacity=4096,layers=layers.open(doc,true)}
layers.activate(lazy.layers[1])
local reads=0
local decode=layers.mask_decode
layers.mask_decode=function(x)reads=reads+1;return decode(x) end
assert(lazy.layers[1].mask[key(8,8)]==mask)
assert(not lazy.layers[1].mask[wall] and reads==1)
local out=assert(layers.write(lazy,{},function() end,flat))
assert(#out.stack[1].mask==4096 and reads==1 and layers.deferredCount(lazy.layers)==1)
local map=lazy.layers[1].mask
map[key(8,8)]=nil
assert(map[key(7,7)]==mask and not map[key(8,8)] and #plane.mask==4096)
assert(reads==1 and layers.maskCount(lazy.layers[1])==4095)
local last=key(63,63)
map[last]=nil
map[last]=layers.mask_value(64)
map[key(8,8)]=mask
map[key(8,8)]=nil
assert(reads==1 and #plane.mask==4096 and plane.mask[4096][2]==('80'):rep(96))
local changed=assert(layers.write(lazy,{},function() end,flat))
assert(#changed.stack[1].mask==4095 and reads==1)
local reopened=layers.open(changed,true)[1]
assert(not reopened.mask[key(8,8)] and reopened.mask[last]==layers.mask_value(64))
assert(layers.open(doc,true)[1].mask[last]==mask)
layers.clearCaches()
assert(layers.composite(lazy,key(8,8))==a)
print('PASS deferred mask sample, untouched hex passthrough, sparse first write, deletion and reopen, release and recompose')
