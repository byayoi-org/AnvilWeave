-- Run title before loading QA_panels in the portable test copy. The exercise
-- advances this disposable fortress by a few ticks. Never save the copy.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and aw.LIFECYCLE_API==1)
local provider,child='qa_life_z','qa_life_a'
local function inspect()
    aw.show('lifecycle',provider)
    local v=assert(manager.view)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='lifecycle' and w.item.id=='summary' and w.scope==provider)
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.item.id=='summary' and w.scope==provider)
    v:onInput{LEAVESCREEN=true}
end
local function row(id) return assert(aw.lifecycle(id).mods[1]) end
if phase=='title' then
    assert(not dfhack.isMapLoaded() and not aw.check(provider) and not aw.check(child))
    aw.register(child,{version='1.0.0',requires={[provider]='*'},lifecycle={start=function(m)
        local ok,value=m:call(provider,'ready')
        assert(ok and value==42)
        m:on('map.paused','pause',function() end)
    end}})
    aw.register(provider,{version='1.0.0',lifecycle={retries=1,delay_ticks=3,recover=true,
        start=function(m,ctx)
            m:provide('ready',function() return 42 end)
            m:claimMany({'qa_draw','qa_view'},1)
            if ctx.attempt==1 then
                m:after('fail',1,'ticks',function() error('intentional QA callback failure') end)
            end
        end}})
    assert(row(provider).status=='waiting' and row(child).status=='waiting')
    inspect()
    print('PASS lifecycle title registration, no early starts, scoped UI')
    return
end
assert(dfhack.isSiteLoaded() and df.global.pause_state and dfhack.gui.matchFocusString('dwarfmode/Default'))
assert(dfhack.getSavePath():gsub('\\','/')==root..'/save/QA_panels')
-- A game announcement or another mod can pause the fixture before tick 4.
-- Retry time is measured in game ticks, so resume only this pending case.
if phase=='resume' then
    assert(row(provider).status=='retrying' and row(child).status=='blocked')
    assert(row(provider).attempts==1 and row(provider).last_error:find('intentional QA callback failure',1,true))
    assert(dfhack.timeout(12,'ticks',function() df.global.pause_state=true end))
    df.global.pause_state=false
    print('PASS paused retry held. Resumed the disposable copy.')
    return
end
assert(row(provider).status=='running' and row(child).status=='running')
if phase=='check' then
    assert(row(child).attempts==1 and row(provider).attempts==1)
    inspect()
    assert(dfhack.timeout(12,'ticks',function() df.global.pause_state=true end))
    df.global.pause_state=false
    print('PASS automatic start and service dependency. Advancing disposable copy for recovery.')
elseif phase=='verify' then
    assert(row(provider).attempts==2 and row(provider).retries_used==1)
    assert(row(provider).last_error:find('intentional QA callback failure',1,true))
    assert(row(child).attempts==2 and aw.mod(child):isListening('map.paused','pause'))
    local old=aw.mod(child)
    assert(aw.mod(provider):ownsMany{'qa_draw','qa_view'})
    assert(aw.stop(provider).status=='stopped' and row(child).status=='blocked')
    assert(not pcall(old.clear,old) and not aw.tryMod(provider))
    assert(aw.restart(provider).status=='running' and row(child).attempts==3)
    assert(aw.mod(child)~=old and aw.mod(child):isListening('map.paused','pause'))
    assert(aw.unregister(child) and aw.unregister(provider))
    assert(#aw.lifecycle(child).mods==0 and #aw.lifecycle(provider).mods==0)
    print('PASS lifecycle callback recovery, restart order, claims, stale handles and cleanup')
else error('expected title, check, resume or verify') end
