-- Run only on the paused disposable QA_panels fixture. Advances 1400 ticks
-- and temporarily designates one L-shaped activity zone. Never save the copy.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
local save=dfhack.getSavePath():gsub('\\','/')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(save==root..'/save/QA_panels','Use the portable QA_panels fixture')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_build_alpha'),aw.mod('qa_build_beta'),aw.mod('anvilweave_demo')
local function run(cmd) assert(dfhack.run_command(cmd)==0,cmd) end
local function inspect()
    local v=assert(manager.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='buildings' and w.item.id=='summary')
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
    assert(aw.BUILDING_API==1 and df.global.world.frame_counter==0)
    local s=aw.buildingStatus()
    assert(s.total==1234 and #s.workshops==27 and not s.scanning and not s.watching)
    local smelter=a:buildingState(462)
    assert(smelter.state=='working' and smelter.active_job_id==49004 and smelter.worker_id==13631)
    assert(#a:buildingTiles(462)==9 and #a:buildingItemIds(462)==6)
    assert(#a:buildingWorkerIds(348)==1 and a:buildingState(348).state=='queued')
    smelter.jobs[1].id=-1
    assert(b:buildingState(462).jobs[1].id==49004)
    local links=0
    for _,building in ipairs(df.global.world.buildings.all) do
        local state=a:buildingState(building.id)
        assert(state.id==building.id and #state.jobs==state.job_count)
        links=links+#a:buildingItemIds(building.id)
    end
    print(('Verified %d buildings, %d item links, %d workshops and furnaces'):format(s.total,links,#s.workshops))
    run('anvilweave-demo buildings start')
    inspect()
    assert(demo:isListening('building.completed','finished'))
    local counts={}
    local function hit(key)
        counts[key]=(counts[key] or 0)+1
        a:watch(key,counts[key])
    end
    local temporary
    for _,name in ipairs{'building.created','building.removed','building.completed','workshop.start',
            'workshop.stop','workshop.idle','workshop.queue','workshop.state'} do
        a:onBuilding(name,'test',function(e)
            assert(e.event==name and e.id==(e.building or e.previous).id)
            if e.event=='workshop.start' then
                assert(e.worker_id and e.job_id and e.building.state=='working')
                e.building.jobs[1].id=-1
            elseif e.event=='building.completed' then
                assert(not e.previous.complete and e.building.complete)
            end
            if e.id==temporary then
                if e.event=='building.created' then hit('zone_added') end
                if e.event=='building.removed' then hit('zone_removed') end
            end
            hit(name)
        end)
    end
    b:on('workshop.start','independent',function(e)
        assert(e.building.jobs[1].id>=0 and b:buildingState(e.id).active_job_id==e.job_id)
        hit('independent')
    end)
    local anchor=assert(df.building.find(82))
    assert(anchor:getType()==df.building_type.Civzone)
    local x,y,z=anchor.x1,anchor.y1,anchor.z
    -- Use the same abstract-zone API and extents helper as Quickfort.
    later(1210,function()
        local ext=reqscript('internal/quickfort/building').make_extents{
            width=2,height=2,extent_grid={{true,true},{true,false}}}
        local zone,err=dfhack.buildings.constructBuilding{
            type=df.building_type.Civzone,subtype=df.civzone_type.MeetingHall,
            abstract=true,pos={x=x,y=y,z=z},width=2,height=2,
            fields={assigned_unit_id=-1,room={x=x,y=y,width=2,height=2,extents=ext}}}
        assert(zone,err)
        temporary=zone.id
        assert(#a:buildingTiles(temporary)==3)
        assert(not a:buildingContains(temporary,{x=x+1,y=y+1,z=z}))
        local tiles,truncated=a:buildingTiles(temporary,2)
        assert(#tiles==2 and truncated)
        hit('footprint')
    end)
    later(1305,function()
        local zone=assert(df.building.find(assert(temporary)))
        assert(zone:getType()==df.building_type.Civzone and zone:getSubtype()==df.civzone_type.MeetingHall)
        assert(zone.x1==x and zone.y1==y and zone.x2==x+1 and zone.y2==y+1 and zone.z==z)
        dfhack.buildings.deconstruct(zone)
    end)
    later(1400,function() df.global.pause_state=true;hit('done') end)
    aw.profile('start')
    df.global.pause_state=false
elseif phase=='resume' then
    assert(not watches().done and df.global.world.frame_counter<1400 and a:isListening('building.created','test'))
    df.global.pause_state=false
elseif phase=='check' then
    local seen=watches()
    assert(seen.done,'If DF paused the game, use resume before check')
    local _,profile=aw.profile('stop')
    for _,r in ipairs(profile) do
        if r.label=='buildings.sample' then
            print(('Calls %d  max %.2f ms  slow %d  errors %d'):format(r.calls,r.self_max_ms,r.slow,r.errors))
            assert(r.errors==0)
        end
    end
    local s=aw.buildingStatus()
    print(('Passes %d  slices %d  workshop samples %d'):format(s.passes,s.slices,s.samples))
    for k,v in pairs(seen) do print(k,v) end
    assert(seen.zone_added==1 and seen.zone_removed==1 and seen.footprint==1)
    assert(seen['building.completed'] and seen['workshop.stop'] and seen['workshop.queue'])
    assert(seen['workshop.state'] and seen['workshop.start'] and seen['workshop.idle'])
    assert(seen.independent==seen['workshop.start'])
    run('anvilweave ui buildings')
    inspect()
    run('anvilweave-demo buildings stop')
    assert(not demo:isListening('building.completed','finished') and aw.buildingStatus().scanning)
    a:clear()
    assert(not aw.buildingStatus().scanning and aw.buildingStatus().watching)
    b:clear()
    assert(not aw.buildingStatus().watching)
    print('PASS building lifecycle, workshop state, queue, UI and cleanup on QA copy')
else
    error('Use start, resume or check')
end
