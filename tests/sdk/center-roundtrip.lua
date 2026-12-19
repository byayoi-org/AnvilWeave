-- Run from a temporary SDK workspace with its extracted core under mods/.
-- Use the actual exported bytes and the real fixed-path reader.
local modules={}
local function off() return false end
dfhack={onStateChange={},isMapLoaded=off,isSiteLoaded=off,world={isFortressMode=off},
    getDFPath=function() return '.' end,hotkey={listAllKeybinds=function() return {} end},printerr=error}
function reqscript(name)
    assert(name=='anvilweave' or name:match('^internal/anvilweave/'))
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mods/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
if not aw.CONFLICTS_API then return end -- baseline core
local host=reqscript('internal/anvilweave/host-discovery')
local build=0
host.snapshot=function()
    return {available=true,world=false,packages={
        {id='alpha',active=false,numeric_version=build,roots={'/a/scripts_modinstalled'},entries={}},
        {id='bravo',active=false,numeric_version=5,roots={'/b/scripts_modinstalled'},entries={}},
    }}
end
local expected={raw_duplicate=3,state_callback_collision=2,keybinding_overlap=3}
local r=aw.conflicts('bravo')
assert(r.offline.status=='loaded' and not r.offline.partial and r.counts.offline==3)
assert(r.counts.unknown==3 and #r.issues==3)
for _,f in ipairs(r.issues) do
    assert(f.match=='unknown' and #f.locations==2 and expected[f.code])
    assert(f.builds[1].id=='alpha' and f.builds[1].match=='matched' and f.builds[1].sample==0)
    assert(f.builds[2].id=='bravo' and f.builds[2].match=='unknown' and not f.builds[2].sample)
    for i,loc in ipairs(f.locations) do
        assert(loc.ref==f.builds[i].ref and loc.line==expected[f.code])
    end
    expected[f.code]=nil
end
assert(not next(expected))
build=1
r=aw.conflicts('alpha')
assert(#r.issues==3 and r.counts.unknown==3)
for _,f in ipairs(r.issues) do assert(f.match=='mismatch') end
print('PASS SDK -> AWCR1 -> core: zero and missing builds, 3 issues, 6 locations, stale build')
