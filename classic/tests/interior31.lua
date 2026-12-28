-- Offline: run both the real survey and the interior projector over a tiny
-- mock world. No DFHack runtime, native handles, or save files are involved.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(names)
    local t={}
    for s in names:gmatch('%S+') do t[#t+1]=s;t[s]=#t end
    return t
end
local df={
    tiletype={'SoilFloor','Wall',attrs={{shape=1,material=1},{shape=2,material=1}}},
    tiletype_shape={'FLOOR','WALL'},tiletype_material={'SOIL'},
    building_type=enum('Workshop Furnace DisplayFurniture Weaponrack Armorstand Cabinet Bookcase Table Bed Stockpile RoadDirt'),
    workshop_type=enum('Kitchen Still Loom'),job_type=enum('PrepareMeal ConstructBuilding DestroyBuilding'),
    item_type=enum('WEAPON AMMO HELM ARMOR BOOK ROUGH RING FOOD DRINK MEAT BARREL PLANT BOX WOOD CORPSE'),
    building_item_role_type={TEMP=0,PERM=1,TEMP_PRINTHIDDEN=2},
    global={world={units={active={}},event={fires={}}}},
}
local world=df.global.world
local block={designation={},occupancy={},tiletype={},items={}}
for x=0,15 do
    block.designation[x],block.occupancy[x],block.tiletype[x]={},{},{}
    for y=0,15 do
        block.designation[x][y]={hidden=false,flow_size=0}
        block.occupancy[x][y]={item=false,building=0}
        block.tiletype[x][y]=1
    end
end
local function pos(x) return {x=x,y=5,z=1} end
local sites,objects,defs={},{},{'ITEM_FOOD_STEW','ITEM_FOOD_ROAST'}
local buildings={
    at=function(x,y) return sites[block.occupancy[x][y].building] end,
    find=function(id) return sites[id] end,
    contains=function(b,x,y) return x>=b.x1 and x<=b.x2 and y==b.centery and not b.holes[x] end,
    kind=function(b) return b.kind end,subtype=function(b) return b.sub end,
    is_actual=function(b) return not b.plan end,complete=function(b) return b.finished end,
}
local items={
    find=function(id) return objects[id] end,
    live=function(i) return i and not i.flags.removed and not i.flags.garbage_collect and i or nil end,
    kind=function(i) return i.kind end,quantity=function(i) return i.qty end,
    container=function(i) return i.parent end,
    material_type=function(i) return i.mat end,material_index=function() return 0 end,
    material_token=function(t) return t end,subtype=function(i) return i.sub end,
    subtype_count=function() return #defs end,subtype_def=function(_,index) return {id=defs[index+1]} end,
}
local deps={
    hosts={dimensions=function() return 16,16,3 end,tile_block=function() return block end,
        unit_position=function(u) return u.pos.x,u.pos.y,u.pos.z end,
        is_active=function() return true end,is_alive=function() return true end},
    ['host-items']=items,['host-buildings']=buildings,
    ['host-jobs']={kind=function(j) return j.kind end,holder=function(j) return j.owner end,
        worker=function(j) return j.worker end},
    ['host-units']={assigned=function(u,j) return u.current==j end},
}
local env=setmetatable({
    df=df,reqscript=function(s) return assert(deps[s:match('[^/]+$')]) end,
    dfhack={units={isVisible=function(u) return not u.hidden end},
        items={getHolderBuilding=function(i) return i.holder end,getContainedItems=function(i) return i.children end}},
},{__index=_G})
local function load(name)
    local t=setmetatable({},{__index=env})
    assert(loadfile(dir..'/../'..name..'.lua','t',t))()
    return t
end
deps.wild=load('wild')
local m=load('interior')
local spec={format=10,rules={},layer=3}
local function bind(kind,key,n)
    spec.rules['interior[kind:'..kind..','..key..']']=n
end
local function group(kind,field,n,names)
    for s in names:gmatch('%S+') do bind(kind,field..':'..s,n);n=n+1 end
end
group('station','type',1,'Workshop Kitchen Furnace Still')
group('production','state',10,'idle suspended blocked queued assigned working')
group('fixture','type',20,'DisplayFurniture Weaponrack Armorstand Cabinet Bookcase Table Bed')
group('exhibit','group',30,'weapon ammo armor book gem craft food drink other mixed')
group('food','type',40,'FOOD FOOD,source:CREATURE FOOD,source:COW FOOD,subtype:ITEM_FOOD_STEW DRINK PLANT MIXED')
group('pantry','type',50,'DRINK DRINK,source:PLANT DRINK,source:BARLEY FOOD FOOD,subtype:ITEM_FOOD_STEW MIXED')
bind('food','type:MEAT,alpha:135',47)
local project=assert(m.compile(spec))
local view={x1=0,x2=15,y1=0,y2=15,z=1}
local projected={}
local samples=0
local function expect(expected,changes,removed,opacity)
    local a,b=project(view)
    samples=samples+1
    if changes then
        assert(#(a or {})==changes and #(b or {})==(removed or 0),'delta at '..samples)
        if changes==0 and not removed then assert(not a and not b) end
    end
    for _,id in ipairs(b or {}) do assert(projected[id]);projected[id]=nil end
    for _,r in ipairs(a or {}) do
        assert(r.z==view.z and r.y==5 and r.layer==3 and r.selector==r.index)
        assert(r.interior_pass==(r.index>=40 and 2 or r.index//10%2))
        projected[r.id]=r
    end
    local ids={}
    for _,r in pairs(projected) do
        assert(r.opacity==(opacity or 255))
        ids[#ids+1]=r.index
    end
    table.sort(ids)
    local got=table.concat(ids,' ')
    assert(got==expected,('sample %d expected "%s", got "%s"'):format(samples,expected,got))
    -- A second identical projection must emit no work.
    local next_a,next_b=project(view)
    assert(not next_a and not next_b)
end
local function build(x,kind,radius)
    radius=radius or 0
    local b={id=x,kind=df.building_type[kind],centerx=x,centery=5,x1=x-radius,x2=x+radius,
        y1=5,y2=5,z=1,holes={},jobs={},contained_items={},finished=true}
    sites[x]=b
    for k=b.x1,b.x2 do block.occupancy[k][5].building=x end
    return b
end
local function item(name,mat,sub)
    local i={id=#objects+1,kind=df.item_type[name],mat=mat,sub=sub or -1,flags={},qty=1,children={}}
    objects[i.id]=i
    return i
end
local function ground(i,x)
    i.flags.on_ground=true;i.pos=pos(x)
    block.items[#block.items+1]=i.id;block.occupancy[x][5].item=true
    return i
end

-- A partially built or incorrectly occupied center cannot prove a station.
local shop=build(2,'Workshop',1)
shop.sub=df.workshop_type.Kitchen
expect('2 10',2)
shop.finished=false;expect('',0,2)
shop.finished=true;shop.plan=true;expect('',0)
shop.plan=false;shop.holes[2]=true;expect('',0)
shop.holes[2]=nil;shop.z=2;expect('',0)
shop.z=1;shop.sub=df.workshop_type.Loom;expect('1 10',2)
shop.kind=df.building_type.Furnace;expect('3 10',1)
shop.kind=df.building_type.Workshop;shop.sub=df.workshop_type.Still;expect('4 10',1)
view.x2=1;expect('',0,2)
view.x2=15;expect('4 10',2)

-- A countdown alone, walking to the shop and filling a hole in its
-- bounding box are all distinct from confirmed production.
local function order()
    return {owner=shop,completion_timer=7,kind=df.job_type.PrepareMeal,flags={suspend=false,item_lost=false}}
end
local j=order()
shop.jobs={j};expect('4 13',1)
local u={pos=pos(4),flags1={caged=false}}
j.worker=u;expect('4',0,1)
u.current=j;expect('4 14',1)
u.pos=pos(3);shop.holes[3]=true;expect('4 14',0)
shop.holes[3]=nil;u.pos.z=2;expect('4 14',0)
u.pos.z=1;j.completion_timer=0;expect('4 14',0)
j.completion_timer=1;expect('4 15',1)
j.flags.item_lost=true;expect('4 12',1)
j.flags.suspend=true;expect('4 11',1)
local suspended,blocked,queued,assigned,working=order(),order(),order(),order(),order()
suspended.flags.suspend=true;blocked.flags.item_lost=true
assigned.worker={pos=pos(5),current=assigned}
working.worker={pos=pos(1),current=working}
local priority={suspended,blocked,queued,assigned,working}
for x,a in ipairs(priority) do for y,b in ipairs(priority) do
    shop.jobs={a,b}
    expect('4 '..(10+math.max(x,y)))
end end
-- Contradictory evidence in one job disqualifies the entire queue.
shop.jobs={working,j}
j.owner={};expect('4',0,1)
j.owner=shop;u.current=nil;expect('4',0)
u.current=j
for _,kind in ipairs{df.job_type.ConstructBuilding,df.job_type.DestroyBuilding,999} do
    j.kind=kind;expect('4',0)
end
shop.jobs=nil;expect('4',0)
shop.jobs={}
for k=1,256 do shop.jobs[k]=order() end
expect('4 13',1)
shop.jobs[257]=order();expect('4',0,1)
shop.finished=false;expect('',0,1)

-- A TEMP role needs a live, visible object linked back to the same holder.
local rack=build(5,'DisplayFurniture')
local function attach(name,role)
    local i=item(name)
    i.holder=rack
    rack.contained_items[#rack.contained_items+1]={item=i,use_mode=df.building_item_role_type[role or 'TEMP']}
    return i
end
attach('RING','PERM');attach('WEAPON','TEMP_PRINTHIDDEN');expect('20',1)
local piece=attach('WEAPON');expect('20 30',1)
rack.kind=df.building_type.Weaponrack;expect('21 30',1)
local extra=attach('WEAPON');expect('21 30',0)
extra.kind=df.item_type.AMMO;expect('21 39',1)
for _,flag in ipairs{'removed','garbage_collect','hidden','on_ground','spider_web'} do
    extra.flags[flag]=true;expect('21',0,1)
    extra.flags[flag]=false;expect('21 39',1)
end
extra.holder=shop;expect('21',0,1)
extra.holder=rack;extra.kind=df.item_type.CORPSE;expect('21',0)
rack.contained_items[4].item=piece;expect('21',0)
rack.contained_items[4]=nil
for n,k in ipairs{'WEAPON','AMMO','HELM','BOOK','ROUGH','RING','FOOD','DRINK','WOOD'} do
    piece.kind=df.item_type[k];expect('21 '..(29+n))
end
rack.kind=df.building_type.Bed;expect('26')
rack.kind=df.building_type.Armorstand;piece.kind=df.item_type.HELM;attach('ARMOR');expect('22 32')
rack.kind=df.building_type.Bookcase;rack.contained_items={};attach('BOOK');expect('24 33')
rack.contained_items={};expect('24',0,1)
rack.finished=false;expect('',0,1)

-- Subtype and source data are re-read after a raw remap. Exact subtype
-- wins over a source, and a missing source falls back to the generic type.
local meal=ground(item('FOOD','CREATURE_MAT:COW:MUSCLE',0),7)
expect('43',1)
defs={'ITEM_FOOD_ROAST','ITEM_FOOD_STEW'};expect('42',1)
meal.sub=1;expect('43',1)
meal.sub=999;meal.mat='CREATURE:COW:MUSCLE';expect('42',1)
meal.mat='CREATURE_MAT:YAK:MUSCLE';expect('41',1)
meal.mat=nil;expect('40',1)
meal.qty=0;expect('',0,1)
meal.qty=5;expect('40',1)
local other=ground(item('FOOD'),7);expect('40',0)
other.mat='CREATURE_MAT:COW:MUSCLE';expect('46',1)
other.kind=df.item_type.WOOD;expect('',0,1)
other.flags.hidden=true;expect('40',1)
other.flags.hidden=false;other.flags.removed=true;expect('40',0)
meal.kind=df.item_type.MEAT;expect('47',1,nil,135)
build(7,'RoadDirt');expect('47',1,nil,80)
world.units.active={{pos=pos(7),flags1={caged=false}}};expect('47',1,nil,60)
world.units.active[1].hidden=true;expect('47',1,nil,80)
world.units.active={}
build(7,'Stockpile');expect('47',1,nil,135)
world.event.fires={{pos=pos(7),timer=1}};expect('',0,1)
world.event.fires={};block.designation[7][5].hidden=true;expect('',0)
block.designation[7][5].hidden=false;block.designation[7][5].flow_size=1;expect('',0)
block.designation[7][5].flow_size=0;block.tiletype[7][5]=2;expect('',0)
block.tiletype[7][5]=1;meal.kind=df.item_type.DRINK;expect('44',1)
-- Food is suppressed on a hard center, even when its fixture isn't complete.
local table_site=build(7,'Table');expect('25',1,1)
table_site.finished=false;expect('',0,1)
block.occupancy[7][5].building=0;meal.flags.removed=true

local barrel=ground(item('BARREL'),8)
local function put(kind,mat,sub)
    local i=item(kind,mat,sub)
    i.flags.in_inventory=true;i.parent=barrel
    barrel.children[#barrel.children+1]=i
    return i
end
expect('',0)
local drink=put('DRINK','PLANT_MAT:BARLEY:DRINK');expect('52',1)
drink.mat='PLANT:BARLEY:DRINK';expect('52',0)
drink.mat='PLANT_MAT:GRASS_WHEAT_CAVE:DRINK';expect('51',1)
drink.mat='-';expect('50',1)
drink.kind=df.item_type.FOOD;drink.sub=1;expect('54',1)
drink.sub=-1;expect('53',1)
local second=put('DRINK');expect('55',1)
second.kind=df.item_type.WOOD;expect('',0,1)
second.kind=df.item_type.FOOD;second.flags.in_inventory=false;expect('',0)
second.flags.in_inventory=true;second.parent=nil;expect('',0)
second.parent=barrel;second.qty=0;expect('',0)
second.qty=1;second.flags.hidden=true;expect('',0)
second.flags.hidden=false;second.flags.container=true;second.children={item('DRINK')};expect('',0)
second.children={};expect('53',1)
barrel.children={drink,drink};expect('',0,1)
barrel.children={barrel};expect('',0)
barrel.children={}
for n=1,256 do put('FOOD') end
expect('53',1)
put('FOOD');expect('',0,1)
barrel.children={drink};expect('53',1)
local spare=ground(item('BOX'),8);expect('',0,1)
spare.flags.removed=true;expect('53',1)
barrel.children=nil;expect('',0,1)
barrel.children={drink};expect('53',1)

-- Replace independent passes together; failures stay local and disappear
-- as soon as their evidence becomes trustworthy again.
shop.finished=true;shop.jobs={working}
rack.finished=true;rack.kind=df.building_type.Cabinet;attach('BOOK')
expect('4 15 23 33 53',4)
rack.contained_items[1].item=nil;expect('4 15 23 53',0,1)
view.z=2;expect('',0,4)
view.z=1;expect('4 15 23 53',4)
view.x1=9;expect('',0,4)
view.x1=0;expect('4 15 23 53',4)
print('PASS interior survey, assignments, job precedence, displays, pantry, raw remap and deltas',samples)
