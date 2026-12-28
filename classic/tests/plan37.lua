-- The same plan can straddle blocks, contain disconnected wings and include
-- an empty notch. Test every isolated tile against a hand-built footprint.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,mid,clear,place=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
world.frame_counter,world.buildings.all=0,{}
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
function map.dimensions()return 32,32,3 end
function buildings.all()return world.buildings.all end
local blocks={}
function map.tile_block(x,y,z)
    local id=z*4+x//16*2+y//16
    if not blocks[id] then
        local b={tiletype={},designation={},occupancy={}}
        for i=0,15 do
            b.tiletype[i],b.designation[i],b.occupancy[i]={},{},{}
            for j=0,15 do
                b.tiletype[i][j]=z==2 and 4 or 1
                b.designation[i][j]={hidden=false,flow_size=0,outside=true}
                b.occupancy[i][j]={building=0,item=false}
            end
        end
        blocks[id]=b
    end
    return blocks[id]
end
local m=setmetatable({},{__index=host})
assert(loadfile(dir..'/../keep.lua','t',m))()
local hex='ff81ff7ffefffdfffbff07fe007c00f800'
local function name(kind,suffix)
    return 'keep[kind:'..kind..',size:15x9,shape:'..hex..(suffix or '')..']'
end
local a,b,c,d=name('layout'),name('pitch'),name('banner',',at:2x8'),name('banner',',at:12x5')
local spec={format=10,id='fixture37',columns=15,layer=6,rules={[a]=0,[b]=135,[c]=270,[d]=270},
    effects={},rectangles={[a]={w=15,h=9},[b]={w=15,h=9}}}
for _,k in ipairs{c,d} do spec.effects[k]={frames={270,271,272,273},ticks=3} end
assert(m.parse(a).w==15 and not m.parse(d).w and m.parse(d).animated)
assert(m.parse('keep[kind:banner,size:16x16,shape:'..('f'):rep(64)..',at:15x15,alpha:255]'))
for _,bad in ipairs{
    name('banner'),name('banner',',at:2x1'),name('banner',',at:02x8'),name('banner',',at:14x8'),
    name('banner',',at:16x0'),name('layout',',at:0x1'),name('pitch',',level:1'),
    'keep[kind:layout,size:3x3,shape:ff9]', -- nonzero padding
    'keep[kind:layout,size:3x3,shape:FF8]',
    'keep[kind:pitch,size:4x3,shape:777]', -- empty first column
    'keep[kind:layout,size:5x3,shape:e73a]', -- orphan stroke
    'keep[kind:pitch,size:3x3,shape:f78]', -- no interior
    a:gsub(hex,hex..'0')..'',
} do assert(not m.parse(bad),bad) end
local project=assert(m.compile(spec))
local current,checks={},0
local x0,y0=10,12
local function mass(i,j)
    return i>=0 and j>=0 and (i<5 and j<9 or i<9 and j<5 or i>=10 and i<15 and j>=1 and j<=5)
end
local function wall(i,j)
    if not mass(i,j) then return false end
    for u=i-1,i+1 do for v=j-1,j+1 do if not mass(u,v) then return true end end end
    return false
end
local function tile(i,j,value,z)
    local x,y=x0+i,y0+j
    local block=map.tile_block(x,y,z or 1)
    if value then block.tiletype[x%16][y%16]=value end
    return block.occupancy[x%16][y%16],block.designation[x%16][y%16]
end
local v={x1=0,x2=31,y1=0,y2=31,z=1}
local function update(count)
    local added,removed=project(v)
    for _,id in ipairs(removed or {}) do assert(current[id]);current[id]=nil end
    for _,p in ipairs(added or {}) do
        assert(not current[p.id] or current[p.id].index~=p.index or current[p.id].opacity~=p.opacity)
        current[p.id]=p
    end
    local total=0
    for _,p in pairs(current) do
        total=total+1
        local i,j=p.x-x0,p.y-y0
        assert(p.z==v.z and p.x>=v.x1 and p.x<=v.x2 and p.y>=v.y1 and p.y<=v.y2 and mass(i,j))
        if p.keep_pass==0 then
            assert(p.index==(p.z==1 and 0 or 135)+i+15*j)
            assert(p.opacity==((p.z==2 or wall(i,j)) and 255 or 100))
        else
            assert(p.keep_pass==1 and p.z==1 and p.index==270 and (i==2 and j==8 or i==12 and j==5))
        end
    end
    assert(total==count,checks..' actual '..total..' expected '..count)
    local a,r=project(v)
    assert(not a and not r,'unstable')
    checks=checks+1
end
for i=0,14 do for j=0,8 do if wall(i,j) then tile(i,j,14) end end end
update(92)
for z=1,2 do
    v.z=z
    for i=-1,15 do for j=-1,9 do
        v.x1,v.x2,v.y1,v.y2=x0+i,x0+i,y0+j,y0+j
        update(mass(i,j) and ((z==1 and (i==2 and j==8 or i==12 and j==5)) and 2 or 1) or 0)
    end end
end
v={x1=0,x2=31,y1=0,y2=31,z=1}
for i=0,14 do for j=0,8 do
    local present=wall(i,j)
    tile(i,j,present and 1 or 14)
    update(0); v.z=2;update(0);v.z=1
    tile(i,j,present and 14 or 1)
    update(92)
end end
tile(15,3,14);update(0)
tile(15,3,1);update(92)
local _,des=tile(12,1)
des.hidden=true;update(0);des.hidden=false;update(92)
v.z=2;update(90)
m.roof_mode('hide');update(0)
m.roof_mode('auto');update(90)
local occ,flags=tile(12,3,nil,2)
occ.item=true;update(89);occ.item=false;update(90)
flags.outside=false;update(89);flags.outside=true;update(90)
flags.flow_size=1;update(89);flags.flow_size=0;update(90)
world.units.active={{pos={x=x0+12,y=y0+3,z=2},flags1={caged=false}}};update(89)
world.units.active={};update(90)
world.event.fires={{pos={x=x0+2,y=y0+8,z=1},timer=1}};update(0)
world.event.fires={};update(90)
local patterns=setmetatable({reqscript=function()return {tick=function()return world.frame_counter end} end},{__index=_G})
assert(loadfile(dir..'/../patterns.lua','t',patterns))()
local selectors,wrap,track=patterns.prepare(spec,spec.rules)
spec.selectors=assert(selectors)
local animated=wrap(assert(m.compile(spec)))
v={x1=x0+2,x2=x0+2,y1=y0+8,y2=y0+8,z=1}
local scene={layers={}}
for _,p in ipairs(assert(animated(v))) do
    scene.layers[p.keep_pass]=string.pack('<I4I4I2I2',0,0,p.index,p.opacity)
end
for tick=0,24 do
    world.frame_counter=tick
    local layers=assert(track.apply(scene))
    assert(string.unpack('<I2',layers[0],9)==122)
    assert(string.unpack('<I2',layers[1],9)==270+tick//3%4)
    assert(not animated(v))
end
print(('PASS plan37 simulated host, %d incremental checks, 25 palette ticks'):format(checks))
-- An actual courtyard has both an exterior and an interior wall.
-- A second plan can match a different orientation at a world edge.
local function encode(rows)
    local bits=table.concat(rows)
    return ((bits..('0'):rep((-#bits)%4)):gsub('....',function(q)return ('%x'):format(tonumber(q,2)) end))
end
local function example(rows)
    local w,h=#rows[1],#rows
    local spec={format=10,columns=16,rules={}}
    local tag=',size:'..w..'x'..h..',shape:'..encode(rows)..']'
    spec.rules['keep[kind:layout'..tag]=0
    spec.rules['keep[kind:pitch'..tag]=256
    local function inside(x,y)return rows[y] and x>0 and rows[y]:sub(x,x)=='1' end
    local function edge(x,y)
        for i=x-1,x+1 do for j=y-1,y+1 do if not inside(i,j) then return true end end end
    end
    for _,base in ipairs{{0,0},{32-w,32-h}} do
        blocks={}
        local expected={}
        for j=1,h do for i=1,w do
            if inside(i,j) then
                local x,y=base[1]+i-1,base[2]+j-1
                expected[x*32+y]=16*(j-1)+i-1
                if edge(i,j) then map.tile_block(x,y,1).tiletype[x%16][y%16]=14 end
            end
        end end
        for z=1,2 do
            local run=assert(m.compile(spec))
            local added=assert(run{x1=0,x2=31,y1=0,y2=31,z=z})
            local seen={}
            for _,row in ipairs(added) do
                local k=row.x*32+row.y
                assert(expected[k] and expected[k]+(z-1)*256==row.index and not seen[k])
                seen[k]=true
            end
            for k in pairs(expected) do assert(seen[k]) end
        end
    end
end
example{'111111111','111111111','111111111','111000111','111000111',
        '111000111','111111111','111111111','111111111'}
example{'0000111','0000111','0000111','0000010','1111110','1110000','1110000'}
example{'0000111','1110111','1110111','1110000'}
-- Limit distinct geometries, not the number of associated sprite rules.
local many={format=10,columns=16,rules={}}
for i=0,32 do
    local w,h=i%14+3,i//14+3
    local tag=',size:'..w..'x'..h..',shape:'..encode{('1'):rep(w*h)}
    many.rules['keep[kind:layout'..tag..']']=0
    many.rules['keep[kind:banner'..tag..',at:0x0]']=512
    local fn,reason=m.compile(many)
    if i<32 then assert(fn) else assert(not fn and reason=='plan_limit') end
end
print('PASS courtyard, corridor, detached plans at world edges, plan limit')
