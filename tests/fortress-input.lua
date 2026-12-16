-- Only in a paused disposable portable QA game. Run start, press, drag,
-- release, modal, resume, finish with at least a frame between phases.
-- Drive the actual widget. Substitute only the AW pointer in this test process.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
local aw=reqscript('anvilweave')
local ui=reqscript('internal/anvilweave/host-ui')
local render=reqscript('internal/anvilweave/render')
local widget=assert(ui.overlay().get_state().db['anvilweave-render.layers']).widget
local a,b=aw.mod('aw_pointer_a'),aw.mod('aw_pointer_b')
local t=render.qa_input
local function cleanup()
    if t then ui.mouse_pos,ui.mouse_down=t.mouse,t.down end
    render.qa_input=nil
    a:clear()
    b:clear()
end
local function check()
    if phase=='fault' then
        assert(a:claimMany({'input_a','input_b'},1))
        a:onRender('fault',function(f)
            f:button('broken',14,8,'Test',function() error('intentional QA input failure') end)
            f:button('healthy',14,9,'Other',function() end)
        end,{resource='input_a'})
        return
    elseif phase=='isolate' then
        assert(#aw.inputStatus(a.id)==2 and not a:activateInput('fault','broken'))
        return
    elseif phase=='handoff' then
        local row=assert(aw.inputStatus(a.id)[1])
        assert(row.state=='failed' and row.events==1 and row.last_error:find('intentional QA input failure',1,true))
        assert(not a:activateInput('fault','broken') and a:activateInput('fault','healthy'))
        assert(aw.renderStatus(a.id)[1].state=='active')
        assert(b:claim('input_b',2))
        assert(not a:activateInput('fault','healthy') and #aw.inputStatus(a.id)==0)
        assert(b:release('input_b'))
        a:onRender('fault',function(f) f:button('broken',14,8,'Test',function() end) end)
        assert(not a:activateInput('fault','broken'))
        return
    elseif phase=='repaired' then
        assert(a:activateInput('fault','broken') and aw.inputStatus(a.id)[1].events==1)
        cleanup()
        print('PASS input: intentional error isolated, grouped claim revoked and same-key replacement')
        return
    end
    if phase=='soak' then
        assert(not t and ui.input_allowed())
        a:onRender('monitor',function(f)
            f:button('status',-8,8,'QA monitor',function() end,{tooltip='QA active'})
        end)
        assert(not aw.inputStatus(a.id)[1])
        return
    elseif phase=='soakend' then
        local status=assert(aw.inputStatus(a.id)[1])
        local r=assert(aw.renderStatus(a.id)[1])
        assert(r.frames>0 and status.state=='active' and not status.captured and not status.focused)
        print(('PASS input soak: %d published frames and %d events'):format(r.frames,status.events))
        a:clear()
        assert(#aw.inputStatus(a.id)==0)
        return
    end
    if phase=='start' then
        assert(aw.INPUT_API==1 and not t and ui.input_allowed())
        local v=assert(a:viewport())
        t={mouse=ui.mouse_pos,down=ui.mouse_down,x=16,y=11,events={},v=v}
        render.qa_input=t
        ui.mouse_pos=function() return v.left+t.x,v.top+t.y end
        ui.mouse_down=function() return t.held end
        local function log(e) t.events[#t.events+1]=e end
        a:onRender('panel',function(f)
            f:button('under',16,11,'Old',log)
        end)
        b:onRender('panel',function(f)
            f:button('main',16,11,'月',log,{fallback='Moon',tooltip='Test',keyboard=true,right=true})
            f:region('drag',22,11,4,1,log,{drag=true})
        end,{layer=5})
        local combo='Ctrl-Alt-Shift-F9'
        assert(b:hotkey('activate',combo,function()
            assert(b:activateInput('panel','main'))
        end).state=='active')
        assert(a:hotkey('activate',combo,function() error('conflict') end).state=='conflict')
        for _,v in ipairs(dfhack.hotkey.listActiveKeybinds()) do
            if v.spec==combo..'@dwarfmode/Default' then t.command=v.command end
        end
        assert(t.command)
        return
    end
    local function last(kind)
        local e=assert(t.events[#t.events],kind)
        assert(e.kind==kind,kind..' expected, got '..e.kind)
        return e
    end
    local function press(key) return widget:onInput{[key]=true} end
    if phase=='press' then
        local r=assert(aw.inputStatus(b.id)[1],'missing regions')
        assert(r.hovered and r.width==2 and r.height==2 and not r.focused)
        assert(dfhack.screen.readTile(t.v.left+17,t.v.top+13).ch==84,'missing hover hint')
        assert(not press('SELECT') and press('_MOUSE_L'))
        assert(last('click').key=='main' and #t.events==1)
        assert(press('SELECT') and last('activate').focused)
        assert(press('_MOUSE_R') and last('right').key=='main')
        assert(not a:blurInput() and b:blurInput() and not press('SELECT'))
        assert(dfhack.run_command(t.command)==0 and #t.events==4 and last('activate'))
        t.x=21
        assert(not press('_MOUSE_L'))
        t.x,t.held=22,true
        assert(press('_MOUSE_L') and last('press').dx==0)
        t.x,t.y=32,16
    elseif phase=='drag' then
        local e=last('drag')
        assert(e.dx==10 and e.dy==5 and not e.inside and aw.inputStatus(b.id)[2].captured)
        t.held=false
    elseif phase=='release' then
        assert(last('release').dx==10 and not aw.inputStatus(b.id)[2].captured)
        t.x,t.y,t.held=22,11,true
        assert(press('_MOUSE_L') and last('press'))
        assert(a:window('AW QA','A dialog must interrupt input.'))
    elseif phase=='modal' then
        assert(not ui.input_allowed() and not press('_MOUSE_L'))
        assert(last('cancel').reason=='focus' and #aw.inputStatus()==0)
        t.x,t.held=16,false
        assert(a:closeWindows()==1)
    elseif phase=='resume' then
        assert(ui.input_allowed() and press('_MOUSE_L') and last('click').key=='main')
        assert(b:offRender('panel') and press('_MOUSE_L') and last('click').key=='under')
        assert(not b:activateInput('panel','main'))
        cleanup()
    elseif phase=='finish' then
        assert(not t and #aw.inputStatus()==0 and not render.input_active())
        print('PASS input: widget hit order, hover text, click, right, focus, hotkey conflict, drag, release, modal cancel and cleanup')
    else error('invalid input phase') end
end
local ok,err=xpcall(check,debug.traceback)
if not ok then cleanup();error(err) end
