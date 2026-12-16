-- QA portable copies only. Drive the real overlay with a temporary pointer.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local ui=reqscript('internal/anvilweave/host-ui')
local render=reqscript('internal/anvilweave/render')
local widget=assert(ui.overlay().get_state().db['anvilweave-render.layers']).widget
local a,b=aw.mod('aw_window_a'),aw.mod('aw_window_b')
local t=render.qa_windows
local path='anvilweave.windows/aw_window_a/main'
local function cleanup()
    if t then ui.mouse_pos,ui.mouse_down=t.mouse,t.down end
    render.qa_windows=nil
    a:clear()
    b:clear()
end
local function status(m) return assert(aw.windowStatus((m or a).id)[1]) end
local function press(key)
    for _,r in ipairs(aw.inputStatus(a.id)) do
        if r.key==key then
            t.x,t.y=r.x,r.y
            assert(widget:onInput{_MOUSE_L=true},key)
            return
        end
    end
    error('missing window input '..key)
end
local function read(x,y)
    return dfhack.screen.readTile(t.v.left+x,t.v.top+y).ch
end
local function run()
    if phase=='soak' then
        a:status('state','Window','Active','ok',{page='One'})
        a:progress('progress','Progress',1,3,{page='Two'})
        a:openWindow('stats',{layout={row={'One','Two'}},x=31,y=23,remember=false})
        return
    elseif phase=='soakend' then
        local layer=assert(aw.renderStatus(a.id)[1])
        assert(status().state=='active' and #status().panes==2 and layer.frames>0)
        print(('PASS windows soak: frames=%d panes=2'):format(layer.frames))
        a:clear()
        return
    elseif phase=='start' then
        assert(not t and ui.input_allowed() and aw.WINDOW_API==1)
        assert(not dfhack.persistent.getSiteData(path),'window test record already present')
        local v=assert(a:viewport())
        t={mouse=ui.mouse_pos,down=ui.mouse_down,v=v,x=0,y=0}
        render.qa_windows=t
        ui.mouse_pos=function() return v.left+t.x,v.top+t.y end
        ui.mouse_down=function() return t.held end
        a:button('action','Go',function() t.hit=true end)
        a:status('state','State','OK','ok',{page='Top'})
        a:progress('progress','Progress',1,3,{page='Bottom'})
        t.opts={title='First',x=3,y=7,width=58,height=20,tabs={'General',
            {title='Detail',layout={row={'Left',{column={'Top','Bottom'}}}}}}}
        a:openWindow('main',t.opts)
        b:openWindow('main',{title='Second',x=35,y=7,width=48,height=20,remember=false})
    elseif phase=='focus' then
        assert(status(b).front and not status().front)
        assert(read(36,7)==42 and read(4,7)==45)
        press('t1.p1.button.action')
        assert(t.hit and status().front)
    elseif phase=='tab' then
        assert(read(4,7)==42)
        press('tab.2')
        assert(not a:activateInput('window.main','t1.p1.button.action'))
    elseif phase=='move' then
        local s=status()
        assert(s.tab==2 and #s.panes==3)
        local l,r,q=table.unpack(s.panes)
        assert(l.x+l.width<r.x and r.y+r.height<q.y and r.x==q.x)
        assert(read(r.x-1,r.y)==124,'missing divider')
        t.held=true
        press('move')
        t.x,t.y=t.x+9,t.y+4
    elseif phase=='moved' then
        assert(status().x==12 and status().y==11)
        assert(not dfhack.persistent.getSiteData(path),'saved while dragging')
        t.held=false
    elseif phase=='resize' then
        assert(dfhack.persistent.getSiteData(path).value.x==12)
        t.held=true
        press('resize')
        t.x,t.y=t.x+6,t.y+3
    elseif phase=='resized' then
        assert(status().width==64 and status().height==23)
        assert(dfhack.persistent.getSiteData(path).value.w==58)
        t.held=false
    elseif phase=='reopen' then
        assert(dfhack.persistent.getSiteData(path).value.w==64 and not status().save_error)
        press('close')
        assert(#aw.windowStatus(a.id)==0 and status(b).front)
        a:openWindow('main',t.opts)
    elseif phase=='reset' then
        local s=status()
        assert(s.x==12 and s.y==11 and s.width==64 and s.height==23 and s.tab==1)
        assert(a:resetWindow('main') and not dfhack.persistent.getSiteData(path))
    elseif phase=='finish' then
        assert(status().x==3 and status().y==7 and status().width==58 and status().height==20)
        assert(b:focusWindow('main') and status(b).front)
        cleanup()
        assert(#aw.windowStatus()==0 and #aw.inputStatus()==0)
        print('PASS windows: native cells, focus, tab, nested panes, move, resize, site memory, reset and cleanup')
    else error('unknown phase') end
end
local ok,err=xpcall(run,debug.traceback)
if not ok then cleanup();error(err) end
