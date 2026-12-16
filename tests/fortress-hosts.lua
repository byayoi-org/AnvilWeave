-- Test the SAME portable consumer on a disposable title and QA fortress.
-- No specific DFHack version baked into this acceptance check.
local guard,expected,stage=...
assert(guard=='test-copy' and (expected=='blocked' or expected=='ready'))
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local aw=reqscript('anvilweave')
local id='fortress_pulse'
local profile=aw.probe{profile='fortress-lua'}
local pass=expected=='ready'
assert(profile.ok==pass and aw.check(id)==pass)
local row=assert(aw.compatibility(id).mods[1])
assert(row.status==expected and row.checks[1].profile=='fortress-lua')
local lifecycle=assert(aw.lifecycle(id).mods[1])
if stage=='title' then
    assert(not dfhack.isMapLoaded() and not aw.isFortressLoaded())
    assert(lifecycle.status~='running' and not aw.mapSize())
elseif stage=='fortress' then
    assert(dfhack.isSiteLoaded() and df.global.pause_state and aw.isFortressLoaded())
    assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
    if pass then
        assert(lifecycle.status=='running' and lifecycle.attempts==1)
        assert(aw.mod(id):isListening('map.paused','census'))
        local size=assert(aw.mapSize())
        local watch=assert(aw.debugSnapshot(id,{kind='watch'}).entries[1])
        assert(watch.key=='citizens' and watch.value==#aw.mod(id):cachedCitizenIds())
        print(('Map %d x %d x %d, %d citizens'):format(size.x,size.y,size.z,watch.value))
    else
        assert(lifecycle.status~='running' and not aw.tryMod(id))
    end
else error('Expected title or fortress') end
print(('PASS %s %s %s %s %s'):format(aw.VERSION,profile.host.df,profile.host.dfhack,expected,stage))
