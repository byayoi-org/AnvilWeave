-- From the project root: lua tests/settings.lua (Lua 5.3).
local site, writes, fail = nil, 0, false
-- Deliberately keep references to prove the library isolates stored snapshots.
local env = setmetatable({dfhack_flags={module=true}, dfhack={
    isSiteLoaded=function() return site ~= nil end,
    persistent={
        getSiteData=function(key) return site[key] end,
        saveSiteData=function(key, value)
            assert(not fail, 'simulated save error')
            site[key], writes = value, writes+1
        end,
    },
}}, {__index=_G})
function env.reqscript(key)
    assert(key=='internal/anvilweave/storage' or key=='internal/anvilweave/host-site'
        or key=='internal/anvilweave/synchronous')
    local storage=setmetatable({},{__index=env})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',storage))()
    return storage
end
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/settings.lua', 't', env))()
local function rejects(fn, ...)
    assert(type(fn) == 'function' and not pcall(fn, ...), 'expected rejection')
end

local schema = {
    bonus={default=100, min=0, max=500, integer=true},
    enabled={default=true},
    mode={default='a', choices={'a','b'}},
    weight={default=0.5, min=0},
}
local spec = {config=schema}
env.validate(spec)
env.validate({})
rejects(env.get, 'demo', spec)
rejects(env.import, 'demo', spec, {})
for _,bad in ipairs({
    {configVersion=0}, {configVersion=false}, {configVersion=1.5}, {configVersion='1'},
    {config='no'}, {config={['x/y']={default=true}}}, {migrations={[2]=print}},
    {configVersion=2, migrations={[2]=false}},
}) do rejects(env.validate, bad) end
for _,bad in ipairs({
    {}, {default={}}, {default=math.huge}, {default=0/0}, {default=2, typo=1},
    {default=0.5,integer=true}, {default=2, min=3}, {default=true, min=0},
    {default=1, max=math.huge}, {default=1, integer=1}, {default='a', choices={'b'}},
    {default=1,choices={1,1}}, {default=1,choices={1,true}}, {default=1,choices={}},
    {default=1,choices={[1]=1,[3]=2}},
    {default=1,label=' '}, {default=1,help='line\nbreak'}, {default=2,step=1},
    {default=0,min=0,max=1,step=0}, {default=0,min=0,max=1,step=2},
    {default=0,min=0,max=1,step=.5,integer=true},
    {default=0,min=0,max=1,step=.1,choices={0,1}},
    {default=0,min=0,max=1,step=math.huge}, {default=0,min=0,max=1,step=0/0},
}) do rejects(env.validate, {config={x=bad}}) end

local range={default=0,min=-2,max=2,step=.25,label='Speed',help='Relative adjustment'}
env.validate{config={adjustment=range}}
assert(env.sliderValue(range,-1)==-2 and env.sliderValue(range,1.5)==2)
assert(env.sliderValue(range,.53)==0 and env.sliderValue(range,.54)==.25)
assert(env.checkValue('adjustment',range,.27)==.27)
assert(not env.range{default=1,min=1,max=1,integer=true})
assert(not env.range{default=1,min=0,max=2,choices={0,1,2}})
assert(not env.range{default=2,min=1,max=3})
for i=0,1000 do
    local n=env.sliderValue(schema.bonus,i/1000)
    assert(math.tointeger(n) and n>=0 and n<=500)
end

site = {}
local key = 'anvilweave.settings/demo'
assert(env.get('demo', spec, 'enabled') and writes == 0)
local patch = {enabled=false, bonus=0, mode='b', weight=1.25}
local saved = env.update('demo', spec, patch)
assert(saved.enabled == false and saved.bonus == 0 and writes == 1)
saved.mode = 'a'
assert(patch.mode == 'b' and schema.mode.default == 'a')
assert(env.get('demo', spec, 'mode') == 'b' and env.get('demo', spec, 'enabled') == false)
assert(env.get('other', spec, 'enabled') == true)
local first = site
site = {}
assert(env.get('demo', spec, 'bonus') == 100)
site = first
assert(env.get('demo', spec, 'bonus') == 0)

for _,bad in ipairs({
    {enabled=true,bonus=501}, {bonus=-1}, {bonus=1.5}, {mode='c'}, {enabled=0},
    {bonus='1'}, {weight=0/0}, {weight=math.huge}, {mode=false}, {extra=true}, false,
}) do rejects(env.update, 'demo', spec, bad) end
rejects(env.get, 'demo', spec, 'bogus')
rejects(env.reset, 'demo', spec, 'bogus')
fail = true
rejects(env.update, 'demo', spec, {mode='a'})
fail = false
assert(writes == 1 and site[key].values.enabled == false and site[key].values.mode == 'b')
local partial = env.reset('demo', spec, 'bonus')
assert(partial.bonus == 100 and partial.enabled == false and partial.weight == 1.25)
assert(env.reset('demo', spec).mode == 'a' and writes == 3)

-- Failed migration chains and invalid post-migration patches keep v1 intact.
local old = site[key]
local nextSpec = {config={points={default=1,integer=true},flag={default=false}},
    configVersion=3, migrations={
        [2]=function(v) v.bonus = v.bonus+1; return {score=v.bonus} end,
    }}
env.validate(nextSpec)
rejects(env.get, 'demo', nextSpec)
for _,fn in ipairs({
    function() error('intentional failure') end,
    function() return nil end,
    function(v) return v end,
    function() return {points=1.5} end,
}) do
    nextSpec.migrations[3] = fn
    rejects(env.get, 'demo', nextSpec)
end
nextSpec.migrations[3] = function(v) return {points=v.score*2} end
rejects(env.update, 'demo', nextSpec, {flag=1})
fail = true
rejects(env.get, 'demo', nextSpec)
fail = false
assert(site[key] == old and old.version == 1 and old.values.bonus == 100 and writes == 3)
-- A callback that touches the same record must not write through a failed migration.
nextSpec.migrations[3] = function()
    env.update('demo', spec, {enabled=false})
    error('nested update unexpectedly succeeded')
end
rejects(env.get, 'demo', nextSpec)
assert(site[key] == old and writes == 3, 'migration leaked a nested write')
nextSpec.migrations[3] = function(v) return {points=v.score*2} end
local result = env.get('demo', nextSpec)
assert(result.points == 202 and result.flag == false and writes == 4)
assert(site[key].version == 3 and env.get('demo', nextSpec, 'points') == 202 and writes == 4)
rejects(env.get, 'demo', spec)
rejects(env.update, 'demo', spec, {enabled=true})
rejects(env.reset, 'demo', spec)
assert(writes == 4 and site[key].values.points == 202)

-- The guard must be per ID. A patch can be captured by the callback and
-- changed after validation. Only the original values count.
local pending = {flag=true}
local other = 'anvilweave.settings/other'
site[other] = old
nextSpec.migrations[3] = function(v)
    assert(env.get('demo', nextSpec, 'points') == 202)
    pending.flag = 123
    return {points=v.score*2}
end
local updated = env.update('other', nextSpec, pending)
assert(updated.flag == true and site[other].values.flag == true and writes == 5)
assert(updated.points == 202 and env.get('other', nextSpec, 'points') == 202 and writes == 5)

-- Legacy settings are a one-time seed per site. Reading defaults alone does
-- not consume that opportunity. Validation, load and save errors allow retry.
site, writes = {}, 0
assert(env.get('demo', spec, 'bonus')==100 and not site[key])
for _, invalid in ipairs({false, {bonus=501}, {bonus=1.5}, {enabled=0}, {bonus=0, mode='c'},
        {weight=math.huge}, {unknown=true}, {mode={}}, setmetatable({}, {})}) do
    rejects(env.import, 'demo', spec, invalid)
end
rejects(env.import, 'demo', spec, nil)
local original = {enabled=false, bonus=0, mode='b'}
fail = true
rejects(env.import, 'demo', spec, original)
fail = false
assert(writes==0 and not site[key] and original.weight==nil)
local imported, values = env.import('demo', spec, original)
assert(imported and values.weight==0.5 and values.enabled==false and values.bonus==0)
assert(writes==1 and site[key].version==1 and not site[other])
values.bonus, original.enabled = 100, true
assert(site[key].values.bonus==0 and site[key].values.enabled==false)
env.update('demo', spec, {bonus=14})
local record = site[key]
-- A stale external file no longer needs to satisfy today's schema.
imported, values = env.import('demo', spec, {retired=42})
assert(not imported and values.bonus==14 and values.enabled==false and writes==2)
values.bonus = 200
assert(site[key]==record and record.values.bonus==14)
env.reset('demo', spec)
imported, values = env.import('demo', spec, {bonus=1})
assert(not imported and values.bonus==100 and writes==3)

-- Import does not replace existing older settings, even for a new schema.
record = site[key]
nextSpec.migrations[3] = function() return env.import('demo', nextSpec, {points=5}) end
local ok, message = pcall(env.import, 'demo', nextSpec, {points=10})
assert(not ok and tostring(message):find('recursive config access',1,true))
nextSpec.migrations[3] = function(v) return {points=v.score*2} end
imported, values = env.import('demo', nextSpec, {points=11})
assert(not imported and values.points==202 and site[key]==record and writes==3)
assert(env.get('demo', nextSpec, 'points')==202 and writes==4)
rejects(env.import, 'demo', spec, {bonus=0})
assert(writes==4)

-- A different site can import directly into the current version. A broken
-- record, including JSON false hidden by DFHack's default, must survive.
site, writes = {}, 0
site[key] = {version=3, values={points='bad'}}
rejects(env.import, 'demo', nextSpec, {points=5})
site[key] = nil
env.dfhack.persistent.getSiteDataString = function(path) assert(path==key) return 'false' end
rejects(env.import, 'demo', nextSpec, {points=5})
env.dfhack.persistent.getSiteDataString = function(path) assert(path==key) return nil end
assert(not site[key] and writes==0)
imported, values = env.import('demo', nextSpec, {points=9})
assert(imported and values.points==9 and values.flag==false)
assert(writes==1 and site[key].version==3)
print('AnvilWeave settings tests passed')
