-- No game, renderer or filesystem writes. Optional DFHack JSON codec path.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local modules={}
local function module(path)
    local name=path:match('[^/]+$')
    if not modules[name] then
        local env=setmetatable({reqscript=module},{__index=_G})
        assert(loadfile(dir..'/../'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local layers,brush,geometry=module('layers'),module('brush'),module('rebind')
local function layout(width,height,x)
    local rows={}
    for y=1,height do
        rows[y]=(y==1 or y==height) and ('#'):rep(width) or '#'..('o'):rep(width-2)..'#'
    end
    return {format='aw-fort-1',width=width,height=height,depth=1,
        buildings={{x=0,y=0,z=0,width=width,height=height,levels={rows}}},
        anchor={site='1234567890abcdef',x=x,y=32,z=4}}
end
local function project(plan)
    return {format='aw-fort-project-1',layout=plan,zones={},tiles={},
        base={id='aw_studio',theme='vault',color='#d34443',trim=true,flags=true}}
end
local function copy(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function rgba(r,g,b,a)
    return brush.encode(string.char(r,g,b,a):rep(96))
end
local red,blue,green=rgba(255,0,0,255),rgba(0,0,255,255),rgba(0,255,0,255)
local wall,floor='0:0:2x0:wall','0:0:1x1:floor'
local doc=project(layout(7,7,30))
doc.tiles={{wall,red}}
local e={layers=layers.open(doc),layer=1}
local function current() return e.layers[e.layer] end
local function edit(op,arg)
    local before={layers=e.layers,layer=e.layer}
    local next,index=layers.edit(e,op,arg)
    assert(next,index)
    assert(before.layers==e.layers and before.layer==e.layer and next~=e.layers)
    e.layers,e.layer=next,index
    return before
end
local function reject(op,arg,why)
    local out,err=layers.edit(e,op,arg)
    assert(not out and err==why,err)
end
assert(#e.layers==3 and not current().locked)
reject('down',nil,'layer_edge')
reject('unknown',nil,'invalid_layer')
for _,name in ipairs{'','  ','\0','\t','\n','\255','\237\160\128','abc\u{202e}','\u{3000}',('名'):rep(17)} do
    reject('rename',name,'invalid_name')
end
local prev=edit('rename','石墙')
assert(current().name=='石墙' and prev.layers[1].name==nil)
assert(current().tiles==prev.layers[1].tiles)
reject('rename','石墙','unchanged')
current().locked=true
for _,op in ipairs{'delete','rename','up','down'} do reject(op,'x','locked_layer') end
local old=edit('duplicate')
assert(e.layer==2 and #e.layers==4 and not current().locked and current().name=='石墙 2')
assert(current().tiles[wall]==red and current().tiles~=old.layers[1].tiles)
current().tiles[wall]=blue
assert(old.layers[1].tiles[wall]==red and layers.composite(e,wall)==blue)
local before=edit('down')
assert(e.layer==1 and layers.composite(e,wall)==red and layers.composite(before,wall)==blue)
edit('up')
assert(e.layer==2 and layers.composite(e,wall)==blue)
current().opacity=50
local mixed=rgba(127,0,128,255)
assert(layers.composite(e,wall)==mixed)
edit('add')
assert(e.layer==3 and #e.layers==5 and current().visible and not next(current().tiles))
edit('rename',('层'):rep(16))
current().tiles[floor]=green
current().visible=false
assert(layers.count(e)==2 and not layers.composite(e,floor))
edit('duplicate')
assert(utf8.len(current().name)==16 and not current().visible)
edit('delete')
assert(#e.layers==5 and e.layer==4)
assert(layers.write(e,doc) and #doc.stack==5 and not doc.layers and #doc.tiles==1)
assert(doc.tiles[1][2]==mixed and doc.stack[1].locked)
local flat=assert(geometry.validated_project(doc))
assert(not flat.layers and not flat.stack and flat.tiles[1][2]==mixed)
if arg[1] then
    local json=assert(loadfile(arg[1]))()
    doc=json:decode(json:encode(doc))
    assert(geometry.validated_project(doc))
end
local nextPlan=layout(10,7,27)
local moved,why,stats=geometry.migrate(doc,nextPlan)
assert(moved and stats.moved==2 and stats.skipped==0,why)
assert(not moved.layers and moved.stack[1].locked and moved.stack[1].name=='石墙')
local restored={layers=layers.open(moved)}
assert(#restored.layers==5 and restored.layers[3].tiles['0:0:4x1:floor']==green)
assert(not restored.layers[3].visible and restored.layers[2].opacity==50)
assert(layers.composite(restored,'0:0:5x0:wall')==mixed)
for _,modify in ipairs{
    function(d)d.stack={} end,
    function(d)d.stack[2]=nil end,
    function(d)d.layers=copy(d.stack) end,
    function(d)d.stack[1].locked=1 end,
    function(d)d.stack[1].locked=nil end,
    function(d)d.stack[1].name=false end,
    function(d)d.stack[1].name='\u{202e}' end,
    function(d)d.stack[1].script=true end,
    function(d)d.stack[1].tiles[1][2]=blue end,
    function(d)d.stack[2].opacity=101 end,
    function(d)d.stack[3].visible=true end,
    function(d)d.tiles[1][2]=green end,
    function(d)for i=6,9 do d.stack[i]=copy(d.stack[4]) end end,
} do
    local bad=copy(doc)
    modify(bad)
    assert(not geometry.validated_project(bad) and not geometry.migrate(bad,nextPlan))
end
local blank=project(layout(26,26,0))
e.layers,e.layer=layers.open(blank),1
edit('delete');edit('delete')
reject('delete',nil,'last_layer')
assert(layers.write(e,blank) and #blank.stack==1 and geometry.validated_project(blank))
edit('add');edit('add')
assert(layers.write(e,blank) and not blank.stack and not blank.layers)
for i=1,5 do edit('add') end
reject('add',nil,'layer_limit')
reject('duplicate',nil,'layer_limit')
reject('up',nil,'layer_edge')
for n=0,511 do
    local id=('0:0:%dx%d:floor'):format(1+n%24,1+n//24)
    for _,p in ipairs(e.layers) do p.tiles[id]=red end
end
assert(layers.write(e,blank) and #blank.stack==8 and #blank.tiles==512)
assert(geometry.validated_project(blank))
current().visible=false
current().tiles['0:0:24x24:floor']=green
local ok,err=layers.write(e,blank)
assert(not ok and err=='too_many_tiles' and blank.stack[8].visible)
print('PASS custom stacks: 1..8 layers, label, lock, independent copy, order and undo, 512 positions, resize and malformed data')
