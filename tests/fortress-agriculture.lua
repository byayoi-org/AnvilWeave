-- Only on the paused portable QA_panels fixture. Designates one tree
-- for felling, then advances 3201 ticks. Never save the disposable copy.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
local save=dfhack.getSavePath():gsub('\\','/')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(save==root..'/save/QA_panels','Use the portable QA_panels fixture')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_crop_alpha'),aw.mod('qa_crop_beta'),aw.mod('anvilweave_demo')
local tree={x=88,y=75,z=70}
local raw='MUSHROOM_HELMET_PLUMP'
local function run(cmd) assert(dfhack.run_command(cmd)==0,cmd) end
local function inspect()
    local v=assert(manager.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='farms' and w.item.id=='summary')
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
    assert(aw.AGRICULTURE_API==1 and df.global.world.frame_counter==0)
    local s=aw.agriculture()
    assert(#s.farms==4 and s.total==41 and s.mature==0 and s.season=='autumn' and not s.observing)
    local plot=assert(a:farm(8))
    assert(#plot.crops==20 and plot.selected==raw and plot.plan.winter==raw)
    assert(#a:crops{id=25448}==0 and #a:crops{species=raw}==41)
    local crop=a:crops{id=30956}[1]
    assert(crop.counter==284 and crop.duration==300 and crop.stage=='growing')
    local site=a:plantingInfo(crop.pos,raw)
    assert(site.candidate and site.soil and site.plant.window_ok)
    assert(not a:plantingInfo({x=84,y=97,z=70},raw).depth_ok)
    assert(not a:plantingInfo({x=23,y=49,z=67},raw))
    assert(a:plantAt(tree).species=='MACADAMIA' and a:plantAt(tree).height==10)
    assert(a:plantAt{x=0,y=16,z=56}.kind=='shrub')
    assert(a:plantAt{x=20,y=4,z=69}.stage=='sapling')
    local box=a:areaAround(tree,4)
    assert(#b:plants(box)==29 and #b:plants(box,{kind='tree'})==15)
    run('anvilweave-demo farms start')
    inspect()
    local counts={}
    local function hit(k) counts[k]=(counts[k] or 0)+1 end
    for _,name in ipairs{'crop.sown','crop.growth','crop.mature','crop.removed','crop.harvested'} do
        a:onFarm(name,'test',function(e)
            assert(e.event==name and e.id==(e.current or e.previous).id)
            if e.seed_id==30956 and name=='crop.mature' then
                assert(e.previous.id==30956 and e.previous.counter<300 and e.current.counter>=300)
                assert(e.current.form=='plant' and e.current.id~=30956)
                hit('ripe')
            elseif e.seed_id==30956 and name=='crop.harvested' then
                assert(e.previous.stage=='mature' and e.job_id and e.finished_tick<=e.tick)
                hit('harvest')
            end
            if e.current then e.current.counter=-10 end
            hit(name)
        end)
    end
    b:onFarm('crop.growth','other',{species=raw},function(e)
        assert(e.current.counter>e.previous.counter)
        hit('growth_copy')
    end)
    a:watchPlants('tree',tree,function(e)
        assert(e.previous.species=='MACADAMIA' and e.changes.removed)
        if e.changes.felled then assert(e.job_id);hit('felled') end
        e.previous.species='changed'
        hit('removed')
    end,{changes={'removed'}})
    b:watchPlants('tree',tree,function(e)
        assert(e.previous.species=='MACADAMIA' and e.job_id)
        hit('independent')
    end,{kind='tree',changes={'felled'}})
    a:watchPlants('grove',a:areaAround(tree,12,1),function() hit('wild') end)
    b:watchArea('terrain',tree,function() hit('terrain') end,{changes={'terrain'}})
    later(100,function()
        assert(a:plantStatus('tree').ready and a:plantAt(tree).stage=='tree')
        local d=dfhack.maps.getTileFlags(tree)
        assert(not d.hidden and d.dig==df.tile_dig_designation.No)
        d.dig=df.tile_dig_designation.Default
        dfhack.maps.getTileBlock(tree).flags.designated=true
    end)
    later(3201,function()
        df.global.pause_state=true
        for k,v in pairs(counts) do a:watch(k,v) end
        a:watch('done',1)
    end)
    aw.profile('start')
    df.global.pause_state=false
elseif phase=='resume' then
    assert(not watches().done and df.global.world.frame_counter<3201 and a:plantStatus('tree'))
    df.global.pause_state=false
elseif phase=='check' then
    local seen=watches()
    assert(seen.done,'If DF paused the game, use resume before check')
    local _,profile=aw.profile('stop')
    local s=aw.agriculture()
    for k,v in pairs(seen) do print(k,v) end
    print('Farm scans',s.scans,'remaining crops',s.total,'mature',s.mature)
    for _,w in ipairs(s.watches) do print(w.id,w.total,w.passes,w.events) end
    local sampled=0
    for _,r in ipairs(profile) do
        if r.label=='farms.sample' or r.label=='terrain.sample' then
            print(('%s  calls %d  max %.2f ms  slow %d  errors %d'):format(
                r.label,r.calls,r.self_max_ms,r.slow,r.errors))
            assert(r.errors==0 and r.calls==(r.label=='farms.sample' and 128 or 640))
            sampled=sampled+1
        end
    end
    assert(sampled==2 and s.scans==128 and #s.watches==4)
    assert(seen.ripe==1 and seen.harvest==1 and seen['crop.sown'] and seen['crop.removed'])
    assert(seen.growth_copy and seen.growth_copy==seen['crop.growth'])
    assert(seen.felled==1 and seen.independent==1 and seen.removed==1 and seen.terrain)
    assert(a:plantStatus('tree').passes==b:plantStatus('tree').passes)
    assert(a:plantStatus('grove').ready and a:plantStatus('grove').total==1875)
    assert(not a:plantAt(tree) and #b:crops{id=30956}==0)
    run('anvilweave ui farms')
    inspect()
    run('anvilweave-demo farms stop')
    assert(not demo:plantStatus('grove') and aw.agriculture().observing)
    a:clear()
    assert(aw.agriculture().observing and #aw.agriculture().watches==1)
    b:clear()
    assert(not aw.agriculture().observing and #aw.agriculture().watches==0)
    assert(aw.terrainStatus().areas==0)
    print('PASS agriculture, harvest and felling evidence, shared scans, UI and cleanup on QA copy')
else
    error('Use start, resume or check')
end
