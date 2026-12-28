-- Species selection, actual footprint tests and live deltas without DF.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick,year,speed=0,60000,1
local blocks,plants,checks,valid={},{},0,true
local function key(x,y)return x*65536+y end
local function block(x,y)
    local k=key(x//16,y//16)
    if not blocks[k] then
        local b={tiletype={},designation={},occupancy={}}
        for i=0,15 do
            b.tiletype[i]={};b.designation[i]={};b.occupancy[i]={}
            for j=0,15 do
                b.tiletype[i][j]=1
                b.designation[i][j]={hidden=false,flow_size=0}
                b.occupancy[i][j]={building=0}
            end
        end
        blocks[k]=b
    end
    return blocks[k]
end
local function tree(x,y,height,index)
    block(x,y).tiletype[x%16][y%16]=height and 2 or 3
    local p={pos={x=x,y=y,z=0},material=index or 1}
    if height then p.tree_info={body_height=10,local_trunk_height=height} end
    plants[key(x,y)]=p
    return p
end
local blossom={id='FLOWERS',timing_1=60000,timing_2=119999}
local fruit={id='NUT',timing_1=120000,timing_2=200000}
local raw={id='APPLE',max_trunk_height=4,growths={fruit,blossom}}
local units={}
local df={global={world={raws={plants={all={raw,{},[0]=raw}}},units={active=units}}},
    tiletype={attrs={{shape=1},{shape=2,material=1},{shape=3},{shape=2,material=2}}},
    tiletype_shape={'FLOOR','WALL','SAPLING'},tiletype_material={'TREE','STONE'}}
local actor={x=17,y=15,z=0,flags1={caged=false},visible=true}
local host={dimensions=function() return 256,256,1 end,tile_block=block,
    plant_at=function(x,y)checks=checks+1;return plants[key(x,y)] end,
    unit_position=function(u)return u.x,u.y,u.z end,
    is_active=function()return true end,is_alive=function()return true end}
local buildings={at=function()return {} end,contains=function()return valid end}
local env=setmetatable({df=df,dfhack={units={isVisible=function(a)return a.visible end}},
    reqscript=function(k)return assert(({hosts=host,['host-buildings']=buildings,
        ['host-time']={tick=function()return tick end,year_tick=function()return year end},
        wind={sample=function()return speed end}})[k:match('[^/]+$')])end},{__index=_G})
assert(loadfile(dir..'/../orchard.lua','t',env))()
for _,k in ipairs{'kind:tree,density:low','kind:bloom,stage:young','kind:fruit,density:dense',
    'kind:tree,alpha:0','kind:tree,alpha:256','kind:tree,species:apple','kind:tree,species:9MANGO',
    'kind:tree,species:'..string.rep('A',49),'kind:tree,season:hot','kind:tree,kind:tree','kind:young,'} do
    assert(not env.parse('orchard['..k..']'),k)
end
assert(env.parse('orchard[species:APPLE_2,kind:tree,density:dense,stage:young,season:summer,alpha:1]'))
local rules={['orchard[kind:tree]']=0,['orchard[kind:tree,season:spring]']=3,
    ['orchard[kind:tree,species:APPLE]']=6,['orchard[kind:tree,season:spring,species:APPLE]']=9,
    ['orchard[kind:young]']=48,['orchard[kind:sapling]']=49,
    ['orchard[kind:bloom]']=50,['orchard[kind:fruit]']=51}
local function compile()
    return assert(env.compile{rules=rules,format=10,columns=12})
end
local v={x1=10,y1=10,x2=24,y2=20,z=0}
local run,all=compile(),{}
local function update()
    local added,gone=run(v)
    for _,id in ipairs(gone or {})do assert(all[id]);all[id]=nil end
    for _,r in ipairs(added or {})do all[r.id]=r end
    return added
end
local function at(x,y,pass)
    for _,r in pairs(all)do if r.x==x and r.y==y and r.orchard_pass==pass then return r end end
end
local function center()return at(16,15,2) end
local function crop()local r=at(16,15,4);return r and r.index end
local p=tree(16,16,3)
local sapling=tree(12,12,nil)
assert(#update()==11 and not update())
assert(center().index==22 and crop()==50 and at(12,12,0).opacity==230)
year=119999;update();assert(crop()==50 and center().index==19)
year=120000;update();assert(crop()==51)
year=200001;update();assert(not crop())
fruit.timing_1,fruit.timing_2=390000,10
year=390000;update();assert(crop()==51)
year=0;update();assert(crop()==51)
year=11;update();assert(not crop())
fruit.timing_1,fruit.timing_2=-1,-1
year=60000;update();assert(crop()==50) -- bloom wins even if fruit occurs first
fruit.timing_1=-2;year=59999;update();assert(not crop())
year=nil;update();assert(not crop() and center().index==19)
year=60000;raw.id='FOREIGN';update();assert(center().index==16)
raw.id='APPLE';p.tree_info.local_trunk_height=2;update()
assert(center().index==48 and not at(16,14,1) and not crop() and at(16,16,3))
p.tree_info.local_trunk_height=nil;update();assert(center().index==22 and not crop())
p.tree_info.local_trunk_height=3;update()
assert(center().opacity==255 and center().edge_opacity==255)
-- An occupied neighbouring tile must only fade the part crossing into it.
local o=block(17,15).occupancy[1][15]
o.building=2;valid=false;update();assert(center().edge_opacity==255)
valid=true;update();assert(center().edge_opacity==96 and center().opacity==255)
units[1]=actor;update();assert(center().edge_opacity==60 and center().opacity==255)
actor.visible=false;update();assert(center().edge_opacity==96)
actor.visible=true;actor.flags1.caged=true;update();assert(center().edge_opacity==96)
actor.flags1.caged=false;actor.x=16;update()
assert(center().edge_opacity==96 and center().opacity==60 and at(16,15,4).opacity==60)
units[1]=nil;o.building=0;update();assert(center().opacity==255 and center().edge_opacity==255)
local d=block(17,15).designation[1][15]
d.hidden=true;update();assert(center().cut==1 and not at(17,15,2))
d.hidden=false;d.flow_size=2;update();assert(center().cut==1)
d.flow_size=0;update();assert(center().cut==0)
tree(14,18,3);update();assert(at(15,15,2).opacity==255)
tree(18,18,3);update();assert(at(15,15,2).opacity==160)
v.x1=15;update();assert(at(15,15,2).opacity==160) -- density halo survives camera movement
p.pos.z=1;update();assert(not center())
p.pos.z=0;block(16,16).designation[0][0].hidden=true;update();assert(not center())
block(16,16).designation[0][0].hidden=false
rules['orchard[kind:tree,species:APPLE,season:spring,stage:young,density:dense]']=36
p.tree_info.local_trunk_height=1;run,all=compile(),{};update()
assert(center().index==49 and at(16,14,1).index==37 and not crop())
v.z=1;update();assert(not next(all))
checks=0
v={x1=0,y1=0,x2=255,y2=255,z=0}
for x=0,255 do for y=0,20 do block(x,y).tiletype[x%16][y%16]=3 end end
update();assert(checks==4096 and not next(all))
print('PASS orchard identity, stages, density, seasonal boundaries, raw fallback, dynamic fade, occupancy holes, host visibility and scan cap')
