-- Farm conversions and vegetation lifecycle across independent clients.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function enum(...)
    local values={_last_item=select('#',...)-1}
    for i,name in ipairs({...}) do values[i-1],values[name]=name,i-1 end
    return values
end
local modules,errors,output,timers,blocks={},{},{},{},{}
local loaded,fail,serial,reads,cost=false,false,0,0,0
local world={frame_counter=0}
local function ready() return loaded end
local function noop() end
local function pos(x,y,z) return {x=x,y=y or 0,z=z or 0} end
local function valid(x,y,z) return x>=0 and x<256 and y>=0 and y<192 and z>=0 and z<4 end
local function block(x,y,z)
    local key=(z*12+y//16)*16+x//16
    if not blocks[key] then
        local b={tiletype={},designation={},temperature_1={}}
        for i=0,15 do
            b.tiletype[i],b.designation[i],b.temperature_1[i]={},{},{}
            for j=0,15 do
                b.tiletype[i][j]=0
                b.designation[i][j]={flow_size=0,dig=0,subterranean=true,liquid_type=false}
                b.temperature_1[i][j]=10015
            end
        end
        blocks[key]=b
    end
    return blocks[key]
end
local cursor=nil
package.loaded['gui.dwarfmode']={getCursorPos=function() return cursor end,
    Viewport={get=function() return {x1=251,x2=280,y1=0,y2=12,z=3} end}}
os.clock=function() return 0 end
df={global={world=world},tile_liquid=enum('Water','Magma'),
    tiletype=enum('StoneWall','StoneWallWorn1','StoneFloor1','OpenSpace'),
    tiletype_shape=enum('WALL','FLOOR','EMPTY'),tiletype_material=enum('STONE','AIR'),
    tiletype_special=enum('NORMAL','WORN_1'),tile_dig_designation=enum('No','Default','Channel')}
df.tiletype.attrs={[0]={shape=0,material=0,special=0},{shape=0,material=0,special=1},
    {shape=1,material=0,special=0},{shape=2,material=1,special=0}}
local absent=false
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},getTickCount=function() return reads*cost end,
    maps={isValidTilePos=valid,getTileSize=function() return 256,192,4 end,
        getTileBlock=function(x,y,z)
            reads=reads+1
            assert(valid(x,y,z))
            if not absent then return block(x,y,z) end
        end},
    timeout=function(n,unit,fn)
        if fail then return end
        assert((n==5 or n==25) and unit=='ticks')
        serial=serial+1
        timers[serial]={fn=fn,n=n}
        return serial
    end,
    timeout_active=function(id) assert(timers[id]);timers[id]=nil end,
    printerr=function(s) errors[#errors+1]=s end}
local function script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or script(name)
    return modules[name]
end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function step()
    local id,fn=next(timers)
    assert(fn and not next(timers,id),'expected one shared timer')
    timers[id]=nil
    world.frame_counter=world.frame_counter+fn.n
    local old=reads
    fn.fn()
    assert(reads-old<=64)
    return reads-old
end
local function reject(fn,...) assert(not pcall(fn,...),'expected rejection') end
local plot={id=7,centerx=1,centery=2,z=0,contained_items={},current_fertilization=0,
    max_fertilization=4,plant_id={[0]=0,1,-1,0},getType=function() return 0 end,
    getBuildStage=function() return 1 end,getMaxBuildStage=function() return 1 end}
df.global.cur_season,df.global.cur_season_tick=0,0
df.building_type=enum('FarmPlot')
df.building={find=function(i) if i==7 then return plot end end}
df.item_type=enum('SEEDS','PLANT','BAR')
df.job_type=enum('HarvestPlants','FellTree')
df.block_square_event_type=enum('material_spatter')
df.builtin_mats={MUD=12}
df.matter_state={Solid=0}
world.buildings={other={FARM_PLOT={plot}}}
local function species(name,tree,depth)
    return {id=name,name=name,flags={TREE=tree,SEED=not tree,SPRING=true,
        SUMMER=false,AUTUMN=true,WINTER=true},growdur=100,
        underground_depth_min=depth,underground_depth_max=depth}
end
local raws={[0]=species('HELMET',false,1),species('LENTIL',false,0),species('OAK',true,0)}
world.raws={plants={all=setmetatable(raws,{__len=function() return 3 end,
    __ipairs=function(self)
        return function(t,i) if i<2 then return i+1,t[i+1] end end,self,-1
    end})}}
local plugin={eventType={JOB_COMPLETED=1},onJobCompleted={other=noop},
    enableEvent=function(t,n) assert(t==1 and n==0) end}
package.loaded['plugins.eventful']=plugin
local function finish(kind,n,x)
    plugin.onJobCompleted.anvilweave{id=n,job_type=df.job_type[kind],pos=pos(x),completion_timer=25}
end
local function item(i,x,kind,n)
    return {item={id=i,pos=pos(x),mat_index=0,flags={in_building=true},
        getType=function() return df.item_type[kind] end,grow_counter=n}}
end
local veg={}
dfhack.maps.getPlantAtTile=function(x) return veg[x] end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.AGRICULTURE_API==1 and catalog.pages()[25].id=='farms' and #catalog.content({id='farms'})==0)
reject(aw.agriculture)
reject(script,'anvilweave','farms')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local mushroom=item(15,2,'SEEDS',98)
local arriving=item(19,4,'SEEDS',0)
arriving.item.flags.in_building=false
plot.contained_items={mushroom,arriving,item(30,3,'BAR'),mushroom}
local first=a:farm(7)
assert(#first.crops==1 and first.crops[1].progress==0.98 and not first.plan.autumn)
first.crops[1].pos.x=-1
assert(#b:farms()==1 and b:farm(7).crops[1].pos.x==2 and not b:farm(9))
assert(#b:crops{plot_id=7,species='HELMET',stage='growing'}==1)
assert(not aw.agriculture().observing and not next(timers))
assert(not a:plantSpecies('UNKNOWN') and a:plantSpecies('HELMET').window_ok)
df.global.cur_season_tick=9080
assert(a:plantSpecies('HELMET').season_ok and not a:plantSpecies('HELMET').window_ok)
df.global.cur_season_tick=0
local rock=block(0,0,0)
local mud={mat_type=12,mat_state=0,amount={[2]={[0]=1},[3]={[0]=0}},getType=function()return 0 end}
rock.block_events={mud}
rock.tiletype[2][0],rock.tiletype[3][0]=2,2
assert(a:plantingInfo(pos(2),'HELMET').candidate)
assert(not a:plantingInfo(pos(3),'HELMET').candidate)
assert(not a:plantingInfo(pos(2),'LENTIL').depth_ok)
assert(not a:plantingInfo(pos(2),'OAK').candidate)
rock.designation[2][0].hidden=true
aw.invalidateCache()
assert(not a:plantingInfo(pos(2),'HELMET'))
rock.designation[2][0].hidden=false
reject(a.crops,a,{stage='harvested'})
reject(a.crops,a,{plot_id=-1})
reject(a.plantingInfo,a,pos(2),'UNKNOWN')
reject(a.onFarm,a,'farm.changed','bad',{species='LENTIL'},noop)
reject(a.onFarm,a,'plant.change','bad',noop)
reject(a.on,a,'plant.change','bad',noop)
reject(a.watchPlants,a,'bad',pos(2),noop,{changes={'wrong'}})
reject(a.plants,a,pos(1),{kind='stone'})
reject(a.plants,a,a:areaAround(pos(40,40),8))
reject(script,'anvilweave','farms','-5')
fail=true
reject(a.onFarm,a,'crop.harvested','bad',noop)
assert(not plugin.onJobCompleted.anvilweave and not aw.agriculture().observing)
fail=false
local records={}
for name in pairs(reqscript('internal/anvilweave/agriculture').events) do
    records[name]={}
    a:onFarm(name,'r',function(e)
        assert(e.event==name)
        table.insert(records[name],e)
    end)
end
local ripe=0
b:onFarm('crop.mature','food',{plot_id=7,species='HELMET',seed_id=15},function(e)
    assert(e.previous.id==15 and e.current.form=='plant' and e.current.id==32)
    e.current.pos.x=-5
    ripe=ripe+1
end)
step()
assert(#records['crop.sown']==0)
plot.plant_id[1]=-1
plot.current_fertilization=2
mushroom.item.grow_counter=99
arriving.item.flags.in_building=true
step()
assert(#records['farm.changed']==1 and #records['crop.sown']==1 and #records['crop.growth']==1)
local mature=item(32,2,'PLANT')
plot.contained_items={mature,arriving}
step()
assert(ripe==1 and records['crop.mature'][1].current.pos.x==2)
assert(#records['crop.sown']==1 and a:crops{seed_id=15}[1].id==32)
assert(aw.agriculture().mature==1 and b:farm(7).counts.HELMET==2)
step()
assert(a:crops{id=32}[1].seed_id==15 and #records['crop.removed']==0)
script('anvilweave','farms','7')
assert(output[#output]:find('Farm #7') and output[#output]:find('HELMET'))
plot.contained_items={arriving}
step()
finish('HarvestPlants',555,2)
step()
assert(records['crop.harvested'][1].job_id==555 and records['crop.harvested'][1].seed_id==15)
assert(records['crop.removed'][1].job_id==555)
-- A vanished seed and a mature crop removed at a different tile are not harvests.
plot.contained_items={item(34,7,'PLANT')}
step()
finish('HarvestPlants',556,8)
plot.contained_items={}
step()
step()
assert(#records['crop.removed']==3 and #records['crop.harvested']==1)
-- Two indistinguishable seeds must not be assigned invented lineage.
plot.contained_items={item(50,8,'SEEDS',99),item(51,8,'SEEDS',99)}
step()
plot.contained_items={item(52,8,'PLANT')}
step()
assert(not a:crops{id=52}[1].seed_id and ripe==1)
assert(not records['crop.mature'][#records['crop.mature']].previous)
table.insert(plot.contained_items,item(53,8,'PLANT'))
step()
plot.contained_items={}
finish('HarvestPlants',557,8)
step()
step()
assert(#records['crop.harvested']==1)
a:clear()
b:clear()
assert(not next(timers) and not plugin.onJobCompleted.anvilweave and #errors==0,errors[1])
-- Observe only root tiles. A branch can resolve to a neighboring tree.
local sapling={pos=pos(0),material=2,damage_flags={dead=false},grow_counter=30}
veg[0],veg[1]=sapling,sapling
local area={x1=0,y1=0,z1=0,x2=1,y2=0,z2=0}
assert(a:plantAt(pos(0)).stage=='sapling' and not a:plantAt(pos(1)))
assert(#b:plants(area,{species='OAK'})==1)
local wild,cut,land={},0,0
a:watchPlants('woods',area,function(e)
    table.insert(wild,e)
    if e.previous then e.previous.species='CHANGED' end
end)
b:watchPlants('copy',area,function(e)
    assert(e.previous.species=='OAK' and e.changes.felled and e.job_id==33)
    cut=cut+1
end,{kind='tree',changes={'felled'}})
b:watchArea('tile',area,function() land=land+1 end)
assert(step()==2 and #wild==0)
assert(#aw.agriculture().watches==2 and aw.terrainStatus().areas==1)
assert(a:plantStatus('woods').counts.saplings==1)
sapling.grow_counter=40
step()
assert(#wild==0)
sapling.tree_info={body_height=2}
step()
assert(wild[1].changes.matured and wild[1].changes.grown and wild[1].current.height==2)
sapling.tree_info.body_height=4
step()
assert(wild[2].changes.grown and not wild[2].changes.matured)
finish('FellTree',33,0)
veg[0],veg[1]=nil,nil
rock.tiletype[0][0]=2
step()
assert(land==1 and cut==1 and wild[3].changes.removed and wild[3].changes.felled)
veg[0]=sapling
step()
assert(wild[4].changes.appeared)
veg[0]=nil
step()
assert(wild[5].changes.removed and not wild[5].changes.felled and cut==1)
rock.designation[0][0].hidden=true
veg[0]=sapling
step()
assert(not a:plantAt(pos(0)) and a:plantStatus('woods').counts.hidden==1)
rock.designation[0][0].hidden=false
step()
assert(#wild==5)
sapling.damage_flags.dead=true
step()
assert(wild[6].changes.died and b:plantStatus('copy').counts.dead==1)
assert(a:unwatchPlants('woods') and b:unwatchPlants('copy') and not plugin.onJobCompleted.anvilweave)
assert(next(timers) and plugin.onJobCompleted.other==noop)
b:unwatchArea('tile')
assert(not next(timers) and #errors==0,errors[1])
a:watchPlants('end',area,noop)
local _,task=next(timers)
map(false)
task.fn()
assert(not next(timers))
map(true)
assert(#aw.agriculture().watches==0 and not aw.agriculture().observing)
reject(a.farms,a)
print('PASS farm crops, maturity lineage, seasonal and mud checks, shared vegetation and native receipts')
