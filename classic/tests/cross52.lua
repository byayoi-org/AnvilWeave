-- Real workbench/editor modules, synthetic 64 x 33 room. No saves or game.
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
local s={id='0:0',x=0,y=0,w=64,h=33,rows={}}
for i=1,32 do s.rows[i]=('o'):rep(64) end
s.rows[33]=('#'):rep(64)
local e=setmetatable({capacity=2048,layer=1,history={},future={},doc={tiles={}},zones={},shared={},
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
local calls=0
local rows=assert(work.begin(e,'tile',1,1,false,function()calls=calls+1 end))
assert(#rows==2048 and calls>=32)
e:change(rows)
wait()
assert(e:usedSpace()==2048)
-- At the limit, replacing existing pixels is valid. Drag from a painted
-- coordinate to a new one: the old pixel must be restored too.
e.ink,e.tool=b,'Paint'
work.begin(e,'tile',12,31,false)
work.move(e,12,32)
assert(e.drag.limit and e.tiles[key(12,31)]==b)
e:finish()
assert(e.count==2048 and e.tiles[key(12,31)]==a and not e.tiles['0:0:12x32:wall'])
assert(e.message=='too_many_tiles' and #e.history==1)
s.rows[33]=('o'):rep(64)
local failed,reason=work.begin({capacity=2048,tiles={},s=s,tool='Fill',ink=b,shared={}},'tile',0,0)
assert(not failed and reason=='too_many_tiles')
local mask=layers.mask_value(128)
assert(not work.apply(e,{{e.layers[2].mask,key(0,32),mask},{e.tiles,key(2,3),b}}))
assert(not e.layers[2].mask[key(0,32)] and e.tiles[key(2,3)]==a)
print('PASS 2048-position flood, 2049th paint and hidden mask rejection, whole-stroke rollback')

e.layers[1].seam=2
work.begin(e,'tile',4,7,false)
work.move(e,27,7)
e:finish()
wait()
assert(#e.history==2 and #e.history[2]==24 and e.lastPaint.tiles==78)
local old={}
for k,v in pairs(e.artCache) do
    assert(layers.composite(e,k)==v)
    old[k]=v
end
assert(e.artCache[key(8,8)]~=a)
e:restore(false)
wait()
for k,v in pairs(e.artCache) do assert(v==a,k) end
e:restore(true)
wait()
for k,v in pairs(e.artCache) do assert(v==old[k],k) end
local patch={layers={{tiles={{key(8,7),a}},mask={{key(8,7),('80'):rep(96)}},visible=true,opacity=100}}}
local id='r0-0-1-0'
assert(not region.merge(e,patch,'r0-0-0-0'))
e.layers[1].locked=true
assert(select(2,region.merge(e,patch,id))=='locked_layer')
e.layers[1].locked=false
assert(region.merge(e,patch,id))
wait()
assert(e.count==1985 and e.tiles[key(7,7)]==b and e.tiles[key(16,7)]==b and e.tiles[key(8,8)]==a)
assert(e.tiles[key(8,7)]==a and e.layers[1].mask[key(8,7)]==mask)
for k in pairs(old) do assert((e.artCache[k] or nil)==layers.composite(e,k)) end
e:restore(false)
wait()
for k,v in pairs(old) do assert(e.artCache[k]==v,k) end
assert(not next(e.layers[1].mask) and e.count==2048)
print('PASS seam across four regions, 78 recomputed, isolated merge with locks, raw masks, undo and redo')

-- Limit whole-room history while keeping ordinary short strokes useful.
e.sliced=false
for i=1,17 do
    local update={}
    for k in pairs(e.tiles) do update[#update+1]={e.tiles,k,i%2==1 and b or a} end
    e:change(update)
end
local weight=0
for _,group in ipairs(e.history) do weight=weight+group.weight end
assert(weight<=24576 and #e.history==12)
for i=1,12 do e:restore(false) end
assert(#e.history==0 and #e.future==12)
for i=1,12 do e:restore(true) end
for i=1,75 do
    e:change({{e.tiles,key(0,0),i%2==1 and a or b}})
end
assert(#e.history==64)
print('PASS history capped at 24576 changes or 64 strokes')


-- Masked halo reads and dirty-cell updates must not search the host's
-- script directories on every cell. Check cold access as well as reuse.
assert(queries['seams/layers']==1,queries['seams/layers'])
assert(queries['studio/canvas']==1,queries['studio/canvas'])
print('PASS one module lookup each for seam masks and studio canvas')
