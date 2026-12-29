-- All native records in this file are synthetic. No network, save or window.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local origin={id='test',site=17,world='a'}
local reads=0
local rows={{id=1,job_id=10,pos={x=1},name='a'},{id=2,count=1},{id=3},{id=4}}
local function clone(v)
    if type(v)~='table' then return v end
    local r={}
    for k,x in pairs(v) do r[k]=clone(x) end
    return r
end
local stamp,broken={},false
local paused=true
local world
local source={
    state=function() return {id=0,tick=world.frame_counter,year_tick=world.frame_counter,paused=paused} end,
    counts=function() return {active_units=#rows,buildings=7} end,
    rates=function() return {simulation_fps=80,render_fps=40} end,
    decorate=function(_,visible)
        for _,row in pairs(visible) do assert(row.visible);row.building_id=3 end
        return true
    end,
    page=function(m,k,offset,budget)
        reads=reads+1
        if broken then error('unavailable') end
        assert(budget<=128)
        local last=math.min(#rows,offset+budget)
        local page={scanned=last-offset,next_offset=last,size=#rows,done=last==#rows,
            previous=rows[offset] and rows[offset].id,last=rows[last] and rows[last].id,tags={},rows={}}
        for i=offset+1,last do
            local row=clone(rows[i])
            page.rows[#page.rows+1]=row
            page.tags[row.id]=stamp[row.id] or 1
        end
        return page
    end,
}
local h=boot('mod/anvilweave',{simulation=source})
local aw=h.aw
local df,hack=aw.df,aw.dfhack
world=df.global.world
df.global.plotinfo={site_id=17}
local seq,waiting=0,{}
function hack.timeout(n,unit,fn)
    seq=seq+1
    waiting[seq]={n=n,fn=fn,unit=unit}
    return seq
end
function hack.timeout_active(i) waiting[i]=nil end
function hack.getTickCount() return 3000 end
function hack.getDFVersion() return '53.18' end
function hack.getDFHackVersion() return '53.18-r1' end
function hack.getOSType() return 'win64' end
local function run(unit)
    local k,s=next(waiting)
    assert(k and s.unit==unit)
    waiting[k]=nil
    if unit=='ticks' then world.frame_counter=world.frame_counter+s.n end
    s.fn()
end
local function frame() world.frame_counter=world.frame_counter+1 end
local function fail(code,r,why) assert(not r and why==code,tostring(why)) end
h.enter({})
local m=aw.mod('sim_probe',1)
local m2=aw.mod('sim_other',1)
local prepared
local function unexpected() error('cancelled preparation') end
fail('invalid_subscription',m:prepareInventoryScan('bad key','summary',unexpected))
fail('invalid_options',m:prepareInventoryScan('prep','orders',unexpected))
do
    -- Fake loader costs on the isolated host. Each client should pay only
    -- for its own imports, even when several steps fit the scheduler budget.
    local host=aw._G
    local previous,load=rawget(host,'os'),host.reqscript
    local clock,this_frame,loads=0,0,{}
    local costs={simulation=3,['sim-snapshot']=3,['sim-inventory']=0.5,['sim-access']=0.5}
    host.os=setmetatable({clock=function() return clock end},{__index=os})
    local fail_once=true
    host.reqscript=function(path)
        local name=path:match('([^/]+)$')
        if costs[name] then
            if fail_once then fail_once=false;error('loader unavailable') end
            loads[name]=(loads[name] or 0)+1
            this_frame=this_frame+1
            clock=clock+costs[name]/1000
        end
        return load(path)
    end
    local failure
    assert(m:prepareInventoryScan('prep','summary',function(_,why) failure=why end))
    run('frames')
    assert(failure=='unsupported_host' and not next(waiting))
    local results={}
    local function collect(r) results[r.mode]=r end
    assert(m:prepareInventoryScan('prep','summary',collect))
    assert(m2:prepareInventoryScan('prep','changes',collect))
    assert(not next(loads))
    for i=1,12 do
        if not next(waiting) then break end
        this_frame=0
        run('frames')
        assert(this_frame<=1)
    end
    host.os,host.reqscript=previous,load
    assert(not next(waiting) and results.summary and results.changes and reads==0)
    for key in pairs(costs) do assert(loads[key]==1,key) end
    local waits,splits=0,0
    for _,r in pairs(results) do
        assert(r.steps>=3 and r.steps<=5 and r.steps==#r.steps_ms and r.steps==#r.step_names)
        local sum,peak=0,0
        for i,ms in ipairs(r.steps_ms) do
            sum,peak=sum+ms,math.max(peak,ms)
            if r.step_names[i]:match(':load$') then
                assert(ms>=2)
                splits=splits+1
            end
        end
        assert(r.work_ms==sum and r.max_step_ms==peak)
        assert(r.frames<=r.steps+r.wait_frames and r.max_frame_ms>=peak)
        waits=waits+r.wait_frames
    end
    assert(waits>0 and splits==2 and math.abs(results.summary.work_ms+results.changes.work_ms-7)<1e-6)
end
assert(m:prepareInventoryScan('prep','details',unexpected))
run('frames')
assert(m:cancelTask('prep') and not next(waiting))
for _,mode in ipairs{'summary','changes','details'} do
    prepared=nil
    assert(m:prepareInventoryScan('prep',mode,unexpected))
    assert(m:prepareInventoryScan('prep',mode,function(v) prepared=v end))
    run('frames')
    assert(not prepared)
    for _=1,4 do
        if prepared then break end
        run('frames')
    end
    assert(not next(waiting) and prepared.mode==mode and prepared.steps>=3)
    assert(prepared.frames>=1 and prepared.frames<=prepared.steps)
    if prepared.work_ms==0 then assert(prepared.frames==1) end
    assert(prepared.work_ms>=prepared.max_step_ms and m:cacheMetrics().revisions==0)
end
assert(aw.SIMULATION_API==1 and m:fortressCapabilities().max_revisions==8)
assert(m:fortressSummary().active_units==4 and not next(waiting))
assert(m:simulationMetrics().simulation_fps==80)
assert(m:worldLoadMetrics().buildings==7)
assert(m:performanceSnapshot().scans)
assert(m:observerCapabilities().enabled==false)
fail('unknown_section',m:createSnapshot{bad=true})
fail('invalid_budget',m:createSnapshot{jobs=true,budget=0})
fail('invalid_budget',m:createSnapshot{jobs=true,max_age=false})
local cycle={};cycle.r=cycle
fail('invalid_options',m:createSnapshot{jobs=true,context=cycle})
local s=m:fortressSnapshot{citizens=true,budget=2}
assert(not s.done and s.count==2 and reads==1)
fail('snapshot_pending',m:getChanges(s.revision))
fail('resync_required',m2:snapshotStatus(s.revision))
s.modules.citizens.rows[1].pos.x=9
local other=m2:createSnapshot{citizens=true,budget=2}
assert(other.revision==s.revision and other.cached and reads==1)
assert(other.modules.citizens.rows[1].pos.x==1 and m:cacheMetrics().hits>0)
assert(m2:cancelSnapshot(other.revision))
assert(m:continueSnapshot(s.revision,2).done and reads==2)
local part=m:snapshotPage(s.revision,'citizens',1,1)
assert(part.rows[1].id==2 and part.next_offset==2 and not part.done)
frame()
assert(m:snapshotStatus(s.revision).stale)
rows[1].job_id=20
rows[1].pos.x=3
stamp[2]=2
rows[3]={id=5}
local r=m:getChanges(s.revision)
assert(not r.done and r.cursor==s.revision)
r=m:getChanges(r.cursor)
assert(r.done and #r.changes==4 and not r.resync)
assert(r.changes[1].kind=='changed' and #r.changes[1].fields==2)
assert(r.changes[2].kind=='replaced' and r.changes[3].kind=='added' and r.changes[4].kind=='removed')
frame()
broken=true
local inc=m:getChanges(r.cursor)
assert(inc.resync and #inc.changes==0)
broken=false
local stale=m:createSnapshot{jobs=true,budget=1}
rows[1],rows[2]=rows[2],rows[1]
local shifted=m:continueSnapshot(stale.revision,4)
assert(shifted.done and not shifted.complete and shifted.sections.jobs.reason=='source_changed')
assert(m:cancelSnapshot(stale.revision))
fail('resync_required',m:snapshotStatus(stale.revision))
local base=m:createSnapshot{animals=true}
for i=1,9 do frame();m:createSnapshot{time=true} end
fail('resync_required',m:getChanges(base.cursor))
assert(m:cacheMetrics().evictions>0 and m:cacheMetrics().revisions==8)
-- A shared revision must not inherit the other mod's tolerance or budget.
local shared=assert(m:createSnapshot{units=true,budget=1,max_age=0,refresh=true})
local peer=assert(m2:createSnapshot{units=true,budget=2,max_age=4})
assert(shared.revision==peer.revision and peer.cached and shared.count==1)
assert(m2:continueSnapshot(peer.revision).count==3)
assert(m:continueSnapshot(shared.revision).done)
frame()
assert(m:snapshotStatus(shared.revision).stale)
assert(not m2:snapshotStatus(peer.revision).stale)
assert(not m2:snapshotPage(peer.revision,'units').stale)
local again=assert(m2:createSnapshot{units=true,budget=2,max_age=4})
assert(again.cached and again.age_ticks==1 and not again.stale)
fail('invalid_budget',m2:getChanges(peer.revision,{budget=false}))
local delta=assert(m2:getChanges(peer.revision))
assert(not delta.done)
assert(m2:snapshotStatus(delta.revision).count==2)
delta=assert(m2:getChanges(peer.revision))
assert(delta.done and not delta.stale and delta.age_ticks==0)
assert(m2:cancelSnapshot(shared.revision) and m:snapshotStatus(shared.revision))
local timings=m:scanMetrics().by_section.units
local total=0
for _,n in ipairs(timings.histogram_ms) do total=total+n end
assert(total==timings.calls and #timings.histogram_ms==6)
-- An external pause toggle has no tick advance but does have an observable delta.
local time=assert(m:createSnapshot{time=true})
assert(time.modules.time.paused)
paused=false
local time_delta=assert(m:getChanges(time.cursor))
assert(time_delta.done and time_delta.previous==time.cursor and time_delta.cursor~=time.cursor)
assert(time_delta.changes[1].fields[1]=='paused')
assert(m:snapshotPage(time.cursor,'time').rows[1].paused)
assert(not m:snapshotPage(time_delta.cursor,'time').rows[1].paused)
paused=true
local before=world.frame_counter
world.frame_counter=before-1
fail('resync_required',m:getChanges(time_delta.cursor))
world.frame_counter=before
local n=#rows
for i=n+1,304 do rows[i]={id=1000+i,count=1} end
local full=m:createSnapshot{buildings=true,budget=128}
while not full.done do full=m:continueSnapshot(full.revision) end
for i=n+1,#rows do rows[i].count=2 end
frame()
local overflow
repeat overflow=assert(m:getChanges(full.cursor)) until overflow.done
assert(overflow.reason=='change_limit' and overflow.resync and #overflow.changes==0)
for i=#rows,n+1,-1 do rows[i]=nil end
local cancel=m:scanSnapshot('stop',{units=true,budget=1},function()error('cancelled task ran')end)
assert(m:cancelTask('stop'))
fail('resync_required',m:snapshotStatus(cancel))
local complete
assert(m:scanSnapshot('go',{units=true,budget=1,refresh=true},function(v) complete=v end))
for _=1,6 do if complete then break end;run('frames') end
assert(complete.done and not next(waiting))
-- Same-client task replacement is atomic even when both read the same cache entry.
local function old_callback()error('replaced task ran')end
local keyopt={animals=true,budget=1}
local first=assert(m:scanSnapshot('replace',keyopt,old_callback))
local winner
local second=assert(m:scanSnapshot('replace',keyopt,function(v) winner=v end))
assert(first==second and m:snapshotStatus(second))
assert(m:scanSnapshot('parallel',keyopt,old_callback)==first)
assert(m:cancelTask('parallel'))
for i=1,6 do if winner then break end;run('frames') end
assert(winner and winner.done and winner.count==#rows and not next(waiting))
local pin=assert(m:createSnapshot{citizens=true,budget=2,refresh=true})
assert(m:scanSnapshot('reused',{citizens=true,budget=2},old_callback)==pin.revision)
assert(m:cancelTask('reused') and m:snapshotStatus(pin.revision))
local interrupted
assert(m2:createSnapshot{citizens=true,budget=2}.revision==pin.revision)
assert(m:scanSnapshot('released',{citizens=true},function(_,err) interrupted=err end)==pin.revision)
assert(m:cancelSnapshot(pin.revision))
assert(m:createSnapshot{citizens=true}.revision==pin.revision)
run('frames')
assert(interrupted=='resync_required' and m:snapshotStatus(pin.revision))
assert(m2:continueSnapshot(pin.revision).done and not next(waiting))
local events={}
assert(m:subscribeChanges('watch',{jobs=true,interval=6},function(v) events[#events+1]=v end))
run('frames')
assert(events[1].baseline)
for _=1,10 do run('ticks');run('frames') end
assert(#events==1)
rows[1].count=7
run('ticks');run('frames')
assert(events[2].changes[1].kind=='changed')
assert(events[2].previous==events[1].cursor and events[2].to_tick-events[2].from_tick==66)
for _=1,8 do m:createSnapshot{time=true,refresh=true} end
run('ticks');run('frames')
assert(events[3].resync and events[3].reason=='resync_required' and events[3].previous==events[2].cursor)
run('ticks');run('frames')
assert(events[4].baseline and events[4].cursor)
assert(m:unsubscribeChanges('watch') and not next(waiting))
-- A failing callback must not tear down a new subscription with the same key.
local replaced=false
assert(m:subscribeChanges('retry',{jobs=true},function()
    assert(m:unsubscribeChanges('retry'))
    assert(m:subscribeChanges('retry',{jobs=true},function(v) replaced=v.baseline end))
    error('old callback retired')
end))
run('frames')
run('frames')
assert(replaced and m:unsubscribeChanges('retry') and not next(waiting))
assert(#h.errors==1 and h.errors[1]:find('old callback retired',1,true))
table.remove(h.errors)
local visible=true
hack.maps={isValidTilePos=function(x,y,z)return x>=0 and x<32 and y>=0 and y<32 and z>=0 and z<=2 end,
    getTileSize=function()return 32,32,3 end,isTileVisible=function(x)return visible and x%2==1 end}
function m:tile(p) return {pos=p,visible=true,secret=true,depth=1} end
local a={x1=0,y1=0,x2=17,y2=1,z1=0,z2=1}
local b=m:mapBlock(0,0,0)
assert(#b.tiles==256 and not b.tiles[1].secret and b.tiles[2].building_id==3)
local page=assert(m:mapBlocks(a,{view={x=16,y=1,z=1},limit=1}))
assert(page.rows[1].id=='1/0/1' and page.next_offset==1)
assert(m:mapLayers{area=a,limit=4}.layers[1][2].z==1)
fail('invalid_block',m:mapBlock(3,0,1))
fail('invalid_area',m:mapBlocks({}))
local focus={x1=0,x2=2,y1=0,y2=0,z1=0,z2=0}
local map=m:createSnapshot{map=true,area=focus}
assert(map.done and m:worldLoadMetrics().liquid_tiles_observed==1)
visible=false;frame()
assert(m:mapChanges(map.cursor).changes[1].kind=='changed')
assert(m:watchMapBlocks('view',focus,function()end))
run('frames')
assert(m:unwatchMapBlocks('view') and not next(waiting))
visible=true
local invoked=0
hack.gui={getCurFocus=function()return {'dwarfmode/Default'}end,
    revealInDwarfmodeMap=function()invoked=invoked+1 end}
local action={request_id='abc',kind='locate',target='position',pos={x=1,y=2,z=0}}
assert(m:actionCapabilities().world_writes==false)
fail('permission_denied',m:enableActions{locate=true})
fail('permission_denied',m:executeAction(action))
assert(not m:previewAction(action).permitted)
h.command('camera','sim_probe','allow')
assert(m:enableActions{locate=true})
assert(m:validateAction(action).permitted)
assert(m:executeAction(action).state=='requested')
assert(m:executeAction(action).state=='requested' and invoked==1)
assert(m:actionStatus('abc').state=='requested')
action.pos.x=3
fail('request_conflict',m:executeAction(action))
visible=false
fail('hidden_target',m:validateAction(action))
h.command('camera','sim_probe','deny')
fail('permission_denied',m:executeAction(action))
assert(m:scanMetrics().subscriptions==0)
local example=assert(loadfile('sdk/simulation-example.lua'))()
fail('unsupported_api',example.scan({},function() end))
local sample
assert(example.scan(m,function(data) sample=data end))
run('frames')
assert(sample and sample.job_count==#rows and sample.first_page.done)
assert(example.poll(m,sample.cursor).done)
assert(example.scan(m,function() error('cancelled sample') end))
assert(example.cancel(m) and not next(waiting))
local oldest=m:createSnapshot{time=true,refresh=true}
for i=1,7 do assert(m:createSnapshot{time=true,refresh=true}) end
assert(m:cacheMetrics().revisions==8)
fail('resync_required',m:getChanges(oldest.cursor,{refresh=true}))
assert(m:cacheMetrics().revisions==7)
local old=m:createSnapshot{time=true}
assert(m:subscribeChanges('exit',{time=true},function()error('lost timer')end))
local _,pending=next(waiting)
h.leave()
assert(not next(waiting))
df.global.plotinfo.site_id=45
h.enter({})
pending.fn()
local fresh=aw.mod('sim_probe',1)
fail('stale_session',m:getChanges(old.cursor))
fail('resync_required',fresh:getChanges(old.cursor))
assert(fresh:fortressCapabilities().session~=old.session and fresh:cacheMetrics().revisions==0)
assert(h.writes==0)
h.leave()
print('PASS bounded snapshots, shared slices, drift, stale cursors, overflow, map fog, permission, callbacks and reload')
