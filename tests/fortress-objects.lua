-- Paused QA copy only. Start before fortress-soak and check after it pauses.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.OBJECT_API==1)
local id='aw_ref_probe'
local m=aw.mod(id)
if phase=='compare' then
    -- Independent native reads on the same paused tick, with no changes to the save.
    local units,stacks=0,0
    for _,obj in ipairs(df.global.world.items.other.IN_PLAY) do
        if not obj.flags.removed and not obj.flags.garbage_collect then
            units=units+obj:getStackSize()
            stacks=stacks+1
        end
    end
    local n,k=m:countItems()
    assert(n==units and k==stacks)
    local buildings=m:cachedBuildingIds()
    local index=0
    for _,b in ipairs(df.global.world.buildings.all) do
        index=index+1
        assert(buildings[index]==b.id)
        local info=assert(m:buildingInfo(b.id))
        assert(info.type_id==b:getType() and info.complete==(b:getBuildStage()==b:getMaxBuildStage()))
    end
    assert(index==#buildings and index>0)
    local jobs={}
    for _,s in ipairs(m:jobs()) do
        assert(not jobs[s.id])
        jobs[s.id]=s
    end
    local count,link=0,df.global.world.jobs.list.next
    while link do
        local j=link.item
        if j then
            local s=assert(jobs[j.id])
            local u,b=dfhack.job.getWorker(j),dfhack.job.getHolder(j)
            assert(s.job==df.job_type[j.job_type] and s.timer==j.completion_timer)
            assert(s.worker_id==(u and u.id) and s.building_id==(b and b.id))
            count=count+1
            jobs[j.id]=nil
        end
        link=link.next
    end
    assert(count>0 and not next(jobs))
    m:clear()
    print(('PASS native comparison, units=%d stacks=%d buildings=%d jobs=%d'):format(n,k,index,count))
    return
end
if phase=='check' then
    local ok,report=m:call(id,'check')
    assert(ok,report)
    local token=assert(m:objectRef('unit',m:citizens()[1].id))
    m:clear()
    local value,why=m:resolveRef(token)
    assert(not value and why=='invalid_ref')
    print('PASS object references, timer and cleanup '..report)
    return
end
assert(phase=='start')
local peer=aw.mod('aw_ref_peer')
local kinds={'unit','item','building','job'}
local pending={}
local function capture(kind,list)
    local count=math.min(#list,32)
    assert(count>0,kind)
    for n=1,count do
        local object_id=list[n].id
        local ref=assert(m:objectRef(kind,object_id))
        local info=assert(m:resolveRef(ref))
        assert(info.id==object_id and not next(ref))
        local value,reason=peer:resolveRef(ref)
        assert(not value and reason=='invalid_ref')
        info.id=-1
        if info.pos then info.pos.x=-10 end
        local fresh=assert(m:resolveRef(ref))
        assert(fresh.id==object_id and (not fresh.pos or fresh.pos.x~=-10))
        if kind=='unit' then assert(fresh.histfig_id==list[n].hist_figure_id)
        elseif kind=='item' then assert(fresh.stack==list[n]:getStackSize())
        elseif kind=='building' then assert(fresh.type_id==list[n]:getType())
        else assert(fresh.job==list[n].job) end
        pending[#pending+1]={kind=kind,id=object_id,ref=ref}
    end
end
capture('unit',m:citizens())
capture('item',m:items({limit=32}))
capture('building',m:buildings({limit=32}))
capture('job',m:jobs({limit=32}))
peer:clear()
local function sample()
    local counts={missing=0,replaced=0}
    for _,kind in ipairs(kinds) do counts[kind]=0 end
    for _,entry in ipairs(pending) do
        local value,why=m:resolveRef(entry.ref)
        if entry.lost then
            assert(not value and why=='invalid_ref')
        elseif value then
            assert(value.id==entry.id)
        else
            assert(why=='missing' or why=='replaced',tostring(why))
            entry.lost=why
        end
        local key=entry.lost or entry.kind
        counts[key]=counts[key]+1
    end
    return ('units=%d items=%d buildings=%d jobs=%d missing=%d replaced=%d'):format(
        counts.unit,counts.item,counts.building,counts.job,counts.missing,counts.replaced)
end
local early
m:after('early',60,'ticks',function() early=sample() end)
m:provide('check',function() return 'early '..assert(early)..' final '..sample() end)
print(('Ready %d references across four object kinds'):format(#pending))
