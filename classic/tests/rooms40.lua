-- Simulated, disposable map. No live game, filesystem writes or timer.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local df,world,host,_,clear=assert(loadfile(dir..'/fixtures/decor-host.lua'))(dir)
clear()
local map,buildings=host.reqscript('hosts'),host.reqscript('host-buildings')
local modules,sites,registry,blocks={},{},{},{}
local function script(name) return modules[name:match('[^/]+$')] or host.reqscript(name) end
local origins=0
modules['host-site']={world_origin=function()origins=origins+1;return 'test-fort' end,id=function()return 1 end}
for _,name in ipairs{'wind','ward','keep'}do
    local scope=setmetatable({reqscript=script},{__index=host})
    assert(loadfile(dir..'/../'..name..'.lua','t',scope))()
    modules[name]=scope
end
local keep,ward=modules.keep,modules.ward
local function key(x,y,z) return ((z or 0)<<32)|(x<<16)|y end
function map.dimensions()return 160,160,8 end
function map.tile_block(x,y,z)
    local id=key(x//16,y//16,z)
    return blocks[id]
end
df.construction={get_vector=function()return registry end}
df.building_type.Door,df.building_type[30]=30,'Door'
df.building_type.Floodgate,df.building_type[31]=31,'Floodgate'
function buildings.at(x,y,z)return sites[key(x,y,z)]end
function buildings.all()return world.buildings.all end

local function reset()
    sites,registry,blocks={},{},{}
    world.buildings.all={}
    world.buildings.other={DOOR={},FLOODGATE={}}
    world.event.fires={}
end
local function place(x,y,z,t)
    local id=key(x//16,y//16,z)
    local b=blocks[id]
    if not b then
        b={tiletype={},designation={},occupancy={}}
        blocks[id]=b
        for i=0,15 do
            b.tiletype[i],b.designation[i],b.occupancy[i]={},{},{}
            for j=0,15 do
                b.tiletype[i][j]=1
                b.designation[i][j]={hidden=false,flow_size=0,outside=true}
                b.occupancy[i][j]={building=0,item=false}
            end
        end
    end
    b.tiletype[x%16][y%16]=t
    return b.designation[x%16][y%16]
end
local function box(x,y,z,n)
    for i=x,x+n-1 do for j=y,y+n-1 do
        if i==x or j==y or i==x+n-1 or j==y+n-1 then
            place(i,j,z,14)
            registry[#registry+1]={pos={x=i,y=j,z=z}}
        end
    end end
end
local function gate(x,y,z,kind)
    local b={kind=kind or 'Door',centerx=x,centery=y,x1=x,y1=y,x2=x,y2=y,z=z,
        id=#world.buildings.all+1,door_flags={closed=true},
        gate_flags={closed=true,opening=false,closing=false}}
    sites[key(x,y,z)]=b
    table.insert(world.buildings.all,b)
    table.insert(world.buildings.other[b.kind:upper()],b)
    place(x,y,z,1)
    return b
end
local function check(groups,n)
    local count=origins
    local f=assert(keep.scan_fort())
    assert(f.format=='aw-fort-1' and #f.buildings==n)
    assert(origins==count+1)
    for i,b in ipairs(f.buildings)do
        assert(b.group==(groups and groups[i] or nil))
        assert(#b.pins==#b.levels)
    end
    return f.buildings
end

-- A row of shared walls does not make a building. Doors across two
-- different floors join the same three room stacks. The outside door,
-- floodgate and fourth enclosed neighbor cannot link a fourth stack.
reset()
for z=1,2 do for i=0,3 do box(9+6*i,9,z,7) end end
local plain=check(nil,4)
gate(9,12,1)
gate(27,12,1,'Floodgate')
check(nil,4)
local a=gate(15,12,1)
check({1,1,2,3},4)
gate(21,12,2)
local f=check({1,1,1,2},4)
assert(f[1].levels[1][4]=='+'..string.rep('o',5)..'+')
for i=1,4 do
    assert(f[i].x==(i-1)*6 and f[i].z==0 and #f[i].levels==2)
    for z=1,2 do assert(f[i].pins[z]==plain[i].pins[z]) end
end
a.door_flags.closed=false
check({1,1,1,2},4)
world.buildings.other={} -- host fallback when typed gate vectors are absent
check({1,1,1,2},4)
-- A missing floor directly opposite the second door cuts this link.
local d=place(22,12,2,1)
d.hidden=true
check({1,1,2,3},4)
d.hidden=false;d.flow_size=3
check({1,1,2,3},4)
d.flow_size=0
world.event.fires={{timer=4,pos={x=22,y=12,z=2}}}
check({1,1,2,3},4)
world.event.fires={}
check({1,1,1,2},4)
-- An unfinished doorway still leaves one continuous interior. A double
-- opening lacks a pair of solid jambs and must not force a room group.
reset()
box(0,0,1,5);box(0,4,1,5)
local door=gate(2,4,1)
check({1,1},2)
door.planned=true
check(nil,1)
door.planned=false
check({1,1},2)
gate(3,4,1)
check(nil,2) -- double opening: no unambiguous solid jambs
reset()
box(0,0,1,5);box(4,0,1,5);box(0,4,1,5);box(4,4,1,5)
gate(4,4,1)
check(nil,4) -- a door at a corner sees only diagonal interiors

-- A tiny crop has the same room origins, wall ownership and roof origin
-- as the full layer. A large interior needs only its visible cells plus
-- the one-cell halo needed by roof masks.
local grid,frame={},{}
local function rect(x1,x2,y1,y2)
    for x=x1,x2 do for y=y1,y2 do
        if x==x1 or x==x2 or y==y1 or y==y2 then
            local k=key(x,y)
            grid[k],frame[k]='W',true
        end
    end end
end
rect(0,127,0,127);rect(127,140,0,127)
local calls=0
local function sample()calls=calls+1;return 'i'end
local v={x1=127,y1=50,x2=127,y2=50}
local h,_,r,o,ro=ward.surfaces(grid,frame,grid,frame,true,sample,sample,v,true)
local middle=key(127,50)
assert(h[middle] and r[middle] and o[middle].x==0 and ro[middle].x==0)
assert(o[key(128,50)].x==127 and ro[key(128,50)].bottom==127)
assert(calls==12,calls)
local empty=ward.surfaces(grid,frame,{}, {},false,function()return nil end,nil,v,false)
assert(not next(empty))
print('PASS rooms40 door groups across levels, visibility, fire, ambiguous openings, pins, owners, clipped floor reads',calls)


-- Bind a style to only one of two identical rooms. The common wall
-- stays with the first room and a tile override never crosses faces.
reset()
box(5,5,1,6);box(10,5,1,6)
for i=5,15 do for j=5,10 do place(i,j,2,4).outside=true end end
local rooms=check(nil,2)
local location=rooms[2].pins[1]
local function rule(s)return 'keep[kind:ward,part:'..s..']'end
local rules={}
for _,opts in ipairs{{'',0},{',style:1',64}} do
    local s,n=table.unpack(opts)
    for i=0,15 do for j,face in ipairs{'wall','roof'} do
        rules[rule(face..',mask:'..i..s)]=n+(j-1)*16+i
    end end
    rules[rule('floor'..s)]=n+32
end
local zone=rule('zone,pin:'..location..',style:1')
local function tile(face,at)
    return rule('tile,pin:'..location..',face:'..face..',at:'..at)
end
rules[zone]=0
rules[tile('wall','2x0')]=171
rules[tile('floor','2x0')]=172
rules[tile('floor','3x1')]=173
rules[tile('roof','3x1')]=174
rules[tile('wall','0x1')]=175
local spec={format=10,rules=rules,columns=16}
local function draw(z)
    local run=assert(keep.compile(spec))
    local v={x1=3,x2=19,y1=3,y2=12,z=z}
    local list=assert(run(v))
    local cells={}
    for _,p in ipairs(list)do cells[key(p.x,p.y)]=p.index end
    assert(not run(v))
    return function(x,y)return cells[key(x,y)]end
end
local view=draw(1)
assert(view(12,5)==171 and view(13,6)==173 and view(12,6)==96)
assert(view(8,6)==32 and view(10,6)<16 and draw(2)(13,6)==174)
local occ=map.tile_block(13,6,1).occupancy[13][6]
occ.item=true
assert(not draw(1)(13,6))
occ.item=false
local site=modules['host-site']
local id=site.id
site.id=function()return 2 end
assert(draw(1)(13,6)==32)
site.id=nil
assert(draw(1)(13,6)==32)
site.id=id
assert(draw(1)(13,6)==173)
local bad=rule('wall,mask:0,style:1')
local index=rules[bad]
rules[bad]=nil
assert(select(2,keep.compile(spec))=='invalid_ward')
rules[bad]=index;rules[zone]=1
assert(select(2,keep.compile(spec))=='invalid_ward')
rules[zone]=0
local unknown=rule('zone,pin:0000000000000000,style:2')
rules[unknown]=0
assert(select(2,keep.compile(spec))=='invalid_ward')
rules[unknown]=nil
for _,s in ipairs{'zone,pin:000,style:1','floor,style:01','floor,style:9','floor,style:0',
    'tile,pin:'..location..',face:floor,at:128x0','tile,pin:'..location..',face:roof,at:1x01',
    'tile,pin:'..location..',face:gate,at:0x0','tile,pin:'..location..',at:0x0'}do
    assert(not keep.parse(rule(s)),s)
end
print('PASS painted tiles and room styles, roof, shared wall, occupied cell, site isolation, malformed maps')
