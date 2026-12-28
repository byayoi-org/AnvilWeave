-- One synthetic map, actual observation and projection providers. No game.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks,owners={},{}
local tick,year=0,100
local function block(x,y,z)return blocks[z]end
local function key(x,y,z)return z*256+x*16+y end
for z=0,4 do
    local b={tiletype={},designation={},occupancy={},items={}}
    blocks[z]=b
    for x=0,15 do
        b.tiletype[x],b.designation[x],b.occupancy[x]={},{},{}
        for y=0,15 do
            b.tiletype[x][y]=1
            b.designation[x][y]={hidden=false,outside=false,flow_size=0,subterranean=z==0}
            b.occupancy[x][y]={building=0,item=false}
        end
    end
end
local function set(x,y,z,t,p)
    blocks[z].tiletype[x][y]=t
    owners[key(x,y,z)]=p
end
local function tree(x)
    local p={pos={x=x,y=8,z=1},material=0,damage_flags={dead=false},tree_info={body_height=3,roots_depth=1}}
    set(x,8,1,2,p)
    return p
end
local a,b=tree(7),tree(12)
set(7,8,0,4,a)
set(7,8,2,3,a)
set(7,7,2,5,a)
set(8,8,2,2,a)
set(6,8,2,3,b) -- same species, different tree
set(9,8,0,6,{pos={x=9,y=8,z=0},material=1})
set(5,5,1,6,{pos={x=5,y=5,z=1},material=0})
local f={id='FRUIT',timing_1=100,timing_2=200,mat_type=13}
local units={}
local df={global={world={raws={plants={all={[0]={id='APPLE',growths={f,{}}},{id='CAVE_BUSH'}, {}}}},
    units={active=units}}},job_type={'FellTree','GatherPlants'},unit_action_type={'Job','Move'},item_type={PLANT_GROWTH=9},
    tiletype={'Floor','TreeTrunkPillar','TreeBranches','TreeRoots','TreeCapWallS','Shrub',
        attrs={{shape=1},{shape=2,material=1},{shape=2,material=1},{shape=2,material=2},
            {shape=2,material=3},{shape=3}}},
    tiletype_shape={'FLOOR','WALL','SHRUB'},tiletype_material={'TREE','ROOT','MUSHROOM'}}
local host={dimensions=function()return 16,16,5 end,tile_block=block,
    plant_at=function(x,y,z)return owners[key(x,y,z)] end,unit_position=function(u)return u.x,u.y,u.z end,
    is_active=function()return true end,is_alive=function()return true end}
local item={pos={x=5,y=5,z=1},flags={on_ground=true}}
local items={find=function()return item end,live=function(i)return i end,kind=function()return 9 end,
    material_type=function()return 13 end,material_index=function()return 0 end,subtype=function()return 1 end}
local deps={hosts=host,['host-items']=items,['host-buildings']={},
    ['host-time']={tick=function()return tick end,year_tick=function()return year end},
    ['host-jobs']={kind=function(j)return j.job_type end,worker=function(j)return j.worker end}}
for _,name in ipairs{'canopy','forest'} do
    local m=setmetatable({df=df,dfhack={units={isVisible=function(a)return a.visible end}},
        reqscript=function(k)return assert(deps[k:match('[^/]+$')])end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    deps[name]=m
end
local env=deps.forest
for _,k in ipairs{'kind:pick','kind:tree,kind:dead','kind:drop,alpha:256','kind:nut,species:a',
    'kind:crown,phase:2','kind:flame,alpha:0','kind:fire','kind:tree,'} do
    assert(not env.parse('forest['..k..']'),k)
end
local spec={format=10,columns=20,rules={},tracks={}}
local function rule(k,n) spec.rules['forest[kind:'..k..']']=n end
rule('tree',0);rule('damaged',5);rule('burning',10);rule('dead',15)
rule('fruit',108);rule('fruit,species:APPLE',200);rule('pile',109);rule('heap',110)
rule('flame',100);rule('ember',104);rule('drop',114);rule('scar',119);rule('crown',118)
spec.tracks['forest[kind:drop]']={frames={114,117,115,116},ticks=2}
local v={x1=0,x2=15,y1=0,y2=15,z=1}
local site
df.building_type={'Statue','RoadPaved'}
deps['host-buildings']={at=function()return site end,kind=function(b)return b.kind end,contains=function()return true end}
deps.wind={sample=function()return 1 end}
df.global.world.event={fires={}}
local fires=df.global.world.event.fires
local n=1
items.quantity=function()return n end
item.pos.x,item.pos.y=5,10
local provider=assert(env.compile(spec))
local live={}
local function update()
    local add,remove=provider(v)
    for _,id in ipairs(remove or {}) do live[id]=nil end
    for _,r in ipairs(add or {}) do live[r.id]=r end
    return add,remove
end
local function get(x,y,pass)
    for _,r in pairs(live) do if r.x==x and r.y==y and r.forest_pass==pass then return r end end
end
local g=blocks[1]
tick=4
update()
assert(get(7,4,0).dx==0 and not update())
g.designation[6][8].outside=true
update()
assert(get(7,4,0).dx==6 and get(12,4,0).dx==0)
g.occupancy[8][4].building=1
site={kind=1}
update()
assert(not get(8,4,0) and get(7,4,0).cut==1)
site.kind=2
update()
assert(get(8,4,0).opacity==80 and get(7,4,0).edge_opacity==80 and get(7,4,0).cut==0)
local u={id=1,x=8,y=4,z=1,visible=true,flags1={caged=false},job={},actions={{type=1}}}
units[1]=u
update()
assert(get(8,4,0).opacity==60 and get(7,4,0).edge_opacity==60)
site.kind=1;update();assert(not get(8,4,0))
u.y=8
u.job.current_job={worker=u,job_type=1,pos=a.pos}
update()
assert(get(7,8,4).index==87 and get(7,8,6))
u.actions[1].type=2;update()
assert(get(7,8,4).index==82 and not get(7,8,6))
a.damage_flags.dead=true;update()
assert(get(7,8,4).index==97 and get(7,4,0).dx==0)
fires[1]={pos=a.pos,timer=2}
update()
assert(get(7,8,4).index==92 and get(7,8,7) and get(7,7,8))
fires[1].timer=0;update()
assert(not get(7,8,7) and get(7,8,4).index==97)
g.designation[7][8].hidden=true;v.z=2;update()
assert(not get(7,8,5))
g.designation[7][8].hidden=false;update()
assert(get(7,8,5))
v.z=1
g.occupancy[5][10].item=true;g.items={1,1}
update()
assert(get(5,10,9).index==200 and not get(5,9,10)) -- re-enter, don't replay or double count
n=2;update()
assert(get(5,10,9).index==109 and get(5,9,10).index==114 and not update())
tick=6;update();assert(get(5,9,10).index==117)
tick=8;update();assert(get(5,9,10).index==115)
n=5;update();assert(get(5,10,9).index==110 and get(5,9,10).index==114)
tick=3;update();assert(not get(5,9,10))
item.flags.on_ground=false;update();assert(not get(5,10,9))
item.flags.on_ground=true;tick=9;update();assert(not get(5,9,10))
g.designation[5][10].hidden=true;update();assert(not get(5,10,9))
g.designation[5][10].hidden=false;update();assert(not get(5,9,10))
g.items={};update();g.items={1};update()
assert(get(5,9,10))
for i=1,8 do tick=tick+1;update() end
assert(not get(5,9,10))
for i=2,2049 do g.items[i]=i end
update();assert(not get(5,10,9) and get(7,8,4))
g.items={1};update();assert(not get(5,9,10))
print('PASS forest: wind field, hard stop, soft edges, unit, axe, fire, visibility, item counts, drop clock and reset')
