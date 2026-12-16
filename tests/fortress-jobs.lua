-- Run only on the paused portable QA_panels copy. Advances 1400 ticks,
-- creates and removes a suspended task in workshop 349. Never save this copy.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
local save=dfhack.getSavePath():gsub('\\','/')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(save==root..'/save/QA_panels','Use the portable QA_panels fixture')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_job_alpha'),aw.mod('qa_job_beta'),aw.mod('anvilweave_demo')
local function run(cmd) assert(dfhack.run_command(cmd)==0,cmd) end
local function inspect()
    local v=assert(manager.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='jobs' and w.item.id=='summary')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id=='summary')
    v:onInput{LEAVESCREEN=true}
end
local function watches()
    local seen={}
    for _,r in ipairs(aw.debugSnapshot(a.id,{kind='watch'}).entries) do seen[r.key]=r.value end
    return seen
end
local function later(delay,fn)
    assert(dfhack.timeout(delay,'ticks',function()
        if dfhack.getSavePath():gsub('\\','/')==save then fn() end
    end))
end
if phase=='start' then
    assert(aw.JOB_API==1 and df.global.world.frame_counter==0)
    local s=aw.jobStatus()
    print(('Initial jobs %d  hauling %d  suspended %d'):format(#s.jobs,s.hauls,s.counts.suspended))
    assert(#s.jobs==188 and s.hauls==13 and not s.observing)
    local vehicle=a:jobInfo(71591)
    assert(vehicle.haul.container_id==8274 and vehicle.haul.destination)
    local transit=b:hauls{worker_id=3530,item_id=31543,building_id=579}
    assert(#transit==1 and transit[1].id==71576 and not transit[1].haul.source)
    assert(transit[1].haul.cargo[1].first_in_transit)
    assert(a:jobInfo(71573).haul.container_id==23850)
    local barrel=b:jobInfo(71585).haul
    assert(barrel.container_id==1857 and barrel.cargo[1].id==31553)
    assert(a:jobs{id=49004,reaction='STEEL_MAKING'}[1].repeating)
    run('anvilweave-demo jobs start')
    inspect()
    assert(demo:isListening('haul.delivered','delivery'))
    local temporary,counts=nil,{}
    local function hit(key)
        counts[key]=(counts[key] or 0)+1
        a:watch(key,counts[key])
    end
    for _,name in ipairs{'job.created','job.assigned','job.started','job.waiting',
            'job.suspended','job.resumed','job.stalled','job.cancelled','job.finished',
            'job.ended','haul.started','haul.delivered'} do
        a:onJob(name,'test',function(e)
            assert(e.event==name and (e.current or e.previous).id==e.id)
            if name=='job.stalled' then
                local j=e.current
                assert(j.unchanged_ticks>=1200 and not j.suspended)
                assert(j.state~='working' or (j.job~='Sleep' and j.job~='Rest'))
            elseif name=='job.cancelled' and e.id==temporary then
                assert(e.inferred and e.reason=='removed_suspended')
                hit('removed')
            elseif name=='job.started' then
                local p=e.previous
                assert(e.current.started and e.worker_id)
                assert(not p or not p.started or p.worker_id~=e.worker_id or p.repeating)
            elseif name=='haul.delivered' then
                assert(e.outcome=='completed' and e.delivered_ids[1] and not e.previous.haul.incomplete)
                e.delivered_ids[1]=-1
            elseif name=='job.ended' then
                assert(not e.current and e.previous and e.reason)
                hit(e.outcome)
            end
            hit(name)
        end)
    end
    b:onJob('haul.delivered','other',{hauling=true},function(e)
        assert(e.delivered_ids[1]>=0)
        hit('independent')
    end)
    local holder=assert(df.building.find(349))
    assert(holder:getType()==df.building_type.Workshop and #holder.jobs<9)
    local task=dfhack.job.createLinked()
    task.job_type=df.job_type.ConstructBed
    task.flags.suspend=true
    dfhack.job.assignToWorkshop(task,holder)
    temporary=task.id
    assert(dfhack.job.getHolder(task).id==349)
    later(55,function()
        for _,j in require('utils').listpairs(df.global.world.jobs.list) do
            if j.id==temporary then
                assert(j.flags.suspend and j.job_type==df.job_type.ConstructBed)
                assert(not dfhack.job.getWorker(j) and dfhack.job.getHolder(j).id==349)
                assert(dfhack.job.removeJob(j))
                return
            end
        end
        error('Missing QA task')
    end)
    later(1400,function() df.global.pause_state=true;hit('done') end)
    aw.profile('start')
    df.global.pause_state=false
elseif phase=='resume' then
    assert(not watches().done and df.global.world.frame_counter<1400 and a:isListening('job.created','test'))
    df.global.pause_state=false
elseif phase=='check' then
    local seen=watches()
    assert(seen.done,'If DF paused the game, use resume before check')
    local _,profile=aw.profile('stop')
    local s=aw.jobStatus()
    print(('Samples %d  recent %d  issues %d'):format(s.scans,#s.recent,#s.issues))
    for k,v in pairs(seen) do print(k,v) end
    local sampled=false
    for _,r in ipairs(profile) do
        if r.label=='jobs.sample' then
            print(('Calls %d  max %.2f ms  slow %d  errors %d'):format(r.calls,r.self_max_ms,r.slow,r.errors))
            assert(r.errors==0 and r.calls==s.scans)
            sampled=true
        end
    end
    assert(sampled and s.scans==140 and #s.recent==32 and seen.removed==1)
    assert(seen['job.created'] and seen['job.assigned'] and seen['job.started'] and seen['job.stalled'])
    assert(seen['haul.started'] and seen['haul.delivered'] and seen.independent==seen['haul.delivered'])
    assert(seen.completed==seen['job.finished'] and seen.cancelled==seen['job.cancelled'])
    assert(seen['job.ended']==seen.completed+seen.cancelled+(seen.unknown or 0))
    assert(#b:jobHistory{outcome='completed',limit=2}==2)
    run('anvilweave ui jobs')
    inspect()
    run('anvilweave-demo jobs stop')
    assert(not demo:isListening('haul.delivered','delivery') and aw.jobStatus().observing)
    a:clear()
    assert(aw.jobStatus().observing)
    b:clear()
    assert(not aw.jobStatus().observing and #aw.jobStatus().recent==32)
    print('PASS jobs, deliveries, history, cancellation, UI and cleanup on QA copy')
else
    error('Use start, resume or check')
end
