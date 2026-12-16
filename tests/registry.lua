-- From the project root: lua tests/registry.lua (Lua 5.3, no game required).
local site, serial = nil, 0
local modules, timers = {}, {}
SC_WORLD_UNLOADED, SC_MAP_LOADED, SC_MAP_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1, 2, 3, 7, 8
local function loaded() return site ~= nil end
dfhack = {
    onStateChange={}, isMapLoaded=loaded, isSiteLoaded=loaded, world={isFortressMode=loaded},
    printerr=function() end,
    persistent={
        getSiteData=function(k, fallback) return site[k] or fallback end,
        saveSiteData=function(k, v) site[k] = v end,
        deleteSiteData=function(k) site[k] = nil end,
    },
    timeout=function(delay, unit, cb)
        assert(delay > 0 and unit == 'ticks')
        serial = serial + 1
        timers[serial] = cb
        return serial
    end,
    timeout_active=function(id, cb) assert(cb == nil); timers[id] = nil end,
}
function reqscript(name)
    if not modules[name] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua', 't', env))()
        modules[name] = env
    end
    return modules[name]
end

local aw = reqscript('anvilweave')
local function rejects(fn, ...)
    assert(type(fn) == 'function' and not pcall(fn, ...), 'expected rejection')
end
local function diagnostic(id)
    for _, row in ipairs(aw.diagnose()) do if row.id == id then return row end end
    error('missing diagnostic for '..id)
end
local function blocked(id)
    local ok, why = aw.check(id)
    assert(ok == false and type(why) == 'string' and #why > 0, id)
    local row = diagnostic(id)
    assert(not row.ok and #row.errors > 0, id)
    if loaded() then rejects(aw.mod, id, 1) end
end
local function declare_from(path, id, spec)
    local chunk = assert(load('aw.register(...)', '@'..path, 't', {aw=aw}))
    chunk(id, spec)
end

-- Module discovery at the title screen may encounter consumers before providers.
assert(aw.check('anvilweave', '>=0.3.0'))
assert(not aw.check('anvilweave', '<0.3.0'))
assert(not aw.check('unknown'))
-- API 1 is distinct from the library release. Honor declared upper bounds.
assert(aw.API == 1 and aw.check('anvilweave', '^1.0.0'))
aw.register('wide', {version='0.5.0', requires={anvilweave='>=0.5.0 <2.0.0'}})
aw.register('pinned', {version='0.5.0', requires={anvilweave='>=0.5.0 <1.0.0'}})
aw.register('stable', {version='1.0.0', requires={anvilweave='^1.0.0'}, conflicts={anvilweave='^0.5.0'}})
assert(aw.check('wide') and aw.check('stable'))
blocked('pinned')
aw.register('pinned', {version='1.0.0', requires={anvilweave='^1.0.0'}})
assert(aw.check('pinned'))
local spec = {version='1.0.0', requires={engine='^2.0.0'}}
aw.register('bridge', spec)
aw.register('consumer', {version='1.0.0', requires={bridge='*'}})
spec.requires.engine = '*'
blocked('bridge')
blocked('consumer')
local bridge = diagnostic('bridge')
assert(bridge.requires.engine=='^2.0.0' and not next(bridge.optional))
bridge.requires.engine = '*'
assert(diagnostic('bridge').requires.engine=='^2.0.0')
local first = {}
site = first
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
blocked('bridge')
aw.register('engine', {version='1.9.9'})
blocked('bridge')
blocked('consumer')
aw.register('engine', {version='2.1.0'})
assert(aw.check('bridge') and aw.check('consumer') and aw.mod('consumer', 1))
local row = diagnostic('engine')
row.ok, row.errors[1], row.version = false, 'tampered', '0.0.1'
assert(aw.check('engine', '2.1.0') and #diagnostic('engine').errors == 0)

aw.register('extra', {version='1.0.0', optional={engine='^1.0.0'}})
assert(aw.check('extra') and #diagnostic('extra').warnings > 0 and aw.mod('extra', 1))
assert(diagnostic('extra').optional.engine=='^1.0.0')
aw.register('loop_a', {version='1.0.0', requires={loop_b='*'}})
aw.register('loop_b', {version='1.0.0', requires={loop_c='*'}})
aw.register('loop_c', {version='1.0.0', requires={loop_a='*'}})
aw.register('downstream', {version='1.0.0', requires={loop_a='*'}})
for _, id in ipairs({'loop_a','loop_b','loop_c','downstream'}) do blocked(id) end
aw.register('loop_c', {version='1.0.1'})
assert(aw.check('downstream'))

-- An incompatible declaration revokes live clients and their dependents,
-- leaving unrelated legacy timers and listeners intact.
local engine, consumer, legacy = aw.mod('engine', 1), aw.mod('consumer', 1), aw.mod('legacy', 1)
local calls = 0
for _, client in ipairs({engine, consumer, legacy}) do
    client:every('same', 1, 'ticks', function() end)
    client:on('map.paused', 'same', function() calls = calls + 1 end)
end
aw.register('rival', {version='1.0.0', conflicts={engine='<2.0.0'}})
assert(aw.check('rival') and timers[1] and timers[2] and timers[3])
aw.register('rival', {version='1.0.1', conflicts={engine='^2.0.0'}})
blocked('rival')
assert(diagnostic('rival').conflicts.engine=='^2.0.0')
blocked('engine')
blocked('consumer')
assert(not timers[1] and not timers[2] and timers[3])
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(calls == 1)
rejects(engine.set, engine, 'x', 1)
rejects(consumer.get, consumer, 'x')
legacy:set('x', 12)
assert(legacy:get('x') == 12)
aw.register('rival', {version='1.0.2'})
assert(aw.check('consumer') and aw.mod('consumer', 1) ~= consumer)
rejects(consumer.set, consumer, 'x', 1)

for _, id in ipairs({'overlay_a', 'overlay_b'}) do
    aw.register(id, {version='1.0.0', exclusive={'ui.panel'}})
end
blocked('overlay_a')
blocked('overlay_b')
local overlay = diagnostic('overlay_a')
assert(overlay.exclusive[1]=='ui.panel')
overlay.exclusive[1] = 'changed'
assert(diagnostic('overlay_a').exclusive[1]=='ui.panel')
declare_from('mods/one.lua', 'shared', {version='1.0.0'})
declare_from('mods/one.lua', 'shared', {version='1.0.1'})
assert(aw.check('shared', '1.0.1'))
declare_from('mods/two.lua', 'shared', {version='1.0.1'})
blocked('shared')
assert(not aw.unregister('shared'), 'cannot unregister a different source')
assert(load('assert(aw.unregister("shared"))', '@mods/two.lua', 't', {aw=aw, assert=assert}))()
assert(aw.check('shared', '1.0.1'))
local protected = {pcall=pcall, assert=assert, aw=aw}
for _,path in ipairs({'one','two'}) do
    assert(load('assert(pcall(aw.register, "protected_id", {version="1.2.3"}))',
        '@mods/'..path..'.lua', 't', protected))()
end
blocked('protected_id')

-- A malformed manifest must not fall through to legacy access.
rejects(function() aw.register('broken', {version='1.2'}) end)
blocked('broken')
for _, key in ipairs({'requires','optional','conflicts','exclusive','configKeys'}) do
    assert(not next(diagnostic('broken')[key]))
end
aw.register('broken', {version='1.2.0'})
assert(aw.check('broken'))
local fixed = aw.mod('broken', 1)
assert(aw.unregister('broken') and not aw.check('broken'))
rejects(fixed.set, fixed, 'x', 1)

-- Settings are isolated by client, fortress and storage namespace.
local fields = {enabled={default=true}, bonus={default=5, min=0, max=10, integer=true}}
aw.register('config_blocked', {version='1.0.0', config=fields, requires={missing='*'},
    configVersion=2, migrations={[2]=function(v) return v end}})
local blocked_config = diagnostic('config_blocked')
assert(not blocked_config.ok and table.concat(blocked_config.configKeys, ',')=='bonus,enabled')
assert(blocked_config.migrations==nil and blocked_config.config==nil)
blocked_config.configKeys[1] = 'changed'
assert(diagnostic('config_blocked').configKeys[1]=='bonus')
aw.register('prefs_a', {version='1.0.0', config=fields})
aw.register('prefs_b', {version='1.0.0', config=fields})
local a, b = aw.mod('prefs_a', 1), aw.mod('prefs_b', 1)
a:set('bonus', 99)
a:configure({enabled=false, bonus=8})
assert(a:config('enabled') == false and a:config('bonus') == 8 and a:get('bonus') == 99)
assert(b:config('enabled') == true and b:config('bonus') == 5)
rejects(a.configure, a, {enabled=true, bonus=20})
assert(a:config('enabled') == false and a:config('bonus') == 8)
a:resetConfig('bonus')
assert(a:config('bonus') == 5 and a:config('enabled') == false)
local function switch(next_site)
    site = nil
    dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
    dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
    site = next_site
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
end
declare_from('mods/map/scripts_modactive/only.lua', 'map_only', {version='1.0.0'})
aw.register('permanent', {version='1.0.0', requires={map_only='*'}})
assert(aw.check('permanent'))
-- A world-only conflict from a relative Windows path must not leak to the next world.
declare_from('scripts_modactive\\rival.lua', 'map_rival', {version='1.0.0', conflicts={stable='*'}})
blocked('stable')
blocked('map_rival')
switch({})
assert(not aw.check('map_only'))
assert(not aw.check('map_rival') and aw.check('stable'))
blocked('permanent')
assert(not next(timers) and aw.mod('prefs_a', 1):config('enabled') == true)
rejects(a.config, a, 'enabled')
switch(first)
assert(aw.mod('prefs_a', 1):config('enabled') == false)
print('AnvilWeave registry tests passed')
