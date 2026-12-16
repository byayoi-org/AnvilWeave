-- Paused disposable portable QA copy. Leave at least one graphics frame
-- between start, check, window, close and finish (and between soak phases).
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local a,b=aw.mod('aw_render_a'),aw.mod('aw_render_b')
assert(aw.RENDER_API==1)
local function center(v)
    local m=assert(v.map)
    return {x=(m.x1+m.x2)//2,y=(m.y1+m.y2)//2,z=m.z}
end
local function register()
    local v=assert(a:viewport())
    local p=center(v)
    local tile=assert(a:mapToScreen(p))
    local back=assert(a:screenToMap(tile.x,tile.y))
    assert(back.x==p.x and back.y==p.y and back.z==p.z)
    assert(a:claim('aw_render_qa',1))
    a:onRender('base',function(f)
        f:text(16,10,'OLD')
    end,{layer=-10,resource='aw_render_qa'})
    b:onRender('label',function(f)
        f:text(16,10,'AW',14)
        f:text(19,10,'月',15,'MOON')
        f:icon(23,10,'star',10)
        f:mark(p,'X',10)
    end,{layer=10})
end
local function verify()
    local v=assert(a:viewport())
    local r1,r2=aw.renderStatus(a.id)[1],aw.renderStatus(b.id)[1]
    assert(r1 and r1.frames>0 and r1.state=='active',r1 and r1.last_error or 'no base frames')
    assert(r2 and r2.frames>0 and r2.state=='active',r2 and r2.last_error or 'no label frames')
    local function read(x,y) return assert(dfhack.screen.readTile(x+v.left,y+v.top)) end
    assert(read(16,10).ch==65 and read(17,10).ch==87,'UI draw order')
    if v.graphics then
        local g=assert(reqscript('internal/anvilweave/glyphs').prepare('月'))[1]
        for i,handle in ipairs(g.tiles) do
            local t=read(19+(i-1)%2,10+(i-1)//2)
            assert(t.tile==dfhack.textures.getTexposByHandle(handle),'glyph tile '..i)
        end
    end
    local tile=assert(a:mapToScreen(center(v)))
    local marker=assert(dfhack.screen.readTile(tile.x,tile.y,true))
    assert(marker.ch==88 or (v.graphics and marker.tile==dfhack.screen.findGraphicsTile('CURSORS',4,3)),
        'map marker')
    print(('PASS render %s ui=%dx%d map=%dx%d graphics=%s frames=%d/%d fallbacks=%d'):format(
        phase,v.width,v.height,v.map.width,v.map.height,tostring(v.graphics),r1.frames,r2.frames,r2.fallbacks))
end
if phase=='start' then
    register()
elseif phase=='check' or phase=='after' then
    verify()
    a:clear()
    b:clear()
    assert(#aw.renderStatus(a.id)==0 and #aw.renderStatus(b.id)==0)
elseif phase=='conflict' then
    register()
    assert(b:claim('aw_render_qa',20))
    a:onRender('invalid',function(f)
        f:text(16,10,'BAD')
        error('QA render failure')
    end,{layer=30})
elseif phase=='recover' then
    local rows=aw.renderStatus(a.id)
    assert(#rows==2 and rows[1].state=='waiting' and rows[1].frames==0)
    assert(rows[2].state=='failed' and rows[2].last_error:find('QA render failure',1,true))
    local v=assert(a:viewport())
    assert(dfhack.screen.readTile(v.left+16,v.top+10).ch==65,'faulty layer painted')
    assert(aw.renderStatus(b.id)[1].frames>0)
    assert(b:release('aw_render_qa'))
    a:onRender('invalid',function(f) f:text(16,10,'OK') end,{layer=30})
elseif phase=='restored' then
    local rows=aw.renderStatus(a.id)
    assert(rows[1].frames>0 and rows[2].frames>0 and not rows[2].last_error)
    local v=assert(a:viewport())
    assert(dfhack.screen.readTile(v.left+16,v.top+10).ch==79,'new layer not visible')
    a:clear()
    b:clear()
    print('PASS render claim handoff, intentional failure isolated and same-key recovery')
elseif phase=='window' then
    assert(a:window('AW QA','Window ownership'))
elseif phase=='close' then
    assert(b:closeWindows()==0 and a:closeWindows()==1 and a:closeWindows()==0)
elseif phase=='manager' then
    assert(reqscript('internal/anvilweave/manager').show('mods'))
elseif phase=='finish' then
    local manager=reqscript('internal/anvilweave/manager')
    assert(manager.view and manager.view:isActive())
    manager.view:dismiss()
    print('PASS render window ownership and manager')
else
    error('unknown render phase')
end
