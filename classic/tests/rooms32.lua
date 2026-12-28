-- Lua 5.3 / 5.4. No game, save or DFHack installation required. Exercise
-- the real survey and projector, including halo cells outside the viewport.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(words)
    local e={}
    for s in words:gmatch('%S+') do e[#e+1]=s;e[s]=#e end
    return e
end
local zones={}
local world={units={active={}},event={fires={}},buildings={other={ACTIVITY_ZONE=zones}}}
local df={
    tiletype={'SoilFloor','Wall',attrs={{shape=1,material=1},{shape=2,material=1}}},
    tiletype_shape={'FLOOR','WALL'},tiletype_material={'SOIL'},
    building_type=enum('Workshop Furnace Chair Bed Table Cabinet Box Door Statue Bookcase DisplayFurniture Weaponrack Armorstand Coffin WindowGlass WindowGem Hatch TractionBench'),
    workshop_type=enum('Kitchen Still Loom'),job_type=enum('PrepareMeal ConstructBuilding DestroyBuilding'),
    civzone_type=enum('Bedroom DiningHall Dormitory Office Tomb Barracks MeetingHall'),
    abstract_building_type=enum('HOSPITAL INN_TAVERN TEMPLE LIBRARY GUILDHALL'),
    item_type=enum('WOOD BOULDER BAR CLOTH PLANT FOOD DRINK FIGURINE MEAT FISH'),
    building_item_role_type={TEMP=0,PERM=1},job_role_type={Reagent=1},
    global={world=world},
}
local b={designation={},occupancy={},tiletype={},items={}}
local sites={}
local function reset()
    sites={}
    for x=0,15 do
        b.designation[x],b.occupancy[x],b.tiletype[x]={},{},{}
        for y=0,15 do
            b.designation[x][y]={outside=false,hidden=false,flow_size=0}
            b.occupancy[x][y]={item=false,building=0}
            b.tiletype[x][y]=1
        end
    end
end
local function build(x,y,kind)
    local id=x*16+y+1
    local site={id=id,kind=assert(df.building_type[kind]),centerx=x,centery=y,x1=x,x2=x,y1=y,y2=y,z=1,
        jobs={},contained_items={},finished=true,mat_type=1,mat_index=0}
    sites[id]=site
    b.occupancy[x][y].building=id
    return site
end
local loc={id=0,site_id=24,getType=function(self) return self.kind end}
local site={id=24,buildings={loc}}
local flags={'WOOD','IS_STONE','IS_METAL','IS_GLASS','IS_GEM','BONE','CLAY','THREAD_PLANT'}
local deps={
    hosts={dimensions=function() return 16,16,3 end,tile_block=function() return b end,
        unit_position=function(u) return u.pos.x,u.pos.y,u.pos.z end,
        is_active=function() return true end,is_alive=function() return true end},
    ['host-buildings']={
        at=function(x,y) return sites[b.occupancy[x][y].building] end,
        find=function(id) return sites[id] end,
        contains=function(o,x,y)
            return x>=o.x1 and x<=o.x2 and y>=o.y1 and y<=o.y2 and x~=o.hole
        end,
        kind=function(o) return o.kind end,subtype=function(o) return o.sub end,
        is_actual=function(o) return not o.plan end,complete=function(o) return o.finished end,
    },
    ['host-items']={
        live=function(i) return i and not i.flags.removed and i or nil end,
        kind=function(i) return i.kind end,
        material_type=function(i) return i.mat end,material_index=function() return 0 end,
        decode=function(t)
            if flags[t] then
                return {material={flags={[flags[t]]=true},
                    reaction_product=t==7 and {id={'FIRED_MAT'}} or nil}}
            end
        end,
    },
    ['host-jobs']={kind=function(j) return j.kind end,holder=function(j) return j.owner end,
        worker=function(j) return j.worker end},
    ['host-units']={assigned=function(u,j) return u.current==j end},
}
local env=setmetatable({
    df=df,reqscript=function(s) return assert(deps[s:match('[^/]+$')]) end,
    dfhack={units={isVisible=function(u) return not u.hidden end},
        world={getCurrentSite=function() return site end},
        items={getHolderBuilding=function(i) return i.holder end}},
},{__index=_G})
local function load(name)
    local t=setmetatable({},{__index=env})
    assert(loadfile(dir..'/../'..name..'.lua','t',t))()
    return t
end
deps.wild=load('wild')
local m=load('rooms')
local spec={format=10,rules={},layer=3}
local function bind(k,i)
    local name='rooms['..k..']'
    local rule=assert(m.parse(name),name)
    assert(rule.animated==(i==77))
    spec.rules[name]=i
end
local function group(kind,field,words,n)
    for s in words:gmatch('%S+') do bind('kind:'..kind..','..field..':'..s,n);n=n+1 end
end
group('zone','type','Bedroom DiningHall Dormitory Office Tomb Barracks MeetingArea Hospital Tavern Temple Library Guildhall',0)
group('base','type','Chair Bed Table Cabinet Box Door Statue Bookcase DisplayFurniture Weaponrack Armorstand Coffin WindowGlass WindowGem Hatch TractionBench',12)
group('station','type','Workshop Furnace Kitchen Still Carpenters Masons Craftsdwarfs MetalsmithsForge',28)
for n=0,15 do bind('kind:join,type:Table,mask:'..n,36+n) end
for i,d in ipairs{'N','E','S','W'} do
    bind('kind:facing,type:Chair,dir:'..d,51+i)
    bind('kind:facing,type:Bed,dir:'..d,55+i)
end
for i,d in ipairs{'open','closed'} do
    bind('kind:gate,type:Door,state:'..d,59+i)
    bind('kind:gate,type:Hatch,state:'..d,61+i)
end
group('finish','material','wood stone metal glass gem bone clay cloth',64)
group('work','state','idle queued assigned suspended blocked working',72)
group('input','group','food wood stone metal other',79)
group('output','group','food drink craft other',84)
bind('kind:lamp,type:Statue',88)
group('glow','tier','1 2 3',89)
group('shade','tier','1 2',92)
bind('kind:input,group:mixed',94)
bind('kind:output,group:mixed',95)
for _,s in ipairs{'kind:zone,type:Tavern,alpha:256','kind:lamp,type:Statue,alpha:0','kind:glow,tier:4',
    'kind:gate,type:WindowGlass,state:open','kind:gate,type:Door,state:ajar',
    'kind:join,type:Table,mask:16','kind:join,type:Table,mask:03','kind:facing,type:Chair,dir:NE',
    'kind:facing,type:Door,dir:W','kind:finish,material:paper','kind:input,group:craft','kind:lamp',
    'kind:zone,type:Office,type:Bedroom','kind:work,state:idle,mask:1'} do
    assert(not m.parse('rooms['..s..']'),s)
end
local _,err=m.compile{format=9,rules=spec.rules}
assert(err=='unknown_rule')
_,err=m.compile{format=10,rules={['rooms[kind:glow,tier:3]']=2,['rooms[tier:3,kind:glow,alpha:123]']=3}}
assert(err=='duplicate_condition')
local project=assert(m.compile(spec))
local v={x1=6,x2=6,y1=6,y2=6,z=1}
local samples,projected=0,{}
local function check(expected)
    samples=samples+1
    local a,d=project(v)
    for _,id in ipairs(d or {}) do assert(projected[id]);projected[id]=nil end
    for _,row in ipairs(a or {}) do
        assert(row.x==v.x1 and row.y==v.y1 and row.z==v.z and row.layer==3 and row.selector==row.index)
        local p=row.rooms_pass
        local alpha=({[0]=95,[1]=row.index==92 and 80 or 140,[2]=(row.index-89)*50+70})[p] or 255
        if #world.units.active>0 then alpha=60 end
        assert(row.opacity==alpha)
        projected[row.id]=row
    end
    local passes={}
    for _,row in pairs(projected) do
        local p=row.rooms_pass
        assert(expected[p]==row.index and not passes[p],('unexpected %d/%d at %d'):format(p,row.index,samples))
        passes[p]=true
    end
    for p,i in pairs(expected) do assert(passes[p],('missing %d/%d at %d'):format(p,i,samples)) end
    a,d=project(v)
    assert(not a and not d)
end

-- Active civzones and their current-site location links, including id 0.
reset()
local z={x1=4,y1=3,x2=9,y2=10,z=1,spec_sub_flag={active=true},location_id=-1,site_id=-1}
zones[1]=z
for i in ipairs(df.civzone_type) do z.type=i;check{[0]=i-1} end
z.location_id,z.site_id=0,24
for i in ipairs(df.abstract_building_type) do loc.kind=i;check{[0]=i+6} end
z.site_id=32;check{[0]=6}
z.site_id=24;z.hole=6;check{}
z.hole=nil;z.spec_sub_flag.active=false;check{}
z.spec_sub_flag.active=true
zones[2]={x1=6,y1=6,x2=6,y2=6,z=1,type=1,spec_sub_flag={active=true}}
check{}
zones[2]=nil
b.occupancy[6][6].item=true;check{}
b.occupancy[6][6].item=false
b.designation[6][6].outside=true;check{[0]=11}
b.designation[6][6].hidden=true;check{}
zones[1]=nil

-- Every join, orientation, ambiguous neighbour fallback and material.
local dx,dy={0,1,0,-1},{-1,0,1,0}
for n=0,15 do
    reset();build(6,6,'Table')
    for i=1,4 do if n&(1<<(i-1))~=0 then build(6+dx[i],6+dy[i],'Table') end end
    check{[3]=36+n,[4]=64}
end
for i=1,4 do
    for _,f in ipairs{{'Chair','Table',51,12},{'Bed','Cabinet',55,13}} do
        reset();build(6,6,f[1])
        local neighbour=build(6+dx[i],6+dy[i],f[2])
        check{[3]=f[3]+i,[4]=64}
        neighbour.finished=false;check{[3]=f[4],[4]=64}
        neighbour.finished=true
        build(6-dx[i],6-dy[i],f[2])
        check{[3]=f[4],[4]=64}
        b.designation[6-dx[i]][6-dy[i]].hidden=true
        check{[3]=f[3]+i,[4]=64}
    end
end
reset()
local door=build(6,6,'Door')
for i=1,8 do door.mat_type=i;check{[3]=17,[4]=63+i} end
door.mat_type=-1
door.door_flags={closed=true};check{[3]=61}
door.door_flags.closed=false;check{[3]=60}
door.kind=df.building_type.Hatch;check{[3]=62}
door.door_flags.closed=1;check{[3]=63}
door.kind=df.building_type.WindowGlass;check{[3]=24}
door.kind=df.building_type.WindowGem;check{[3]=25}
door.plan=true;check{}

-- Light cannot travel through walls, hidden/occupied cells or the outdoors.
reset()
build(6,6,'Statue');check{[3]=18,[4]=64,[8]=88}
b.designation[6][6].outside=true;check{[3]=18,[4]=64}
for i=1,3 do
    reset();build(6-i,6,'Statue')
    check{[1]=i==1 and 92 or nil,[2]=92-i}
end
b.tiletype[4][6]=2;check{}
b.tiletype[4][6]=1;b.designation[4][6].outside=true;check{}
b.designation[4][6].outside=false;b.occupancy[4][6].item=true;check{}
b.occupancy[4][6].item=false
build(6,5,'Chair');check{[1]=92,[2]=89}
build(5,5,'Chair');check{[1]=93,[2]=89}
build(5,6,'Chair');check{[1]=93}
build(6,7,'Statue');check{[1]=93,[2]=91}
world.units.active[1]={pos={x=6,y=6,z=1},flags1={caged=false}}
check{[1]=93,[2]=91}
world.units.active[1]=nil
world.event.fires[1]={pos={x=6,y=6,z=1},timer=10}
check{}
world.event.fires[1]=nil

-- A walk to the shop is not work. Items transit from referenced physical
-- reagents to an unreferenced prepared meal already flagged for hauling.
reset()
local shop=build(6,6,'Workshop')
shop.sub=df.workshop_type.Kitchen
shop.mat_type=-1
check{[3]=30,[5]=72}
local job={kind=1,items={},owner=shop,flags={},completion_timer=31}
shop.jobs[1]=job
check{[3]=30,[5]=73}
job.worker={pos={x=2,y=6,z=1},current=job}
check{[3]=30,[5]=74}
job.worker.pos.x=6;check{[3]=30,[5]=77}
job.flags.suspend=true;check{[3]=30,[5]=75}
job.flags.suspend=false;job.flags.item_lost=true;check{[3]=30,[5]=76}
job.flags.item_lost=false
local function held(id,kind)
    local i={id=id,kind=df.item_type[kind],mat=3,flags={in_job=true},holder=shop}
    shop.contained_items[id]={item=i,use_mode=0}
    return i
end
local meal=held(1,'FOOD')
local plant=held(2,'PLANT')
local fish=held(3,'FISH')
job.items={{item=plant,role=1},{item=fish,role=1}}
check{[3]=30,[5]=77,[6]=79,[7]=84}
meal.flags.hidden=true;check{[3]=30,[5]=77}
meal.flags.hidden=false
shop.contained_items[1].use_mode=1
check{[3]=30,[5]=77,[6]=79}
shop.contained_items[1].use_mode=0
fish.kind=df.item_type.WOOD
check{[3]=30,[5]=77,[6]=94,[7]=84}
job.items[2]=nil
for i,name in ipairs{'PLANT','WOOD','BOULDER','BAR','CLOTH'} do
    plant.kind=df.item_type[name]
    check{[3]=30,[5]=77,[6]=78+i,[7]=84}
end
job.items[2]={item=meal,role=2};check{[3]=30,[5]=77,[6]=83}
shop.jobs={};shop.contained_items[2]=nil;shop.contained_items[3]=nil
for i,name in ipairs{'FOOD','DRINK','FIGURINE','CLOTH'} do
    meal.kind=df.item_type[name]
    check{[3]=30,[5]=72,[7]=83+i}
end
held(2,'FOOD');check{[3]=30,[5]=72,[7]=95}
meal.holder=nil;check{[3]=30,[5]=72}
v.z=2;check{}
v.z=1;check{[3]=30,[5]=72}
v.x2=17;check{}
print(('rooms32 OK %d host samples and %d stable repeats'):format(samples,samples))
