-- Run with the center closed on a paused, disposable fortress copy.
assert((...)=='test-copy' and df.global.pause_state and dfhack.isSiteLoaded(),'Use a paused test copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
local model=reqscript('internal/anvilweave/center-index')
local id,blocked='aw_center_probe','aw_center_blocked'
local pref='anvilweave.ui/language'
local keys={pref,'anvilweave.controls/'..id..'/enabled','anvilweave.controls/'..id..'/frequency'}
assert(not manager.view,'Close the center first')
for _,r in ipairs(aw.diagnose()) do
    assert(r.id~=id and r.id~=blocked and r.id~='aw_center_missing','Test ID in use')
end
for _,k in ipairs(keys) do assert(not dfhack.persistent.getSiteDataString(k),'Use a fresh test site') end
local function test()
    local original,lang=aw.language(),model.preference()
    local m
    aw.register(id,{version='1.0.0',requires={anvilweave='^1.50.0'},lifecycle={
        start=function(client)
            m=client
            m:toggle('enabled','启用模组',true)
            m:slider('frequency','触发频率',1,100,50)
        end,
    }})
    aw.register(blocked,{version='1.0.0',requires={aw_center_missing='^1.0.0'}})
    assert(m and m:controlValue('enabled') and m:controlValue('frequency')==50)
    local v=aw.show()
    local function press(k) assert(v:onInput{[k]=true},k) end
    local function home() return assert(v.subviews.home) end
    local function detail_click(id)
        local button=assert(v.subviews.manager.subviews[id])
        button.getMousePos=function() return 2,1 end
        local ok,err=pcall(press,'_MOUSE_L')
        button.getMousePos=nil
        assert(ok,err)
    end
    -- Synthesize local pointer coordinates, leaving native Window input
    -- handling (including the host's drag and resize checks) intact.
    local function click(x,y)
        local h=home()
        local function point(self,rect)
            if not rect then return x,y end
            return rect:localXY(self.frame_body.x1+x,self.frame_body.y1+y)
        end
        h.getMousePos=point
        local ok,err=pcall(press,'_MOUSE_L')
        h.getMousePos=nil
        assert(ok,err)
        assert(not h.drag_offset,'Window intercepted a menu click as a drag')
    end
    local function select_row(page,owner)
        for i,r in ipairs(home().rows) do
            if r.page==page and r.owner==owner then home():select(i);return end
        end
        error('Missing shortcut '..page..' for '..owner)
    end
    local function meter(i)
        local area=home():geometry().meters[i]
        click(area.x+area.w//2,1)
    end
    local function entry()
        local h=home()
        local b=h:geometry()
        click(b.split+3,b.top+(h.index-h.first)*b.step)
    end
    assert(home().info.blocked>=1 and home().state.lang==lang)
    local box=home():geometry()
    local atlas=home().atlas
    if dfhack.screen.inGraphicsMode() and dfhack.screen.findGraphicsTile then
        assert(atlas and atlas.frame[1][1]==dfhack.screen.findGraphicsTile('INTERFACE_BITS',0,0))
        if box.w>=68 and box.h>=26 then assert(box.native) end
        if atlas.hub then
            for _,name in ipairs{'nw','ne','sw','se','top','bottom','left','right','close','close_hot'} do
                local sprite=assert(atlas.hub[name],name)
                assert(#sprite==2 and #sprite[1]==3 and #sprite[2]==3)
                for _,line in ipairs(sprite) do for _,tile in ipairs(line) do assert(tile>0) end end
            end
        end
    end
    click(box.actions*2+1,box.h-2)
    assert(home().state.lang==model.next_language(lang))
    for i=1,3 do
        if home().state.lang=='zh-tw' then break end
        press('CUSTOM_CTRL_L')
        assert(home().supported and model.preference()==home().state.lang)
    end
    assert(home().state.lang=='zh-tw' and aw.language()==original)
    meter(2)
    assert(home().filter==3)
    select_row('diagnostics',blocked)
    entry()
    local w=v.subviews.manager
    assert(w.atlas==atlas)
    assert(w.scope==blocked and w.item.state=='BLOCKED' and w.item.detail:find('aw_center_missing',1,true))
    assert(not w.subviews.heading_line.visible)
    if atlas then detail_click('back_button') else press('CUSTOM_CTRL_O') end
    assert(home().filter==3 and home().rows[home().index].owner==blocked)
    press('LEAVESCREEN')
    box=home():geometry()
    click(1,box.top+box.group_step)
    assert(home().state.group==2)
    meter(2)
    assert(home().filter==3)
    meter(2)
    assert(home().state.group==2)
    box=home():geometry()
    -- The last visible counter now reaches all the way to the magnifier.
    click(box.find-1,1)
    assert(home().filter==4)
    click(box.find-1,1)
    assert(home().state.group==2 and home().filter==1)
    click(box.find+1,1)
    local expanded=home():geometry()
    assert(expanded.searching and expanded.find==box.find and expanded.close==box.close)
    if expanded.find>=59 then
        local last=assert(expanded.meters[3])
        assert(last.x+last.w==expanded.field and last.w<box.meters[3].w)
    else
        assert(expanded.field==0 and #expanded.meters==0)
    end
    click(expanded.field,1)
    click(box.find-1,1)
    assert(home().state.query=='' and home().filter==1)
    for j=1,#id do assert(v:onInput{_STRING=id:byte(j)}) end
    assert(home().state.query==id and home().rows[1].owner==id)
    click(box.find+1,1)
    assert(not home().state.query and home().state.group==2)
    select_row('panels',id)
    entry()
    w=v.subviews.manager
    assert(w.scope==id and w.panel.page=='General' and w.item.key=='enabled')
    press('SELECT')
    assert(m:controlValue('enabled')==false)
    press('CUSTOM_CTRL_D')
    assert(m:controlValue('enabled')==true)
    press('CUSTOM_CTRL_O')
    assert(home().state.group==2 and home().rows[home().index].owner==id)
    press('CUSTOM_CTRL_R')
    assert(home().rows[home().index].owner==id)
    v:dismiss()
    v=aw.show('home')
    assert(home().state.lang=='zh-tw')
    box=home():geometry()
    meter(1)
    assert(home().filter==2 and #home().rows==home().info.registered)
    entry()
    assert(v.subviews.manager.pages[v.subviews.manager.page].id=='mods')
    press('CUSTOM_CTRL_O')
    click(box.actions*3+1,box.h-2)
    assert(home().filter==1)
    press('CUSTOM_CTRL_D')
    assert(home().state.lang==lang and aw.language()==original and not dfhack.persistent.getSiteDataString(pref))
    m:showPanel('General')
    assert(v.subviews.manager.scope==id)
    press('LEAVESCREEN')
    assert(not manager.view)
    if box.native then
        v=aw.show()
        assert(v:onInput{_STRING=47})
        assert(home().state.query=='')
        press('LEAVESCREEN')
        select_row('mods')
        press('SELECT')
        detail_click('close_button')
        assert(not manager.view)
        v=aw.show()
        box=home():geometry()
        click(box.find+1,1)
        assert(home().state.query=='')
        click(box.w-2,1)
        assert(not manager.view)
    end
end
local ok,err=xpcall(test,debug.traceback)
if manager.view then manager.view:dismiss() end
aw.unregister(blocked)
aw.unregister(id)
for _,k in ipairs(keys) do dfhack.persistent.deleteSiteData(k) end
if not ok then error(err) end
print('PASS native center, sidebar, status lists, search, CJK navigation, two-line panel, reset and reopen')
