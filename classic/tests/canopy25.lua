-- Regression without DF: Z slice identity, incomplete profiles, selector
-- precedence, shelter, active jobs and invalidation of removed actors/trees.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local year,tick=0,0
local blocks,plants={},{}
local function at(x,y,z) return z*256+x*16+y end
for z=0,5 do
    local b={tiletype={},designation={},occupancy={}}
    for i=0,15 do
        b.tiletype[i],b.designation[i],b.occupancy[i]={},{},{}
        for j=0,15 do
            b.tiletype[i][j]=1
            b.designation[i][j]={flow_size=0,hidden=false}
            b.occupancy[i][j]={building=0}
        end
    end
    blocks[z]=b
end
local function set(x,y,z,tt,p) blocks[z].tiletype[x][y]=tt;plants[at(x,y,z)]=p end
local function plant(x,y,m)
    return {pos={x=x,y=y,z=0},material=m}
end
local function tree(x)
    local p=plant(x,8,0)
    p.tree_info={dim_x=5,dim_y=5,body_height=5}
    set(x,8,0,2,p)
    return p
end
local a=tree(8)
local b=tree(12)
set(8,8,1,3,a)
set(9,8,2,4,a)
set(10,8,4,5,b) -- neighbouring canopy overhang
set(6,3,0,6,plant(6,3,1))
set(7,3,0,6,plant(7,3,2))
set(8,3,0,6,plant(8,3,0))
set(9,3,0,7,plant(9,3,0))
set(10,3,0,8,plant(10,3,1))
local units={}
local df={global={world={raws={plants={all={[0]={id='APPLE'},{id='CUCUMBER'},{id='TEST'}, {}}}},
    units={active=units}}},job_type={'FellTree','GatherPlants','HarvestPlants'},unit_action_type={'Job','Job2','Move'},
    tiletype={'Floor','TreeTrunkPillar','TreeBranchN','TreeBranches','TreeTwigs','Shrub','Sapling','ShrubDead',
    attrs={{shape=1},{shape=2,material=1},{shape=2,material=1},{shape=2,material=1},
        {shape=2,material=1},{shape=3},{shape=4},{shape=3}}},
    tiletype_shape={'FLOOR','WALL','SHRUB','SAPLING'},tiletype_material={'TREE'}}
local host={dimensions=function()return 16,16,6 end,tile_block=function(x,y,z)return blocks[z] end,
    plant_at=function(x,y,z)return plants[at(x,y,z)] end,
    unit_position=function(u)return u.x,u.y,u.z end,
    is_active=function()return true end,is_alive=function()return true end}
local deps={hosts=host,['host-buildings']={at=function()return true end,contains=function()return true end},
    ['host-time']={tick=function()return tick end,year_tick=function()return year end},
    ['host-jobs']={kind=function(j)return j.job_type end,worker=function(j)return j.worker end},
    wind={sample=function()return 1 end}}
local env=setmetatable({df=df,dfhack={units={isVisible=function(a)return a.visible end}},
    reqscript=function(k)return assert(deps[k:match('[^/]+$')])end},{__index=_G})
assert(loadfile(dir..'/../canopy.lua','t',env))()
for _,k in ipairs{'kind:shrub,level:2','kind:crown,level:0','kind:twig,level:256','kind:trunk,level:01',
    'kind:branch,level:3,level:4','kind:shrub,alpha:0','kind:tree,alpha:256','kind:tree,species:apple',
    'kind:tree,species:'..string.rep('A',49),'kind:tree,season:hot','kind:tree,kind:tree','kind:sapling,'} do
    assert(not env.parse('canopy['..k..']'),k)
end
local p=assert(env.profile(9,8,2))
assert(p.x==8 and p.z==0 and p.height==3 and p.capacity==5 and p.complete)
assert(p.levels[3].count==1 and p.levels[5].count==0 and p.levels[5].complete)
blocks[4].designation[10][8].hidden=true
p=assert(env.profile(8,8,0))
assert(not p.complete and not p.height and p.observed_height==3 and not p.levels[5].complete)
blocks[4].designation[10][8].hidden=false
assert(not env.profile(-1,0,0) and not env.profile(0,0,1) and not env.profile(0.5,0,0))
a.tree_info.dim_x=255;a.tree_info.dim_y=255
assert(select(2,env.profile(8,8,0))=='profile_bounds')
a.tree_info.dim_x=5;a.tree_info.dim_y=5
local rules={}
local function rule(k,n) rules['canopy[kind:'..k..']']=n end
rule('tree',0);rule('tree,season:winter',5)
rule('branch',50);rule('twig',51);rule('crown',52);rule('crown,season:spring',53)
rule('crown,level:2',54);rule('crown,species:APPLE',55);rule('crown,species:APPLE,level:2',56)
rule('vine',57);rule('vine,species:TEST',58);rule('shrub',59);rule('sapling',60)
rule('harvest',61);rule('fell',62);rule('fell,species:APPLE',63)
local provider=assert(env.compile{rules=rules,format=10,columns=10})
local v={x1=0,x2=15,y1=0,y2=15,z=0}
local function find(rows,x,y,pass)
    for _,r in ipairs(rows or {}) do if r.x==x and r.y==y and r.canopy_pass==pass then return r end end
end
blocks[0].occupancy[8][4].building=1
blocks[0].designation[9][4].hidden=true
local rows=provider(v)
local top=find(rows,8,4,2)
assert(top.index==2 and top.dx==2 and top.cut==1 and top.opacity==96)
assert(not find(rows,9,4,2) and find(rows,8,8,6).index==42)
assert(find(rows,6,3,0).index==57 and find(rows,6,3,0).opacity==220)
assert(find(rows,7,3,0).index==58 and find(rows,8,3,0).index==59)
assert(find(rows,9,3,0).index==60 and not find(rows,10,3,0))
top.index=0 -- simulate compact palette resolving in place
assert(provider(v)==nil)
year=302400
assert(find(provider(v),8,8,6).index==47)
v.z=1
local changes,removed=provider(v)
assert(#removed==#rows and #changes==1 and changes[1].index==50)
v.z=2
assert(find(provider(v),9,8,1).index==56)
blocks[0].designation[8][8].hidden=true
changes,removed=provider(v)
assert(#changes==0 and #removed==1)
assert(not env.profile(9,8,2))
blocks[0].designation[8][8].hidden=false
v.z=0
local j={job_type=1,pos=a.pos}
local u={id=42,x=7,y=7,z=0,visible=true,flags1={caged=false},job={current_job=j},actions={{type=3}}}
units[1]=u;j.worker=u
rows=provider(v)
assert(not find(rows,8,8,8) and find(rows,7,7,5).opacity==60)
u.actions[1].type=2
assert(find(provider(v),8,8,8).index==63)
j.worker={id=43}
changes,removed=provider(v);assert(#removed==1)
j.worker=u;u.visible=false
assert(not find(provider(v),8,8,8))
u.visible=true;u.x=6
assert(not find(provider(v),8,8,8))
u.x=7;j.job_type=2;u.actions[1].type=1
assert(find(provider(v),8,8,7).index==61)
j.job_type=3;j.pos={x=6,y=6,z=0}
assert(find(provider(v),6,6,7).index==61)
u.job.current_job=nil
set(8,8,0,1)
changes,removed=provider(v)
assert(#removed>=20)
v.z=2
assert(not find(provider(v),9,8,1))
print('PASS real-plane ownership model, bounded height, selector precedence, clipping, active worker gates and removals')
