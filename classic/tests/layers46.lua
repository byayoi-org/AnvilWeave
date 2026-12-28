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
local function stroke(x,y,u,v,erase)
    local _,reason=work.begin(e,'tile',x,y,erase)
    assert(e.drag,reason)
    work.move(e,u,v)
    return work.finish(e)
end
local function valid()
    assert(layers.write(e,doc))
    assert(geo.validated_project(doc))
end
local function alpha(value) return string.char(value):rep(96) end
local white,black=alpha(255),alpha(0)
local key,nextkey='0:0:1x1:floor','0:0:2x1:floor'
local raw=('\129\128\127\151'):rep(96)
local source=brush.encode(raw)
select(1)
e.tiles[key]=source;e.count=1
valid()
assert(not doc.stack and not doc.layers and doc.tiles[1][2]==source)
assert(layers.mask_read(current(),key)==white)
local bytes={}
for n=1,96 do bytes[n]=string.char(42,43,44,((n-1)*255)//95) end
local stamp=table.concat(bytes)
local gradient=layers.mask_value(stamp)
assert(layers.mask_value(gradient)==gradient and #gradient==96)
for i=1,96 do assert(gradient:byte(i)==stamp:byte(i*4)) end
for _,value in ipairs{true,false,{},1.5,-1,256,'',('x'):rep(95),('x'):rep(385)} do
    assert(not layers.mask_value(value))
    reject('mask',{key=key,value=value},'invalid_mask')
end
reject('mask_enabled',1,'invalid_mask')
reject('mask',{key='bad',value=0},'invalid_mask')
reject('mask_clear',nil,'unchanged')
local baseline=edit('mask',{key=key,value=stamp})
assert(not next(baseline[1].mask) and layers.mask_read(current(),key)==gradient)
local function check(invert)
    local out=assert(brush.pixels(layers.composite(e,key)))
    for i=1,96 do
        local a=gradient:byte(i)
        if invert then a=255-a end
        local expected=math.floor(151*current().opacity/100*a/255+.500000001)
        assert(out:byte(i*4)==expected)
        assert(out:sub(i*4-3,i*4-1)==raw:sub(i*4-3,i*4-1))
    end
    assert(current().tiles[key]==source)
end
check(false)
current().opacity=61
check(false)
edit('mask_invert');check(true)
assert(layers.mask_read(current(),nextkey)==black)
edit('mask_enabled',false)
reject('mask',{key=key,value=0},'mask_disabled')
assert(layers.mask_read(current(),key)==white)
assert(select(1).mask[key]==gradient)
assert(not work.begin(e,'tile',1,1) and not e.drag)
valid()
local disabled=layers.open(assert(geo.migrate(doc,layout(19))))
assert(disabled[1].mask_disabled and disabled[1].mask_inverted and disabled[1].mask[nextkey]==gradient)
edit('mask_enabled',true);check(true)
edit('mask_invert');current().opacity=100
edit('mask',{key=nextkey,value=125})
valid()
assert(doc.stack[1].mask and #doc.stack[1].mask==2 and #doc.tiles==1)
if arg[1] then
    local json=assert(loadfile(arg[1]))()
    doc=json:decode(json:encode(doc))
end
local copied=layers.open(doc)
assert(copied[1].mask[key]==gradient and copied[1].mask[nextkey]==alpha(125))
local moved,err,stats=geo.migrate(doc,layout(19))
assert(moved and stats.moved==2 and stats.skipped==0,err)
local new=layers.open(moved)
assert(new[1].mask[nextkey]==gradient and new[1].mask['0:0:3x1:floor']==alpha(125))
assert(layers.composite({layers=new},nextkey)==doc.tiles[1][2])
local smaller,_,lost=geo.migrate(doc,layout(21))
assert(smaller and lost.moved==1 and lost.skipped==1 and #smaller.tiles==0)
assert(layers.open(smaller)[1].mask[key]==alpha(125))
local function bad(t,k,value)
    local old=t[k];t[k]=value
    assert(not geo.validated_project(doc) and not geo.migrate(doc,layout(21)),k)
    t[k]=old
end
local plane=doc.stack[1]
for _,v in ipairs{true,'f',('ff'):rep(95),('zz'):rep(96),('FF'):rep(96),('00'):rep(96)} do
    bad(plane.mask[1],2,v)
end
bad(plane.mask[1],1,nextkey)
bad(plane.mask[1],1,'0:0:1x1:wall')
bad(plane,'mask_disabled',1)
bad(plane,'mask_inverted',{})
bad(plane,'mask_inverted',true)
bad(plane,'mask',false)
assert(geo.validated_project(doc))
edit('duplicate')
assert(current().mask~=e.layers[1].mask and current().mask[key]==gradient)
current().locked=true
for _,op in ipairs{'mask','mask_clear','mask_enabled','mask_invert'} do reject(op,nil,'locked_layer') end
current().locked=false
for _,mode in ipairs{'normal','screen','multiply','overlay'} do
    current().blend=mode
    current().mask[key]=black
    assert(layers.composite(e,key)==doc.tiles[1][2])
    current().mask[key]=gradient
    assert(layers.composite(e,key)~=doc.tiles[1][2])
end
edit('delete')
select(1)
edit('mask_clear');valid()
assert(not doc.stack and not doc.layers and doc.tiles[1][2]==source)
e.maskInk=stamp
e.gate=function(x,y) return x~=2 end
local undo,msg,n=stroke(1,1,3,1)
assert(n==2 and msg=='painted' and not current().mask[nextkey])
assert(e.count==1 and layers.count(e)==2)
local redo=work.apply(e,undo)
assert(not next(current().mask) and layers.count(e)==1)
work.apply(e,redo)
e.gate=nil
assert(current().mask[key]==gradient)
e.tool='Box'
local _,copied_msg,amount=stroke(1,1,3,1)
assert(copied_msg=='copied' and amount==2 and e.tool=='Paste')
local rows=assert(work.begin(e,'tile',4,1))
local reverse=assert(work.apply(e,rows))
assert(e.tiles['0:0:4x1:floor']==source and current().mask['0:0:4x1:floor']==gradient)
assert(not e.tiles['0:0:6x1:floor'] and current().mask['0:0:6x1:floor']==gradient)
assert(e.count==2 and layers.count(e)==4)
work.apply(e,reverse)
assert(e.count==1 and layers.count(e)==2)
work.apply(e,rows)
e.tool='Mask'
stroke(1,1,3,1,true)
assert(e.count==2 and not current().mask[key] and layers.composite(e,key)==source)
edit('mask_clear')
for i=0,510 do
    current().mask[('0:0:%dx%d:floor'):format(1+i%28,1+i//28)]=black
end
assert(layers.count(e)==511)
e.maskInk=100
local no,why=stroke(1,25,2,25)
assert(not no and why=='too_many_tiles' and layers.count(e)==511 and e.count==2)
assert(not current().mask['0:0:1x25:wall'])
stroke(1,25,1,25)
assert(layers.count(e)==512)
reject('mask',{key='0:0:2x25:wall',value=13},'too_many_tiles')
local overflow='0:0:15x24:floor'
no,why=work.apply(e,{{e.tiles,overflow,source},{current().mask,overflow,black}})
assert(not no and why=='too_many_tiles' and not e.tiles[overflow] and not current().mask[overflow])
e.tool='Paint';e.ink=source
stroke(2,1,2,1)
assert(e.count==3 and e.tiles[nextkey]==source and layers.count(e)==512)
valid()
current().mask[overflow]=black
local old=doc.stack
no,why=layers.write(e,doc)
assert(not no and why=='too_many_tiles' and doc.stack==old and geo.validated_project(doc))
print('PASS mask: 96 alpha samples, opacity, four blends, disable, inversion, copy, undo, guard, migration, 512-tile atomic rollback')
