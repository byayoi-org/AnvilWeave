-- ONLY in a paused disposable QA copy starting just after midnight in clear
-- weather. Changes local weather with DFHack's weather command for 60 ticks.
-- Run start, resume if DF itself pauses, then check at the automatic stop.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath():gsub('\\','/')
assert(save:find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
assert(not mgr.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local a,b,demo=aw.mod('qa_world_alpha'),aw.mod('qa_world_beta'),aw.mod('anvilweave_demo')
local s=aw.world()
local function run(cmd)
    assert(dfhack.run_command(cmd)==0,cmd)
end
local function inspect()
    local v=assert(mgr.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='world' and w.item.id=='calendar')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id=='calendar')
    v:onInput{LEAVESCREEN=true}
end
assert(s.clock.year_tick==dfhack.world.ReadCurrentTick())
assert(s.clock.month==dfhack.world.ReadCurrentMonth()+1 and s.clock.day==dfhack.world.ReadCurrentDay())
assert(s.region.name and s.region.biome and s.site_id==dfhack.world.getCurrentSite().id)
if phase=='start' then
    assert(s.clock.year_tick%1200==1 and s.weather.kind=='clear')
    run('anvilweave world')
    run('anvilweave ui world')
    inspect()
    run('anvilweave-demo world start')
    inspect()
    assert(demo:isListening('time.date','morning') and demo:isListening('weather.change','weather'))
    local counts={}
    local function hit(k)
        counts[k]=(counts[k] or 0)+1
        a:watch(k,counts[k])
    end
    local sequence=''
    a:on('weather.change','record',function(w)
        sequence=sequence..' '..w.kind
        a:watch('sequence','start'..sequence)
        w.clock.day=-1
    end)
    b:on('weather.change','verify',function(w)
        assert(w.clock.day==s.clock.day and w.kind==b:weather().kind)
        hit('independent')
    end)
    for _,name in ipairs{'time.hour','time.day','time.dawn','time.dusk',
            'weather.rain.start','weather.rain.stop','weather.snow.start','weather.snow.stop'} do
        a:on(name,'count',function(e)
            if name:match('^time') then assert(e.year_tick%50==0) end
            hit(name)
        end)
    end
    a:onDate('midnight',{},function(c) assert(c.hour==0);hit('midnight') end)
    b:onDate('daybreak',{hour=6},function(c) assert(c.phase=='day');hit('morning') end)
    local function later(ticks,fn)
        assert(dfhack.timeout(ticks,'ticks',function()
            if dfhack.getSavePath():gsub('\\','/')==save then fn() end
        end))
    end
    later(1205,function() df.global.pause_state=true;hit('done') end)
    later(35,function() run('weather snow') end)
    later(60,function() run('weather clear') end)
    run('weather rain')
    assert(a:weather().kind=='rain')
    print('Started world event QA at '..s.clock.year_tick)
    df.global.pause_state=false
elseif phase=='check' then
    local seen={}
    for _,row in ipairs(aw.debugSnapshot(a.id,{kind='watch'}).entries) do seen[row.key]=row.value end
    print(('Tick %d   hours %s   weather %s'):format(s.clock.year_tick,seen['time.hour'] or '-',seen.sequence or '-'))
    assert(seen.done and seen.sequence=='start rain snow clear' and seen.independent==3)
    assert(seen['time.hour']==24)
    for _,key in ipairs{'time.day','time.dawn','time.dusk','morning','midnight',
            'weather.rain.start','weather.rain.stop','weather.snow.start','weather.snow.stop'} do
        assert(seen[key]==1,key)
    end
    run('anvilweave-demo world stop')
    assert(not demo:isListening('time.date','morning') and not demo:isListening('weather.change','weather'))
    assert(a:isListening('time.hour','count'))
    a:clear()
    b:clear()
    assert(not a:isListening('time.hour','count') and not b:isListening('time.date','daybreak'))
    print('PASS calendar, weather, region, UI and demo lifecycle on QA copy')
else
    error('Use start or check')
end
