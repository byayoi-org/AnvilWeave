-- Exercise the actual projector and animation palette with a private, simulated
-- multi-level map. No game process, save, network or third-party mod is needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,mid,clear,place,_,_,dirs=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
local function extend(t,names)
    for name in names:gmatch('%S+') do
        if not t[name] then t[#t+1]=name;t[name]=#t end
    end
    return t
end
extend(df.tiletype_shape,'FORTIFICATION EMPTY RAMP_TOP PEBBLES BOULDER')
extend(df.tiletype_material,'AIR')
extend(df.building_type,'Floodgate Door Hatch Construction')
local floor,paved,rock,wall,fort,gap=1,4,11,14,22,23
df.tiletype.attrs[fort]={shape=df.tiletype_shape.FORTIFICATION,material=df.tiletype_material.CONSTRUCTION}
df.tiletype.attrs[gap]={shape=df.tiletype_shape.EMPTY,material=df.tiletype_material.AIR}
local planes={[1]=mid}
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
function map.dimensions() return 16,16,11 end
function map.tile_block(x,y,z) if x>=0 and x<16 and y>=0 and y<16 then return planes[z] end end
function buildings.all() return world.buildings.all end
local at=buildings.at
function buildings.at(x,y,z) if z==1 then return at(x,y,z) end end
local function reset()
    clear()
    world.buildings.all,world.frame_counter,df.global.cur_year_tick={},0,0
    for z=0,10 do
        if z~=1 then
            local b={tiletype={},designation={},occupancy={}}
            planes[z]=b
            for x=0,15 do
                b.tiletype[x],b.designation[x],b.occupancy[x]={},{},{}
                for y=0,15 do
                    b.tiletype[x][y]=z>1 and gap or floor
                    b.designation[x][y]={hidden=false,flow_size=0,outside=true}
                    b.occupancy[x][y]={building=0,item=false}
                end
            end
        end
    end
end
local function build(kind,x,y)
    local b=place(kind,x,y,0)
    table.insert(world.buildings.all,b)
    if kind=='Floodgate' then
        b.gate_flags={closed=true,opening=false,closing=false}
        b.timer=0
    else b.door_flags={closed=true} end
    return b
end
local m=setmetatable({},{__index=host})
assert(loadfile(dir..'/../keep.lua','t',m))()
local function name(body) return 'keep[kind:'..body..']' end
local spec={format=10,id='fixture36',columns=16,layer=6,rules={},effects={},rectangles={}}
local function bind(body,index,second)
    local key=name(body)
    spec.rules[key]=index
    if second then spec.effects[key]={frames={index,second},ticks=3} end
    local w,h=body:match('size:(%d+)x(%d+)$')
    if w then spec.rectangles[key]={w=tonumber(w),h=tonumber(h)} end
end
for mask=0,15 do
    for i,kind in ipairs{'wall','battlement','roof'} do bind(kind..',mask:'..mask,16*(i-1)+mask) end
end
for axis,first in pairs{EW=48,NS=54} do
    local prefix='gate,axis:'..axis..',state:'
    bind(prefix..'closed',first);bind(prefix..'open',first+1)
    bind(prefix..'opening',first+2,first+3);bind(prefix..'closing',first+4,first+5)
end
for i,part in ipairs{'base','middle','top'} do bind('tier,part:'..part,59+i) end
bind('condition,state:damaged',64);bind('condition,state:critical',65)
bind('condition,state:repairing',66,67);bind('condition,state:breaking',68,69)
local starts={80,87,160,167}
for i=1,3 do bind('floor,size:7x5,level:'..i,starts[i]) end
bind('cap,size:7x5',167)
for _,bad in ipairs{'wall,mask:16','battlement,mask:00','roof,mask:-1','tier,part:below',
        'gate,axis:E,state:open','gate,axis:EW,state:raised','condition,state:planned',
        'floor,size:7x5','floor,size:3x3,level:0','floor,size:7x5,level:9','floor,size:07x5,level:3',
        'cap,size:7x5,level:1','cap,size:7x2','cap,size:17x3'} do
    assert(not m.parse(name(bad)),bad)
end
assert(not m.compile{format=9,rules=spec.rules,columns=16})
assert(not m.compile{format=10,rules={[name('cap,size:7x5')]=14},columns=16})
local project=assert(m.compile(spec))
local view={x1=6,x2=6,y1=6,y2=6,z=1}
local current,checks={},0
-- Apply only actual incremental updates. Validate the whole surviving scene,
-- including stale entries after a pan or a changed Z, at every checkpoint.
local function check(expected,adds,removes)
    checks=checks+1
    local add,del=project(view)
    for _,id in ipairs(del or {}) do assert(current[id],'unknown drop');current[id]=nil end
    for _,row in ipairs(add or {}) do
        local old=current[row.id]
        assert(not old or old.index~=row.index or old.opacity~=row.opacity,'redundant upsert')
        assert(row.layer==6 and row.z==view.z and row.atlas=='art')
        current[row.id]=row
    end
    if adds then assert(#(add or {})==adds,'upserts') end
    if removes then assert(#(del or {})==removes,'removals') end
    local actual={}
    local function key(pass,x,y) return ('%d/%d/%d'):format(pass,x,y) end
    for _,row in pairs(current) do
        local k=key(row.keep_pass,row.x,row.y)
        assert(not actual[k],k)
        actual[k]=row
    end
    for _,e in ipairs(expected or {}) do
        local k=key(e[1],e[3] or 6,e[4] or 6)
        local a=actual[k]
        assert(a and a.index==e[2] and a.opacity==(e[5] or 255),
            ('checkpoint %d, %s expected index %d opacity %d, got %s/%s'):format(
            checks,k,e[2],e[5] or 255,tostring(a and a.index),tostring(a and a.opacity)))
        actual[k]=nil
    end
    local k,excess=next(actual)
    assert(not k,('checkpoint %d stale %s index %s'):format(checks,tostring(k),tostring(excess and excess.index)))
    local a,d=project(view)
    assert(not a and not d,'unstable rescan')
end
local function one(index,alpha) check(index and {{0,index,6,6,alpha}}) end

reset()
for mask=0,15 do
    for i,p in ipairs(dirs) do mid.tiletype[p[1]][p[2]]=mask&(1<<(i-1))~=0 and (i%2==1 and wall or fort) or floor end
    mid.tiletype[6][6]=wall;one(mask)
    mid.tiletype[6][6]=fort;one(16+mask)
end
reset()
mid.tiletype[6][6]=wall;mid.tiletype[6][5]=rock;one(0)
mid.tiletype[6][5]=fort;one(1)
mid.designation[6][5].hidden=true;one(0)
mid.designation[6][6].hidden=true;one()
mid.designation[6][6].hidden=false
world.event.fires={{pos={x=6,y=6,z=1},timer=30}};one()
world.event.fires[1].timer=0;one(0)
planes[2].tiletype[6][6]=fort;check{{0,0},{1,60}}
planes[0].tiletype[6][6]=wall;check({{0,0},{1,61}},1,0)
planes[2].designation[6][6].hidden=true;check{{0,0},{1,62}}
planes[0].tiletype[6][6]=rock;check({{0,0}},0,1)
reset()
for mask=0,15 do
    for i,p in ipairs(dirs) do
        local x,y=p[1],p[2]
        mid.tiletype[x][y]=i%2==0 and wall or fort
        planes[2].tiletype[x][y]=mask&(1<<(i-1))~=0 and paved or gap
    end
    mid.tiletype[6][6]=wall;planes[2].tiletype[6][6]=paved
    view.z=2;one(32+mask)
end
mid.designation[6][6].hidden=true;one()
mid.designation[6][6].hidden=false
planes[2].occupancy[6][6].item=true;one()
planes[2].occupancy[6][6].item=false
planes[2].designation[6][6].flow_size=2;one()
planes[2].designation[6][6].flow_size=0
world.units.active={{pos={x=6,y=6,z=2},flags1={caged=false}}};one()
world.units.active[1].hidden=true;one(47)
assert(m.roof_mode()=='auto')
m.roof_mode('hide');assert(m.roof_mode()=='hide');one()
m.roof_mode('auto');one(47)
view.z=1
for _,kind in ipairs{'Door','Floodgate'} do
    for i,base in ipairs{54,48} do
        reset()
        local a,b=dirs[i],dirs[i+2]
        local gate=build(kind,6,6)
        local flags=gate.gate_flags or gate.door_flags
        one()
        mid.tiletype[a[1]][a[2]]=wall;one()
        mid.tiletype[b[1]][b[2]]=fort;one(base)
        flags.closed=false;one(base+1)
        if kind=='Floodgate' then
            flags.closing=true;one(base+4)
            flags.closing,flags.closed,flags.opening=false,true,true;one(base+2)
            flags.opening,flags.closed=false,false
        end
        mid.designation[b[1]][b[2]].hidden=true;one()
        mid.designation[b[1]][b[2]].hidden=false;one(base+1)
        gate.planned=true;one()
    end
end

-- The complete silhouette may be larger than the active view. Check exact
-- source offsets for a one-cell crop, then pan and change levels.
local function ring(z,x0,y0,w,h,t)
    for y=y0,y0+h-1 do for x=x0,x0+w-1 do
        local perimeter=x==x0 or x==x0+w-1 or y==y0 or y==y0+h-1
        planes[z].tiletype[x][y]=perimeter and t or paved
    end end
end
local function building()
    reset()
    for z=1,4 do ring(z,3,4,7,5,({wall,wall,fort,paved})[z]) end
end
local function layer(z,x1,y1,x2,y2)
    local expected={}
    for y=y1,y2 do for x=x1,x2 do
        local interior=z~=4 and x~=3 and x~=9 and y~=4 and y~=8
        local tile=starts[z]+x-3+16*(y-4)
        table.insert(expected,{0,tile,x,y,interior and 100 or 255})
    end end
    view={z=z,x1=x1,y1=y1,x2=x2,y2=y2}
    return expected
end
building()
for z=1,4 do
    check(layer(z,3,4,9,8))
    check(layer(z,6,5,8,7),0,26)
    check(layer(z,7,6,9,8),5,5)
    check(layer(z,9,8,9,8),0,8)
end
for z=4,1,-1 do
    for x=3,9 do for y=4,8 do check(layer(z,x,y,x,y)) end end
end
view={x1=6,x2=6,y1=6,y2=6,z=1}
one(115,100)
mid.occupancy[6][6].item=true;one()
mid.occupancy[6][6].item=false;one(115,100)
world.units.active={{pos={x=6,y=6,z=1},flags1={caged=false}}};one()
world.units.active={};one(115,100)
mid.designation[6][6].hidden=true;one()
mid.designation[6][6].hidden=false;one(115,100)
mid.designation[3][4].hidden=true;one()
mid.designation[3][4].hidden=false;one(115,100)
mid.tiletype[3][4]=floor;one()
mid.tiletype[3][4]=wall;one(115,100)


-- Complete rings below a level count even if a lower ring has a spur.
-- A spur on the current level invalidates the whole silhouette.
building()
view.z=2
one(122,100)
mid.tiletype[2][4]=wall;one(122,100)
planes[2].tiletype[2][4]=wall
planes[2].designation[6][6].outside=false
one()
planes[2].tiletype[2][4]=gap;one(122,100)
mid.tiletype[3][4]=floor;one(115,100)
view.z=3;one(122,100)
mid.tiletype[3][4]=wall;one(195,100)
view.z=4;one(202)
m.roof_mode('hide');one()
view.z=3;one(195,100)
view.z=4;m.roof_mode('auto');one(202)
planes[4].designation[6][6].outside=false;one()
planes[4].designation[6][6].outside=true
planes[4].occupancy[6][6].item=true;one()
planes[4].occupancy[6][6].item=false
world.units.active={{pos={x=6,y=6,z=4},flags1={caged=false}}};one()
world.units.active={};one(202)
view.z=1
building()
mid.tiletype[6][8]=floor
local entrance=build('Door',6,8)
check(layer(1,4,5,6,6))
view={x1=6,x2=6,y1=8,y2=8,z=1}
check{{0,48,6,8}}
entrance.door_flags.closed=false;check{{0,49,6,8}}
view.z=3
check{{0,227,6,8}}
entrance.planned=true;check{{0,154,6,8}}
view={x1=6,x2=6,y1=6,y2=6,z=1}
reset()
ring(1,5,5,3,3,wall)
ring(2,5,5,3,3,paved)
view.z=2;one(47)
planes[2].occupancy[6][5].item=true;one(46)
planes[2].occupancy[6][5].item=false
world.units.active={{pos={x=6,y=5,z=2},flags1={caged=false}}};one(47)
mid.tiletype[5][5]=floor;one()

reset()
for z=1,9 do ring(z,3,4,7,5,wall) end
project=assert(m.compile{format=10,layer=6,columns=16,rules={
    [name('floor,size:7x5,level:8')]=0,[name('floor,size:7x5,level:1')]=7}})
current={} -- Each independently compiled provider owns its own output IDs.
view.z=8;one(35,100)
view.z=9;one()
mid.tiletype[3][4]=floor;one(35,100)
view.z=1
project=assert(m.compile(spec))
current={}

-- Durability is observed, never assigned by the projector. Decreasing or
-- increasing HP emits only a 12-tick visual transition, with no cause implied.
local function watch()
    reset()
    world.frame_counter=0
    local b=build('TradeDepot',6,6)
    b.design={hitpoints=300,max_hitpoints=300,flags={built=true}}
    return b,b.design
end
local function condition(n,alpha)
    check(n and {{2,n,6,6,alpha}})
end
local depot,design=watch()
condition()
local function sample(t,hp,expected)
    world.frame_counter,design.hitpoints=t,hp
    condition(expected)
    assert(design.hitpoints==hp)
end
sample(1,101,68)
sample(12,101,68)
sample(13,101,64)
sample(14,100,68)
sample(26,100,65)
sample(27,0,68)
sample(39,0,65)
sample(40,300,66)
sample(51,300,66)
sample(52,300,nil)
sample(55,50,68)
sample(54,50,65)
design.max_hitpoints=90;sample(56,70,64)
design.max_hitpoints=0;sample(57,70,nil)
design.max_hitpoints=300;sample(58,101,64)
sample(59,301,nil)
sample(60,100,65)
sample(61,200,66)
mid.designation[6][6].hidden=true;condition()
mid.designation[6][6].hidden=false;sample(62,201,64)
view.z=2;condition();view.z=1
sample(63,199,64)
view={x1=7,x2=7,y1=6,y2=6,z=1};check()
view={x1=6,x2=6,y1=6,y2=6,z=1};sample(64,195,64)
depot.id=depot.id+30;sample(65,60,65)
world.units.active={{pos={x=6,y=6,z=1},flags1={caged=false}}}
condition(65,60)
world.units.active={}
depot.planned=true;condition()
depot.planned=false;sample(66,150,64)
depot.design=nil;condition()
depot.design=design;sample(67,70,65)
reset()
local plate=build('Door',6,6)
mid.tiletype[5][6],mid.tiletype[7][6]=wall,fort
plate.design={hitpoints=1,max_hitpoints=30,flags={built=true}}
check{{0,48},{2,65}}
world.units.active={{pos={x=6,y=6,z=1},flags1={caged=false}}}
check{{0,48,6,6,60},{2,65,6,6,60}}


-- Exercise all custom sizes, including maximum spans at the map edges.
-- A bare two-rule pack has neither masks nor a dependency on stock art.
local change=function(rules,opacity)
    current={}
    project=assert(m.compile{format=10,layer=6,columns=16,rules=rules,opacity=opacity})
end
for w=3,16 do for h=3,16 do
    reset()
    ring(1,0,0,w,h,wall);ring(2,0,0,w,h,paved)
    local size=w..'x'..h
    change({[name('floor,size:'..size..',level:1')]=0,[name('cap,size:'..size)]=256})
    local x,y=w-1,h-1
    view={z=1,x1=x,x2=x,y1=y,y2=y}
    check{{0,16*y+x,x,y}}
    view.z=2
    check{{0,256+16*y+x,x,y}}
end end
assert(select(2,m.roof_mode('unknown'))=='invalid_roof_mode' and m.roof_mode()=='auto')
assert(select(2,m.compile{format=10,rules={[name('wall,mask:1')]=1,
    [name('wall,mask:1,alpha:40')]=2}})=='duplicate_condition')
assert(select(2,m.compile{format=10,columns=16,rules={[name('cap,size:3x3')]=65504}})=='rectangle_bounds')

-- Nested rings resolve to the smallest matching enclosure. Hidden or invalid
-- supports cannot leak lower levels into the automatic roof pass.
reset()
ring(1,1,1,11,11,wall);ring(1,4,4,5,5,fort);ring(2,1,1,11,11,paved)
change({[name('floor,size:11x11,level:1')]=0,[name('floor,size:5x5,level:1')]=176,
        [name('cap,size:11x11')]=256,[name('cap,size:5x5')]=432})
view={x1=6,x2=6,y1=6,y2=6,z=1}
one(210,100)
view.z=2;one(466)
mid.designation[4][4].hidden=true;one(341)
mid.designation[1][1].hidden=true;one()
mid.designation[4][4].hidden=false;one(466)
world.event.fires={{pos={x=8,y=5,z=1},timer=10}};one()
world.event.fires={};one(466)
view.z=1
change({[name('floor,size:5x5,level:1,alpha:40')]=176},128)
one(210,20)
world.units.active={{pos={x=6,y=6,z=1},flags1={caged=false}}};one()
world.units.active[1].flags1.caged=true;one(210,20)

-- A complete shell straddling a map block. Only the rightmost map cell is
-- requested, so the left edge must still be sampled to verify the rectangle.
reset()
local size,read=map.dimensions,map.tile_block
local extra=planes[9]
function map.dimensions() return 32,16,8 end
function map.tile_block(x,y,z)
    if x>=16 and x<32 and z==1 then return extra end
    return read(x,y,z)
end
for x=5,20 do for y=4,8 do
    local b=x<16 and mid or extra
    b.tiletype[x%16][y]=(x==5 or x==20 or y==4 or y==8) and wall or floor
end end
view={x1=20,x2=20,y1=7,y2=7,z=1}
change({[name('floor,size:16x5,level:1')]=0,[name('wall,mask:5')]=200})
check{{0,63,20,7}}
mid.tiletype[4][4]=fort;check{{0,200,20,7}}
mid.tiletype[4][4]=floor;check{{0,63,20,7}}
mid.tiletype[5][4]=floor;check{{0,200,20,7}}
map.dimensions,map.tile_block=size,read
view={x1=6,x2=6,y1=6,y2=6,z=1}

-- Gate ambiguity, actor filtering, and fallback for packs with no motion.
reset()
change(spec.rules)
local gate=build('Floodgate',6,6)
for _,dir in ipairs(dirs) do mid.tiletype[dir[1]][dir[2]]=wall end
one(48)
gate.gate_flags.opening=true;gate.gate_flags.closing=true;one()
gate.gate_flags.opening=false;gate.gate_flags.closing=false
mid.designation[5][6].hidden=true;one(54)
mid.tiletype[6][7]=rock;one()
gate.design={hitpoints=4,max_hitpoints=6};condition(64)
gate.abstract=true;condition()
gate.abstract=false;condition(64)
mid.designation[6][6].flow_size=4;condition()
mid.designation[6][6].flow_size=0;condition(64)
change({[name('condition,state:critical')]=65,[name('condition,state:damaged')]=64})
condition(64)
world.frame_counter=1;gate.design.hitpoints=1;condition(65)
world.frame_counter=2;gate.design.hitpoints=4;condition(64)
world.frame_counter=3;gate.design.hitpoints=6;condition()
world.frame_counter=4;gate.design.hitpoints=-1;condition()
change(spec.rules)
for _,kind in ipairs{'Workshop','Furnace','TradeDepot','Door','Floodgate','Hatch','Bed'} do
    reset()
    local item=build(kind,6,6)
    item.design={max_hitpoints=10,hitpoints=3}
    condition((kind~='Hatch' and kind~='Bed') and 65 or nil)
end

-- Standalone and clipped rectangles are resolved through the actual compact
-- palette too. Animation changes the atlas slot, not the projected coordinates.
local patterns=setmetatable({reqscript=function(path)
    assert(path=='internal/anvilweave/host-time')
    return {tick=function()return world.frame_counter end}
end},{__index=_G})
assert(loadfile(dir..'/../patterns.lua','t',patterns))()
local selectors,wrap,track=patterns.prepare(spec,spec.rules)
spec.selectors=assert(selectors)
local animated=wrap(assert(m.compile(spec)))
local function commands()
    local rows=assert(animated(view))
    local scene={layers={}}
    for _,row in ipairs(rows) do
        scene.layers[row.keep_pass]=string.pack('<I4I4I2I2',0,0,row.index,row.opacity)
    end
    return scene
end
local function physical(scene,t,base,changes)
    world.frame_counter=t
    local layers=assert(track.apply(scene))
    assert(string.unpack('<I2',layers[0],9)==base)
    assert(track.changes==changes and not animated(view))
end
building()
view={x1=9,x2=9,y1=8,y2=8,z=4}
local scene=commands()
physical(scene,0,237,1)
reset()
view={x1=6,x2=6,y1=6,y2=6,z=1}
local gate=build('Floodgate',6,6)
gate.gate_flags.opening=true
mid.tiletype[5][6],mid.tiletype[7][6]=wall,fort
scene=commands()
physical(scene,0,50,1)
physical(scene,2,50,1)
physical(scene,3,51,2)
physical(scene,3,51,2)
physical(scene,6,50,3)
print(('PASS keep36 simulated host, %d incremental checkpoints, 6 palette samples'):format(checks))
