-- Lua 5.3, isolated native-object doubles. No DF installation needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function module(name,api)
    local m=setmetatable(api or {},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    return m
end
local tile,blocks,miss={},0,false
local W,H=35,36
local calls,checked,hidden_reads=0,0,0
local function id(x,y) return x*32768+y end
local function install(b)
    for x=b.x1,b.x2 do
        for y=b.y1,b.y2 do tile[id(x,y)]={object=b,building=2,hidden=false} end
    end
end
local types=setmetatable({
    Workshop=0,[0]='Workshop',Furnace=1,[1]='Furnace',
    Civzone=2,[2]='Civzone',Stockpile=3,[3]='Stockpile',NONE=-1,[-1]='NONE',
},{__index=function() error('bad enum') end})
local refs=setmetatable({},{__mode='v'})
local host={dimensions=function() return W,H,5 end}
function host.tile_block(x,y,z)
    blocks=blocks+1
    assert(x>=0 and y>=0 and x<W and y<H and z>=0 and z<5)
    if miss then return end
    local b={designation={},occupancy={}}
    refs[1]=b
    for i=0,15 do
        local d,t={},{}
        b.designation[i],b.occupancy[i]=d,t
        for j=0,15 do
            local cell=tile[id(x+i,y+j)] or {hidden=false,building=0}
            d[j]=cell
            if cell.hidden then
                t[j]=setmetatable({},{__index=function()
                    hidden_reads=hidden_reads+1
                    error('hidden occupancy')
                end})
            else t[j]=cell end
        end
    end
    return b
end
local structures={
    all=function()error('global enumeration')end,
    at=function(x,y,z)
        calls=calls+1
        local c=assert(tile[id(x,y)])
        assert(not c.hidden and c.building>0)
        if c.fail then error('transient host error') end
        return c.object
    end,
    kind=function(b)return b.kind end,
    complete=function(b)return b.done end,
    is_actual=function(b)return b.real end,
    contains=function(b,x,y)
        checked=checked+1
        return not tile[id(x,y)].hole
    end,
}
local buildings=module('buildings',{df={building_type=types},reqscript=function(path)
    if path=='internal/anvilweave/hosts' then return host end
    assert(path=='internal/anvilweave/host-buildings')
    return structures
end})
local manifest=module('manifest')
local function header(w,h)
    return '\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',w*16,h*16)..string.rep('\0',9)
end
local cfg=[[
format=4
opacity=170
layer=-2
building.any[size:3x3]=0
building.Workshop[size:3x3]=5
]]
local spec=assert(manifest.parse(cfg,'stone'))
assert(spec.buildings==2)
local function bounds(w,h)
    local n,reason=manifest.check_image(spec,header(w,h))
    assert(not n and reason=='rectangle_bounds')
end
bounds(7,3)
bounds(8,2)
assert(manifest.check_image(spec,header(8,3))==24)
local paint=assert(buildings.compile(spec))
for _,k in ipairs{'Workshop','workshop','NOPE','Civzone','Stockpile','NONE'} do
    local key='building.'..k..'[size:3x3]'
    local fn,why,which=buildings.compile{format=4,columns=8,rules={[key]=0}}
    if k=='Workshop' then assert(fn) else assert(not fn and why=='unknown_rule' and which==key) end
end
for _,k in ipairs{'building','building.any','building.any[size:3x0]','building.any[size:2x33]',
                   'building.any[size:32x1]','building.any[size:1x2,season:winter]'} do
    assert(not buildings.compile{format=4,columns=8,rules={[k]=0}})
end
assert(not buildings.compile{format=3,columns=8,rules=spec.rules})
local _,why,bad=buildings.compile{format=4,columns=8,rules={x=1,y=1},lines={x=21,y=10}}
assert(why=='unknown_rule' and bad=='y')

local v={x1=10,x2=23,y1=10,y2=23,z=2}
local b={id=0,kind=0,real=true,done=true,x1=15,x2=17,y1=15,y2=17,z=2}
install(b)
local registry={}
local function delta(n,r)
    local add,remove=paint(v)
    if n==0 and r==0 then assert(not add and not remove);return end
    assert(#add==n and #remove==r)
    for _,k in ipairs(remove) do assert(registry[k]);registry[k]=nil end
    for _,t in ipairs(add) do
        assert(t.id==id(t.x,t.y) and t.z==v.z and t.atlas=='art' and t.layer==-2 and t.opacity==170)
        assert(t.x>=v.x1 and t.x<=v.x2 and t.y>=v.y1 and t.y<=v.y2)
        registry[t.id]=t.index
    end
end
delta(9,0)
assert(blocks==4 and calls==9 and checked==9)
for x=15,17 do for y=15,17 do assert(registry[id(x,y)]==5+(x-15)+(y-15)*8) end end
delta(0,0)
v.x1,v.y1=16,16
delta(0,5)
assert(registry[id(16,16)]==14 and registry[id(17,17)]==23)
v.x1,v.y1=10,10
delta(5,0)
local center=tile[id(16,16)]
center.hidden=true
delta(0,1)
assert(not registry[id(16,16)] and hidden_reads==0)
center.hidden,center.hole=false,true
delta(0,0)
center.hole=false
delta(1,0)
center.building=0
delta(0,1)
center.building=2
delta(1,0)
center.fail=true
assert(not pcall(paint,v))
center.fail=false
delta(0,0)
b.kind=1
delta(9,0)
assert(registry[id(15,15)]==0 and registry[id(17,17)]==18)
for _,k in ipairs{2,3} do b.kind=k;delta(0,k==2 and 9 or 0) end
b.kind,b.done=0,false
delta(0,0)
b.done,b.real=true,false
delta(0,0)
b.real=true
delta(9,0)
miss=true
delta(0,9)
miss=false
delta(9,0)
v.z=3
delta(0,9)
b.z=3
delta(9,0)
v.z,b.z=1,1
delta(9,0)
b.x2=18
delta(0,9)
b.x2=17
delta(9,0)
tile={}
delta(0,9)
refs[2]=b
center,b=nil,nil
collectgarbage('collect')
assert(not refs[1] and not refs[2])
-- Clipped viewport and partial map blocks at the southeast corner.
install{id=2,real=true,done=true,x1=32,x2=34,y1=33,y2=35,z=1,kind=0}
v.x1,v.y1,v.x2,v.y2=33,34,200,200
delta(4,0)
assert(registry[id(34,35)]==23)
v.z=-1
delta(0,4)
W,H=1024,1024
v.z,v.x2,v.y2=1,820,820
assert(not pcall(paint,v))
print('PASS whole buildings, typed priority, 4 blocks, holes, clipping, host errors, teardown and bounds')
