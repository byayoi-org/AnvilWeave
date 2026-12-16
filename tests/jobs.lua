-- Job flow and delivery evidence with two independent clients and one clock.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function enum(...)
    local values={_last_item=select('#',...)-1}
    for i,name in ipairs({...}) do values[i-1],values[name]=name,i-1 end
    return values
end
local loaded,fail,serial,reads=false,false,0,0
local modules,items,errors,output,timers={},{},{},{},{}
local world={frame_counter=0,jobs={list={}}}
local shop={id=44}
local function ready() return loaded end
local function noop() end
local function pos(x) return {x=x,y=1,z=0} end
local function xyz(item) return item.pos.x,item.pos.y,item.pos.z end
local plugin={eventType={JOB_COMPLETED=3,JOB_INITIATED=1},
    onJobCompleted={other=noop},onJobInitiated={other=noop},
    enableEvent=function(t,n) assert((t==3 and n==0) or (t==1 and n==1)) end}
package.loaded['plugins.eventful']=plugin
os.clock=function() return 0 end
df={global={world=world},
    building={find=function(id) if id==shop.id then return shop end end},
    item={find=function(id) return items[id] end},
    job_type=enum('StoreItemInStockpile','ConstructBed','Eat','Sleep','StoreItemInBarrel','CustomReaction'),
    job_type_class=enum('Hauling','Manufacture','Other'),
    job_role_type=enum('Hauled','QueuedContainer','TargetContainer','PushHaulVehicle','Reagent'),
    unit_action_type=enum('Move','Job','JobRecover')}
df.job_type.attrs={[0]={type=0},{type=1},{type=2},{type=2},{type=0},{type=1}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    maps={isValidTilePos=function() return true end},
    job={getWorker=function(j) reads=reads+1;return j.worker end,getHolder=function(j) return j.shop end},
    items={getContainer=function(o) return o.box end,getHolderUnit=function(o) return o.unit end,getPosition=xyz},
    timeout=function(n,unit,fn)
        if fail then return end
        assert(n==10 and unit=='ticks')
        serial=serial+1
        timers[serial]=fn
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
local function step(n)
    for _=1,n or 1 do
        local id,fn=next(timers)
        assert(fn and not next(timers,id),'expected one shared timer')
        timers[id]=nil
        world.frame_counter=world.frame_counter+10
        fn()
        assert(#errors==0,errors[1])
    end
end
local function reject(fn,...) assert(not pcall(fn,...),'expected rejection') end
local function list(...)
    local node=world.jobs.list
    for _,j in ipairs({...}) do node.next={item=j};node=node.next end
    node.next=nil
end
local function item(id,x)
    items[id]={id=id,flags={},pos=pos(x or 2)}
    return items[id]
end
local function job(id,kind,holder)
    return {id=id,job_type=df.job_type[kind],flags={},completion_timer=-1,
        pos=pos(8),items={},reaction_name='',shop=holder}
end
local function ref(o,role) return {item=o,role=df.job_role_type[role]} end
local function complete(j,timer)
    plugin.onJobCompleted.anvilweave(setmetatable({id=j.id,job_type=j.job_type,completion_timer=timer},
        {__index=function(_,k) error('stale job field '..k) end}))
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.JOB_API==1 and catalog.pages()[23].id=='jobs' and #catalog.content({id='jobs'})==0)
reject(aw.jobStatus)
reject(script,'anvilweave','jobs')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local j,k,l=job(7,'ConstructBed',shop),job(2,'ConstructBed',shop),job(9,'ConstructBed',shop)
local u={id=0,pos=pos(1),job={current_job=j},actions={{type=0}}}
local wood=item(16)
j.items,k.items={ref(wood,'Reagent'),ref(wood,'Reagent')},{ref(wood,'Reagent')}
j.worker,k.worker=u,u
l.flags['repeat']=true
list(j,k,l)
local initial=aw.jobStatus()
assert(not initial.observing and #initial.jobs==3 and initial.jobs[1].id==2)
assert(initial.counts.assigned==2 and #initial.issues==3)
for i,kind in ipairs{'duplicate_order','shared_item','shared_worker'} do
    local r=initial.issues[i]
    assert(r.kind==kind and table.concat(r.job_ids,',')=='2,7')
end
initial.jobs[1].item_ids[1]=-1
local search={worker_id=0,job='ConstructBed',item_id=16,building_id=44,hauling=false,limit=1}
assert(a:jobs(search)[1].id==2 and b:jobInfo(2).item_ids[1]==16)
assert(not b:jobInfo(99) and #b:hauls()==0 and reads==3 and not next(timers))
script('anvilweave','jobs','7')
assert(output[#output]:find('ConstructBed'))
reject(script,'anvilweave','jobs','-1')
reject(a.jobs,a,{state='ready'})
reject(a.jobs,a,{job='unknown'})
reject(a.jobs,a,{limit=0})
reject(a.jobHistory,a,{outcome='gone'})
reject(a.jobIssues,a,9)
reject(a.onJob,a,'job.assigned','bad',{after=10},noop)
reject(a.onJob,a,'job.stalled','bad',{after=9},noop)
reject(a.onJob,a,'job.completed','bad',noop)
reject(a.onJob,a,'job.created','bad',{limit=1},noop)
fail=true
reject(a.onJob,a,'job.created','bad',noop)
assert(not plugin.onJobInitiated.anvilweave and not plugin.onJobCompleted.anvilweave)
fail=false
j.worker=nil
list(j)
local events={}
for name in pairs(reqscript('internal/anvilweave/jobs').events) do
    events[name]={}
    a:onJob(name,'watch',function(e)
        assert(e.event==name)
        table.insert(events[name],e)
    end)
end
local function count(name) return #events[name] end
local function last(name) return events[name][count(name)] end
local stalls,starts,legacy=0,0,0
local watch={after=20,id=7}
b:onJob('job.stalled','stall',watch,function(e)
    assert(e.current.unchanged_ticks==20)
    stalls=stalls+1
end)
watch.after=60
b:on('job.completed','raw',function(e) assert(e.completion_timer==0);legacy=legacy+1 end)
b:on('job.started','start',function(e) e.current.item_ids[1]=999;starts=starts+1 end)
step(3)
assert(stalls==1 and count('job.created')==0 and count('job.stalled')==0)
assert(a:jobIssues(20)[1].ticks==30)
j.worker=u
step()
assert(last('job.assigned').worker_id==0 and starts==0)
u.pos=pos(3)
step()
assert(b:jobInfo(7).unchanged_ticks==0)
u.actions={{type=1}}
step()
assert(starts==1 and last('job.started').current.item_ids[1]==16)
u.actions={}
step()
assert(a:jobInfo(7).state=='assigned' and a:jobInfo(7).started)
u.actions={{type=2}}
step()
assert(starts==1)
j.flags.suspend=true
step(4)
assert(count('job.suspended')==1 and #b:jobIssues(10)==0 and stalls==1)
j.worker=nil
j.flags.suspend=false
step(3)
assert(stalls==2 and count('job.resumed')==1 and count('job.waiting')==1)
j.worker=u
step()
assert(starts==2)
-- Repeating jobs retain the ID but begin a new cycle.
j.flags['repeat']=true
complete(j,0)
step()
assert(legacy==1 and last('job.finished').reason=='native' and starts==3)
assert(b:jobInfo(7).unchanged_ticks==0)
-- A short meal between samples, with positive time left on the historical copy.
local meal=job(10,'Eat')
plugin.onJobInitiated.anvilweave(meal)
complete(meal,5)
local retro=0
b:onJob('job.created','late',function() retro=retro+1 end)
b:onJob('job.finished','late',function() retro=retro+1 end)
step()
assert(legacy==1 and count('job.created')==1 and last('job.finished').id==10 and retro==0)
local sleep=job(11,'Sleep')
local sleeper={id=3,pos=pos(2),job={current_job=sleep},counters={unconscious=40}}
sleep.worker=sleeper
list(j,sleep)
step(4)
assert(b:jobInfo(11).state=='working' and b:jobInfo(11).unchanged_ticks==0)
j.worker=nil
j.flags.suspend=true
step()
list()
step()
assert(count('job.cancelled')==0)
complete(sleep,0)
step()
assert(last('job.cancelled').reason=='removed_suspended' and last('job.cancelled').inferred)
assert(a:jobHistory{outcome='cancelled'}[1].previous.id==7)
assert(a:jobHistory{id=11}[1].reason=='native' and legacy==2)
-- Observe pickup with a wheelbarrow, drop-off, and two independent consumers.
local h=job(20,'StoreItemInStockpile',shop)
local stone,cart=item(21),item(22)
h.items={ref(stone,'Hauled'),ref(cart,'PushHaulVehicle')}
h.worker,u.job.current_job,u.actions=u,h,{{type=0}}
list(h)
step()
local route=a:hauls{item_id=21}[1].haul
assert(#route.cargo==1 and route.source.x==2 and route.destination.x==8)
route.source.x=-1
stone.box,stone.pos=cart,pos(5)
step()
assert(last('haul.started').current.haul.source.x==2 and a:jobInfo(20).picked_up)
stone.box=nil
step()
stone.box=cart
step()
assert(count('haul.started')==1)
stone.box,stone.pos=nil,pos(8)
list()
step(2)
assert(last('haul.delivered').delivered_ids[1]==21 and last('job.finished').reason=='destination')
local history=a:jobHistory{outcome='completed',item_id=21,limit=1}
history[1].delivered_ids[1]=0
assert(b:jobHistory{hauling=true}[1].delivered_ids[1]==21)
script('anvilweave','jobs','20')
assert(output[#output]:find('Delivered'))
local barrel,food,more=item(31),item(32),item(33)
local store=job(30,'StoreItemInBarrel')
store.items={ref(barrel,'Hauled'),ref(food,'QueuedContainer'),ref(more,'QueuedContainer')}
list(store)
step()
assert(a:jobInfo(30).haul.container_id==31 and not a:jobInfo(30).haul.source)
food.box,more.box=barrel,barrel
list()
step(2)
assert(#last('haul.delivered').delivered_ids==2)
-- Partial deliveries, cargo already at the destination and unrelated removals are ambiguous.
more.box=nil
store.id=34
store.items={ref(barrel,'TargetContainer'),ref(food,'QueuedContainer'),ref(more,'QueuedContainer')}
store.pos=pos(-30000)
h.id=35
stone.pos=pos(8)
list(store,h)
step()
assert(a:jobInfo(34).haul.destination.x==2)
list()
step(2)
assert(count('haul.delivered')==2 and #a:jobHistory{outcome='unknown'}==2)
assert(last('job.ended').reason=='disappeared' and not last('job.ended').inferred)
food.box=nil
store.id=37
list(store)
step()
table.remove(store.items)
step()
assert(a:jobInfo(37).haul.incomplete)
food.box=barrel
list()
step(2)
assert(count('haul.delivered')==2 and a:jobHistory{id=37}[1].outcome=='unknown')
local lost=job(36,'CustomReaction',shop)
lost.reaction_name='SOAP'
lost.flags.item_lost=true
list(lost)
step()
assert(a:jobs{reaction='SOAP'}[1].id==36)
list()
step(2)
assert(last('job.cancelled').reason=='item_lost')
for id=50,84 do
    local brief=job(id,'Eat')
    plugin.onJobInitiated.anvilweave(brief)
    complete(brief,1)
end
step()
assert(#b:jobHistory()==32 and b:jobHistory()[1].previous.id==84)
a:clear()
b:off('job.stalled','stall')
b:off('job.started','start')
b:off('job.created','late')
b:off('job.finished','late')
assert(not aw.jobStatus().observing and not next(timers) and not plugin.onJobInitiated.anvilweave)
assert(plugin.onJobCompleted.anvilweave and #b:jobHistory()==32)
b:off('job.completed','raw')
assert(not plugin.onJobCompleted.anvilweave and plugin.onJobCompleted.other==noop and plugin.onJobInitiated.other==noop)
a:onJob('job.started','end',noop)
local _,stale=next(timers)
map(false)
stale()
assert(not next(timers) and #errors==0)
map(true)
assert(#aw.jobStatus().recent==0 and not aw.jobStatus().observing)
print('PASS jobs, worker transitions, delivery evidence, diagnostics, history and listener isolation')
