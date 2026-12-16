-- Shared map queries and cooperative work, using a deterministic DFHack clock.
local loaded,ms,serial=false,0,0
local modules,timers,errors={},{},{}
local play,shops,citizens={},{},{{id=12},{id=33}}
local scans,builds,censuses=0,0,0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local world={frame_counter=0,items={other={IN_PLAY=play}},buildings={all=shops}}
df={global={world=world},item_type={DRINK=0,[0]='DRINK',FOOD=1,[1]='FOOD'},
    building_type={_last_item=0,Workshop=0,[0]='Workshop'},workshop_type={_last_item=0,[0]='Still'}}
local function item(id)
    return {id=id,flags={},stack=2,getType=function() scans=scans+1;return 0 end,
        getStackSize=function(self) return self.stack end,getQuality=function() return 1 end,
        getActualMaterial=function() return 0 end,getActualMaterialIndex=function() return 1 end}
end
for i=1,1200 do play[i]=item(i) end
for i=1,3 do
    shops[i]={id=i-1,getType=function() builds=builds+1;return 0 end,
        getSubtype=function() return 0 end,getBuildStage=function() return i end,
        getMaxBuildStage=function() return 3 end}
end
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    matinfo={find=function(t) if t=='water' then return {type=0,index=1} end end},
    items={isCasteMaterial=function() return false end},
    units={getCitizens=function() censuses=censuses+1;return citizens end},
    persistent={getSiteData=function(_,d) return d end},printerr=function(s) errors[#errors+1]=s end,
    timeout=function(n,unit,fn)
        assert(n==1 and unit=='frames' and not next(timers))
        serial=serial+1
        timers[serial]=fn
        return serial
    end,
    timeout_active=function(id,fn) assert(not fn and timers[id]);timers[id]=nil end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true},os={clock=function() return ms/1000 end}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local function reject(fn,...) assert(not pcall(fn,...)) end
local function frame()
    local id,fn=next(timers)
    assert(id and fn,'missing frame pump')
    timers[id]=nil
    fn()
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(#catalog.content{id='work'}==0)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local drink={type='DRINK'}
local n,k=a:cachedCountItems(drink)
assert(n==2400 and k==1200 and scans==1200)
assert(b:cachedCountItems{type='drink'}==n and scans==1200)
play[1].stack=3
assert(a:countItems(drink)==2401 and a:cachedCountItems(drink)==2400)
world.frame_counter=2
assert(b:cachedCountItems(drink,2)==2400 and a:cachedCountItems(drink)==2401)
assert(b:cachedCountItems({type='FOOD'})==0 and a:cachedCountItems({type='FOOD'})==0)
assert(a:cachedCountItems({type='drink',material='water'})==2401)
assert(b:cachedCountItems({material='water',type='drink',minQuality=2})==0)
reject(a.cachedCountItems,a,{type='DRINK',limit=1})
reject(a.cachedCountItems,a,drink,1201)
reject(a.cachedCountItems,a,drink,-1)
reject(a.cachedCountItems,a,drink,0.5)
local ids=a:cachedCitizenIds()
ids[1]=55
assert(b:cachedCitizenIds()[1]==12 and censuses==1)
local shops1=a:cachedBuildingIds{type='Workshop',complete=false}
assert(#shops1==2 and shops1[1]==0)
shops1[1]=55
assert(b:cachedBuildingIds{complete=false,type='WORKSHOP'}[1]==0 and builds==3)
assert(#a:cachedBuildingIds{type='Workshop'}==3)
assert(#b:cachedBuildingIds{type='Workshop',complete=true}==1)
assert(#a:cachedBuildingIds{subtype='Still',limit=1}==1)
reject(a.cachedBuildingIds,a,{complete=1})
for i=1,140 do a:cachedBuildingIds{limit=i} end
assert(aw.workload().cache.entries==128 and aw.workload().cache.evictions>0)
aw.invalidateCache()
assert(aw.workload().cache.entries==0 and a:cachedCitizenIds()[1]==12 and censuses==2)

-- Two subscribers, one slice per frame. A caller changing its filter or
-- mutating a report cannot alter the active scan or another subscriber.
local function completed(units,count,err,rolling)
    assert(units==2401 and count==1200 and not err and rolling==false)
    k=k+1
end
local filter={type='drink'}
scans,k=0,0
a:countItemsAsync('test',filter,completed)
filter.type='FOOD'
b:countItemsAsync('test',drink,completed)
local r=aw.workload()
assert(r.pending==2 and r.cache.joined==1 and #catalog.content{id='work'}==5)
r.tasks[1].key='changed'
assert(aw.workload().tasks[1].key=='test' and scans==0)
frame()
assert(scans==512 and k==0)
frame()
assert(scans==1024 and k==0)
frame()
assert(k==2 and scans==1200 and not next(timers))
assert(a:cachedCountItems(drink)==2401 and scans==1200)
a:countItemsAsync('hit',drink,completed)
assert(k==2)
frame()
assert(k==3 and scans==1200)

-- Live counts must not poison an instantaneous query.
aw.invalidateCache()
local rolling
a:countItemsAsync('live',drink,function(total,_,err,live) assert(total==2401 and not err);rolling=live end)
b:countItemsAsync('live',drink,function() error('cancelled subscriber') end)
frame()
assert(b:cancelTask('live') and not b:cancelTask('live'))
world.frame_counter=3
play[1].stack=4
frame(); frame()
assert(rolling and a:cachedCountItems(drink)==2402 and #errors==0)
aw.invalidateCache()
local answer
a:countItemsAsync('changes',drink,function(total) answer=total end)
frame()
table.remove(play,1)
frame(); frame(); frame()
assert(answer==2398 and aw.workload().cache.restarts==1)
aw.invalidateCache()
local failure
a:countItemsAsync('churn',drink,function(total,_,err) assert(not total); failure=err end)
frame()
for _=1,4 do table.remove(play,1);frame() end
assert(failure:find('Retry') and not next(timers) and aw.workload().cache.entries==0)

-- An over-budget step yields to another owner. Replacements queued from
-- inside the step must wait until the next frame, even when time remains.
local seen={}
aw.profile('start')
a:task('same',function(step)
    seen[#seen+1]='a'..step
    ms=ms+3
    return step<2
end)
b:task('same',function() seen[#seen+1]='b' end)
frame()
assert(table.concat(seen)== 'a1' and aw.workload().pending==2)
frame()
assert(table.concat(seen)=='a1ba2' and not next(timers))
a:task('replace',function()
    a:task('replace',function() seen[#seen+1]='new' end)
    return true
end)
frame()
assert(aw.workload().pending==1 and seen[#seen]=='a2')
frame()
assert(seen[#seen]=='new' and not next(timers))
a:task('fail',function() error('task error') end)
b:task('other',function() seen[#seen+1]='safe' end)
frame()
assert(#errors==1 and aw.workload().failed==1 and seen[#seen]=='safe')
assert(aw.performance('alpha').failures[1].label=='task/fail')
for i=1,10 do a:task('job'..i,function() end) end
frame()
assert(aw.workload().pending==2)
a:clear()
assert(not next(timers))
local cap=aw.workload().max_jobs
for i=1,cap do a:task('n'..i,function() end) end
reject(b.task,b,'extra',function() end)
a:task('n1',function() end)
assert(aw.workload().pending==cap)
a:clear()
assert(aw.workload().pending==0 and not next(timers))
-- A manual invalidation discards partial counts even while paused.
aw.invalidateCache()
answer=nil
a:countItemsAsync('restart',drink,function(total) answer=total end)
frame()
play[1].stack=5
aw.invalidateCache()
frame(); frame()
assert(answer==nil)
frame()
assert(answer==a:countItems(drink))
-- A failing subscriber must not prevent delivery to its peers.
aw.invalidateCache()
a:countItemsAsync('fault',drink,function() error('reader failed') end)
b:countItemsAsync('peer',drink,function(total) answer=total end)
answer=nil
frame();frame();frame()
assert(answer==a:countItems(drink) and not next(timers) and #errors==2)
aw.register('alpha',{version='1.0.0'})
a:task('revoked',function() error('revoked') end)
aw.register('conflict',{version='1.0.0',conflicts={alpha='*'}})
assert(aw.workload().pending==0 and not next(timers))
reject(a.cachedCitizenIds,a)
aw.unregister('conflict')
local real_timeout=dfhack.timeout
dfhack.timeout=function() return nil end
reject(b.countItemsAsync,b,'retry',drink,completed)
assert(aw.workload().pending==0)
dfhack.timeout=real_timeout
b:countItemsAsync('retry',drink,completed)
local _,stale=next(timers)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(timers))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(aw.workload().pending==0 and aw.workload().cache.entries==0 and aw.workload().frames==0)
reject(b.task,b,'old',function() end)
print('AnvilWeave shared snapshots, coalesced counts and bounded task scheduling passed')
