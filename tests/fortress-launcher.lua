-- Run on a fresh, paused QA copy. No desktop clicks or changes to overlay.json.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local lib='internal/anvilweave/'
local host=reqscript(lib..'host-ui')
local menu=reqscript(lib..'launcher-menu')
local manager=reqscript(lib..'manager')
local launcher=reqscript(lib..'launcher')
local state=host.overlay().get_state()
local key='anvilweave-render.launcher'
local w=assert(state.db[key]).widget
local x,y=w.frame_body.x1,w.frame_body.y1
local path='anvilweave.ui/launcher'
assert(host.input_allowed() and not manager.view and not menu.view)
assert(not dfhack.persistent.getSiteDataString(path),'Use a fresh test site')
assert(state.config[key].enabled and launcher.settings().shown)
local peers={}
local function same_slot(b)
    return b.x1<x+4 and b.x2>=x and b.y1<y+3 and b.y2>=y
end
for name,entry in pairs(state.db) do
    local p=entry.widget
    local cfg=state.config[name]
    if cfg.enabled and p~=w and p.frame.w==4 and p.frame.h==3 and
            cfg.pos.x==10 and cfg.pos.y==1 and p.frame_body and
            (p.viewscreens=='dwarfmode' or p.viewscreens=='dwarfmode/Default') then
        peers[#peers+1]={widget=p,cfg=cfg}
    end
end
local function check(shown)
    assert(w.frame_body.x1==x and w.frame_body.y1==y)
    assert(w.frame.l==9 and w.frame.t==0,'Use the default AW position')
    for _,e in ipairs(peers) do
        local b=e.widget.frame_body
        assert(same_slot(b)~=shown and e.cfg.pos.x==10 and e.cfg.pos.y==1)
        if e.widget.subviews.button then
            local c=e.widget.subviews.button.frame_body
            assert(c.x1==b.x1 and c.y1==b.y1,'Mouse target and icon differ')
        end
    end
end
local old=rawget(w,'getMousePos')
local function test()
    check(true)
    local atlas=reqscript(lib..'launcher-art').resolve()
    if atlas then
        for j=0,2 do for i=0,3 do
            local tex=dfhack.screen.readTile(x+i,y+j,false).tile
            local matched=false
            for _,variant in ipairs(atlas) do matched=matched or tex==variant[j+1][i+1] end
            assert(matched,'AW icon does not own its tile')
        end end
    end
    w.getMousePos=function() end
    assert(not w:onInput{_MOUSE_L=true})
    w.getMousePos=function() return 0,0 end
    if phase=='left' then
        -- A dismissed ZScreen retains focus until the next game frame.
        assert(w:onInput{_MOUSE_L=true})
        local center=assert(manager.view)
        local home=center.subviews.home
        assert(home:onInput{CUSTOM_CTRL_I=true})
        assert(menu.view.subviews.menu:onInput{LEAVESCREEN=true})
        assert(not menu.view)
        home:selectGroup(2)
        local row
        for _,item in ipairs(home.rows) do if item.page=='launcher' then row=item end end
        home:open(assert(row))
        assert(menu.view.subviews.menu:onInput{_MOUSE_R=true})
        center:dismiss()
        return
    end
    assert(not w:onInput{SELECT=true} and w:onInput{_MOUSE_R=true})
    local panel=menu.view.subviews.menu
    assert(panel.options.shown and panel.options.badge)
    for _,row in ipairs{4,4,3} do panel:activate(row);assert(not panel.failed) end
    check(false)
    assert(not w:onInput{_MOUSE_L=true} and not launcher.settings().shown)
    panel:activate(3)
    w:overlay_onupdate()
    check(true)
    panel:activate(2)
    local center=assert(manager.view)
    assert(center.subviews.home.state.status==3)
    center:dismiss()
    launcher.release()
    check(false)
    w:overlay_onupdate()
    check(true)
end
local ok,err=xpcall(test,debug.traceback)
w.getMousePos=old
if menu.view then menu.view:dismiss() end
if manager.view then manager.view:dismiss() end
assert(launcher.set('shown',true))
assert(launcher.set('badge',true))
reqscript(lib..'data').delete(path)
assert(ok,err)
print('PASS fixed AW anchor, real icon, input, quick menu, restore, displaced peers',phase,#peers)
