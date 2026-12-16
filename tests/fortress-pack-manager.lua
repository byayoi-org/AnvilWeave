-- Disposable, muted QA fortress only. Run the phases in separate DFHack
-- commands to allow actual screen renders between preview assertions.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(df.global.init.media.flag.SOUND_OFF)
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
local editor=reqscript('internal/anvilweave/editor')
local registry=reqscript('internal/anvilweave/registry')
local demo,luna,rival='anvilweave_demo','luna_chimes','aw_pack_rival'
local m=aw.mod(demo)
local v=mgr.view
local function panel() return v.subviews.manager end
local function key(id) v:onInput{[id]=true} end
local function selectrow(id)
    local w=panel()
    for i,row in ipairs(w.subviews.list:getChoices()) do
        if row.item.id==id then
            w.subviews.list:setSelected(i)
            assert(w.item.id==id)
            return
        end
    end
    error('missing row '..id)
end
local function choose(n)
    key('SELECT')
    local dialog=assert(editor.active)
    dialog.subviews.list:setSelected(n)
    dialog:onInput{SELECT=true}
    assert(not editor.active)
end
local function provider()
    for _,p in ipairs(aw.resourceStatus(demo).providers) do
        if p.id==luna then return p end
    end
    error('Luna unavailable')
end
local function entry(k)
    for _,s in ipairs(aw.resourceStatus(demo).entries) do
        if s.key==k then return s end
    end
    error('missing '..k)
end
local function wav(name)
    local audio=aw.audioStatus(demo)
    assert(audio.entries[1].path=='sounds/'..name..'.wav',audio.entries[1].path)
    assert(aw.audioStatus().active==0)
end
local function drawn()
    for _,r in ipairs(aw.assetStatus().entries) do
        if r.owner=='@preview' then
            assert(r.draws>0 and r.fallbacks==0,'preview not drawn')
            return
        end
    end
    error('missing preview')
end
if phase=='start' then
    assert(aw.PACK_MANAGER_API==1 and aw.check(luna) and aw.check('anvilweave_demo_fr'))
    editor.close()
    if v then key('LEAVESCREEN') end
    dfhack.run_command('anvilweave pack reset')
    assert(m:useResources().ready==3)
    wav('luna')
    v=aw.show('packs')
    selectrow('provider/'..luna)
    key('SELECT')
    assert(not provider().enabled)
    wav('chime')
    assert(m:t('target',nil,'es-MX')=='Stock target')
    assert(m:t('target',nil,'fr')=='Objectif de stock')
    key('SELECT')
    assert(provider().enabled and m:t('target',nil,'es-MX')=='Objetivo de existencias')
    wav('luna')
    key('CUSTOM_CTRL_H')
    assert(editor.active):setValue(50)
    editor.active:onInput{SELECT=true}
    assert(provider().priority==50)
    assert(panel().subviews.list:getChoices()[1].item.pack==luna)
    key('CUSTOM_CTRL_E')
    assert(panel().scope==luna)
    key('CUSTOM_CTRL_G')
    assert(not panel().scope)
    selectrow(demo..'/sounds/notice')
    choose(2)
    assert(entry('notice').choice==demo)
    wav('chime')
    key('CUSTOM_CTRL_P')
    local text=panel().subviews.detail.text_to_wrap
    local expected=aw.audioStatus().backend=='absent' and 'absent' or 'muted'
    assert(text:find(expected,1,true),text)
    wav('chime')
    selectrow(demo..'/images/badge')
    key('CUSTOM_CTRL_P')
    assert(panel().subviews.translation.media)
elseif phase=='image' then
    drawn()
    local r=panel().subviews.translation.frame_body
    local x,y=r.x1+(r.width-2)//2,r.y1+(r.height-2)//2
    local tiles={}
    for i=0,3 do
        local t=dfhack.screen.readTile(x+i%2,y+i//2).tile
        assert(t and t>0 and not tiles[t],'expected four distinct 03 image tiles')
        tiles[t]=true
    end
    selectrow(demo..'/animations/wave')
    key('CUSTOM_CTRL_P')
    assert(panel().subviews.translation.media and panel().preview_index==1)
    assert(#aw.animationStatus()==0)
elseif phase=='anim' then
    drawn()
    key('CUSTOM_CTRL_P')
    assert(panel().preview_index==2 and entry('wave').source==luna)
    assert(#aw.animationStatus()==0)
    selectrow(demo..'/translations/es/target')
    key('CUSTOM_CTRL_P')
    local views=panel().subviews
    assert(views.translation.line or views.detail.text_to_wrap=='Objetivo de existencias')
    choose(2)
    assert(m:t('target',nil,'es')=='Stock target')
    choose(1)
    assert(m:t('target',nil,'es')=='Objetivo de existencias')
    key('CUSTOM_CTRL_D')
    assert(editor.active):onInput{LEAVESCREEN=true}
    assert(not editor.active and provider().priority==50)
    key('CUSTOM_CTRL_D')
    assert(editor.active):onInput{SELECT=true}
    assert(not editor.active and provider().priority==0 and not entry('notice').choice)
    wav('luna')
    key('LEAVESCREEN')
elseif phase=='conflict' then
    aw.register(rival,{version='1.0.0',requires={[demo]='^1.40.0'},
        resource_packs={[demo]={animations={wave={duration=1800}}}}})
    assert(m:useResources().ready==3)
    assert(entry('wave').source==demo and entry('wave').reason=='resource_conflict')
    v=aw.show('diagnostics',demo)
    local found
    for _,row in ipairs(panel().subviews.list:getChoices()) do
        if row.item.pack_issue then found=row.item.id;break end
    end
    selectrow(assert(found,'missing resource conflict'))
    key('SELECT')
    assert(panel().scope==demo and panel().item.id==demo..'/animations/wave')
    assert(panel().item.choices[3].value==rival)
    choose(3)
    assert(entry('wave').source==rival and not entry('wave').reason)
    key('LEAVESCREEN')
    assert(m:playAnimation('wave',{x=24,y=15}))
    local function duration() return assert(aw.animationStatus(demo)[1]).duration end
    assert(duration()==1800)
    dfhack.run_command('anvilweave pack disable '..rival)
    assert(entry('wave').source==luna and duration()==1800)
    assert(m:playAnimation('wave',{x=24,y=15}))
    assert(duration()==3600)
    m:stopAnimation('wave')
    dfhack.run_command('anvilweave pack priority '..luna..' 99')
    local path=demo..'/animations/wave'
    local saved=assert(dfhack.persistent.getSiteData('anvilweave.packs/preferences')).value
    assert(saved.disabled[rival] and saved.priority[luna]==99 and saved.choices[path]==rival)
    registry.reset_pack_state()
    assert(provider().priority==99 and entry('wave').choice==rival and entry('wave').source==luna)
    dfhack.run_command('anvilweave pack enable '..rival)
    assert(entry('wave').source==rival)
    dfhack.run_command('anvilweave pack choose '..path..' --auto')
    assert(not entry('wave').choice and entry('wave').source==luna)
    for i=1,12 do
        v=aw.show('packs')
        selectrow('provider/'..luna)
        key('SELECT')
        wav(i%2==1 and 'chime' or 'luna')
        assert(#aw.resourceStatus(demo).bindings==3)
        key('LEAVESCREEN')
    end
    aw.unregister(rival)
    dfhack.run_command('anvilweave pack reset')
    v=aw.show('packs')
    selectrow(demo..'/images/badge')
    key('CUSTOM_CTRL_P')
elseif phase=='close' then
    drawn()
    key('LEAVESCREEN')
    assert(#aw.assetStatus().entries==1 and aw.assetStatus(demo).entries[1].refs==1)
    m:releaseResources()
elseif phase=='clean' then
    assert(not v and not editor.active)
    assert(#aw.resourceStatus().bindings==0 and #aw.animationStatus()==0)
    assert(#aw.assetStatus().entries==0 and aw.audioStatus().bytes==0)
    assert(provider().priority==0 and provider().enabled and entry('wave').source==luna)
-- For a full restart test only, save a separate copy of the QA fixture
-- after persist, then launch a new process and run reload on that copy.
elseif phase=='persist' or phase=='reload' then
    if phase=='persist' then
        assert(provider().enabled and provider().priority==0 and not entry('notice').choice)
        dfhack.run_command('anvilweave pack priority '..luna..' 73')
        dfhack.run_command('anvilweave pack choose '..demo..'/sounds/notice '..demo)
        dfhack.run_command('anvilweave pack disable anvilweave_demo_fr')
    end
    assert(provider().enabled and provider().priority==73)
    assert(entry('notice').choice==demo and entry('wave').source==luna)
    assert(m:t('target',nil,'es')=='Objetivo de existencias' and m:t('target',nil,'fr')=='Stock target')
    assert(m:useResources().ready==3)
    wav('chime')
    m:releaseResources()
    if phase=='reload' then
        v=aw.show('packs')
        selectrow('provider/anvilweave_demo_fr')
        assert(panel().item.operation=='enable')
        selectrow('provider/'..luna)
        assert(panel().item.priority==73)
        selectrow(demo..'/sounds/notice')
        assert(panel().item.selected==2)
        key('LEAVESCREEN')
    end
elseif phase=='routes' then
    -- A foreign client gets a qualified key. The diagnostic must lead to
    -- the library's original key, even when opened from the client scope.
    local client='aw_pack_client'
    local notice=demo..'/sounds/notice'
    local text=demo..'/translations/es/target'
    aw.register(client,{version='1.0.0',requires={[demo]='^1.40.0'}})
    aw.register(rival,{version='1.0.0',requires={[demo]='^1.40.0'},
        resource_packs={[demo]={sounds={notice='absent.wav'},
            translations={es={target='Diferente'}}}}})
    dfhack.run_command('anvilweave pack choose '..notice..' '..rival)
    local g=aw.mod(client)
    assert(g:useResources(demo).fallbacks==1)
    local function route(owner,path)
        v=aw.show('diagnostics',owner)
        local id
        for _,row in ipairs(panel().subviews.list:getChoices()) do
            if row.item.pack_issue==path then id=row.item.id;break end
        end
        selectrow(assert(id,'no link to '..path))
        key('SELECT')
        assert(panel().scope==demo and panel().item.id==path)
        assert(panel().item.choices[4].value==luna)
        choose(4)
        key('LEAVESCREEN')
    end
    route(client,notice)
    assert(aw.audioStatus(client).entries[1].path=='sounds/luna.wav')
    route(rival,text)
    assert(m:t('target',nil,'es')=='Objetivo de existencias')
    g:releaseResources(demo)
    aw.unregister(rival)
    aw.unregister(client)
    dfhack.run_command('anvilweave pack reset')
else
    error(phase)
end
print('PASS pack manager',phase,dfhack.getDFHackVersion())
