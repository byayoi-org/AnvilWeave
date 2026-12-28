-- No game process needed. Exercise real survey, parser and incremental
-- projection at the 32 x 32 x 4 limit, with asymmetric floor setbacks.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,_,clear=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
world.frame_counter,world.buildings.all=0,{}
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
function buildings.all()return world.buildings.all end
function map.dimensions()return 32,32,6 end
local blocks={}
function map.tile_block(x,y,z)
    local id=z*4+x//16*2+y//16
    if not blocks[id] then
        local b={tiletype={},designation={},occupancy={}}
        for i=0,15 do
            b.tiletype[i],b.designation[i],b.occupancy[i]={},{},{}
            for j=0,15 do
                b.tiletype[i][j]=z==5 and 4 or 1
                b.designation[i][j]={hidden=false,flow_size=0,outside=true}
                b.occupancy[i][j]={building=0,item=false}
            end
        end
        blocks[id]=b
    end
    return blocks[id]
end
local function set(x,y,z,n)
    local b=map.tile_block(x,y,z)
    b.tiletype[x%16][y%16]=n
    return b.designation[x%16][y%16],b.occupancy[x%16][y%16]
end
local modules,weather={}, {east_1=true,east_2=false,west_1=false,west_2=false}
local time=150
function map.region_biome()return {wind=weather}end
local function script(name)
    local mod=modules[name:match('[^/]+$')]
    if mod then return mod end
    return host.reqscript(name)
end
modules['host-time']={year_tick=function()return time end}
modules['host-site']={current=function()return {pos={x=1,y=2}} end}
for _,file in ipairs{'wind','district','keep'}do
    local scope=setmetatable({reqscript=script},{__index=host})
    assert(loadfile(dir..'/../'..file..'.lua','t',scope))()
    modules[file]=scope
end
local keep=modules.keep
local function code(x,y,z)
    local bound=32-(z-1)*2
    if x>=bound or y>=bound then return 0 end
    if x==0 or y==0 or x==bound-1 or y==bound-1 then return 1 end
    return 2
end
local rules={}
local function bind(body,n)
    local k='keep[kind:'..body..']'
    assert(keep.parse(k),k)
    rules[k]=n
    return k
end
local function two(x,y,z)
    return ('%x'):format(4*code(x,y,z)+code(x+1,y,z))
end
for z=1,4 do
    for x=0,31 do for y=0,31 do if code(x,y,z)==1 then set(x,y,z,14) end end end
    for x=0,31,8 do for y=0,31,8 do
        local hex=''
        for j=y,y+7 do for i=x,x+7,2 do hex=hex..two(i,j,z)end end
        bind(('sector,group:0,level:%d,at:%dx%d,size:8x8,shape:%s'):format(z,x,y,hex),
            (z-1)*1024+y*32+x)
    end end
end
bind('ridge,group:0,size:32x32',4096)
local function flag(wind,n)
    return bind('vane,group:0,level:1,at:8x0,wind:'..wind,n)
end
local east=flag('east',5200)
flag('west',5201);flag('still',5202)
local spec={format=10,columns=32,rules=rules,layer=7}
local run=assert(keep.compile(spec))
local plan=assert(keep.inspect_layout(0,0,1,32,32,4))
assert(plan.format=='aw-layout-1' and #plan.levels==4 and plan.width==32 and plan.height==32)
for z,rows in ipairs(plan.levels)do
    for j,line in ipairs(rows)do for i=1,32 do
        local n=code(i-1,j-1,z)
        assert(line:sub(i,i)==('.#o'):sub(n+1,n+1))
    end end
end
assert(select(2,keep.inspect_layout(0,0,1,31,32,4))=='cut_wall')
assert(select(2,keep.inspect_layout(1,1,1,32,32,4))=='out_of_map')
assert(select(2,keep.inspect_layout(1,1,1,31,32,5))=='invalid_area')
assert(select(2,keep.inspect_layout(0,0,5,32,32,1))=='no_enclosed_floor')
local view={x1=0,y1=0,x2=31,y2=31,z=1}
local current,checks={},0
local function check(count,flag,changes)
    local add,drop=run(view)
    for _,id in ipairs(drop or {}) do assert(current[id]);current[id]=nil end
    if changes then assert(#(add or {})==changes)end
    for _,p in ipairs(add or {}) do current[p.id]=p end
    local n=0
    for _,p in pairs(current)do
        n=n+1
        assert(p.z==view.z and p.layer==7)
        if p.keep_pass==1 then assert(p.x==8 and p.y==0 and p.index==flag)
        else
            assert(p.index==(view.z-1)*1024+p.y*32+p.x)
            assert(p.opacity==((view.z==5 or code(p.x,p.y,p.z)==1) and 255 or 100))
        end
    end
    assert(n==count,'got '..n..' expected '..count)
    assert(not run(view),'redundant update')
    checks=checks+1
end
check(1025,5200)
weather.east_1,weather.west_1=false,true;check(1025,5201,1)
time=0;check(1025,5202,1)
time=nil;check(1025,5202,0)
time=150;weather=nil;check(1025,5200,1)
for z=1,5 do
    view.z=z
    for _,x in ipairs{0,7,8,15,16,23,24,31} do
        for _,y in ipairs{0,7,8,15,16,23,24,31} do
            view.x1,view.x2,view.y1,view.y2=x,x,y,y
            check(z==1 and x==8 and y==0 and 2 or code(x,y,math.min(z,4))>0 and 1 or 0,5200)
        end
    end
end
view={x1=0,x2=31,y1=0,y2=31,z=5}
check(676)
keep.roof_mode('hide');check(0);keep.roof_mode('auto');check(676)
local _,o=set(8,8,5,4);o.item=true;check(675);o.item=false;check(676)
set(31,31,1,1);check(0)
set(31,31,1,14);check(676)
view.z=1;check(1025,5200)
local d=set(25,25,4,14);d.hidden=true;check(0);d.hidden=false;check(1025,5200)
set(26,25,4,14);check(0)
set(26,25,4,1);check(1025,5200)
rules[east]=nil
assert(select(2,keep.compile(spec))=='invalid_district')
for _,bad in ipairs{
 'sector,group:0,level:0,at:0x0,size:1x1,shape:4',
 'sector,group:8,level:1,at:0x0,size:1x1,shape:4',
 'sector,group:0,level:1,at:1x0,size:1x1,shape:4',
 'sector,group:0,level:1,at:0x0,size:1x1,shape:5',
 'sector,group:0,level:1,at:0x0,size:1x1,shape:c',
 'ridge,group:0,size:33x32','vane,group:0,level:1,at:0x0,wind:up',
} do assert(not keep.parse('keep[kind:'..bad..']'))end
print(('PASS district38 survey and 32x32x4 sectors, wind, %d incremental checks'):format(checks))
