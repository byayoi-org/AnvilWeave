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
            b.designation[x][y]={hidden=false,flow_size=0,subterranean=z==0}
            b.occupancy[x][y]={building=0,item=false}
        end
    end
end
local function set(x,y,z,t,p)
    blocks[z].tiletype[x][y]=t
    owners[key(x,y,z)]=p
end
local function tree(x)
    local p={pos={x=x,y=8,z=1},material=0,tree_info={body_height=3,roots_depth=1}}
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
local df={global={world={raws={plants={all={[0]={id='APPLE',growths={f}},{id='CAVE_BUSH'}, {}}}},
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
for _,name in ipairs{'canopy','arbor'} do
    local m=setmetatable({df=df,dfhack={units={isVisible=function(a)return a.visible end}},
        reqscript=function(k)return assert(deps[k:match('[^/]+$')])end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    deps[name]=m
end
local env=deps.arbor
for _,k in ipairs{'kind:join','kind:join,mask:00','kind:join,mask:16','kind:tree,phase:1',
    'kind:tree,side:right','kind:pick,mask:2','kind:fall','kind:fall,side:right,phase:6',
    'kind:tree,species:apple','kind:tree,alpha:0','kind:tree,alpha:256','kind:root,kind:fungus'} do
    assert(not env.parse('arbor['..k..']'),k)
end
local spec={format=10,columns=20,rules={}}
local function rule(k,n)spec.rules['arbor[kind:'..k..']']=n end
rule('tree',0);rule('fungus',26);rule('root',30);rule('root,species:APPLE',31)
rule('bud',28);rule('ripe',29);rule('trunk',34);rule('stump',35);rule('pick',36)
for m=0,15 do rule('join,mask:'..m,40+m) end
for i=1,5 do
    rule('fall,side:left,phase:'..i,100+(i-1)*120)
    rule('fall,side:right,phase:'..i,110+(i-1)*120)
end
local v={x1=0,x2=15,y1=0,y2=15,z=0}
local provider=assert(env.compile(spec))
local function find(rows,x,y,pass)
    for _,r in ipairs(rows or {}) do if r.x==x and r.y==y and r.arbor_pass==pass then return r end end
end
local function tile(x,y,pass)
    local rows=assert(env.compile(spec))(v)
    local r=find(rows,x,y,pass)
    return r and r.index
end
assert(tile(7,8,0)==31 and tile(9,8,0)==26)
blocks[1].designation[7][8].hidden=true
assert(not tile(7,8,0))
blocks[1].designation[7][8].hidden=false
a.tree_info.roots_depth=0;assert(not tile(7,8,0));a.tree_info.roots_depth=1
v.z=2;v.x2=7
assert(tile(7,8,1)==43 and tile(7,7,1)==44)
blocks[2].designation[8][8].hidden=true;assert(tile(7,8,1)==41)
blocks[2].designation[8][8].hidden=false
v.z=1;v.x2=15
assert(tile(7,6,7)==28 and tile(5,5,0)==28)
year=150;assert(tile(7,6,7)==29)
year=201;assert(not tile(7,6,7))
f.timing_1=403100;f.timing_2=100;year=0;assert(tile(7,6,7)==29)
year=403199;assert(tile(7,6,7)==28)
f.timing_1=-1;f.timing_2=-1;assert(tile(5,5,0)==29)
blocks[1].items={1};blocks[1].occupancy[5][5].item=true
assert(not tile(5,5,0))
item.flags.on_ground=false;assert(tile(5,5,0)==29)
local u={id=1,x=6,y=5,z=1,visible=true,flags1={caged=false},job={},actions={{type=1}}}
local j={worker=u,job_type=2,pos={x=5,y=5,z=1}}
u.job.current_job=j;units[1]=u
assert(tile(5,5,8)==36)
u.actions[1].type=2;assert(not tile(5,5,8))
u.y=8;u.x=8;j.job_type=1;j.pos=a.pos
provider(v);set(7,8,1,1);tick=1
assert(not find(provider(v),7,8,10)) -- movement did not arm a fall
local function chop(x)
    tree(7);u.x=x;u.actions[1].type=1;tick=tick+1
    provider=assert(env.compile(spec))
    provider(v);set(7,8,1,1);tick=tick+1
end
chop(8)
local rows=provider(v)
assert(find(rows,7,8,9) and find(rows,7,8,10).index==187)
assert(provider(v)==nil)
tick=tick+2;assert(find(provider(v),7,8,10).index==307)
tick=tick-1;assert(not find(provider(v),7,8,10))
chop(6)
for i=0,9 do
    rows=provider(v)
    if i%2==0 then assert(find(rows,7,8,10).index==192+(i//2)*120) else assert(not rows) end
    tick=tick+1
end
local _,removed=provider(v)
assert(removed and #removed>1)
chop(6);v.z=0;provider(v);v.z=1;assert(not find(provider(v),7,8,10))
chop(8);tick=tick+4;assert(not find(provider(v),7,8,10))
chop(8);blocks[1].designation[7][8].hidden=true;assert(not find(provider(v),7,8,10))
print('PASS arbor joins, halo ownership, roots, underground, fruit windows and drops, real worker gate, 2 directions, 5 phases, pause, removal and reset')
