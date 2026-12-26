-- Stock Lua 5.3. Only revealed cells of this partial world block may be read.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(tokens)
    local e={_first_item=0}
    for i,k in ipairs(tokens) do e[k],e[i-1]=i-1,k end
    return e
end
local shape=enum{'FLOOR','WALL','RAMP','STAIR_UP','STAIR_DOWN','STAIR_UPDOWN','SAPLING',
    'SHRUB','BOULDER','PEBBLES','EMPTY','BRANCH','FORTIFICATION'}
local material=enum{'STONE','SOIL','GRASS_LIGHT','GRASS_DARK','GRASS_DRY','GRASS_DEAD',
    'TREE','AIR','MINERAL'}
local tile=enum{'StoneFloor1','SoilFloor','Grass1','Grass2','Grass3','Grass4','TreeBranch',
    'TreeWall','RockWall','SoilWall','Other','StairUp','StairDown','StairBoth','Ramp','Sapling',
    'Shrub','Boulder','Pebbles','OpenSpace','Fortification'}
local attrs={}
local reads=0
tile.attrs=setmetatable({},{__index=function(_,id) reads=reads+1;return attrs[id] end})
local x,y,z=16,32,1
local r={x1=x,y1=y,z=z,x2=x+6,y2=y+2,size=16}
local b={tiletype={},occupancy={},designation={}}
local host={tile_block=function(a,c,d)
    assert(a==x and c==y and d==z)
    return b
end}
local env=setmetatable({df={tiletype_shape=shape,tiletype_material=material,tiletype=tile},
    reqscript=function(path) assert(path=='internal/anvilweave/hosts');return host end},{__index=_G})
assert(loadfile(dir..'/../mapping.lua','t',env))()
local cells={
    {'FLOOR','STONE',2},{'FLOOR','SOIL',3},{'FLOOR','GRASS_LIGHT',4},
    {'FLOOR','GRASS_DARK',4},{'FLOOR','GRASS_DRY',4},{'FLOOR','GRASS_DEAD',4},
    {'BRANCH','TREE',5},{'WALL','TREE',5},{'WALL','STONE',1},
    {'WALL','SOIL',1},{'FLOOR','MINERAL',0},{'STAIR_UP','STONE',6},
    {'STAIR_DOWN','STONE',6},{'STAIR_UPDOWN','STONE',6},{'RAMP','STONE',7},
    {'SAPLING','SOIL',5},{'SHRUB','SOIL',8},{'BOULDER','STONE',9},
    {'PEBBLES','STONE',10},{'EMPTY','AIR',11},{'FORTIFICATION','STONE',false},
}
for i=0,6 do
    b.tiletype[i],b.occupancy[i],b.designation[i]={},{},{}
    for j=0,2 do
        local id=i*3+j
        local cell=cells[id+1]
        attrs[id]={shape=assert(shape[cell[1]]),material=assert(material[cell[2]])}
        b.tiletype[i][j]=id
        b.occupancy[i][j]={building=0}
        b.designation[i][j]={hidden=false,flow_size=0,liquid_type=1}
    end
end
local simple={floor=0,wall=1,stone=2,soil=3,grass=4,tree=5,stairs=6,ramp=7,shrub=8,
    boulder=9,pebbles=10,open=11,water=12,magma=13,building=14}
local compile=env.compile
local get=assert(compile{rules=simple,layer=-2,opacity=97})
simple.floor=999
for _=1,2 do
    local rows=get(r)
    assert(#rows==20)
    for n,row in ipairs(rows) do
        local i,j=(n-1)//3,(n-1)%3
        assert(row.x==x+i and row.y==y+j and row.z==z and row.index==cells[n][3])
        assert(row.layer==-2 and row.opacity==97 and row.atlas=='art')
    end
end
assert(reads==#cells) -- includes caching of the negative match
local d,o=b.designation[0][0],b.occupancy[0][0]
local exact=assert(compile{rules={['tile.StoneFloor1']=0,['shape.FLOOR']=17,
    ['material.STONE']=18,['material.SOIL']=19,stone=99,water=12,magma=13,building=14}})
local t=exact(r)
assert(t[1].index==0 and t[1].layer==0 and t[1].opacity==255 and t[2].index==17)
assert(t[7].index==18 and t[8].index==19)
for _,kind in ipairs{1,true,0,false} do
    d.flow_size,d.liquid_type=1,kind
    assert(exact(r)[1].index==((kind==true or kind==1) and 13 or 12))
    o.building=1
    assert(exact(r)[1].index==14)
    o.building=0
end
local water=assert(compile{rules={water=0}})
d.liquid_type=true
assert(#water(r)==0)
d.liquid_type=false
assert(#water(r)==1)
d.flow_size=0
assert(#water(r)==0)
-- Format 2. More conditions win, then the earlier manifest line. Index
-- zero is a valid result, including when a later exact selector matches.
local function compile_lines(list)
    local rules,lines={},{}
    for i,key in ipairs(list) do rules[key],lines[key]=i-1,i+8 end
    return compile{rules=rules,lines=lines}
end
local get2=assert(compile_lines{
    'floor[material:STONE,outside:no]',
    'shape.FLOOR[building:no,depth:0]',
    'floor[material:STONE,building:no,outside:yes]',
    'building[depth:0]',
    'water[depth:4-7,outside:yes]',
    'magma[depth:3]',
    'material.STONE[shape:WALL]',
    'tile.StoneFloor1[outside:yes,depth:2]',
    'tile.StoneFloor1','water','magma','building',
})
d.outside=false
local start=get2(r)
assert(start[1].index==0 and start[2].index==1 and start[7].index==6)
local cached=reads
assert(get2(r)[1].index==0 and reads==cached)
d.outside=1
assert(get2(r)[1].index==2)
o.building=2
assert(get2(r)[1].index==3)
d.flow_size=2
assert(get2(r)[1].index==7)
d.flow_size=3
assert(get2(r)[1].index==11)
o.building=0
d.flow_size=4
-- Three static conditions also match a flooded floor.
assert(get2(r)[1].index==2)
o.building=3
assert(get2(r)[1].index==4)
d.flow_size=7
assert(get2(r)[1].index==4)
d.liquid_type=true
assert(get2(r)[1].index==11)
d.flow_size=3
assert(get2(r)[1].index==5)
o.building,d.outside,d.flow_size=0,false,0
local get3=assert(compile_lines{'floor[material:STONE,depth:1-2]','floor','building'})
assert(get3(r)[1].index==1)
d.flow_size=1
assert(get3(r)[1].index==0)
d.flow_size=0
for _,key in ipairs{'floor[]','floor[depth:8]','floor[depth:0-9]','floor[depth:7-0]',
    'floor[depth:2,]','floor[,depth:2]','floor[depth:2,depth:3]','water[depth:0]',
    'building[building:no]','floor[shape:WALL]','floor[material:fake]','shape.FLOOR[shape:EMPTY]',
    'floor[outside:0]','floor[building:TRUE]','floor[z:4]','floor[invalid]','floor[outside:yes]['} do
    local fn,code,bad=compile_lines{key,'aaa'}
    assert(not fn and code=='invalid_condition' and bad==key,key)
end
local function duplicate(first,second)
    local fn,code,bad=compile_lines{first,second}
    assert(not fn and code=='duplicate_condition' and bad==second,second)
end
duplicate('water[depth:4,outside:yes]','water[outside:yes,depth:4-4]')
duplicate('floor[material:STONE]','material.STONE[shape:FLOOR]')
duplicate('floor[outside:yes]','shape.FLOOR[outside:yes]')
local many={}
for _,base in ipairs{'floor','wall'} do
    for i=0,7 do for j=i,7 do
        many[#many+1]=base..'[depth:'..i..'-'..j..']'
    end end
end
local at_limit,code,bad=compile_lines(many)
assert(not at_limit and code=='conditional_limit' and bad==many[65])
assert(compile_lines{table.unpack(many,1,64)})
local trap={__index=function() error('concealed terrain was inspected') end}
b.designation[0]={[0]=setmetatable({hidden=true},trap),setmetatable({hidden=1},trap),
    setmetatable({},trap)}
b.designation[0][2].hidden=true
b.occupancy[0],b.tiletype[0]=setmetatable({},trap),setmetatable({},trap)
assert(#get(r)==17 and exact(r)[1].x==x+1)
assert(get2(r)[1].x==x+1)
assert(#assert(compile{rules={floor=0},opacity=0})(r)==0)
for _,key in ipairs{'floor1','shape.FAKE','material.floor','tile.2','tile._first_item',
    'tile.attrs','shape.FLOOR.','token.EMPTY','wall = 5'} do
    local fn,code,bad=compile{rules={[key]=0}}
    assert(not fn and code=='unknown_rule' and bad==key)
end
local _,_,bad=compile{rules={abc=1,oth=1},lines={abc=10,oth=3}}
assert(bad=='oth')
print('PASS mapping aliases, enum selectors, 5 conditions, cache, precedence, duplicates, hidden cells and partial blocks')
