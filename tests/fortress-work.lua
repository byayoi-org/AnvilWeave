-- Portable QA copy only. Run test-copy start, leave paused for a second,
-- then test-copy check. No world objects are held across callbacks.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(aw.WORK_API==1 and not manager.view)
local a,b=aw.mod('aw_work_first'),aw.mod('aw_work_second')
local filter={type='DRINK'}
local building={type='Workshop',complete=true}

local function median(fn)
    local samples={}
    for i=1,5 do
        aw.invalidateCache()
        local start=os.clock()
        for j=1,10 do fn(j%2==1 and a or b) end
        samples[i]=(os.clock()-start)*1000
    end
    table.sort(samples)
    return samples[3]
end

local function same_ids(list,ids)
    assert(#ids==#list)
    for i,obj in ipairs(list) do assert(ids[i]==obj.id) end
end

if phase=='start' then
    assert(aw.workload().pending==0 and not aw.profile(),'Start with idle QA work and timing')
    local units,stacks=a:countItems(filter)
    local count=#a:buildings(building)
    local direct=median(function(m)
        local n,k=m:countItems(filter)
        assert(n==units and k==stacks and #m:buildings(building)==count)
    end)
    local base=aw.workload().cache
    local shared=median(function(m)
        local n,k=m:cachedCountItems(filter)
        assert(n==units and k==stacks and #m:cachedBuildingIds(building)==count)
    end)
    local sampled=aw.workload().cache
    assert(sampled.hits-base.hits==90 and sampled.misses-base.misses==10)
    same_ids(a:buildings(building),b:cachedBuildingIds(building))
    local citizens=a:cachedCitizenIds()
    same_ids(a:citizens(),citizens)
    citizens[1]=-1
    same_ids(b:citizens(),b:cachedCitizenIds())
    print(('10 stock reports, median of 5 batches: direct %.3f ms, shared %.3f ms (cold first)'):format(
        direct,shared))
    print(('%d items, %d drinks, %d stacks, %d workshops, %d citizens'):format(
        #df.global.world.items.other.IN_PLAY,units,stacks,count,#a:citizens()))

    aw.invalidateCache()
    aw.profile('reset')
    aw.profile('start')
    local before=aw.workload()
    local results={calls=0,steps=0,scans=before.cache.scans,slices=before.cache.slices,
        joined=before.cache.joined,frame=before.frames,length=#df.global.world.items.other.IN_PLAY}
    local function complete(n,k,err,rolling)
        assert(not err and not rolling and n==units and k==stacks)
        results.calls=results.calls+1
    end
    a:provide('result',function() return results end)
    a:countItemsAsync('sample',filter,complete)
    b:countItemsAsync('sample',{type='drink'},complete)
    b:task('steps',function(i,frame)
        assert(i==results.steps+1 and frame>results.frame)
        results.frame,results.steps=frame,i
        return i<3
    end)
    a:task('cancel',function() error('cancelled task fired') end)
    assert(a:cancelTask('cancel') and not a:cancelTask('cancel'))
    local v=aw.show('work',b.id)
    local w=v.subviews.manager
    assert(w.item.owner==b.id and w.item.id=='task/'..b.id..'/sample')
    assert(results.calls==0 and aw.workload().pending==3)
    v:onInput{LEAVESCREEN=true}
    print('PASS: queued two equivalent queries and a three-frame task. Remain paused.')
elseif phase=='check' then
    local out=aw.workload()
    assert(out.pending==0,'Wait until the frame queue drains')
    aw.profile('stop')
    local ok,r=b:call(a.id,'result')
    assert(ok and r.calls==2 and r.steps==3)
    local slices=out.cache.slices-r.slices
    assert(out.cache.scans-r.scans==1 and out.cache.joined-r.joined==1)
    assert(slices==math.max(1,math.ceil(r.length/out.cache.slice)))
    for _,m in ipairs({a,b}) do
        local report=aw.performance(m.id)
        assert(report.errors==0 and #report.failures==0)
        for _,row in ipairs(report.callbacks) do
            print(('%s/%s  steps %d  peak %.3f ms'):format(m.id,row.label,row.calls,row.self_max_ms))
        end
    end
    local before=aw.workload().cache.hits
    local n,k=b:cachedCountItems(filter)
    local live,objects=a:countItems(filter)
    assert(n==live and k==objects and aw.workload().cache.hits==before+1)
    a:clear()
    b:clear()
    aw.profile('reset')
    print(('PASS: 1 scan, %d slices, 2 matching replies, safe IDs and queue cleanup'):format(slices))
else
    error('Expected start or check')
end
