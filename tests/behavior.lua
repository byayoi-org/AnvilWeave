-- One deterministic clock, two consumers and a native completion hook.
local loaded,serial,reads=false,0,0
local modules,timers,errors={},{},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local function citizen(id)
    return {id=id,pos={x=10,y=12,z=1},actions={},job={},active=true,citizen=true}
end
local u,v=citizen(42),citizen(7)
local citizens={u,v}
local world={frame_counter=0}
df={global={world=world},unit_action_type={Move=0,Job=6,JobRecover=15},
    job_type_class={[1]='Digging',[2]='LifeSupport',[3]='Building',[4]='Hauling'},
    job_type={[0]='Dig',[1]='Sleep',[2]='ConstructBuilding',[3]='StoreItemInStockpile',
        attrs={[0]={type=1},[1]={type=2},[2]={type=3},[3]={type=4}}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    units={getCitizens=function(all) assert(all);reads=reads+1;return citizens end,
        isCitizen=function(unit) return unit.citizen end,isActive=function(unit) return unit.active end},
    job={getWorker=function(job) return job.worker end},printerr=function(s) errors[#errors+1]=s end,
    timeout=function(delay,unit,fn)
        assert(unit=='ticks' and (delay==3 or delay==6))
        serial=serial+1
        timers[serial]={fn=fn,delay=delay}
        return serial
    end,
    timeout_active=function(id,fn) assert(timers[id] and not fn); timers[id]=nil end}
local plugin={onJobCompleted={},eventType={JOB_COMPLETED=2},enableEvent=function() end}
package.loaded['plugins.eventful']=plugin
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
assert(aw.BEHAVIOR_API==1 and not pcall(aw.behavior))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local function tick(before)
    local id,t=next(timers)
    assert(t and not next(timers,id),'expected a single sampler')
    world.frame_counter=world.frame_counter+t.delay
    if before then before() end
    timers[id]=nil
    t.fn()
end
local function assign(id,kind)
    u.job.current_job={id=id,job_type=kind,worker=u,completion_timer=0}
end
assign(123,0)
u.actions={{type=0}}
local list=a:unitsWithState()
assert(list[1].id==7 and list[2].id==42 and list[2].activity=='moving')
list[2].position.x=555
local s=b:unitState(u)
assert(s.position.x==10 and s.assigned and s.job=='Dig' and s.category=='mining')
assert(b:isMoving(42) and not b:isWorking(42) and not a:unitState(999))
assert(#a:unitsWithState('assigned')==1 and #b:unitsWithState('working')==0)
assert(not pcall(a.unitsWithState,a,'unknown') and not pcall(b.unitState,b,-1))
assert(reads==1 and not next(timers) and not aw.behavior().active)

local got={}
local function collect(e)
    assert(e.unit_id==42 and e.source=='sample' and e.tick==world.frame_counter)
    got[#got+1]=e
end
for _,event in ipairs({'unit.move.step','unit.move.start','unit.move.stop','unit.move.turn',
        'unit.move.zchange','unit.job.change','unit.work.start','unit.work.stop','unit.work.change'}) do
    b:on(event,'record',collect)
end
assert(serial==1 and reads==1 and aw.behavior().interval==3)
local function expect(names)
    local names_seen={}
    for _,e in ipairs(got) do names_seen[#names_seen+1]=e.event end
    local actual=table.concat(names_seen,',')
    assert(actual==names,'expected '..names..', got '..actual)
    local events=got
    got={}
    return events
end
tick()
expect('')
local late=0
a:on('unit.move.step','mutate',function(e)
    e.from.x=4000
    e.to.x=4000
    b:on('unit.move.step','late',function() late=late+1 end)
    a:off('unit.move.step','mutate')
end)
u.pos.x=11
tick(function() assert(b:unitState(42).position.x==11) end)
local step=expect('unit.move.step')[1]
assert(step.direction=='E' and step.from.x==10 and step.to.x==11 and late==0)
u.pos.y=11
tick()
assert(expect('unit.move.turn,unit.move.step')[1].previous_direction=='E' and late==1)
u.pos.z=2
tick()
assert(expect('unit.move.turn,unit.move.step,unit.move.zchange')[3].direction=='UP')
u.pos.x=500
tick()
expect('') -- no invented intermediate steps
u.actions={{type=6}}
tick()
local events=expect('unit.move.stop,unit.work.start')
assert(events[2].job_id==123 and b:isWorking(42) and not b:isMoving(42))
u.actions={}
tick();tick()
expect('') -- tolerate one short gap
u.actions={{type=15}}
tick()
expect('')
assign(124,2)
tick()
local changed=expect('unit.job.change,unit.work.change')[2]
assert(changed.previous_job_id==123 and changed.category=='construction')
assign(125,2)
tick()
expect('unit.job.change,unit.work.change')
u.job.current_job=nil
u.actions={}
tick()
assert(expect('unit.job.change,unit.work.stop')[2].job_id==125)
assign(126,1)
u.actions={{type=6}}
tick()
expect('unit.job.change')
assert(not b:isWorking(42) and b:unitState(42).activity=='assigned')
u.actions={{type=0},{type=6}}
assign(127,3)
tick()
expect('unit.job.change,unit.move.start')
citizens={v}
tick()
assert(not a:unitState(42))
u.pos.x=505
citizens={v,u}
tick()
expect('') -- returning citizen establishes a new baseline
u.actions={{type=6}}
tick()
expect('unit.move.stop,unit.work.start')
u.actions={}
tick();tick();tick()
expect('unit.work.stop')
-- A single adjacent change while already doing a job at the next poll
-- does not imply two extra moving-state transitions.
u.pos.x=506
u.actions={{type=6}}
tick()
expect('unit.move.step,unit.work.start')
u.actions={}
u.pos.x=507
tick()
expect('unit.work.stop,unit.move.start,unit.move.step')
local before=reads
b:clear()
assert(not next(timers) and not aw.behavior().active)
assert(b:isMoving(42) and b:unitState(42).direction=='E' and reads==before)
world.frame_counter=world.frame_counter+1
u.pos.y=12
assert(a:unitState(42).direction=='S' and not next(timers))
world.frame_counter=world.frame_counter+100
u.pos.y=13
assert(not a:isMoving(42))

-- A movement subscription brings the first work poll forward. Removing it
-- during the wait still lets that poll proceed, then work uses six ticks.
a:on('unit.job.change','work',collect)
assert(aw.behavior().interval==6 and timers[serial].delay==6)
local first=timers[serial].fn
b:on('unit.move.start','walk',collect)
assert(aw.behavior().interval==3 and timers[serial].delay==3)
local samples=aw.behavior().samples
first()
assert(aw.behavior().samples==samples)
b:clear()
tick()
expect('')
assert(aw.behavior().interval==6 and timers[serial].delay==6)
a:clear()
assert(not next(timers))

-- Native completion is independently subscribed. No inferred cancellation.
local completions,raw={},0
b:on('unit.work.complete','jobs',function(e) completions[#completions+1]=e end)
a:on('unit.work.complete','bad',function(e) e.job_id=-1 end)
a:on('job.completed','raw',function() raw=raw+1 end)
local finish=assert(plugin.onJobCompleted.anvilweave)
local job=u.job.current_job
finish(job)
assert(not next(timers) and completions[1].job_id==127 and completions[1].category=='hauling')
assert(completions[1].source=='job.completed' and completions[1].unit_id==42)
job.completion_timer=1
finish(job)
job.completion_timer=0
job.worker=nil
finish(job)
job.worker=v
v.citizen=false
finish(job)
assert(#completions==1 and raw==3)
b:clear()
a:off('unit.work.complete','bad')
assert(plugin.onJobCompleted.anvilweave==finish)
a:clear()
assert(not plugin.onJobCompleted.anvilweave)

-- An exception removes just that listener. Last unsubscribe, revocation,
-- failed timer startup and an old map's pending callback must all be safe.
a:on('unit.work.start','oops',function() error('bad listener') end)
assert(aw.behavior().interval==6)
u.actions={{type=6}}
tick()
assert(#errors==1 and #aw.performance('alpha').failures==1 and not next(timers))
local timeout=dfhack.timeout
dfhack.timeout=function() return nil end
assert(not pcall(a.on,a,'unit.move.start','failed',collect))
assert(not a:isListening('unit.move.start','failed') and not aw.behavior().active)
dfhack.timeout=timeout
aw.register('alpha',{version='1.0.0'})
a:on('unit.move.start','listener',collect)
aw.register('rival',{version='1.0.0',conflicts={alpha='*'}})
assert(not next(timers) and not pcall(a.unitState,a,u))
b:on('unit.move.step','stale',collect)
local stale=timers[serial].fn
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(timers))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(not aw.behavior().active and aw.behavior().samples==0 and not next(timers))
assert(aw.behavior().tick==nil)
assert(not pcall(b.unitState,b,u))
print('AnvilWeave citizen snapshots, transitions, native completion and shared sampler passed')
