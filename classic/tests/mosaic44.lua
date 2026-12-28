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
local site,work,layers,mosaic=module('onsite'),module('workbench'),module('layers'),module('mosaic')
local s={id='0:0',u=10,v=10,z=0,w=7,h=3,x=0,y=0,rows={'oooooo+','ooooooo','o#ooooo'}}
local e={origin={x=10,y=10,z=2},list={s},s=s,n=1,byId={['0:0']=s},page='direct',
    scale=1.25,layers=layers.open{tiles={}},count=0,layer=1,shared={},tool='Paint',
    x=3,y=1,zones={},motif={w=2,h=2,'a','b','c','d'}}
e.tiles=e.layers[1].tiles
local function put(x,y) return work.begin(e,'tile',x,y) end
assert(not put(5,0) and not put(0,1) and not put(6,1))
e.gate=function(x,y) return x~=2 or y~=1 end
assert(not put(1,0))
e.gate=nil
local undo=assert(work.apply(e,put(1,0)))
assert(#undo==4 and e.tiles['0:0:2x1:floor']=='d')
e.tool='Box';put(2,1);work.move(e,1,0);work.finish(e)
local m=mosaic.clipped(e.clip)
assert(m.w==2 and m.h==2 and table.concat(m)=='abcd')
e.clip[4]=nil
assert(not mosaic.clipped(e.clip))
assert(work.apply(e,undo) and e.count==0)
e.tool='Pave';put(6,1);work.move(e,0,1);work.move(e,5,1)
undo=assert(work.finish(e))
assert(#undo==13 and e.tiles['0:0:1x1:floor']=='b' and e.tiles['0:0:4x2:floor']=='c')
assert(work.apply(e,undo) and e.count==0)
for i=1,510 do e.layers[3].tiles['hidden'..i]='X' end
e.layers[3].visible=false
put(1,0);work.move(e,4,0)
local result,why=work.finish(e)
assert(not result and why=='too_many_tiles' and e.count==0 and not next(e.tiles))
e.layers[3].tiles={}
e.tool='Fill'
local fill=put(3,1)
assert(#fill==19)
undo=assert(work.apply(e,fill))
assert(e.tiles['0:0:0x0:floor']=='d' and e.tiles['0:0:4x1:floor']=='b')
assert(work.apply(e,undo) and e.count==0)
local v={x1=2,x2=118,y1=2,y2=55,left=1,top=1,cols=125,z=2,cell_w=8,cell_h=12,
    ox=-3,oy=-5,revealed=function(x,y,z)return x~=22 and z==2 end}
local x,y=(v.ox+23*8+4)/e.scale,(v.oy+21*12+6)/e.scale
site.zoom(e,v,{},1,x,y)
local slot
local c={e=e,box=function() end,feature=function(_,l,t,w,h,_,id)
    if id==32 then
        local u,a,b=site.point(e,v,{},l+w/2,t+h/2)
        assert(u==1 and work.cell(s,a,b)=='o')
        if a==3 and b==1 then slot={l+w/2,t+h/2} end
    end
end}
for _,n in ipairs{2,4,8} do
    if n>2 then site.zoom(e,v,{},1) end
    slot=nil
    assert(e.zoom.scale==n and site.draw(c,v,{}) and slot)
    local l,t=table.unpack(slot)
    local function mask(x,y)return {[(y-v.top)*v.cols+x-v.left]=true} end
    assert(not site.point(e,v,mask(23,21),l,t))
    assert(not site.point(e,v,mask((l*e.scale-v.ox)//8,(t*e.scale-v.oy)//12),l,t))
    assert(not site.point(e,v,{},l-8/e.scale*n,t))
    assert(not site.point(e,v,{},0,0))
end
v.z=3
assert(not site.point(e,v,{},table.unpack(slot)))
v.z=2
site.pan(e,v,1,0)
assert(e.zoom.x==24)
site.zoom(e,v,{},0)
assert(not e.zoom and site.point(e,v,{},x,y)==1)
print('PASS indivisible motif, copy, reverse drag, atomic rollback, fill phase, scaled zoom, HUD and z guards')

