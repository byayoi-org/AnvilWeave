-- No game required. Simulate a shifted / scaled viewport and shared HUD.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local loaded={}
local function module(id)
    local name=id:match('[^/]+$')
    if loaded[name] then return loaded[name] end
    local env=setmetatable({reqscript=module},{__index=_G})
    loaded[name]=env
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local site,work,layers=module('onsite'),module('workbench'),module('layers')
local v={x1=10,x2=60,y1=15,y2=40,left=8,top=9,cols=64,z=2,cell_w=8,cell_h=12,
    ox=3-8*8,oy=2-9*12,revealed=function(x,y,z)return x~=22 and z==2 end}
local mask={[(20-9)*64+24-8]=true}
local s={id='0:0',u=10,v=10,z=0,w=9,h=1,x=0,y=0,rows={'#oooooo+#'}}
local e={origin={x=10,y=10,z=2},list={s},s=s,n=1,byId={['0:0']=s},page='direct',
    scale=1.2,layers=layers.open{tiles={}},count=0,layer=1,shared={},ink='ink',tool='Paint'}
e.tiles=e.layers[1].tiles
function e:finish() if self.drag then self.undo=work.finish(self);self.gate=nil end end
function e:press(kind,x,y,right)work.begin(self,kind,x,y,right)end
local function point(x,y)return (v.ox+x*8+4)/e.scale,(v.oy+y*12+6)/e.scale end
local x,y=point(20,20)
assert(site.point(e,v,mask,x,y)==1)
assert(not site.point(e,v,mask,point(22,20)))
assert(not site.point(e,v,mask,point(24,20)))
assert(not site.point(e,v,mask,point(20,16)))
assert(not site.point(e,nil,'ui',0,0))
site.begin(e,v,mask,x,y,false)
site.move(e,v,mask,false,point(28,20))
assert(e.count==6 and #e.undo==6)
for _,i in ipairs{2,4,7} do assert(not e.tiles['0:0:'..i..'x0:floor']) end
assert(e.tiles['0:0:8x0:wall'])
local key='0:0:1x0:floor'
local set=work.matching(e,key,'next',false)
assert(#set==4 and #work.matching(e,key,'ink',true)==0)
e.tiles['1:0:1x0:floor']='ink';e.count=e.count+1
assert(#work.matching(e,key,'next',true)==5 and #work.matching(e,key,'next',false)==4)
local undo=assert(work.apply(e,set))
assert(e.tiles[key]=='next' and e.tiles['0:0:8x0:wall']=='ink')
assert(work.apply(e,undo) and e.tiles[key]=='ink')
local inactive=e.layers[3]
inactive.visible=false
for i=1,505 do inactive.tiles['else'..i]='X' end
assert(layers.count(e)==512)
assert(not work.apply(e,{{e.tiles,'extra','new'}}))
assert(work.apply(e,{{e.tiles,'else1','new'}}) and layers.count(e)==512)
print('PASS map transform, protected stroke, hidden cells, door, scoped replacement, undo, union of layers')
