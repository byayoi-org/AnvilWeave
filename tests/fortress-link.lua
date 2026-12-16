-- Launch only against isolated, muted legacy-link QA copies.
local guard,phase,side=...
local root=dfhack.getDFPath():gsub('\\','/')
assert(guard=='test-copy' and side=='A' and root:match('^D:/appdataaa/TEMP/aw%-x148%-%x+%-r[12]%-A$'))
assert(df.global.init.media.flag.SOUND_OFF)
local title=phase=='title' or phase=='unloaded'
assert(dfhack.isWorldLoaded()~=title)
if not title then
    assert(dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state)
    assert(dfhack.getSavePath():gsub('\\','/')==root..'/save/QA_A')
end
local aw=reqscript('anvilweave')
assert(aw.SCRIPT_INFO_API==1 and aw.VERSION=='1.49.0')
local link=reqscript('legacy-link')
local function info()
    local t,why=link.run('lamp','inspect')
    assert(t and t.control and t.state=='external' and not t.legacy and t.world==not title,why)
    assert(link.run('bell','status').control==false)
    assert(select(2,link.run('bell','enable','confirm'))=='diagnostic_only')
    assert(aw.check('legacy_link') and not aw.check('legacy_lamp') and not aw.check('legacy_bell'))
    assert(aw.discovery('legacy_link').registered==1)
    return t
end
local function control(action,confirmed)
    local r,why=link.run('lamp',action,confirmed and 'confirm' or nil)
    assert(r,why)
    return r
end
local function refused(action,code,confirmed)
    local r,why=link.run('lamp',action,confirmed and 'confirm' or nil)
    assert(not r and why==code,tostring(why)..' vs '..code)
end
local t=info()
if title then
    refused('enable','no_fortress',true)
    print('PASS legacy '..phase..' verified files, only adapter registered, no world controls')
    return
end
local m=aw.mod('legacy_link')
local resource='compat.legacy_lamp'
local function check(enabled,restore)
    local status=control('status')
    assert(status.enabled==enabled and status.restorable==restore)
    assert(m:owns(resource)==restore)
end
if phase=='session' then
    check(false,false)
    refused('enable','confirmation_required')
    check(false,false)
    dfhack.run_script('legacy-link','lamp','enable','confirm')
    check(true,true)
    local guard,peer=aw.mod('zzz_guard'),aw.mod('veto_peer')
    local slots={resource,'compat.other'}
    assert(guard:claim(slots[2],0,function(_,_,reason)
        if reason=='preempted' then return false,'test veto' end
    end))
    local held,owner,why=peer:claimMany(slots,30)
    assert(not held and owner=='zzz_guard' and why:find('test veto',1,true))
    assert(guard:release(slots[2]))
    check(true,true)
    assert(guard:claim(slots[2],1,function(_,_,reason)
        if reason=='preempted' then coroutine.yield('parked') end
    end))
    local thread=coroutine.create(function()
        local claimed,who,err=peer:claim(slots[2],30)
        assert(not claimed and who=='zzz_guard' and err:find('synchronously',1,true))
    end)
    assert(coroutine.resume(thread))
    assert(coroutine.status(thread)=='dead' and guard:release(slots[2]))
    check(true,true)
    print('PASS legacy grouped veto restored control and suspended handoff refused')
    assert(control('enable',true).enabled)
    check(true,true)
    assert(not control('restore',true).enabled)
    check(false,false)
    refused('restore','no_change',true)
    dfhack.enable_script('legacy-lamp',true)
    assert(not control('disable',true).enabled)
    check(false,true)
    assert(control('restore',true).enabled)
    check(true,false)
    dfhack.run_script('legacy-lamp','external')
    refused('disable','other_manager',true)
    dfhack.run_script('legacy-lamp','release')
    check(true,false)
    dfhack.enable_script('legacy-lamp',false)
    control('enable',true)
    dfhack.enable_script('legacy-lamp',false)
    refused('restore','state_changed',true)
    check(false,false)
    print('PASS legacy confirmed console and module, both restore directions, ownership and manual drift')
    control('enable',true)
    local competitor=aw.mod('legacy_competitor')
    assert(competitor:claim(resource,30))
    refused('disable','other_manager',true)
    assert(reqscript('legacy-lamp').isEnabled())
    print('PASS legacy preempted without rewriting the target')
elseif phase=='withdraw' then
    local competitor=aw.mod('legacy_competitor')
    assert(competitor:release(resource))
    assert(m:holder(resource)==nil)
    check(true,false)
    refused('restore','no_change',true)
    dfhack.enable_script('legacy-lamp',false)
    control('enable',true)
    check(true,true)
    print('PASS legacy preemption left no queued adapter, active change carried to unload')
elseif phase=='reload' then
    check(false,false)
    refused('restore','no_change',true)
    assert(m:holder(resource)==nil and reqscript('legacy-lamp').getPauseCount()==0)
    local start=dfhack.getTickCount()
    for _=1,10 do assert(aw.scriptInfo(t.id,t.name).sha256==t.sha256) end
    print('PASS legacy reload cleared state, ten file checks ms',dfhack.getTickCount()-start)
else error('Unexpected QA phase') end
assert(info().sha256==t.sha256)
