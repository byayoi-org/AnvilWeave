-- Run phases start, live, frozen and export in order, at least 0.7 seconds
-- apart. The final phase intentionally fails one synthetic service callback
-- and writes one local report. Do not run in a player's fortress.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
local editor=reqscript('internal/anvilweave/editor')
local a,b,c=aw.mod('qa_debug_alpha'),aw.mod('qa_debug_beta'),aw.mod('qa_debug_gamma')
local function entries(owner,kind)
    return aw.debugSnapshot(owner,{kind=kind}).entries
end
local function reports()
    local n,last=0
    for _,f in ipairs(dfhack.filesystem.listdir(root)) do
        if f:match('^anvilweave%-%d+%-%d+%-?%d*%.txt$') then
            n=n+1
            if not last or f>last then last=f end
        end
    end
    return n,last
end
local v=mgr.view
local w=v and v.subviews.manager
if phase=='start' then
    assert(not v and not aw.debugSnapshot().tracing)
    a:log('main log')
    a:logAt('warn','warning sample')
    a:watch('active',false)
    v=aw.show('debug',a.id)
    w=v.subviews.manager
    w.frame.w,w.frame.h=70,22
    w:updateLayout()
    assert(w.item.label=='active = false' and w.subviews.debug_save.visible)
    v:onInput{CUSTOM_CTRL_H=true}
    assert(aw.debugSnapshot().trace_owner==a.id)
    b:listen(a.id,'pulse','relay',function(data)
        assert(data=='hidden payload')
        assert(b:call(c.id,'ack','hidden request'))
    end)
    c:provide('ack',function() return 'hidden reply' end)
    assert(a:emit('pulse','hidden payload')==1)
    for i=1,400 do assert(b:call(c.id,'ack',i)) end
    a:watch('active',true)
    a:log('库存已更新')
    print('PASS scoped trace, 400 unrelated calls and Chinese message queued')
elseif phase=='live' then
    local traces=entries(a.id,'trace')
    assert(#traces>=2 and traces[1].parent==traces[2].seq and traces[1].source==b.id)
    assert(w.item.debug_text=='库存已更新' and w.subviews.translation.line)
    local t=w.subviews.translation
    local g=t.line[1]
    local tile=dfhack.screen.readTile(t.frame_body.x1,t.frame_body.y1)
    assert(tile.tile==dfhack.textures.getTexposByHandle(g.tiles[1]),'glyph mismatch')
    v:onInput{CUSTOM_CTRL_L=true}
    assert(w.frozen)
    a:logAt('info','after freeze')
    print('PASS live refresh, scoped ancestry and rendered glyph')
elseif phase=='frozen' then
    assert(w.item.debug_text=='库存已更新')
    v:onInput{CUSTOM_CTRL_L=true}
    assert(w.item.label=='after freeze')
    for i=2,5 do v:onInput{CUSTOM_CTRL_J=true} end
    assert(w.debug_mode==5 and w.item.label=='active = true')
    v:onInput{CUSTOM_CTRL_J=true}
    assert(w.item.label:find('service/ack',1,true))
    v:onInput{CUSTOM_CTRL_J=true}
    v:onInput{CUSTOM_CTRL_F=true}
    editor.active.subviews.edit:setText('warning sample')
    editor.active:onInput{SELECT=true}
    assert(w.item.label=='warning sample' and w.item.state=='WARNING')
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and not w.query)
    a:log('filter me')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.label=='filter me')
    w.subviews.list:setSelected(2)
    local selected=w.item.id
    a:log('new entry')
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id==selected)
    w.subviews.list:setSelected(1)
    v:onInput{SELECT=true}
    assert(w.scope==a.id)
    local n=reports()
    v:onInput{CUSTOM_CTRL_E=true}
    editor.active:onInput{LEAVESCREEN=true}
    assert(not editor.active and n==reports())
    print('PASS freeze, resume, filters, search, scope and export cancellation')
elseif phase=='export' then
    a:provide('fault',function() error('intentional QA failure') end)
    assert(not b:call(a.id,'fault','hidden failure payload'))
    assert(entries(a.id,'log')[1].message:find('intentional QA failure',1,true))
    b:log('private beta log')
    v:onInput{CUSTOM_CTRL_H=true}
    assert(not aw.debugSnapshot().tracing)
    local n=reports()
    v:onInput{CUSTOM_CTRL_E=true}
    editor.active:onInput{SELECT=true}
    local new,path=reports()
    assert(new==n+1 and not editor.active)
    local f=assert(io.open(root..'/'..path,'rb'))
    local text=f:read('a')
    f:close()
    for _,s in ipairs{'库存已更新','active = true','callback_error','intentional QA failure',
            'service/fault','Parent #','service/ack'} do assert(text:find(s,1,true),s) end
    assert(not text:find('hidden',1,true) and not text:find('private beta log',1,true))
    v:onInput{LEAVESCREEN=true}
    a:clear();b:clear();c:clear()
    assert(not mgr.view and #entries(a.id,'watch')==0)
    print('PASS intentional callback failure, local report, scope and cleanup '..path)
else error('Expected start, live, frozen or export') end
