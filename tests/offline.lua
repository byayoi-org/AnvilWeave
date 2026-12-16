-- From the project root: lua tests/offline.lua (Lua 5.3, no game required).
local loaded, fortress = false, true
local store, errors, timers, modules = {}, {}, {}, {}
local serial = 0
SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1, 2, 3, 4
local events = {
    onUnitDeath = {}, onJobCompleted = {},
    eventType = {UNIT_DEATH=1, JOB_COMPLETED=2},
    enableEvent = function(kind) assert(kind == 1 or kind == 2) end,
}
package.loaded['plugins.eventful'] = events
dfhack = {
    onStateChange = {},
    isMapLoaded = function() return loaded end,
    isSiteLoaded = function() return loaded end,
    world = {isFortressMode = function() return fortress end},
    printerr = function(msg) errors[#errors+1] = msg end,
    persistent = {
        getSiteData = function(key, default) return store[key] or default end,
        saveSiteData = function(key, value) store[key] = value end,
        deleteSiteData = function(key) store[key] = nil end,
    },
    timeout = function(delay, unit, fn)
        assert(delay > 0 and unit == 'ticks')
        serial = serial + 1
        timers[serial] = fn
        return serial
    end,
    timeout_active = function(id, ...)
        local old = timers[id]
        if old and select('#', ...) > 0 then timers[id] = ... end
        return old
    end,
}

function reqscript(name)
    if not modules[name] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        local path = 'mod/anvilweave/scripts_modinstalled/'..name..'.lua'
        assert(loadfile(path, 't', env))()
        modules[name] = env
    end
    return modules[name]
end

local function rejects(fn, ...)
    assert(not pcall(fn, ...), 'expected rejection')
end

-- Simulate one DFHack timeout. A repeating task must explicitly reschedule.
local function fire(id)
    local fn = assert(timers[id], 'no pending timer '..id)
    timers[id] = nil
    fn()
end

local aw = reqscript('anvilweave')
rejects(aw.mod, 'a', 1)
loaded, fortress = true, false
rejects(aw.mod, 'a', 1)
fortress = true
rejects(aw.mod, 'a/b', 1)
rejects(aw.mod, 'a', 2)
local a, b = aw.mod('mod-a', 1), aw.mod('mod-b', 1)
assert(a:get('flag', 42) == 42)
a:set('flag', false)
b:set('flag', {points={1,2}})
assert(a:get('flag', true) == false and b:get('flag').points[2] == 2)
a:set('temp', 1)
a:delete('temp')
assert(a:get('temp', 2) == 2)
local cycle = {}
cycle.self = cycle
for _,bad in ipairs({cycle, math.huge, {[2]=1}, {1, x=2}, print}) do
    rejects(a.set, a, 'flag', bad)
end
assert(a:get('flag', true) == false)

local seen, jobs, pauses = {}, 0, 0
local function record(id) seen[#seen+1] = id end
a:on('unit.death', 'same', function() record('old') end)
a:on('unit.death', 'same', function() error('intentional event failure') end)
b:on('unit.death', 'same', record)
events.onUnitDeath.anvilweave(17)
assert(#seen == 1 and seen[1] == 17 and #errors == 1)
assert(b:off('unit.death', 'same'))
assert(not events.onUnitDeath.anvilweave, 'failed listener remained registered')
a:on('job.completed', 'work', function() jobs = jobs + 1 end)
events.onJobCompleted.anvilweave({completion_timer=2})
assert(jobs == 0)
events.onJobCompleted.anvilweave({completion_timer=0})
assert(jobs == 1)
b:on('map.paused', 'pause', function() pauses = pauses + 1 end)
-- A replacement during dispatch first runs on the next notification.
local resumed = 0
a:on('map.unpaused', 'first', function()
    a:off('map.unpaused', 'first')
    b:on('map.unpaused', 'second', function() resumed = resumed + 1 end)
end)
b:on('map.unpaused', 'second', function() resumed = -1 end)
dfhack.onStateChange.anvilweave(SC_UNPAUSED)
assert(resumed == 0 and pauses == 0)
dfhack.onStateChange.anvilweave(SC_UNPAUSED)
assert(resumed == 1)
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(pauses == 1)

local calls = 0
local function count() calls = calls + 1 end
rejects(a.after, a, 'timer', 0, 'ticks', count)
rejects(a.after, a, 'timer', 1, 'frame', count)
a:every('timer', 2, 'ticks', count)
assert(calls == 0)
fire(serial)
assert(calls == 1 and timers[serial])
local old = serial
a:every('timer', 2, 'ticks', function()
    a:after('timer', 1, 'ticks', count)
end)
assert(not timers[old])
fire(serial)
fire(serial)
assert(calls == 2 and not next(timers), 'replaced timer rescheduled itself')
local before = #errors
a:every('timer', 1, 'ticks', function() error('intentional timer failure') end)
fire(serial)
assert(#errors == before + 1 and not next(timers))
a:after('timer', 1, 'ticks', count)
a:cancel('timer')
assert(not next(timers))
a:after('timer', 1, 'ticks', count)
b:after('timer', 1, 'ticks', count)
a:clear()
fire(serial)
assert(calls == 3 and not next(timers))
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(pauses == 2)
assert(not events.onJobCompleted.anvilweave)

-- Failure to re-arm a repeating timer is observable and retires its key.
local timeout=dfhack.timeout
for _,fails in ipairs({function() return nil end,function() error('timer backend failed') end}) do
    local n=#errors
    b:every('repeat_test',1,'ticks',count)
    dfhack.timeout=fails
    fire(serial)
    dfhack.timeout=timeout
    assert(#errors==n+1 and errors[#errors]:find('timer/repeat_test'))
    assert(not b:cancel('repeat_test') and not next(timers))
end

-- A script edit reuses the DFHack script environment. Only our own hooks retire.
local runtime = reqscript('internal/anvilweave/runtime')
events.onUnitDeath.other = record
b:on('unit.death', 'same', record)
b:every('pending', 1, 'ticks', count)
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/runtime.lua', 't', runtime))()
assert(not next(timers) and not events.onUnitDeath.anvilweave and events.onUnitDeath.other == record)
rejects(b.get, b, 'flag')
b = aw.mod('mod-b', 1)
b:on('unit.death', 'same', record)
b:every('pending', 1, 'ticks', count)
loaded = false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(timers) and not events.onUnitDeath.anvilweave)
loaded = true
rejects(b.set, b, 'flag', 0)
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(pauses == 2)
assert(aw.mod('mod-a', 1):get('flag', true) == false)
assert(aw.mod('mod-b', 1):get('flag').points[2] == 2)
local reloaded = aw.mod('mod-a', 1)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
rejects(reloaded.delete, reloaded, 'flag')
print('AnvilWeave offline tests passed')
