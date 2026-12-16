-- Run on a paused, portable QA copy with the demo and its French pack.
-- Phases: send, banner (within six seconds of unpausing), history, window.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
local glyphs=reqscript('internal/anvilweave/glyphs')
local demo=reqscript('anvilweave-demo')
local m=aw.mod('anvilweave_demo')
local sample='食物库存不足，仅剩 12 份。'
local function check_tiles(line,x,y)
    local count=0
    for _,g in ipairs(line) do
        for i,h in ipairs(g.tiles) do
            local p=dfhack.screen.readTile(x+(i-1)%g.width,y+(i-1)//g.width)
            assert(p and p.tile==dfhack.textures.getTexposByHandle(h),'glyph tile mismatch')
            count=count+1
        end
        x=x+g.width
    end
    assert(count==52)
end
if phase=='send' then
    assert(not manager.view and not demo.qa_locale and #aw.notifications().entries==0)
    local fr_report=aw.languages(m.id,'fr')
    assert(aw.check('anvilweave_demo_fr') and fr_report.total>=2 and fr_report.translated==fr_report.total)
    demo.qa_locale=aw.language()
    aw.setLanguage('en')
    local v=aw.show('languages')
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='languages' and w.item.language=='en')
    w.query='French'
    w:selectPage(w.page)
    assert(w.item.language=='fr')
    v:onInput{SELECT=true}
    assert(aw.language()=='fr')
    v:onInput{LEAVESCREEN=true}
    local fr=m:t('food_low',{count=12})
    assert(fr:find('réserves',1,true))
    m:notify(fr,{silent=true})
    local item=m:notifications().entries[1]
    assert(not item.bitmap and dfhack.df2utf(item.native)==fr)
    m:clearNotifications()
    assert(aw.setLanguage('zh_CN')=='zh-cn')
    assert(m:t('food_low',{count=12})==sample)
    assert(dfhack.run_command('anvilweave-demo translate')==0)
    assert(m:notifications().entries[1].text==sample)
    print('PASS language selection, external French, native accents, regional fallback and Chinese message')
elseif phase=='banner' then
    local item=assert(m:notifications().entries[1])
    assert(item.state=='shown' and item.bitmap and glyphs.visible())
    check_tiles(assert(glyphs.prepare(item.text)),5,6) -- default overlay coordinates
    local reports=df.global.world.status.announcements
    local native=false
    for i=#reports-1,math.max(0,#reports-10),-1 do
        if reports[i].text:find('anvilweave_demo / example  Food supplies are low. Only 12 remaining.',1,true) then
            native=true
        end
    end
    assert(native)
    aw.show('notifications',m.id)
    print('PASS all 52 banner tiles and readable native fallback')
elseif phase=='history' then
    local v=assert(manager.view)
    local msg=v.subviews.manager.subviews.translation
    check_tiles(msg.line,msg.frame_body.x1,msg.frame_body.y1)
    v:onInput{LEAVESCREEN=true}
    demo.qa_dialog=m:window('AW demo',m:t('food_low',{count=12}))
    print('PASS inbox tiles')
elseif phase=='window' then
    local box=assert(demo.qa_dialog)
    local r=box.subviews.label.frame_body
    check_tiles(glyphs.prepare(sample),r.x1,r.y1)
    box:onInput{SELECT=true}
    assert(not box:isActive())
    demo.qa_dialog=nil
    m:clearNotifications()
    aw.setLanguage(demo.qa_locale)
    demo.qa_locale=nil
    print('PASS native dialog tiles, dismissal and cleanup')
else error('Expected send, banner, history or window') end
