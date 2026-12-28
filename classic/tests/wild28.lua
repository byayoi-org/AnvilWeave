-- Pure Lua provider tests. Mock data exercises missing and contradictory
-- evidence separately from the two runs of the native game.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local b={designation={},occupancy={},tiletype={},items={},flows={}}
for x=0,15 do
    b.designation[x],b.occupancy[x],b.tiletype[x]={},{},{}
    for y=0,15 do
        b.designation[x][y]={hidden=false,flow_size=0}
        b.occupancy[x][y]={item=false,building=0}
        b.tiletype[x][y]=1
    end
end
local fires,units,objects={},{},{}
local tick,w=0,1
local df={global={world={event={fires=fires},units={active=units},
    raws={plants={all={[0]={id='TEA',growths={[0]={id='LEAVES',mat_type=40},
    {id='NUT',mat_type=41},{}}},{}}}}}},
    tiletype={'SoilFloor','GrassLightFloor1','Ashes1','BurningTreeTrunk','TreeDeadTrunkPillar',
        'Fire','Shrub','Sapling','Wall',attrs={{shape=1},{shape=1,material=1},
        {},{},{},{},{},{},{shape=2}}},
    tiletype_shape={'FLOOR','WALL'},tiletype_material={'GRASS_LIGHT'},
    flow_type={Smoke=1},building_type={'Statue','RoadDirt'},
    item_type={'WOOD','BAR','BOOT','THREAD','PLANT_GROWTH','CORPSE'}}
local function pos(x,y) return {x=x,y=y,z=1} end
local deps={hosts={dimensions=function()return 16,16,2 end,tile_block=function()return b end,
    unit_position=function(u)return u.x,u.y,u.z end,is_active=function()return true end,is_alive=function()return true end},
    ['host-time']={tick=function()return tick end},wind={sample=function()return w end},
    ['host-items']={find=function(id)return objects[id] end,live=function(o)return o end,
        kind=function(i)return i.kind end,quantity=function(i)return i.n end,
        subtype=function(i)return i.sub end,material_index=function()return 0 end,
        material_type=function(i)return i.mat end},
    ['host-buildings']={at=function(x,y)return b.occupancy[x][y].building end,
        kind=function(i)return i end,contains=function()return true end}}
local m=setmetatable({df=df,dfhack={units={isVisible=function()return true end}},
    reqscript=function(k)return assert(deps[k:match('[^/]+$')])end},{__index=_G})
assert(loadfile(dir..'/../wild.lua','t',m))()
for _,k in ipairs{'front','front,mask:01','smoke,alpha:0','stack,group:wood,tier:4',
        'sprout,mask:0','stack,tier:1','stack,group:stack,tier:1','ash,group:bar','fire','stack,group:bar,tier:1,alpha:256'} do
    assert(not m.parse('wild[kind:'..k..']'),k)
end
local spec={format=10,rules={},tracks={}}
local function rule(k,i)spec.rules['wild[kind:'..k..']']=i end
for n=0,15 do rule('front,mask:'..n,120+n) end
for i,k in ipairs{'blaze','smoke','plume','ash','sprout'} do rule(k,132+i*4) end
for i,k in ipairs{'char','newgrass','grass','sapling','shrub','spark','cinder','litter'} do rule(k,155+i) end
for j,k in ipairs{'wood','mixed','other','food'} do
    for tier=1,3 do rule('stack,group:'..k..',tier:'..tier,200+j*10+tier) end
end
spec.tracks['wild[kind:sprout]']={frames={152,154,153,155},ticks=2}
local v={x1=0,y1=0,x2=15,y2=15,z=1}
local provider=assert(m.compile(spec))
local live={}
local function run()
    local add,del=provider(v)
    for _,id in ipairs(del or {}) do live[id]=nil end
    for _,r in ipairs(add or {}) do live[r.id]=r end
    return add,del
end
local function at(x,y,n)
    for _,r in pairs(live) do if r.x==x and r.y==y and r.wild_pass==n then return r.index,r.opacity end end
end
for mask=0,15 do
    for k,p in ipairs{{4,3},{5,4},{4,5},{3,4}} do
        b.tiletype[p[1]][p[2]]=mask&(1<<(k-1))>0 and 6 or 1
    end
    b.tiletype[4][4]=4
    run()
    assert(at(4,4,4)==120+mask and at(4,4,5)==136 and not run())
end
assert(at(5,3,7))
w=-1;run();assert(at(3,3,7))
w=0;run();assert(not at(3,3,7))
w=1;b.designation[5][4].hidden=true;run()
assert(at(4,4,4)==133 and not at(5,4,5) and not at(5,3,7))
b.tiletype[4][4]=3;run();assert(at(4,4,1)==148 and at(4,4,6)==162)
b.tiletype[4][4]=2;run();assert(at(4,4,0)==157 and at(4,4,2)==152 and not run())
for i=1,32 do
    tick=i;run()
    if tick<8 then assert(at(4,4,2)==({152,154,153,155})[tick//2+1]) else assert(not at(4,4,2)) end
    assert(at(4,4,0)==(tick<32 and 157 or 158))
end
for _,mode in ipairs{'rewind','late','hide','revisit','liquid'} do
    tick=10;b.tiletype[7][7]=3;run()
    if mode=='rewind' then tick=9 elseif mode=='late' then tick=15
    elseif mode=='hide' then b.designation[7][7].hidden=true;run();b.designation[7][7].hidden=false
    elseif mode=='liquid' then b.designation[7][7].flow_size=3;run();b.designation[7][7].flow_size=0
    else v.z=0;run();v.z=1 end
    b.tiletype[7][7]=2;run();assert(at(7,7,0)==158 and not at(7,7,2))
end
local p=pos(9,9)
fires[1]={pos=p,timer=1};run();assert(at(9,9,4)==120)
fires[1].timer=0;run();assert(not at(9,9,4))
for i,n in ipairs{5,50,78} do b.flows[i]={pos=p,type=1,density=n,flags={DEAD=false}} end
run();assert(at(9,9,8)==144)
b.flows[2].flags.DEAD=true;b.flows[3].type=2;run();assert(at(9,9,8)==140)
b.occupancy[9][9]={item=true,building=1};run();assert(not at(9,9,8))
b.occupancy[9][9].building=2;run();assert(select(2,at(9,9,8))==80)
units[1]={x=9,y=9,z=1,flags1={caged=false}};run();assert(select(2,at(9,9,8))==60)
local function obj(i,n)return {pos=p,kind=i,n=n,flags={on_ground=true}} end
objects[1],objects[2]=obj(1,1),obj(1,3)
b.items={1,1};run();assert(at(9,9,3)==211)
b.items={1,2};run();assert(at(9,9,3)==212)
objects[2].n=4;run();assert(at(9,9,3)==213)
objects[2].kind=2;run();assert(at(9,9,3)==223)
for _,flag in ipairs{'hidden','spider_web'} do
    objects[2].flags[flag]=true;run();assert(at(9,9,3)==211)
    objects[2].flags[flag]=false
end
objects[2].flags.on_ground=false;run();assert(at(9,9,3)==211)
objects[1].kind=6;run();assert(not at(9,9,3))
objects[1].kind=5;objects[1].mat=40;objects[1].sub=0;run();assert(at(9,9,3)==163)
objects[1].sub=1;run();assert(not at(9,9,3))
objects[1].mat=41;run();assert(at(9,9,3)==241)
spec.fruit_layer={nut={TEA=true}};run();assert(not at(9,9,3))
objects[1].kind=1
for j=1,2049 do b.items[j]=1 end
run();assert(not at(9,9,3) and at(9,9,8)==140)
print('PASS wild: 16 fire masks, corners, smoke, regrowth transitions, invalidation, stack limits and ground evidence')
