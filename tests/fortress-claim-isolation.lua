--@ module=true
-- QA only. Install as hack/scripts/aw-qa-claims.lua in the temporary clone.
-- Keep this module alive while leaving without saving between A, B and A.
function check(guard,side,step)
    local function norm(path) return (path:gsub('\\','/'):gsub('/+$','')) end
    local root=norm(dfhack.getDFPath())
    assert(guard=='test-copy' and root:match('^D:/appdataaa/TEMP/aw%-x148%-%x+%-r[12]%-A$'))
    assert(dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state)
    assert(df.global.init.media.flag.SOUND_OFF and norm(dfhack.filesystem.getBaseDir())==root)
    assert(step==#(sessions or {})+1 and ({'A','B','A'})[step]==side)
    assert(norm(dfhack.getSavePath())==root..'/save/QA_'..side)
    local aw=reqscript('anvilweave')
    assert(aw.API==1 and aw.VERSION=='1.49.1')
    local id,key,slot='qa_guard','marker','qa.focus'
    local world=dfhack.translation.translateName(df.global.world.world_data.name,true)
    sessions=sessions or {}
    local m=aw.mod(id)
    assert(not m:holder(slot) and m:get(key)==nil)
    assert(m:claim(slot,1,function(_,_,reason)
        if reason=='preempted' then coroutine.yield('parked') end
    end))
    for _,prior in ipairs(sessions) do
        assert((world==prior.world)==(side==prior.side) and prior.session~=aw.lifecycle().session)
        local ok,err=pcall(prior.client.set,prior.client,key,step)
        assert(not ok and tostring(err):find('inactive fortress session',1,true),tostring(err))
        assert(not coroutine.resume(prior.thread))
        assert(m:get(key)==nil and m:owns(slot))
    end
    local peer=aw.mod('qa_peer')
    local thread=coroutine.create(function()
        local held,owner,why=peer:claim(slot,5)
        assert(not held and owner==id and why:find('synchronously',1,true))
    end)
    assert(coroutine.resume(thread))
    assert(coroutine.status(thread)=='dead' and m:owns(slot))
    m:set(key,step)
    assert(m:get(key)==step)
    sessions[step]={world=world,side=side,client=m,thread=thread,session=aw.lifecycle().session}
    print('PASS claim isolation',step,side,world,'stale handles refused',step-1,'current marker',m:get(key))
end
