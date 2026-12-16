-- Paused portable test fortress only. Run one phase per invocation, leaving
-- at least two display frames between phases.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local render=reqscript('internal/anvilweave/render')
local t=render.qa_animation
local demo='anvilweave_demo'
local m,a=aw.mod(demo),aw.mod('aw_timeline_qa')
local function cache() return aw.assetStatus().cache end
local function status(id,key)
    for _,r in ipairs(aw.animationStatus(id or demo)) do
        if r.key==(key or 'drift') then return r end
    end
    error('no animation for '..(id or demo))
end
local function command(arg)
    dfhack.run_command('anvilweave-demo animation'..(arg and ' '..arg or ''))
end
local function read(x,y)
    local view=assert(a:viewport())
    return assert(dfhack.screen.readTile(view.left+x,view.top+y))
end
local function shared()
    local load_copy=assert(load([[
        return function(a)
            assert(a:registerImage('logo','art/03.png',{tile_width=17,tile_height=17}))
            local ok,reason=a:registerImage('lost','art/no-such-image.png',{fallback='OK'})
            assert(not ok and reason=='missing')
        end]],'@'..assert(dfhack.findScript('anvilweave-demo'))))()
    load_copy(a)
    local function event(e)
        t.events=t.events+1
        t.loops=t.loops+e.loops
        t.last=e.kind
    end
    assert(a:playAnimation('drift',{image='logo',x=64,y=18,duration=480,frames={1,3,4,2},
        clock='ticks',loop=true,dy=4,on_event=event}))
    assert(a:playAnimation('text',{image='lost',x=70,y=18,clock='ticks',loop=true,duration=480}))
end
local function stop()
    command('off')
    a:clear()
end
if phase=='start' or phase=='soak' then
    assert(not t and #aw.animationStatus()==0 and cache().sheets==0)
    t={initial=cache(),tick=df.global.world.frame_counter,events=0,loops=0,levels={}}
    render.qa_animation=t
    command()
    shared()
    assert(cache().sheets==1 and cache().tiles==32 and cache().pixels==34*34*8)
    local c=cache()
    t.uploads,t.reuses=c.uploads,c.reuses
    if c.lifetime=='dynamic' then
        assert(c.uploads==t.initial.uploads+2 and c.reuses==t.initial.reuses+1)
    else
        assert(c.released==0 and c.reuses>t.initial.reuses)
        if t.initial.retained_tiles>=32 then assert(c.uploads==t.initial.uploads) end
    end
    assert(aw.assetStatus(demo).entries[1].refs==2)
    if phase=='start' then
        command('pause')
        command('seek 1200')
    end
elseif phase=='middle' then
    local r=status()
    assert(r.state=='paused' and r.elapsed==1200 and r.dx==6 and r.opacity==1 and r.fallbacks==0)
    assert(status(a.id).elapsed==0 and t.last=='start' and t.events==1)
    t.cells={}
    for i=0,3 do
        local cell=assert(read(48+i%2,18+i//2).tile)
        assert(cell>0 and not t.levels[cell])
        t.cells[i+1],t.levels[cell]=cell,true
    end
    assert(read(64,18).tile==t.cells[1])
    assert(read(70,18).ch==79 and read(71,18).ch==75)
    assert(a:seekAnimation('drift',120))
    command('seek 50')
elseif phase:match('^alpha%d$') then
    local level=tonumber(phase:sub(-1))
    local r=status()
    assert(r.opacity==level/8 and r.elapsed==level*50 and r.state=='paused')
    assert(read(64,19).tile==t.cells[3] and t.last=='seek' and t.events==2)
    for i=0,3 do
        local cell=assert(read(42+r.dx+i%2,18+i//2).tile)
        assert(cell>0 and not t.levels[cell],'incorrect texture band '..level)
        t.levels[cell]=true
    end
    if level<7 then command('seek '..(50*(level+1))) else command('seek 0') end
elseif phase=='hidden' then
    local n=0
    for _ in pairs(t.levels) do n=n+1 end
    assert(n==32 and status().opacity==0 and not t.levels[read(42,18).tile])
    command('resume')
elseif phase=='resume' then
    local r=status()
    assert(r.state=='playing' and (r.cycle>0 or r.elapsed>0) and r.fallbacks==0)
    assert(status(a.id).elapsed==120 and df.global.world.frame_counter==t.tick)
    assert(status(a.id,'text').fallbacks>0 and t.events==2)
    command('off')
    assert(a:playAnimation('chain',{image='logo',clock='ticks',duration=50,
        on_event=function(e)
            assert(e.kind=='finish')
            t.finished=(t.finished or 0)+1
            assert(a:playAnimation('chain',{image='logo',x=66,y=18,frames={4},clock='ticks',loop=true}))
        end}))
    assert(a:seekAnimation('chain',50))
elseif phase=='chain' then
    assert(t.finished==1 and status(a.id,'chain').tile==4 and read(66,18).tile==t.cells[4])
    assert(#aw.animationStatus(demo)==0 and aw.assetStatus(a.id).entries[1].refs==1)
    assert(read(64,19).tile==t.cells[3])
    print('PASS animation: two clocks, pause, seek, resume, clipping-free midpoint, 32 native tiles, hidden endpoint, fallback and same-key finish')
    a:clear()
elseif phase=='soakend' then
    local elapsed=df.global.world.frame_counter-t.tick
    local ui,sim,missing=status(),status(a.id),status(a.id,'text')
    assert(elapsed==12000 and t.loops==25 and sim.cycle==25 and sim.elapsed==0)
    assert(sim.frame==1 and sim.tile==1 and sim.fallbacks==0 and ui.fallbacks==0)
    assert(t.events>50 and t.events<=sim.draws and ui.cycle>0)
    assert(missing.draws>0 and missing.draws==missing.fallbacks)
    local c=cache()
    assert(c.tiles==32 and c.uploads==t.uploads and c.reuses==t.reuses)
    assert(c.release_errors==0 and c.retiring==0)
    print(('PASS animation soak: ticks=%d loops=%d events=%d tick_draws=%d ms_draws=%d ms_cycles=%d missing=%d uploads=%d')
        :format(elapsed,t.loops,t.events,sim.draws,ui.draws,ui.cycle,missing.fallbacks,c.uploads-t.initial.uploads))
    stop()
elseif phase=='finish' then
    local c=cache()
    assert(c.tiles==0 and c.pixels==0 and c.sheets==0 and c.retired==t.initial.retired+1)
    if c.lifetime=='dynamic' then
        assert(c.released==t.initial.released+2 and c.retained_tiles==0)
    else
        assert(c.retained_tiles>=32 and c.released==0)
    end
    assert(c.release_errors==0 and #aw.animationStatus()==0 and #aw.assetStatus().entries==0)
    print(('PASS animation cleanup: zero tracks, bindings, active tiles and release errors, lifetime=%s retained_tiles=%d released=%d')
        :format(c.lifetime,c.retained_tiles,c.released))
    render.qa_animation=nil
elseif phase=='cycles' then
    assert(not t and #aw.animationStatus()==0 and cache().sheets==0)
    t={initial=cache(),cycles=0}
    render.qa_animation=t
    local function run()
        local c=cache()
        assert(c.tiles==0 and c.release_errors==0 and c.retired==t.initial.retired+t.cycles)
        if t.cycles==20 then t.done=true return end
        assert(m:registerImage('moving_logo','art/03.png',{tile_width=17,tile_height=17}))
        assert(m:playAnimation('drift',{image='moving_logo',x=42,y=18,fade_in=100,clock='ticks'}))
        assert(m:seekAnimation('drift',50))
        -- A display timeout can run before the overlay is drawn. Only retry
        -- a missing first draw, never a bad tile, fallback or failed render.
        local waited=4
        local function check_draw()
            local r=status()
            if r.draws==0 and waited<30 then
                waited=waited+1
                dfhack.timeout(1,'frames',check_draw)
                return
            end
            assert(r.draws>0 and r.opacity==0.5 and r.fallbacks==0 and cache().tiles==32)
            local p,q=read(42,18).tile,read(43,19).tile
            assert(p and q and p~=q)
            assert(m:stopAnimation('drift') and m:removeImage('moving_logo'))
            t.cycles=t.cycles+1
            dfhack.timeout(4,'frames',run)
        end
        dfhack.timeout(4,'frames',check_draw)
    end
    run()
elseif phase=='cyclesend' then
    assert(t.done and t.cycles==20)
    local c=cache()
    local uploads,releases=c.uploads-t.initial.uploads,c.released-t.initial.released
    if c.lifetime=='dynamic' then
        assert(c.retained_tiles==0 and uploads==40 and releases==40)
    else
        assert(c.retained_tiles==t.initial.retained_tiles and uploads==0 and releases==0)
    end
    assert(c.tiles==0 and #aw.animationStatus()==0 and #aw.assetStatus().entries==0)
    assert(#aw.renderStatus()==0 and #aw.windowStatus()==0 and #aw.inputStatus()==0 and #aw.hudStatus()==0)
    print(('PASS animation cycles: 20 warm fade restarts, uploads=%d releases=%d retained=%d all layers cleared')
        :format(uploads,releases,c.retained_tiles))
    render.qa_animation=nil
elseif phase=='fault' then
    assert(a:playAnimation('bad',{image='absent',on_event=function() error('intentional animation fault') end}))
    assert(a:playAnimation('ok',{image='absent',loop=true}))
elseif phase=='recover' then
    assert(status(a.id,'bad').state=='failed' and status(a.id,'bad').last_error:find('intentional animation fault'))
    assert(status(a.id,'ok').draws>0 and status(a.id,'ok').state=='playing')
    assert(a:playAnimation('bad',{image='absent',loop=true}))
elseif phase=='recovered' then
    assert(status(a.id,'bad').state=='playing' and status(a.id,'bad').draws>0)
    a:clear()
    assert(#aw.animationStatus()==0)
    print('PASS animation fault: callback isolated, same key restarted, peer alive')
elseif phase=='abort' then
    stop()
    render.qa_animation=nil
else error('unknown animation phase') end
