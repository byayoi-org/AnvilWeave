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
deps.wild=m
df.tiletype[10]='TreeTrunkPillar'
df.tiletype.attrs[10]={material=3}
df.tiletype.attrs[1].material=2
df.tiletype_material[2],df.tiletype_material[3]='SOIL','TREE'
df.block_square_event_type={grass=0,material_spatter=1}
df.building_type[3]='Stockpile'
local host=deps['host-buildings']
host.at=function(x,y)return b.occupancy[x][y] end
host.kind=function(s)return s.building end
local items=deps['host-items']
items.quality=function(i)return i.q end
items.material_token=function(t)return t end
items.decode=function()return {material={flags={IS_STONE=true}}} end
local h=setmetatable({},{__index=m})
assert(loadfile(dir..'/../habitat.lua','t',h))()
local spec={rules={},format=10}
local function bind(k,i)spec.rules['habitat[kind:'..k..']']=i end
for n=0,15 do bind('zone,mask:'..n,189+n) end
for n=0,3 do bind('load,tier:'..n,205+n) end
for j,fluid in ipairs{'blood','mud','vomit','other'}do
    for tier=1,3 do bind('stain,fluid:'..fluid..',tier:'..tier,205+j*3+tier) end
end
for j,k in ipairs{'ash','soil','sparse','lush','shrub','sapling','tree'}do bind('stage,stage:'..k,220+j)end
for j,mat in ipairs{'wood','stone','iron','copper','gold','glass','cloth','other','mixed'}do
    for q=0,6 do for tier=1,3 do
        bind('item,material:'..mat..',quality:'..q..',tier:'..tier,(j-1)*21+q*3+tier-1)
    end end
end
bind('item,group:gear,material:iron,quality:1,tier:2,alpha:121',250)
local function event(mat)
    local e={amount={},mat_type=mat,getType=function()return mat and 1 or 0 end}
    for x=0,15 do e.amount[x]={} for y=0,15 do e.amount[x][y]=0 end end
    return e
end
local grass,blood,mud,snow=event(),event('CREATURE:DWARF:BLOOD'),event('MUD'),event('WATER')
b.block_events={grass,blood,mud,snow}
local v={x1=0,y1=0,x2=15,y2=15,z=1}
local provider=assert(h.compile(spec))
local live={}
local function run()
    local add,del=provider(v)
    for _,id in ipairs(del or {}) do live[id]=nil end
    for _,r in ipairs(add or {}) do live[r.id]=r end
    return add,del
end
local function at(x,y,n)
    for _,r in pairs(live) do if r.x==x and r.y==y and r.habitat_pass==n then return r.index,r.opacity end end
end

local here=b.occupancy[5][5]
for i,t in ipairs{3,1,2,2,7,8,10} do
    b.tiletype[5][5]=t;grass.amount[5][5]=i==4 and 50 or 49
    run();assert(at(5,5,0)==220+i and not run())
end
b.tiletype[5][5]=1;here.building=3;here.id=1
for mask=0,15 do
    for j,p in ipairs{{5,4},{6,5},{5,6},{4,5}}do
        local c=b.occupancy[p[1]][p[2]]
        c.building=3;c.id=mask&(1<<(j-1))>0 and 1 or 2
    end
    run();assert(at(5,5,1)==189+mask and at(5,5,4)==205)
end
b.designation[5][4].hidden=true;run();assert(at(5,5,1)==203 and not at(5,4,1))
snow.amount[5][5]=100
for j,n in ipairs{1,9,10,49,50,255}do
    blood.amount[5][5]=n;mud.amount[5][5]=n
    run();assert(at(5,5,2)==209+(j-1)//2)
end
blood.amount[5][5]=0;run();assert(at(5,5,2)==214)
mud.amount[5][5]=0;run();assert(not at(5,5,2))
local p=pos(5,5)
here.item=true
local o={kind=2,n=1,pos=p,flags={on_ground=true}}
objects[1]=o;b.items={1,1}
for j,token in ipairs{':WOOD',0,'INORGANIC:IRON','INORGANIC:COPPER','INORGANIC:GOLD','GLASS_CLEAR','thread','RUBY'}do
    o.kind=j==7 and 4 or 2
    o.mat=token
    if token==0 then items.material_token=function(t)return 'INORGANIC:GRANITE' end
    else items.material_token=function(t)return t end end
    for q=0,6 do for _,n in ipairs{1,2,4,5,2000}do
        o.q,o.n=q,n
        run()
        local tier=n==1 and 1 or n<5 and 2 or 3
        assert(at(5,5,3)==(j-1)*21+q*3+tier-1 and at(5,5,4)==205+tier)
    end end
end
o.kind,o.mat,o.q,o.n=3,'INORGANIC:IRON',1,2
-- Change mock item kind to an actual gear token.
df.item_type[3]='SHIELD'
run();assert(at(5,5,3)==250 and select(2,at(5,5,3))==121)
objects[2]={kind=2,n=4,q=0,pos=p,mat='INORGANIC:GOLD',flags={on_ground=true}}
b.items={1,2};run();assert(at(5,5,3)==170 and at(5,5,4)==208)
objects[2].flags.hidden=true;run();assert(at(5,5,3)==250)
o.flags.on_ground=false;run();assert(not at(5,5,3) and at(5,5,4)==205)
here.building=1;run();assert(not at(5,5,0) and not at(5,5,1))
here.building=3;b.designation[5][5].flow_size=1;run();assert(not at(5,5,1))
b.designation[5][5].flow_size=0;fires[1]={pos=p,timer=1};run();assert(not at(5,5,0))
fires[1]=nil
for j=1,2049 do b.items[j]=1 end
run();assert(not at(5,5,4) and at(5,5,1))
v.z=2;run();assert(not next(live))
print('PASS habitat: 7 stages, 16 stockpile masks, spatter thresholds, material/quality/quantity variants, filters and invalidation')
