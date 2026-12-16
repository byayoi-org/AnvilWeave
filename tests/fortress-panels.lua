-- Run on a paused portable QA copy with AW and the demo. "seed" and
-- "reload" optionally bracket a save and restart. Wait one frame before "tiles".
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
local editor=reqscript('internal/anvilweave/editor')
local demo=reqscript('anvilweave-demo')
local m=aw.mod('anvilweave_demo')
local function open()
    assert(not mgr.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
    assert(dfhack.run_command('anvilweave-demo panel')==0)
    local w=assert(mgr.view).subviews.manager
    assert(w.scope==m.id and w.panel.page=='General' and w.item.kind=='slider')
    return mgr.view,w
end
if phase=='seed' then
    local v,w=open()
    v:onInput{SELECT=true}
    editor.active:setValue(57)
    editor.active:onInput{SELECT=true}
    w.subviews.list:setSelected(2)
    if not w.item.value then v:onInput{SELECT=true} end
    w.subviews.list:setSelected(3)
    v:onInput{SELECT=true}
    editor.active.subviews.list:setSelected(3)
    editor.active:onInput{SELECT=true}
    v:onInput{LEAVESCREEN=true}
    assert(m:controlValue('stock_target')==57 and m:controlValue('by_stack') and m:controlValue('supply')=='SEEDS')
    print('PASS staged panel settings. Save and restart the QA copy before reload.')
elseif phase=='reload' then
    local v,w=open()
    assert(w.item.value==57 and m:controlValue('by_stack') and m:controlValue('supply')=='SEEDS')
    for i,value in ipairs{60,false,'DRINK'} do
        w.subviews.list:setSelected(i)
        v:onInput{CUSTOM_CTRL_D=true}
        assert(w.item.value==value and m:controlValue(w.item.key)==value)
    end
    v:onInput{LEAVESCREEN=true}
    print('PASS fortress reload and reset of number, boolean and dropdown')
elseif phase=='open' then
    demo.panel_lang=aw.language()
    aw.setLanguage('zh-cn')
    local v,w=open()
    w.frame.w,w.frame.h=70,22
    w:updateLayout()
    assert(w.item.unicode=='库存目标')
    print('PASS opened localized demo panel at minimum size')
elseif phase=='tiles' then
    local v=assert(mgr.view)
    local w=v.subviews.manager
    local preview=w.subviews.control
    local r=preview.frame_body
    assert(r.width>20 and r.height>=8 and preview.visible)
    local x=r.x1
    for _,g in ipairs(assert(preview.heading)) do
        for i,h in ipairs(g.tiles) do
            local t=dfhack.screen.readTile(x+(i-1)%g.width,r.y1+(i-1)//g.width)
            assert(t.tile==dfhack.textures.getTexposByHandle(h),'panel glyph mismatch')
        end
        x=x+g.width
    end
    local other=aw.mod('aw_panel_test')
    other:toggle('by_stack','Other mod')
    local view,reason=other:showPanel()
    assert(not view and reason=='busy' and w.scope==m.id)
    v:onInput{SELECT=true}
    assert(editor.active:isActive() and not m:showPanel())
    editor.active:setValue(73)
    editor.active:onInput{SELECT=true}
    assert(m:controlValue('stock_target')==73)
    w.subviews.list:setSelected(2)
    local before=w.item.value
    v:onInput{SELECT=true}
    assert(w.item.value~=before and other:controlValue('by_stack')==false)
    w.subviews.list:setSelected(3)
    v:onInput{SELECT=true}
    editor.active.subviews.list:setSelected(2)
    editor.active:onInput{SELECT=true}
    assert(m:controlValue('supply')=='FOOD' and w.item.choice_utf=='成品餐')
    w.subviews.list:setSelected(4)
    assert(w.item.kind=='progress' and w.item.fraction>=0 and w.item.fraction<=1)
    w.subviews.list:setSelected(5)
    assert(w.item.kind=='status' and w.item.status_utf and w.item.detail:find('FOOD',1,true))
    w.subviews.list:setSelected(6)
    assert(w.item.unicode=='刷新快照')
    v:onInput{SELECT=true}
    v:onInput{CUSTOM_CTRL_N=true}
    assert(w.panel.page=='Residents' and w.item.kind=='list')
    v:onInput{SELECT=true}
    local total=#m:citizens()
    assert(w.panel.count==math.max(1,math.ceil(total/12)))
    if total>12 then
        v:onInput{CUSTOM_CTRL_N=true}
        assert(w.panel.number==2)
        v:onInput{CUSTOM_CTRL_P=true}
        assert(w.panel.number==1)
    end
    if total>0 then
        v:onInput{CUSTOM_CTRL_J=true}
        assert(w.panel.group and w.panel.group==w.item.sub)
        local id,group=w.item.row_id,w.panel.group
        local query='#'..id..' '
        v:onInput{CUSTOM_CTRL_F=true}
        editor.active.subviews.edit:setText(query)
        editor.active:onInput{SELECT=true}
        assert(w.item and w.item.row_id==id and w.panel.number==1 and w.query=='#'..id)
        other:tab('tools',{title='Tools'})
        v:onInput{CUSTOM_CTRL_R=true}
        w=v.subviews.manager
        assert(w.panel and w.panel.group==group and w.query=='#'..id and w.item.row_id==id)
        v:onInput{SELECT=true}
        assert(m:notifications().entries[1].text=='Citizen #'..id)
        m:clearNotifications()
    end
    v:onInput{CUSTOM_CTRL_G=true}
    assert(w.item.kind=='list' and not w.query)
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and not w.panel)
    v:onInput{LEAVESCREEN=true}
    assert(not mgr.view)
    other:clear()
    aw.setLanguage(demo.panel_lang)
    demo.panel_lang=nil
    assert(dfhack.run_command('anvilweave-demo panel off')==0)
    for _,row in ipairs(aw.panels()) do assert(row.owner~=m.id) end
    print('PASS panel glyphs, edits, isolation, refresh, navigation, search, action, cleanup and '..total..' citizens')
else error('Expected open, tiles, seed or reload') end
