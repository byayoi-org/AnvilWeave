-- Disposable portable game only. Leave a screen refresh between phases.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local ui=reqscript('internal/anvilweave/host-ui')
local render=reqscript('internal/anvilweave/render')
local widget=assert(ui.overlay().get_state().db['anvilweave-render.layers']).widget
local a,b=aw.mod('aw_hud_a'),aw.mod('aw_hud_b')
local t=render.qa_hud
local function cleanup()
    if t then ui.mouse_pos,ui.mouse_down=t.mouse,t.down end
    render.qa_hud=nil
    a:clear()
    b:clear()
end
local function status(m) return assert(aw.hudStatus((m or a).id)[1]) end
local function find(key)
    for _,r in ipairs(aw.inputStatus(a.id)) do
        if r.key==key then return r end
    end
    error('missing HUD region '..key)
end
local function press(key,event)
    local r=find(key)
    t.x,t.y=r.x,r.y
    assert(widget:onInput{[event or '_MOUSE_L']=true},key)
    return r
end
local function read(x,y)
    return dfhack.screen.readTile(t.v.left+x,t.v.top+y)
end
local function run()
    if phase=='soak' then
        a:status('state','HUD','Ready','ok')
        a:progress('load','Load',2,4)
        a:showHud()
        return
    elseif phase=='soakend' then
        local layer=assert(aw.renderStatus(a.id)[1])
        assert(status().state=='active' and layer.frames>0 and #aw.inputStatus(a.id)>0)
        print(('PASS HUD soak: frames=%d, errors=0'):format(layer.frames))
        a:clear()
        return
    elseif phase=='start' then
        assert(not t and aw.HUD_API==1 and ui.input_allowed())
        local v=assert(a:viewport())
        t={mouse=ui.mouse_pos,down=ui.mouse_down,v=v,x=0,y=0}
        render.qa_hud=t
        ui.mouse_pos=function() return t.x+v.left,t.y+v.top end
        ui.mouse_down=function() return t.held end
        a:toggle('enabled','Enabled')
        a:slider('level','Volume',0,100,{step=5,integer=true,default=25})
        a:dropdown('mode','Mode',{'compact','full','all'})
        local rows={}
        for i=1,1000 do rows[i]={id=i+5000,label='Item '..i} end
        a:list('stock','Stock',rows,function(_,id) t.item=id end)
        a:button('first','Alpha',function() t.called=true end)
        a:button('second','Beta',function() error('wrong button') end)
        a:showHud('General',{title='HUD QA',width=32,height=11})
        b:status('state','State','Running','ok')
        b:showHud()
    elseif phase=='toggle' then
        local p,q=status(),status(b)
        assert(p.total==5 and p.last==4 and q.total==1)
        assert(q.y>=p.y+p.height or q.x+q.width<=p.x)
        assert(read(p.x+1,p.y).ch==72 and read(p.x+2,p.y+2).ch==32)
        press('toggle.enabled')
        assert(a:controlValue('enabled'))
        t.held=true
        local r=press('slider.level')
        t.x=r.x+r.width-1
    elseif phase=='release' then
        local p=status()
        local r=find('slider.level')
        assert(r.captured and read(p.x+2,p.y+2).ch==120)
        assert(read(r.x+r.width-1,r.y+1).ch==35 and a:controlValue('level')==25)
        t.held=false
    elseif phase=='select' then
        assert(a:controlValue('level')==100)
        press('dropdown.mode')
    elseif phase=='choice' then
        assert(status().section=='dropdown')
        press('choice.2')
        assert(a:controlValue('mode')=='full')
    elseif phase=='browse' then
        local items=reqscript('internal/anvilweave/runtime').panel_content(a.id,{page='General'})
        assert(items[1].value and items[2].value==100 and items[3].value=='full')
        press('list.stock')
    elseif phase=='scroll' then
        assert(status().total==1000 and #aw.inputStatus(a.id)<12)
        press('row.1','CONTEXT_SCROLL_PAGEDOWN')
    elseif phase=='row' then
        assert(status().first==5 and status().last==8)
        press('row.6')
        assert(t.item==5006)
        press('back')
    elseif phase=='buttons' then
        press('next')
    elseif phase=='hide' then
        assert(find('button.first').y==find('button.second').y)
        press('button.first')
        assert(t.called)
        press('close')
        assert(#aw.hudStatus(a.id)==0 and #aw.inputStatus(a.id)==0 and status(b).state=='active')
        for _,key in ipairs{'enabled','level','mode'} do a:resetControl(key) end
        cleanup()
        print('PASS HUD: real screen cells, automatic placement, toggle, slider preview, manager values, dropdown, 1000 rows, button group, cleanup')
    else error('unknown phase') end
end
local ok,err=xpcall(run,debug.traceback)
if not ok then cleanup();error(err) end
