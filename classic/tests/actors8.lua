-- Stock Lua 5.3. Simulated residents, clock and map, actual selectors,
-- animation palette and rider evidence checks. No game access.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local tick=0
local block={designation={}}
for x=0,15 do
    block.designation[x]={}
    for y=0,15 do block.designation[x][y]={hidden=false} end
end
local world={units={},raws={creatures={all=setmetatable({
    [0]={creature_id='DWARF'},[1]={creature_id='YAK'}
},{__len=function() return 2 end})}}}
local function animal(id,human)
    return {id=id,x=8,y=7,z=3,citizen=human,race=human and 0 or 1,inventory={},
        flags1={rider=false,ridden=false,caged=false},flags4={carrying_somebody=false},
        relationship_ids={RiderMount=-1}}
end
local host={
    unit_position=function(u)return u.x,u.y,u.z end,
    tile_block=function(x,y,z)assert(x>=0 and y>=0 and x<16 and y<16 and z==3);return block end,
    is_active=function(u)return not u.inactive end,
    is_alive=function(u)return not u.dead end,
    is_citizen=function(u)return u.citizen end,
}
local modules={hosts=host,['host-items']={},['host-time']={tick=function()return tick end}}
local function script(name)
    local env=setmetatable({df={global={world=world}},dfhack={units={
        getPosition=host.unit_position,isVisible=function(u)return not u.hidden end}},
        reqscript=function(p)return assert(modules[p:match('([^/]+)$')],p) end},{__index=_G})
    assert(loadfile(dir..name..'.lua','t',env))()
    modules[name]=env
    return env
end
local schema,fauna,markers,patterns=script('manifest'),script('fauna'),script('markers'),script('patterns')
local lookups=0
fauna.appearance=function(u)lookups=lookups+1;return u.colors end
local v={x1=0,y1=0,x2=15,y2=15,z=3}
local header='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',16,16)..string.rep('\0',9)
local function pack(text)
    local spec,why,where=schema.parse('format=8\ntile=1\n'..text,'actors')
    assert(spec,where or why)
    assert(schema.check_image(spec,header))
    return spec
end
local function draw(text)return assert(markers.compile(pack(text)))end
local function check(run,n,m)
    local rows,gone=run(v)
    assert(#(rows or {})==n and #(gone or {})==m,('%d/%d instead of %d/%d'):format(
        #(rows or {}),#(gone or {}),n,m))
    local by_id={}
    for _,r in ipairs(rows or {}) do
        assert(r.x>=v.x1 and r.x<=v.x2 and r.y>=v.y1 and r.y<=v.y2 and r.z==v.z)
        assert(not by_id[r.id] and not block.designation[r.x][r.y].hidden)
        assert(math.abs(r.dx or 0)<=15 and math.abs(r.dy or 0)<=15)
        by_id[r.id]=r
    end
    return by_id,gone
end
for _,param in ipairs{'span:0x2','span:9x2','span:2x2,anchor:2x1','anchor:0x0','facing:idle',
    'role:leader','pattern:spotted','part:tail,dye:RED','part:mane,wear:1'} do
    local key='creature['..param..']'
    assert(not schema.parse('format=8\n'..key..'=1','bad'))
    assert(not markers.compile{format=8,columns=16,rules={[key]=1}})
end
for _,k in ipairs{'smooth=2','turn=1','creature[span:2x2]=0','creature[part:wings]=1',
    'creature[role:mount]=2','creature[coat:BLACK]=3','creature[facing:e]=4'} do
    assert(not schema.parse('format=7\ncitizen=0\n'..k,'old'))
end
assert(not schema.parse('format=8\nsmooth=13\ncreature=1','bad'))
assert(not schema.parse('format=8\nturn=-1\ncreature=1','bad'))
assert(not schema.check_image(pack('creature[span:2x2]=0,2@3'),header:sub(1,16)..string.pack('>I4I4',3,2)..header:sub(25)))
assert(not markers.compile(pack('creature=0\ncreature[span:2x2]=2')))
assert(not markers.compile(pack('creature[role:mount]=0\ncreature[part:saddle]=1\nlayer=32740')))
assert(markers.compile(pack('creature[role:mount]=0\ncreature[part:saddle]=1\nlayer=32739')))
local yak,person=animal(11),animal(2,true)
world.units.active={yak}
local large=draw([[
creature[span:3x2,part:body]=0
creature[part:tail,anchor:2x0,span:3x1]=32
creature[part:wings]=35
creature[part:hindlegs]=36
creature[part:markings,coat:BROWN,pattern:SPOTS,marking:BROWN_SPOTS]=37
creature[part:forelegs]=38
creature[part:mane]=39
creature[part:face]=40
creature[part:saddle]=41]])
local cache=check(large,15,0)
assert(cache.u11.index==17 and cache.u11.layer==3 and cache['u11.0.0'].index==0)
assert(cache['u11.tail.0.0'].x==6 and cache['u11.tail'].index==34)
assert(cache['u11.wings'].layer==1 and cache['u11.face'].layer==7 and lookups==1)
yak.colors={coat='BROWN',pattern='SPOTS',marking='BROWN_SPOTS'}
assert(check(large,1,0)['u11.markings'].layer==4)
yak.colors.coat='RED';check(large,0,1)
check(large,0,0)
block.designation[7][6].hidden=true
local _,gone=check(large,0,1)
assert(gone[1]=='u11.0.0')
block.designation[8][7].hidden=true;check(large,0,14)
block.designation[7][6].hidden=false;block.designation[8][7].hidden=false
v.x1,v.y1=8,7
check(large,9,0)
v.x1=9;check(large,0,9)
v.x1,v.y1=0,0

-- An unrelated occupant keeps its anchor even with no rule, or when a
-- higher-priority unit of a different species is drawing a big footprint.
local overlap=draw('creature[race:YAK,span:5x1]=0')
person.x=9;world.units.active={yak,person}
local r=check(overlap,4,0)
assert(r.u11 and not r['u11.3.0'])
person.race=1;person.x=10
r=check(overlap,4,1)
assert(r.u2 and r['u2.1.0'] and r['u2.2.0']==nil)
world.units.active={person,yak}
check(overlap,0,0)
person.race=0;person.x=8
person.x=9
local wide_citizen=draw('citizen[span:3x1]=0')
r=check(wide_citizen,2,0)
assert(r.u2 and not r.u11 and not r['u2.0.0'])
yak.hidden=true
assert(check(wide_citizen,1,0)['u2.0.0'].x==8)
yak.hidden=false;person.x=8

-- Ordinary stacked residents, false flags, separated partners and unrelated
-- role rules do not turn an overlap into a rider. The base drives the motion.
local duo=draw([[
smooth=3
creature=0
creature[role:mount,race:YAK,span:3x1]=1
creature[role:rider]=4
citizen[role:carrier]=5
creature[role:passenger]=6]])
assert(check(duo,1,0).u2.index==0)
person.flags1.rider=true;person.relationship_ids.RiderMount=11
check(duo,0,0)
yak.flags1.ridden=true
r=check(duo,4,0)
assert(r.u11.index==2 and r.u11.layer==3 and r.u2.index==4 and r.u2.layer==23)
local unrelated=draw('creature=0\ncreature[role:carrier]=1')
assert(check(unrelated,1,0).u2.layer==3)
tick=1;person.x=9;yak.x=9
r=check(duo,4,0)
for _,tile in pairs(r) do assert(tile.dx==-12 and tile.dy==0) end
person.hidden=true
r=check(duo,1,3)
assert(r.u11.index==0 and r.u11.layer==3)
person.hidden=false;person.x=8
r=check(duo,2,0)
assert(r.u2.index==0 and r.u11.cut==1)
person.x=9
person.flags1.rider=false;person.relationship_ids.RiderMount=-1
yak.flags1.ridden=false;yak.flags1.rider=true;yak.relationship_ids.RiderMount=2
person.flags4.carrying_somebody=true
r=check(duo,2,0)
assert(r.u2.index==5 and r.u2.layer==3 and r.u11.index==6 and r.u11.layer==23)
person.flags4.carrying_somebody=false;yak.relationship_ids.RiderMount=-1;yak.flags1.rider=false
world.units.active={yak}

local run=draw([[
smooth=3
turn=2
creature=0
creature[facing:e]=1
creature[facing:nw]=2
creature[facing:nw,move:idle]=3
creature[part:tail]=4]])
tick=10
assert(check(run,2,0).u11.index==0)
tick=11;yak.x=10
r=check(run,2,0);assert(r.u11.index==1 and r.u11.dx==-12)
for i=1,100 do check(run,0,0) end
tick=12;assert(check(run,2,0).u11.dx==-8)
tick=13;assert(check(run,2,0).u11.dx==-4)
tick=14;assert(check(run,2,0).u11.index==1)
tick=15;check(run,0,0)
tick=16;yak.x,yak.y=9,6
r=check(run,3,0)
assert(r.u11.index==2 and r.u11.opacity==85 and r.u11.dx==12 and r.u11.dy==12)
assert(r['u11.turn'].index==1 and r['u11.turn'].opacity==170 and r['u11.tail'].opacity==255)
assert(r['u11.turn'].turning==true and r.u11.turning==nil and r['u11.tail'].turning==nil)
check(run,0,0)
tick=17;r=check(run,3,0)
assert(r.u11.opacity==170 and r['u11.turn'].opacity==85)
tick=18;r,gone=check(run,2,1);assert(gone[1]=='u11.turn' and r.u11.opacity==255)
tick=19;assert(check(run,2,0).u11.index==3)
tick=20;yak.x=10;assert(check(run,3,0).u11.dx==-12)
block.designation[9][6].hidden=true
tick=21;assert(not check(run,2,1).u11.dx)
block.designation[9][6].hidden=false
tick=24;assert(check(run,1,0).u11.index==0)
tick=25;yak.x=11;assert(check(run,2,0).u11.index==1)
tick=26;yak.x=14;assert(check(run,2,0).u11.index==0)
tick=27;yak.x=15;check(run,2,0)
tick=21;yak.x=14;assert(check(run,2,0).u11.index==0)
tick=22;yak.x=15;check(run,2,0)
yak.hidden=true;check(run,0,2)
tick=23;yak.hidden=false;yak.x=14;assert(check(run,2,0).u11.index==0)

-- The maximum interval reaches at most 15 sixteenths. Even if the game
-- advances on every observation, consecutive steps never overshoot.
local eight=draw('smooth=12\ncreature=0')
yak.x,yak.y,tick=8,7,100
check(eight,1,0)
for _,d in ipairs{{0,-1},{1,-1},{1,0},{1,1},{0,1},{-1,1},{-1,0},{-1,-1}} do
    tick=tick+1
    yak.x,yak.y=yak.x+d[1],yak.y+d[2]
    local cell=check(eight,1,0).u11
    assert(cell.dx==-15*d[1] and cell.dy==-15*d[2])
    check(eight,0,0)
end
for i=1,12 do
    tick=tick+1
    local cell=check(eight,1,0).u11
    assert((cell.dx or 0)==math.floor((12-i)*16/13+0.5) and cell.dy==cell.dx)
end
yak.x,yak.y=14,6

-- A clipped rectangle keeps the atlas stride for all animated and still
-- layers. The palette changes once, without a marker rewrite.
local spec=pack('creature[span:3x2]=0,4@2\ncreature[part:markings,span:3x2]=8')
local ids,wrap,track=patterns.prepare(spec,spec.rules)
spec.rules=ids
local palette=wrap(assert(markers.compile(spec)))
tick=0;v.x2=14
local rows=palette(v)
assert(#rows==8)
local data={}
for i,row in ipairs(rows) do data[i]=string.pack('<I8I2I2',0,row.index,0) end
local scene={layers={table.concat(data)}}
for i=0,6 do
    tick=i
    local pixels=track.apply(scene)[1]
    for j,row in ipairs(rows) do
        local base=row.layer==3 and i//2%2*4 or 8
        assert(string.unpack('<I2',pixels,(j-1)*12+9)==base+row.x-13+(row.y-5)*16)
    end
    assert(not palette(v))
end
-- Many independent moving footprints. A repeated render of a paused tick
-- must have no deltas. Removal is exact even after a failed oversized scan.
local walk=draw([[smooth=4
turn=3
creature[span:3x2]=0
creature[span:3x2,facing:e]=3
creature[span:3x2,facing:w]=6
creature[span:3x2,part:forelegs]=9]])
local herd={}
for i=1,9 do herd[i]=animal(i,false) end
world.units.active=herd
local active,edits,releases={},0,0
v.x2=15
local function delta()
    local up,rm=walk(v)
    for _,id in ipairs(rm or {}) do
        assert(active[id])
        active[id]=nil
        releases=releases+1
    end
    for _,r in ipairs(up or {}) do
        assert(r.x>=v.x1 and r.x<=v.x2)
        active[r.id]=r
        edits=edits+1
    end
    local a,b=walk(v)
    assert(not a and not b)
end
local warm,peak
for i=1,4096 do
    tick=100+i
    v.x1=i%5
    for j,u in ipairs(herd) do
        local phase=(i//4+j)%4
        u.x=1+(j%3)*5+math.min(phase,4-phase)
        u.y=2+((j-1)//3)*4
        u.hidden=(j+i)%43==0
    end
    delta()
    if i%256==0 then
        collectgarbage('collect')
        local kb=collectgarbage('count')
        warm=warm or kb
        peak=math.max(peak or kb,kb)
    end
end
world.units.active={}
delta()
assert(not next(active) and peak<warm+256)
local many=draw([[creature[span:8x8]=0
creature[part:face,span:8x8]=0
creature[part:tail,span:8x8]=0]])
v.x1=0
local full={}
for j=0,255 do
    local u=animal(j,false)
    u.x,u.y=j%16,j//16
    full[j+1]=u
end
world.units.active={full[1]}
check(many,3*4,0)
world.units.active=full
local ok,why=pcall(many,v)
assert(not ok and tostring(why):find('marker_limit'))
world.units.active={}
check(many,0,3*4)
print(('PASS 4096 simulated movement ticks + repeats, %d edits, %d releases, GC warm/peak %.2f/%.2f KiB, oversized herd recovery'):format(edits,releases,warm,peak))
print('PASS simulated format 8 body layers, visibility, footprint overlap, coat/pattern, riders, carrying, walks, turns, discontinuity and rectangle palette')
