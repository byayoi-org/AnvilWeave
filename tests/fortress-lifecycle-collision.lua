-- Paused portable QA copy only. Exercise real AW clients without advancing
-- the clock, writing site data, changing host settings or saving the game.
local guard,side=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and (side=='A' or side=='B'))
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state)
assert(dfhack.getSavePath():gsub('\\','/')==root..'/save/QA_'..side)
local aw=reqscript('anvilweave')
local id,peer,slot='qa_pause_owner','qa_pause_peer','qa_pause_slot'
local function unused()
    for _,row in ipairs(aw.diagnose()) do assert(row.id~=id and row.id~=peer) end
    for _,row in ipairs(aw.claims()) do assert(row.resource~=slot) end
end
unused()
-- Give the conflicting declaration its own Lua source, as two mods would.
local other=assert(load('local fn,id,spec=...; fn(id,spec)','@qa_pause_second.lua','t',{}))
local function conflict()
    other(aw.register,id,{version='1.0.0'})
    assert(not aw.check(id) and not aw.tryMod(id))
    other(aw.unregister,id)
    assert(aw.check(id))
end
local starts=0
local ok,err=xpcall(function()
    aw.register(id,{version='1.0.0',lifecycle={start=function(m)
        starts=starts+1
        assert(m:claim(slot,10))
    end}})
    aw.register(peer,{version='1.0.0'})
    local first,waiting=aw.mod(id,1),aw.mod(peer,1)
    assert(first:owns(slot) and not waiting:claim(slot,1))
    assert(aw.stop(id).status=='stopped' and waiting:owns(slot))
    conflict()
    assert(starts==1 and aw.lifecycle(id).stopped==1 and waiting:owns(slot))
    assert(not aw.tryMod(id) and not pcall(first.clear,first))
    assert(aw.restart(id).status=='running' and starts==2)
    local second=aw.mod(id,1)
    assert(second~=first and second:owns(slot) and not waiting:owns(slot))
    conflict()
    assert(starts==3 and not pcall(second.clear,second) and aw.mod(id):owns(slot))
end,debug.traceback)
other(aw.unregister,id)
aw.unregister(peer)
aw.unregister(id)
assert(ok,err)
unused()
assert(df.global.pause_state)
print('PASS paused owner, waiting peer, explicit restart, active collision, stale handles and cleanup')
