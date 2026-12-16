-- Full API surface against a small roster and one simulated tick timer.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,fail_timer=true,false
local world={frame_counter=0}
local modules,errors,output,units,timers={},{},{},{},{}
for i=0,16 do
    units[i]={id=i,hist_figure_id=i+100,pos={x=10+i%3,y=0,z=0},counters={}}
end
local function ready()return loaded end
df={global={world=world},unit={find=function(id)return units[id] end}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d)return d end},printerr=function(e)errors[#errors+1]=e end,
    units={isActive=function(u)return not u.gone end,isCitizen=function(u)return not u.visitor end},
    timeout=function(n,kind,fn)
        assert(kind=='ticks')
        if fail_timer then return end
        local h={fn=fn,n=n};timers[h]=true;return h
    end,timeout_active=function(h)timers[h]=nil end}
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(x)output[#output+1]=x end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local function advance(n,tick)
    local h=assert(next(timers))
    assert(h.n==n and not next(timers,h))
    timers[h]=nil;world.frame_counter=tick or world.frame_counter+n;h.fn()
end
local aw=reqscript('anvilweave')
local a,b,c=aw.mod('alpha'),aw.mod('beta'),aw.mod('gamma')
assert(aw.INTERACTION_API==1 and #aw.interactions().active==0)
local function bad(ids,opts)
    assert(not pcall(a.interact,a,'greeting',ids,opts))
end
for _,ids in ipairs{{},{0},{0,0},{1,2.5},{1,2,bad=3},{[1]=1,[3]=2},
        {event='unit.trigger',unit_id=1},{1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,0}} do bad(ids) end
for _,opts in ipairs{{duration=0},{radius=-1},{duration=0/0},{cooldown=1.5},{bad=3}} do bad({1,2},opts) end
assert(not pcall(a.interact,a,'bad id',{0,1}) and not next(timers))
local function reject(ids,reason,opts)
    local id,why=a:interact('greeting',ids,opts)
    assert(not id and why==reason,why)
end
reject({0,1,99},'unavailable')
reject({0,{id=1,histfig_id=98}},'replaced')
reject({0,1,2},'out_of_range',{radius=1}) -- diameter
units[1].pos.z=1;reject({0,1},'out_of_range');units[1].pos.z=0
units[0].visitor=true;reject({0,1},'unavailable');units[0].visitor=nil
units[0].counters.unconscious=3;reject({0,1},'unconscious');units[0].counters.unconscious=0
fail_timer=true;reject({0,1},'timer_error');fail_timer=false
assert(not next(timers) and not a:isInteracting(0))
local seen={}
a:on('interaction.start','mutate',function(e)e.participant_ids[1]=99 end)
b:on('interaction.start','listen',function(e)
    assert(e.participant_ids[1]==e.unit_id and e.histfig_ids[1]==e.unit_id+100)
    local id,why=b:interact('nested',{5,6})
    assert(not id and why=='notifying')
    seen[#seen+1]=e
end)
b:on('interaction.end','listen',function(e)
    assert(not a:isInteracting(e.unit_id))
    seen[#seen+1]=e
end)
local people={0,1,2}
local id=assert(a:interact('tavern',people,{duration=8,cooldown=10}))
people[1]=9
local busy,owner,serial=b:isInteracting(2)
assert(busy and owner=='alpha' and serial==id and seen[1].owner=='alpha')
local row=b:interactionFor(0);assert(row.participant_ids[1]==0 and row.id==id)
row.participant_ids[1]=-1
local snap=aw.interactions('alpha')
assert(snap.active[1].participant_ids[1]==0 and snap.recent[1].event=='interaction.start')
snap.active[1].histfig_ids[2]=42
assert(b:interactionFor(1).histfig_ids[2]==101)
local ok,why,unit,other=b:interact('greeting',{3,1})
assert(not ok and why=='busy' and unit==1 and other=='alpha' and not c:isInteracting(3))
assert(not b:cancelInteraction(id) and not b:finishInteraction(id))
reject({2,4},'busy')
local event={event='unit.trigger',unit_id=3,partner_id=4,histfig_id=103,partner_histfig_id=104}
-- A failed earlier wake must not detach the original group's timer.
fail_timer=true
reject(event,'timer_error',{duration=3})
fail_timer=false
assert(a:isInteracting(0) and not a:isInteracting(4) and next(timers).n==6)
local nextid=assert(b:interact('lesson',event,{duration=3}))
assert(#aw.interactions().active==2 and #aw.interactions('gamma').active==0)
load_script('anvilweave','interactions','beta')
assert(table.concat(output,' '):find('Held by alpha'))
local page=reqscript('internal/anvilweave/catalog').content({id='interactions'},'beta')
assert(page[1].state=='READY' and page[1].owner=='beta')
advance(3)
assert(seen[3].id==nextid and seen[3].reason=='completed' and b:isInteracting(0))
advance(5)
assert(seen[4].id==id and seen[4].reason=='completed' and not next(timers))
reject({0,2},'cooldown')
local otherid=assert(c:interact('comfort',{0,1}))
assert(c:cancelInteraction(otherid) and not c:cancelInteraction(otherid))
-- A stale trigger cannot silently address a replacement with the same ID.
units[3].hist_figure_id=700
reject(event,'replaced')
units[3].hist_figure_id=103
world.frame_counter=18
local function start()return assert(a:interact('pair',{0,1}))end
assert(a:finishInteraction(start()) and seen[#seen].reason=='completed')
start();units[1].pos.x=18;advance(6)
assert(seen[#seen].reason=='out_of_range' and seen[#seen].reason_unit==1)
units[1].pos.x=11;start();units[1].hist_figure_id=555;advance(6)
assert(seen[#seen].reason=='replaced' and not a:isInteracting(1))
units[1].hist_figure_id=101;start();units[1].gone=true;advance(6)
assert(seen[#seen].reason=='unavailable');units[1].gone=nil
start();advance(6,0);assert(seen[#seen].reason=='rewind' and not next(timers))
start();fail_timer=true;advance(6);fail_timer=false
assert(seen[#seen].reason=='timer_error' and not next(timers))
start();a:clear()
assert(seen[#seen].reason=='cleared' and not next(timers))
-- Mutating listeners must not leak or reorder the lifecycle.
a:on('interaction.start','cancel',function(e) a:cancelInteraction(e.id) end)
start()
assert(seen[#seen-1].event=='interaction.start' and seen[#seen].reason=='cancelled')
a:clear()
c:on('interaction.start','broken',function()error('bad listener')end)
start()
assert(#errors==1 and not c:isListening('interaction.start','broken') and b:isInteracting(1))
a:clear()
for i=1,135 do reject({0,50},'unavailable') end
assert(#aw.interactions().recent==128 and not aw.behavior().active)
local total=aw.interactions('alpha').counts
assert(total.rejected>128 and total.started==total.completed+total.interrupted)
total.rejected=0
assert(aw.interactions('alpha').counts.rejected>128)
aw.register('alpha',{version='1.0.0'})
start();aw.unregister('alpha')
assert(not b:isInteracting(0) and not next(timers) and not pcall(a.interactionFor,a,0))
local x=assert(c:interact('group',{2,3,4}))
local stale=next(timers).fn
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(timers))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(#aw.interactions().active==0 and #aw.interactions().recent==0 and not next(timers))
assert(aw.interactions().counts.started==0)

-- A listener in another mod can retain a handle. During forced cleanup
-- allow inspection but never let it revive the retiring owner's bindings.
local managed,ended,ghost,stopped=nil,0,0,0
b=aw.mod('beta')
aw.register('managed',{version='1.0.0',lifecycle={
    start=function(m)
        managed=m
        assert(m:interact('greeting',{0,1}))
    end,
    stop=function()
        assert(managed:isInteracting(0))
        assert(managed:claim('final',1))
        stopped=stopped+1
    end}})
b:on('interaction.end','cleanup',function(e)
    if e.owner~='managed' then return end
    assert(e.reason=='cleared' and not managed:isInteracting(0))
    assert(not pcall(managed.claim,managed,'exclusive',99))
    assert(not pcall(managed.on,managed,'map.paused','ghost',function() ghost=ghost+1 end))
    assert(not pcall(managed.provide,managed,'ghost',function() return true end))
    ended=ended+1
end)
b:on('interaction.end','suspend_cleanup',function() coroutine.yield('blocked') end)
local stopping=coroutine.create(function() return aw.stop('managed').status end)
local ok,stage=coroutine.resume(stopping)
assert(ok and stage=='stopped' and ended==1 and stopped==1)
assert(not b:isListening('interaction.end','suspend_cleanup'))
assert(errors[#errors]:find('synchronously'))
assert(not pcall(managed.claim,managed,'exclusive',99))
assert(not b:call('managed','ghost') and b:claim('exclusive',1) and b:claim('final',1))
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(ghost==0 and aw.unregister('managed'))

-- Suspend both old and new interaction queues. Resuming the old listener
-- cannot steal the new queue's pending end or unlock a nested interaction.
local function suspended_start()
    local owner,reader=aw.mod('alpha'),aw.mod('beta')
    reader:on('interaction.start','hold',function() coroutine.yield('waiting') end)
    local co=coroutine.create(function() assert(owner:interact('pair',{0,1})) end)
    local ok,marker=coroutine.resume(co)
    assert(ok and marker=='waiting')
    return co,owner,reader
end
local old=suspended_start()
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local fresh,owner,reader=suspended_start()
local ends=0
reader:on('interaction.end','count',function() ends=ends+1 end)
assert(owner:cancelInteraction(owner:interactionFor(0).id) and ends==0)
assert(coroutine.resume(old) and ends==0)
local refused,why=owner:interact('pair',{0,1})
assert(not refused and why=='notifying')
assert(coroutine.resume(fresh) and ends==1)
reader:off('interaction.start','hold')
assert(owner:interact('pair',{0,1}))
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(ghost==0 and not reader:call('managed','ghost'))
print('AnvilWeave interaction ownership, groups, conflicts, events, cooldowns and lifecycle passed')
