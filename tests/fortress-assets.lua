-- Portable paused QA only. Let at least two UI frames elapse between phases.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
assert(aw.ASSET_API==1)
local demo='anvilweave_demo'
local a=aw.mod('aw_asset_qa')
local render=reqscript('internal/anvilweave/render')
local t=render.qa_assets
local function cache() return aw.assetStatus().cache end
local function read(x,y)
    local v=assert(a:viewport())
    return assert(dfhack.screen.readTile(v.left+x,v.top+y))
end
local function status(id) return assert(aw.assetStatus(id).entries[1]) end
local function stop()
    dfhack.run_command('anvilweave-demo image off')
    a:clear()
end
if phase=='start' or phase=='soak' then
    assert(not t and cache().sheets==0)
    t={initial=cache(),hits=0}
    render.qa_assets=t
    dfhack.run_command('anvilweave-demo image')
    assert(status(demo).state=='ready',status(demo).reason)
    -- A second client resolves the very same file through the demo's script
    -- directory. No absolute path or handles are passed through the AW API.
    local fn=assert(load([[
        return function(m)
            assert(m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17}))
            local ok,why=m:registerImage('lost','art/missing.png',{fallback='03'})
            assert(not ok and why=='missing')
        end]],'@'..assert(dfhack.findScript('anvilweave-demo'))))()
    fn(a)
    a:onRender('copy',function(f)
        f:image(37,14,'logo')
        f:image(40,14,'logo',3)
        f:imageButton('missing',42,14,'lost',function(e)
            if e.kind=='activate' then t.hits=t.hits+1 end
        end)
    end)
    local c=cache()
    local fresh=c.uploads-t.initial.uploads
    assert((fresh==1 or (c.lifetime=='process' and fresh==0)) and c.reuses-t.initial.reuses==2-fresh)
    t.fresh=fresh
    t.tiles=status(demo).fade_ready and 32 or 4
    assert(c.tiles==t.tiles and status(demo).refs==2)
elseif phase=='check' then
    t.cells={}
    for i=0,3 do
        local cell=read(32+i%2,14+i//2).tile
        assert(cell and cell>0 and cell==read(37+i%2,14+i//2).tile)
        for _,old in pairs(t.cells) do assert(old~=cell) end
        t.cells[i+1]=cell
    end
    assert(read(40,14).tile==t.cells[3])
    assert(read(42,14).ch==48 and read(43,14).ch==51)
    local r=aw.inputStatus(demo)[1]
    assert(r.width==2 and r.height==2 and r.key=='about')
    local fallback=aw.inputStatus(a.id)[1]
    assert(fallback.width==2 and fallback.height==1)
    assert(a:activateInput('copy','missing') and t.hits==1)
    assert(status(demo).draws>0 and status(demo).fallbacks==0)
    dfhack.run_command('anvilweave-demo image off')
elseif phase=='survive' then
    assert(#aw.assetStatus(demo).entries==0 and #aw.inputStatus(demo)==0)
    assert(cache().sheets==1 and cache().retiring==0 and status(a.id).refs==1)
    for i=0,3 do assert(read(37+i%2,14+i//2).tile==t.cells[i+1]) end
    a:clear()
    assert(cache().retiring==1 and #aw.inputStatus(a.id)==0)
elseif phase=='reload' then
    assert(cache().tiles==0 and cache().retired==t.initial.retired+1)
    dfhack.run_command('anvilweave-demo image')
    local m=aw.mod(demo)
    assert(m:registerImage('single','art/03.png'))
    m:onRender('single',function(f) f:image(40,14,'single') end)
    assert(cache().sheets==2 and cache().tiles==t.tiles+1)
elseif phase=='reloaded' then
    local set={}
    for i=0,3 do
        local pos=assert(read(32+i%2,14+i//2).tile)
        assert(pos>0 and not set[pos])
        set[pos]=true
    end
    assert(not set[assert(read(40,14).tile)])
    local both=aw.assetStatus(demo).entries
    assert(both[1].columns==2 and both[2].columns==1)
    for _,r in ipairs(both) do assert(r.draws>0 and r.fallbacks==0) end
    aw.mod(demo):offRender('single')
    assert(aw.mod(demo):removeImage('single'))
    dfhack.run_command('anvilweave-demo image off')
    assert(cache().retiring==2)
    t.reloaded=true
    print('PASS assets reload: same path after deletion, two simultaneous grids and five distinct cells')
elseif phase=='soakend' then
    local r=status(demo)
    assert(r.draws>0 and r.fallbacks==0 and r.refs==2)
    assert(cache().tiles==t.tiles and cache().uploads==t.initial.uploads+t.fresh)
    assert(cache().reuses==t.initial.reuses+2-t.fresh and cache().release_errors==0)
    local copy=aw.assetStatus(a.id).entries
    assert(copy[1].draws>0 and copy[1].fallbacks==0)
    assert(copy[2].draws>0 and copy[2].fallbacks==copy[2].draws)
    print(('PASS assets soak: demo draws=%d shared draws=%d missing=%d tiles=%d uploads=%d')
        :format(r.draws,copy[1].draws,copy[2].fallbacks,t.tiles,t.fresh))
    stop()
elseif phase=='finish' then
    local c=cache()
    local count=t.reloaded and 3 or 1
    assert(c.retired==t.initial.retired+count and c.release_errors==0)
    if c.lifetime=='dynamic' then
        assert(c.released==t.initial.released+count and c.retained_tiles==0)
    else
        assert(c.released==0 and c.retained_tiles>0)
    end
    assert(c.sheets==0 and c.tiles==0 and c.pixels==0 and #aw.assetStatus().entries==0)
    if t.cells then
        assert(t.reloaded)
        print('PASS assets: four native cells, sharing, tile 3, ASCII button, surviving owner and deferred retirement')
    else print('PASS assets after soak: zero bindings and zero tiles') end
    render.qa_assets=nil
elseif phase=='cycles' then
    assert(not t and cache().sheets==0)
    local m=aw.mod(demo)
    t={initial=cache(),cycles=0}
    render.qa_assets=t
    local function cycle()
        local c=cache()
        assert(c.sheets==0 and c.tiles==0 and c.release_errors==0)
        assert(c.retired==t.initial.retired+t.cycles)
        if t.cycles==20 then t.done=true return end
        assert(m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17}))
        local ok,why=m:registerImage('logo','art/not-present.png')
        assert(not ok and why=='missing' and status(demo).reload_error=='missing')
        m:onRender('image',function(f) f:image(32,14,'logo') end)
        -- A display timeout can run before the overlay is drawn. Only retry
        -- a missing first draw, never a bad tile, fallback or failed render.
        local waited=3
        local function check_draw()
            local r=status(demo)
            if r.draws==0 and waited<30 then
                waited=waited+1
                dfhack.timeout(1,'frames',check_draw)
                return
            end
            assert(r.draws>0 and r.fallbacks==0 and r.state=='ready')
            assert(read(32,14).tile>0 and read(32,14).tile~=read(33,15).tile)
            assert(m:offRender('image') and m:removeImage('logo'))
            t.cycles=t.cycles+1
            dfhack.timeout(4,'frames',cycle)
        end
        dfhack.timeout(3,'frames',check_draw)
    end
    cycle()
elseif phase=='about' then
    local c=cache()
    assert(t.done)
    local n=c.uploads-t.initial.uploads
    if c.lifetime=='dynamic' then assert(n==20)
    else assert(n<=1 and c.released==0 and c.reuses-t.initial.reuses==20-n) end
    dfhack.run_command('anvilweave-demo image')
elseif phase=='activate' then
    assert(aw.mod(demo):activateInput('image','about'))
elseif phase=='close' then
    assert(a:closeWindows()==0 and aw.mod(demo):closeWindows()==1)
    stop()
elseif phase=='cyclesend' then
    assert(cache().retired==t.initial.retired+21 and cache().release_errors==0)
    assert(cache().sheets==0 and cache().tiles==0 and #aw.assetStatus().entries==0)
    assert(#aw.windowStatus()==0 and #aw.hudStatus()==0 and #aw.inputStatus()==0 and #aw.renderStatus()==0)
    local c=cache()
    print(('PASS assets cycles: repeated starts, failed replacements retained, demo dialog activated, all layers cleared, lifetime=%s uploads=%d retained_tiles=%d')
        :format(c.lifetime,c.uploads-t.initial.uploads,c.retained_tiles))
    render.qa_assets=nil
elseif phase=='abort' then
    stop()
    render.qa_assets=nil
else error('unknown assets test phase') end
