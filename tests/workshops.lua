-- Deterministic map, irregular zone, live jobs and two independent clients.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function enum(...)
    local values={_last_item=select('#',...)-1}
    for i,name in ipairs({...}) do values[i-1],values[name]=name,i-1 end
    return values
end
local all,by_id,modules,errors,output,timers={},{},{},{},{},{}
local loaded,fail,serial,reads=false,false,0,0
local world={frame_counter=0,buildings={all=all}}
local function ready() return loaded end
os.clock=function() return 0 end
df={global={world=world},building_type=enum('Workshop','Furnace','Civzone','Stockpile','Bed'),
    workshop_type=enum('Still','Custom'),furnace_type=enum('Smelter','Custom'),
    civzone_type=enum('MeetingHall'),job_type=enum('CustomReaction','ConstructDoor','DestroyBuilding'),
    coord={is_instance=function() return false end},
    building_actual={is_instance=function(_,b) return b.actual end},
    building={find=function(id) return by_id[id] end}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    job={getWorker=function(job) return job.worker end},
    buildings={getName=function(b) reads=reads+1;return 'Building '..b.id end,
        containsTile=function(b,x,y) return not (b.hole and x==b.x2 and y==b.y2) end,
        getStockpileContents=function(b) return b.stock end},
    timeout=function(n,unit,fn)
        if fail then return end
        assert(n>0 and unit=='ticks')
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
local function add(id,kind,stage)
    local b={id=id,x1=4,x2=5,y1=7,y2=8,z=1,centerx=4,centery=7,jobs={},stage=stage or 1,
        actual=kind~='Civzone' and kind~='Stockpile',contained_items={},
        getType=function() return df.building_type[kind] end,getSubtype=function() return 0 end,
        getCustomType=function() return -1 end,getBuildStage=function(self) return self.stage end,
        getMaxBuildStage=function() return 1 end}
    all[#all+1],by_id[id]=b,b
    return b
end
local function remove(id)
    for i,b in ipairs(all) do if b.id==id then table.remove(all,i);break end end
    by_id[id]=nil
end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function step()
    local id,t=next(timers)
    assert(t and not next(timers,id),'expected one shared timer')
    timers[id]=nil
    world.frame_counter=world.frame_counter+t.n
    t.fn()
end
local function reject(fn,...) assert(not pcall(fn,...),'expected rejection') end
local function noop() end
local function item(id) return {id=id,flags={}} end
local function job(id,kind)
    return {id=id,job_type=kind or 0,flags={},completion_timer=-1,items={},reaction_name=''}
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.BUILDING_API==1 and catalog.pages()[22].id=='buildings')
assert(#catalog.content({id='buildings'})==0)
reject(aw.buildingStatus)
reject(script,'anvilweave','buildings')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local still,kiln=add(0,'Workshop'),add(1,'Furnace')
local zone,pile=add(2,'Civzone'),add(3,'Stockpile')
zone.hole=true
pile.stock={item(9),item(10)}
local dead=item(7)
dead.flags.garbage_collect=true
local j=job(100)
j.items={{item=item(2)},{item=dead}}
still.jobs={j}
still.contained_items={{item=item(5)},{item=item(2)}}
local tiles,truncated=a:buildingTiles(zone,2)
assert(#tiles==2 and truncated and tiles[2].x==5)
tiles,truncated=a:buildingTiles(zone)
assert(#tiles==3 and not truncated and tiles[3].x==4 and tiles[3].y==8)
assert(not a:buildingContains(2,{x=5,y=8,z=1}) and not a:buildingContains(0,{x=4,y=7,z=2}))
assert(a:buildingContains(zone,{x=4,y=8,z=1}))
assert(a:buildingInfo(2).bounds.y2==8)
assert(table.concat(a:buildingItemIds(0),',')=='2,5' and #a:buildingItemIds(zone)==0)
assert(table.concat(a:buildingItemIds(pile),',')=='9,10')
assert(not a:buildingTiles(40) and not a:buildingState(40) and not a:buildingWorkerIds(40))
assert(not a:buildingItemIds(40) and not a:buildingContains(40,{x=5,y=8,z=1}))
reject(a.buildingContains,a,0,{x=4,y=1,z=0.2})
reject(a.buildingTiles,a,0,0)
reject(a.buildingState,a,0,1201)
local before=reads
local s=a:buildingState(0)
assert(s.jobs[1].id==100 and s.state=='queued' and s.job_count==1)
s.jobs[1].id=5
assert(b:buildingState(0).jobs[1].id==100 and reads==before+1)
world.frame_counter=5
assert(a:buildingState(0,5).tick==0 and a:buildingState(0,4).tick==5)
j.flags.suspend=true
aw.invalidateCache()
local overview=aw.buildingStatus()
assert(overview.total==4 and #overview.workshops==2 and overview.counts.suspended==1)
overview.workshops[1].jobs[1].suspended=false
assert(b:buildingState(0).jobs[1].suspended and not next(timers))
script('anvilweave','buildings')
assert(#output==3 and output[1]:find('4 buildings') and #catalog.content({id='buildings'})==3)
reject(script,'anvilweave','buildings','bad')
for _,spec in ipairs{true,{type='Bad'},{id=-1},{limit=3},{other=1},{complete=1},
    {type='Workshop',subtype='Smelter'},{type='Civzone'},{subtype='MeetingHall'}} do
    reject(a.onBuilding,a,'workshop.start','bad',spec,noop)
end
reject(a.onBuilding,a,'building.changed','bad',{},noop)
fail=true
reject(a.onBuilding,a,'workshop.idle','bad',noop)
assert(not next(timers) and not a:isListening('workshop.idle','bad'))
fail=false
local log={}
local function record(e) log[#log+1]=e end
local function expect(names)
    local actual={}
    for _,e in ipairs(log) do actual[#actual+1]=e.event end
    assert(table.concat(actual,' ')==names,table.concat(actual,' ')..' vs '..names)
    log={}
end
local filter={type='Workshop',subtype='still',id=0}
for _,event in ipairs{'workshop.queue','workshop.state','workshop.start','workshop.stop','workshop.idle'} do
    a:onBuilding(event,'test',filter,record)
end
filter.id=1
b:on('workshop.start','second',function(e)
    assert(e.building.state=='working' and e.building.jobs[1].id==e.job_id)
    e.building.jobs[1].id=-1
    b:off('workshop.start','second')
end)
step()
assert(aw.buildingStatus().slices==0 and aw.buildingStatus().watching)
expect('')
j.flags.suspend=false
step()
expect('workshop.queue workshop.state')
local u={id=0,job={current_job=j},pos={x=12,y=7,z=1}}
j.worker=u
j.completion_timer=10
step()
assert(a:buildingState(0).state=='queued' and a:buildingWorkerIds(0)[1]==0)
expect('')
u.pos.x=4
u.job.current_job={id=99}
step()
expect('')
u.job.current_job=j
j.completion_timer=-1
step()
expect('')
j.completion_timer=9
step()
assert(log[2].job_id==100 and log[2].worker_id==0 and log[2].building.jobs[1].id==100)
expect('workshop.state workshop.start')
j.completion_timer=8
step()
expect('')
local k=job(101,1)
still.jobs[2]=k
step()
expect('workshop.queue')
still.jobs={k,j}
step()
expect('workshop.queue')
j.flags['repeat']=true
step()
expect('workshop.queue')
k.worker,k.completion_timer,u.job.current_job=u,3,k
step()
assert(log[1].job_id==100 and log[2].job_id==101 and #a:buildingWorkerIds(0)==1)
expect('workshop.stop workshop.start')
still.jobs={}
step()
expect('workshop.queue workshop.stop workshop.state workshop.idle')
step()
expect('')
still.jobs={job(110,2)}
step()
assert(log[2].building.state=='removing')
expect('workshop.queue workshop.state')
a:clear()
assert(not next(timers))

-- A new subscriber starts from the next complete pass. A disappearing
-- active station emits a final stop with a detached previous snapshot.
still.jobs={j}
u.job.current_job=j
a:onBuilding('workshop.stop','remove',record)
for _,e in ipairs{'building.created','building.completed','building.removed'} do a:on(e,'all',record) end
step()
expect('')
local bed=add(5,'Bed',0)
step()
step()
step()
assert(#log==1 and log[1].id==5 and not log[1].previous)
expect('building.created')
bed.stage=1
step()
step()
step()
assert(log[1].previous.complete==false and log[1].building.complete)
expect('building.completed')
remove(0)
step()
assert(not log[1].building and log[1].previous.jobs[1].id==100)
expect('workshop.stop')
step()
step()
assert(log[1].id==0 and not log[1].building)
expect('building.removed')
a:clear()
assert(not next(timers))
-- Shift indices across slices and ensure a new high ID waits for the next pass.
for id=6,305 do add(id,'Bed',0) end
a:onBuilding('building.completed','one',{id=305,complete=true},record)
a:onBuilding('building.created','new',{type='Bed'},record)
a:onBuilding('building.removed','gone',{type='Bed'},record)
step()
assert(aw.buildingStatus().progress==128)
remove(5)
local late=add(306,'Bed')
step()
step()
expect('')
by_id[305].stage=1
step()
step()
step()
assert(#log==3 and log[1].id==5 and log[2].id==305 and log[3].id==late.id)
expect('building.removed building.completed building.created')
assert(#errors==0,errors[1])
a:clear()
-- Error isolation, cancellation before delivery, replacement and map cleanup.
a:on('building.completed','a',function(e)
    b:off('building.completed','skip')
    b:onBuilding('building.completed','later',record)
    e.building.pos.x=-1
    a:off('building.completed','a')
end)
a:on('building.completed','bad',function() error('intentional') end)
b:on('building.completed','skip',record)
b:on('building.completed','verify',function(e)
    assert(e.building.pos.x==4)
    b:off('building.completed','verify')
end)
local function pass() step();step();step() end
pass()
by_id[200].stage=1
pass()
expect('')
assert(#errors==1 and errors[1]:find('intentional') and not a:isListening('building.completed','bad'))
pass()
by_id[201].stage=1
pass()
expect('building.completed')
local _,stale=next(timers)
map(false)
assert(not next(timers))
map(true)
local fresh=aw.mod('alpha')
fresh:on('workshop.state','new',record)
stale.fn()
step()
expect('')
reject(a.buildingState,a,1)
reject(a.buildingTiles,a,1)
assert(aw.buildingStatus().passes==0)
fresh:clear()
assert(not next(timers))
map(false)
print('AnvilWeave building lifecycle, footprint, workshop queues and cache tests passed')
