-- Only on the paused portable QA_panels fixture. Designates one visible
-- wall for mining and advances the simulation. Never save the test copy.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
local save=dfhack.getSavePath():gsub('\\','/')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(save==root..'/save/QA_panels','Use the portable QA_panels fixture')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_map_alpha'),aw.mod('qa_map_beta'),aw.mod('anvilweave_demo')
local wall,water={x=182,y=56,z=67},{x=104,y=47,z=69}
local function run(cmd) assert(dfhack.run_command(cmd)==0,cmd) end
local function inspect()
    local v=assert(manager.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='terrain' and w.item.id=='summary')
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
    assert(aw.TERRAIN_API==1 and df.global.world.frame_counter==0)
    local s=aw.terrainStatus(water)
    assert(s.areas==0 and s.size.x==192 and s.size.y==192 and s.size.z==86)
    assert(s.tile.liquid=='water' and s.tile.depth==2 and s.tile.light and s.tile.outside)
    local t=a:tile(wall)
    assert(t.material=='STONE' and t.shape=='WALL' and t.subterranean and t.dig=='No')
    assert(a:tile{x=181,y=56,z=67}.shape=='FLOOR')
    local fog=b:tile{x=23,y=49,z=67}
    assert(not fog.visible and not fog.material and not fog.temperature)
    local box=a:areaAround(water,4)
    assert(#b:tiles(box,{liquid='water'})==20)
    run('anvilweave-demo terrain start 104 47 69')
    inspect()
    assert(demo:isListening('tile.change','land'))
    local counts={}
    local function hit(key) counts[key]=(counts[key] or 0)+1 end
    a:watchArea('pool',box,function(e)
        assert(e.event=='tile.change' and e.changes.liquid)
        if e.crossings.flood then hit(e.crossings.flood) end
        e.current.depth=-1
        e.changes.liquid=false
        hit('liquid')
    end,{changes={'liquid'},water_at=2})
    b:watchArea('pool',box,function(e)
        assert(e.changes.liquid and e.current.depth>=0)
        hit('independent')
    end,{changes={'liquid'}})
    a:watchArea('mine',wall,function(e)
        if e.changes.dig and e.current.dig=='Default' then hit('designated') end
        if e.changes.terrain then hit('terrain') end
        if e.changes.excavated then
            assert(e.previous.shape=='WALL' and e.current.shape~='WALL')
            hit('excavated')
        end
    end)
    a:watchArea('large',a:areaAround(water,15,1),function() hit('visibility') end,
        {changes={'visibility'}})
    assert(aw.terrainStatus().areas==3 and #aw.terrainStatus().watches==5)
    later(12,function()
        assert(a:areaStatus('mine').ready and a:tile(wall).dig=='No')
        local d=dfhack.maps.getTileFlags(wall)
        assert(not d.hidden and d.dig==df.tile_dig_designation.No)
        d.dig=df.tile_dig_designation.Default
    end)
    -- Hold the designation for a sample before requesting job creation.
    later(30,function()
        dfhack.maps.getTileBlock(wall).flags.designated=true
    end)
    -- Snapshot counters one tick after the last five-tick sampling boundary.
    later(2001,function()
        df.global.pause_state=true
        for k,v in pairs(counts) do a:watch(k,v) end
        a:watch('done',1)
    end)
    aw.profile('start')
    df.global.pause_state=false
elseif phase=='resume' then
    assert(not watches().done and df.global.world.frame_counter<2001 and a:areaStatus('mine'))
    df.global.pause_state=false
elseif phase=='check' then
    local seen=watches()
    assert(seen.done,'If DF paused the game, use resume before check')
    local _,profile=aw.profile('stop')
    local s=aw.terrainStatus(wall)
    for k,v in pairs(seen) do print(k,v) end
    print('Mining tile',s.tile.tiletype,s.tile.dig)
    local sampled=false
    for _,r in ipairs(profile) do
        if r.label=='terrain.sample' then
            print(('Calls %d  max %.2f ms  slow %d  errors %d'):format(r.calls,r.self_max_ms,r.slow,r.errors))
            assert(r.errors==0 and r.calls==s.slices)
            sampled=true
        end
    end
    for _,w in ipairs(s.watches) do print(w.id,w.total,w.passes,w.events) end
    assert(sampled and s.slices==400)
    local wide=a:areaStatus('large')
    assert(wide.ready and wide.total==2883 and wide.passes>0)
    local c=wide.counts
    assert(c.hidden+c.visible+c.unavailable==wide.total)
    assert(seen.designated==1 and seen.excavated==1 and s.tile.shape=='FLOOR')
    assert(seen.rise and seen.fall)
    assert(seen.liquid and seen.liquid==seen.independent and seen.liquid==a:areaStatus('pool').events)
    assert(a:areaStatus('pool').passes==b:areaStatus('pool').passes)
    run('anvilweave ui terrain')
    inspect()
    run('anvilweave-demo terrain stop')
    assert(not demo:areaStatus('land') and aw.terrainStatus().areas==3)
    a:clear()
    assert(aw.terrainStatus().areas==1)
    b:clear()
    assert(aw.terrainStatus().areas==0 and #aw.terrainStatus().watches==0)
    print('PASS terrain, liquid observations, designation, sliced sampling, UI and cleanup on QA copy')
else
    error('Use start, resume or check')
end
