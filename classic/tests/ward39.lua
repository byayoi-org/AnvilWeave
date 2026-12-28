-- No game process needed. Exercise real survey, parser and incremental
-- projection at the 32 x 32 x 4 limit, with asymmetric floor setbacks.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,_,clear=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
world.frame_counter,world.buildings.all=0,{}
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
function buildings.all()return world.buildings.all end
function map.dimensions()return 160,160,6 end
local blocks={}
function map.tile_block(x,y,z)
    local id=z*100+x//16*10+y//16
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
for _,file in ipairs{'wind','district','ward','keep'}do
    local scope=setmetatable({reqscript=script},{__index=host})
    assert(loadfile(dir..'/../'..file..'.lua','t',scope))()
    modules[file]=scope
end
local keep,ward=modules.keep,modules.ward
local index={}
df.construction={get_vector=function()return index end}
local function box(x1,y1,x2,y2,z)
    for x=x1,x2 do for y=y1,y2 do
        if x==x1 or x==x2 or y==y1 or y==y2 then
            set(x,y,z,14);index[#index+1]={pos={x=x,y=y,z=z}}
        end
    end end
end
local rules={}
local function bind(part,n)
    local name='keep[kind:ward,part:'..part..']'
    assert(keep.parse(name),name)
    rules[name]=n
    return name
end
for i=0,15 do bind('wall,mask:'..i,i);bind('roof,mask:'..i,16+i) end
bind('floor',32)
local spec={format=10,columns=16,rules=rules}
assert(keep.compile(spec))
local east=bind('flag,wind:east',33)
assert(select(2,keep.compile(spec))=='invalid_ward')
bind('flag,wind:west',37);bind('flag,wind:still',41)
for _,bad in ipairs{'wall,mask:01','roof,mask:16','wall','flag,wind:north','floor,mask:0','wall,mask:1,alpha:22'}do
    assert(not keep.parse('keep[kind:ward,part:'..bad..']'))
end
local run=assert(keep.compile(spec))
local t={}
local function step(x1,y1,x2,y2,z,expected)
    local view={x1=x1,y1=y1,x2=x2,y2=y2,z=z}
    local add,remove=run(view)
    for _,id in ipairs(remove or {}) do t[id]=nil end
    for _,p in ipairs(add or {}) do t[p.id]=p end
    local n=0
    for _,p in pairs(t) do
        n=n+1
        assert(p.x>=x1 and p.x<=x2 and p.y>=y1 and p.y<=y2 and p.z==z)
    end
    assert(n==expected,n..' vs '..expected)
    assert(not run(view))
    return #(add or {}),#(remove or {})
end
local function point(x,y,z,pass)
    return assert(t['k'..((pass or 0)<<48|z<<32|x<<16|y)])
end
assert(select(2,keep.scan_fort())=='no_enclosed_floor')
box(0,0,127,127,1)
step(0,0,127,127,1,16385)
local stamp={}
for _,p in pairs(t) do stamp[p.id]=p.index end
for _,x in ipairs{0,1,7,8,15,16,31,32,63,64,95,96,126,127} do
    for _,y in ipairs{0,7,8,31,32,63,64,95,96,126,127} do
        step(x,y,x,y,1,x==63 and y==127 and 2 or 1)
        assert(point(x,y,1).index==stamp[point(x,y,1).id])
    end
end
local fort=assert(keep.scan_fort())
assert(#fort.buildings==1 and fort.width==128 and fort.height==128 and fort.depth==1)
assert(fort.buildings[1].levels[1][2]=='#'..string.rep('o',126)..'#')
assert(fort.buildings[1].x==0 and fort.buildings[1].y==0)
set(63,0,1,1);step(64,64,64,64,1,0)
set(63,0,1,14);step(64,64,64,64,1,1)
-- Wall sharing, independent adjacent walls, and a new wing with a gap.
blocks,index={},{}
box(0,0,6,6,1);box(6,0,12,6,1);box(13,0,19,6,1)
step(0,0,30,7,1,143)
assert(point(6,3,1).index==5 and point(12,3,1).index==7 and point(13,3,1).index==13)
assert(#assert(keep.scan_fort()).buildings==3)
box(19,0,25,6,1);set(22,6,1,1);step(0,0,30,7,1,143)
set(22,6,1,14)
local added,removed=step(0,0,30,7,1,186)
assert(added==43 and removed==0)
local _,o=set(23,4,1,1);o.item=true;step(0,0,30,7,1,185)
o.item=false;step(0,0,30,7,1,186)
local des=set(3,0,1,14);des.hidden=true;step(0,0,30,7,1,143)
des.hidden=false
assert(modules.wind.set_provider('test',function()return -1 end))
step(0,0,30,7,1,186)
assert(point(3,6,1,1).index==37)
assert(modules.wind.set_provider('test',function()return 1 end))
assert(step(0,0,30,7,1,186)==4)
modules.wind.clear_provider()
for x=0,25 do for y=0,6 do set(x,y,2,4) end end
step(0,0,30,7,2,182)
assert(point(12,2,2).index==31)
keep.roof_mode('hide');step(0,0,30,7,2,0);keep.roof_mode('auto')
for z=2,4 do box(0,0,6,6,z) end
local saved=assert(keep.scan_fort())
assert(#saved.buildings==4 and saved.depth==4 and #saved.buildings[1].levels==4)
-- An upper floor bridging two equal rooms must not arbitrarily join one.
blocks,index={},{}
box(2,2,6,6,1);box(6,2,10,6,1);box(2,2,10,6,2)
assert(#assert(keep.scan_fort()).buildings==3)
-- Adjacent exact sectors opt in, old strict outlines still reject a branch.
blocks,index={},{}
box(0,0,2,2,1);box(2,0,4,2,1);box(5,0,7,2,1)
for _,opt in ipairs{'',',split:1'} do
    local name='keep[kind:sector,group:0,level:1,at:0x0,size:3x3,shape:55954'..opt..']'
    local draw=assert(keep.compile{format=10,columns=3,rules={[name]=0}})
    local out=draw{x1=0,y1=0,x2=7,y2=2,z=1}
    assert(#(out or {})==(opt=='' and 0 or 24))
end
assert(not keep.parse('keep[kind:sector,group:0,level:1,at:0x0,size:3x3,shape:55954,split:2]'))
print('PASS ward39 128x128, 154 clips, dense joins, independent growth, four levels, split opt-in, wind delta')
