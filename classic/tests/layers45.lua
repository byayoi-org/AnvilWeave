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
local layers,brush,geo=module('layers'),module('brush'),module('rebind')
local function plan(x)
    local width=25-x
    local border=('#'):rep(width)
    local floor='#'..('o'):rep(width-2)..'#'
    return {format='aw-fort-1',width=width,height=4,depth=1,
        buildings={{x=0,y=0,z=0,width=width,height=4,levels={{border,floor,floor,border}}}},
        anchor={site='1234567890abcdef',x=x,y=32,z=4}}
end
local doc={format='aw-fort-project-1',layout=plan(20),zones={},tiles={},
    base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
local function encode(r,g,b,a) return brush.encode(string.char(r,g,b,a):rep(96)) end
local k='0:0:1x1:floor'
local e={layers=layers.open(doc),layer=2}
local function edit(op,arg)
    local before=e.layers
    local result,n=layers.edit(e,op,arg)
    assert(result and n and before==e.layers and result~=before,n)
    e.layers,e.layer=result,n
    return before
end
local function reject(op,arg,why)
    local result,err=layers.edit(e,op,arg)
    assert(not result and err==why,err)
end
local function valid()
    assert(layers.write(e,doc))
    assert(geo.validated_project(doc))
end
valid()
assert(not doc.stack and not doc.layers)
reject('blend','outside','invalid_layer')
reject('group',1.5,'invalid_layer')
reject('group',5,'invalid_layer')
reject('group','2','invalid_layer')
reject('group_visible',false,'no_group')
-- Check the integer implementation against a normalized reference,
-- including mixtures with non-opaque base and source coverage.
local function channel(mode,d,s)
    if mode=='normal' then return s end
    if mode=='multiply' then return d*s end
    if mode=='screen' then return d+s-d*s end
    if mode=='overlay' then
        return d<=.5 and 2*d*s or 1-2*(1-d)*(1-s)
    end
end
local function rounded(value) return math.floor(value*255+.500000001) end
local function reference(mode,a,b,opacity)
    local dst,src=b/255,math.floor(a*opacity/100+.5)/255
    local coverage=src+(1-src)*dst
    if src==0 then return encode(50,127,255,b) end
    local function expected(background,foreground)
        local d,s=background/255,foreground/255
        local mixed=(1-dst)*s+dst*channel(mode,d,s)
        return rounded((mixed*src+d*dst*(1-src))/coverage)
    end
    return encode(expected(50,209),expected(127,101),expected(255,5),rounded(coverage))
end
local count=0
for _,a in ipairs{0,1,62,129,255} do
    for _,b in ipairs{0,1,89,165,255} do
        for _,opacity in ipairs{1,40,100} do
            local top,bottom=encode(209,101,5,a),encode(50,127,255,b)
            e.layers[1].tiles[k]=bottom
            e.layers[2].tiles[k]=top
            e.layers[2].opacity=opacity
            for _,mode in ipairs{'normal','multiply','screen','overlay','normal'} do
                if mode~=e.layers[2].blend then edit('blend',mode) end
                assert(layers.composite(e,k)==reference(mode,a,b,opacity),mode)
                count=count+1
            end
        end
    end
end
valid()
assert(doc.layers and not doc.stack)
edit('blend','screen')
valid()
assert(doc.stack and not doc.layers and doc.stack[2].blend=='screen')
local mixed=layers.composite(e,k)
doc.stack[2].blend='multiply'
assert(not geo.validated_project(doc) and not geo.migrate(doc,plan(19)))
doc.stack[2].blend='screen'
edit('group',1)
e.layer=3
e.layers[3].visible=false
e.layers[3].tiles[k]=encode(9,9,9,255)
edit('group',1)
e.layers[3].locked=true
reject('blend','multiply','locked_layer')
reject('group',0,'locked_layer')
local before=edit('group_visible',false)
assert(e.layers[2].visible and not e.layers[3].visible and e.layers[3].locked)
assert(e.layers[2].group_hidden and e.layers[3].group_hidden)
assert(layers.composite(e,k)==e.layers[1].tiles[k])
local hidden=e.layers
e.layers=before
assert(layers.composite(e,k)==mixed)
e.layers=hidden
e.layer=1
edit('group',1)
assert(e.layers[1].group_hidden and not layers.composite(e,k))
edit('group',4)
assert(not e.layers[1].group_hidden and layers.composite(e,k)==e.layers[1].tiles[k])
e.layer=2
edit('rename','底纹')
edit('duplicate')
assert(e.layers[3].name=='底纹 2' and e.layers[3].group_hidden and e.layers[3].blend=='screen')
edit('group',0)
assert(not e.layers[3].group and not e.layers[3].group_hidden and layers.composite(e,k)==mixed)
edit('delete')
assert(#e.layers==3)
valid()
if arg[1] then
    local json=assert(loadfile(arg[1]))()
    doc=json:decode(json:encode(doc))
    assert(geo.validated_project(doc))
end
local nextPlan=plan(19)
local moved,why=geo.migrate(doc,nextPlan)
assert(moved,why)
e={layers=layers.open(moved),layer=2}
assert(e.layers[2].group==1 and e.layers[2].blend=='screen')
assert(e.layers[3].locked and e.layers[3].group_hidden and not e.layers[3].visible)
assert(layers.composite(e,'0:0:2x1:floor')==doc.tiles[1][2])
edit('group_visible',true)
assert(layers.composite(e,'0:0:2x1:floor')==mixed)
assert(not e.layers[3].group_hidden and not e.layers[3].visible)
local function bad(index,key,v)
    local member=doc.stack[index]
    local old=member[key]
    member[key]=v
    assert(not geo.validated_project(doc) and not geo.migrate(doc,nextPlan),key)
    member[key]=old
end
for _,v in ipairs{0,5,2.5,false,'4',{}} do bad(2,'group',v) end
bad(2,'group',nil)
bad(3,'group_hidden',false)
bad(2,'group_hidden',1)
bad(1,'group_hidden',true)
for _,v in ipairs{'','normal ',false,{},1} do bad(2,'blend',v) end
assert(geo.validated_project(doc))
-- Removing the last custom attributes must emit a plain 0.43 document.
e={layers=layers.open(doc),layer=3}
e.layers[3].locked=false
edit('group',0)
e.layer=2
edit('group',0)
edit('blend','normal')
e.layers[2].name=nil
e.layer=1
edit('group',0)
valid()
assert(not doc.stack and #doc.layers==3)
doc.layers[2].group=2
assert(not geo.validated_project(doc))
print('PASS grouped visibility, lock, undo, stale composites, resize, stack checks and '..count..' blend cases')

