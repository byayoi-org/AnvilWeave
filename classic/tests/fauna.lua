-- Stock Lua. Synthetic zero-based DF vectors and relationships only.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function vec(...)
    local t,n={},select('#',...)
    for i=0,n-1 do t[i]=select(i+1,...) end
    return setmetatable(t,{__len=function()return n end})
end
local function pattern(code,kind,...)
    return {id=code,pattern=kind,colors=vec(...)}
end
local unknown=setmetatable({},{__index=function()error('unavailable') end})
local huge=setmetatable({},{__len=function()return 65536 end})
local d={patterns=vec(pattern('TAN',0,0),pattern('STRIPES_ORANGE_BLACK',1,1,2),
    pattern('SPOTS_TAN_BLACK',3,0,2),pattern('MOTTLED_ORANGE_TAN',5,1,0),
    pattern('IRIS_EYE_BLUE',2,1,0,2)),
    colors=vec({id='TAN'},{id='ORANGE'},{id='BLACK'})}
local caste={}
local raws={creatures={all=vec({caste=vec(caste)})},descriptors=d}
local df={global={world={raws=raws}},pattern_type={[0]='MONOTONE','STRIPES','IRIS_EYE',
    'SPOTS','PUPIL_EYE','MOTTLED'}}
local function position(u) return u.x,u.y,u.z end
local mod=setmetatable({df=df,dfhack={units={getPosition=position}}},{__index=_G})
assert(loadfile(dir..'fauna.lua','t',mod))()
local checked=0
local function eq(a,b)
    assert(a==b,('expected %s, got %s'):format(tostring(b),tostring(a)))
    checked=checked+1
end

-- This animal has a solid tail, patterned coat and contrasting skin.
local function modifier(bp,layer,...)
    return {start_date=0,end_date=0,body_part_id=vec(bp),tissue_layer_id=vec(layer),
        pattern_index=vec(...)}
end
local tail,coat,skin=modifier(0,0,0),modifier(1,0,0,1,2,3,4),modifier(1,1,0)
local trunk={flags={UPPERBODY=true},layers=vec({layer_name='HAIR'},{layer_name='SKIN'})}
local animal={race=0,caste=0,appearance={colors=vec(0,1,0)},
    body={body_plan={body_parts=vec({flags={},layers=vec({layer_name='HAIR'})},trunk)}}}
caste.color_modifiers=vec(tail,coat,skin)
local function check(color,kind,marking)
    local a=mod.appearance(animal)
    eq(a.coat,color);eq(a.pattern,kind);eq(a.marking,marking)
end
check('ORANGE','STRIPES','STRIPES_ORANGE_BLACK')
for _,layer in ipairs{'FUR','WOOL','FEATHER','HAIR'} do
    trunk.layers[0].layer_name=layer
    animal.appearance.colors[1]=2
    check('TAN','SPOTS','SPOTS_TAN_BLACK')
end
trunk.flags={LOWERBODY=1}
for _,layer in ipairs{'SCALE','CHITIN','SKIN'} do
    trunk.layers[0].layer_name=layer
    animal.appearance.colors[1]=3
    check(nil,'MOTTLED','MOTTLED_ORANGE_TAN')
end
trunk.layers[0].layer_name='SPINE';check()
trunk.layers[0].layer_name='HAIR'
animal.appearance.colors[1]=0;check('TAN','MONOTONE','TAN')
-- Invalid pattern choices, incompatible tissue IDs and timed blends.
for _,bad in ipairs{4,5,-1,1.5,math.huge,'1'} do animal.appearance.colors[1]=bad;check() end
animal.appearance.colors[1]=1
coat.start_date=2;check();coat.start_date=0
coat.end_date=2;check();coat.end_date=0
coat.tissue_layer_id[0]=1;check();coat.tissue_layer_id[0]=0
trunk.flags={HEAD=true};check();trunk.flags={UPPERBODY=true}
coat.body_part_id=huge;check();coat.body_part_id=vec(1,2);check()
coat.body_part_id=vec(-1);check();coat.body_part_id=vec(1)
d.patterns[1].colors[1]=99;check();d.patterns[1].colors[1]=2
d.patterns[1].pattern=0;check();d.patterns[1].pattern=1
d.colors[1].id='orange red';check();d.colors[1].id='ORANGE'
d.patterns[1].colors=huge;check();d.patterns[1].colors=vec(1,2)
animal.race=-1;check();animal.race=0
animal.caste=1;check();animal.caste=0
caste.color_modifiers=huge;check()
caste.color_modifiers=vec(tail,coat);check()
caste.color_modifiers=vec(tail,coat,modifier(1,0,0));check()
caste.color_modifiers=vec(tail,coat,modifier(1,0,1))
check('ORANGE','STRIPES','STRIPES_ORANGE_BLACK')
eq(next(mod.appearance(unknown)),nil)

-- A frame may reuse a caste's torso lookup but never an actor's color.
local budget={}
caste.color_modifiers=vec(tail,coat,skin)
caste.body_info=animal.body.body_plan
eq(mod.appearance(animal,budget).coat,'ORANGE')
eq(budget._surfaces[0][0][1],1)
local sibling={race=0,caste=0,body=animal.body,appearance={colors=vec(0,2,0)}}
eq(mod.appearance(sibling,budget).coat,'TAN')
eq(mod.appearance(sibling,budget).pattern,'SPOTS')
sibling.body={body_plan={body_parts=vec({flags={}},{flags={HEAD=true}})}}
eq(next(mod.appearance(sibling,budget)),nil)
eq(mod.appearance(animal,budget).coat,'ORANGE')
trunk.layers[0].layer_name='SCALE'
eq(mod.appearance(animal,{}).coat,nil)
eq(mod.appearance(animal,{}).marking,'STRIPES_ORANGE_BLACK')

local function unit(id,peer)
    return {id=id,x=15,y=24,z=31,relationship_ids={RiderMount=peer or -1},
        flags1={rider=peer~=nil,ridden=false},flags4={carrying_somebody=false}}
end
local base,top,other=unit(0),unit(3,0),unit(24)
local cell={[0]=base,[3]=top,[24]=other}
local function pair(a,b)
    local links=mod.links(cell)
    eq(links[0].role,a);eq(links[0].partner,3)
    eq(links[3].role,b);eq(links[3].partner,0)
    eq(links[24],nil)
end
local function none(list) eq(next(mod.links(list or cell)),nil) end
none()
base.flags4.carrying_somebody=true;pair('carrier','passenger')
base.flags1.ridden=true;none()
base.flags4.carrying_somebody=false;pair('mount','rider')
none({[0]=base});none({[3]=top});none({[0]=base,[5]=top})
top.flags1.rider=false;none();top.flags1.rider=true
top.flags1.ridden=true;none();top.flags1.ridden=false
base.flags4.carrying_somebody=nil;none();base.flags4.carrying_somebody=0
base.flags1.ridden=1;pair('mount','rider')
for _,k in ipairs{'x','y','z'} do
    top[k]=base[k]+1;none();top[k]=base[k]
end
top.relationship_ids.RiderMount=-1;top.relationship_ids.Mother=0
top.relationship_ids.Dragger=0;base.relationship_ids.Draggee=3;none()
top.relationship_ids.RiderMount=3;none()
top.relationship_ids.RiderMount=0
base.relationship_ids.RiderMount=3;none();base.relationship_ids.RiderMount=-1
cell[24]=unit(24,0);none() -- two claimants
cell[24]=unit(24,3);none() -- chain
cell[24]=unknown;none()
cell[24]=other;pair('mount','rider')
for i=100,170 do cell[i]=unit(i) end
none()
print(('PASS %d synthetic outer coat, skin, pattern, same-cell mount/carry and ambiguity assertions'):format(checked))
