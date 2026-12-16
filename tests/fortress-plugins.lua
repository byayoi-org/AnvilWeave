-- Run lua -f <path> test-copy from the title or a paused portable QA fortress.
-- Uses only the bundled eventful plugin. Temporary declarations are removed.
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert((...)=='test-copy' and root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
if dfhack.isMapLoaded() then
    assert(df.global.pause_state and dfhack.getSavePath():find(root..'/save/QA_',1,true)==1)
end
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
assert(not manager.view and aw.PLUGIN_CENTER_API==1)
local a,b='aw_plugins_qa','aw_plugins_peer'
local host=dfhack.getDFHackVersion()
local before=aw.plugins()
assert(before.complete and not aw.plugins(a).registered and not aw.plugins(b).registered)
local function test()
    aw.register(a,{version='1.0.0',plugin_checks={eventful={dfhack=host}}})
    aw.register(b,{version='1.0.0',plugin_checks={eventful={dfhack=host..'-other'}}})
    local r=aw.plugins(a)
    assert(r.conflicts==1 and r.plugins[1].required_conflict and r.plugins[1].loaded)
    local v=aw.show('plugins',a)
    local w=v.subviews.manager
    assert(w.pages[w.page].id=='plugins' and w.scope==a and w.item.title=='eventful')
    assert(w.item.state=='BLOCKED' and w.item.detail:find(b))
    aw.unregister(b)
    v:onInput{CUSTOM_CTRL_R=true}
    assert(w.scope==a and w.item.state=='READY')
    v:onInput{CUSTOM_CTRL_G=true}
    assert(not w.scope and w.pages[w.page].id=='plugins')
    w.query='eventful'
    w:selectPage(w.page)
    assert(w.item.title=='eventful' and w.item.detail:find(a))
    v:onInput{LEAVESCREEN=true}
end
local ok,err=xpcall(test,debug.traceback)
if manager.view then manager.view:dismiss() end
aw.unregister(b)
aw.unregister(a)
assert(ok,err)
local after=aw.plugins()
assert(before.declared==after.declared and before.conflicts==after.conflicts)
print('PASS AnvilWeave plugin center, scoped conflict and refresh',#after.plugins,after.dfhack)
