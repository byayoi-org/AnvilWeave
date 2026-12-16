-- From the project root: lua tests/attributes.lua (Lua 5.3).
local function copy(value)
    if type(value) ~= 'table' then return value end
    local result = {}
    for k,v in pairs(value) do result[k] = copy(v) end
    return result
end

local loaded, failSave, serial = false, false, 0
local store, timers, modules, errors = {}, {}, {}, {}
local unit = {
    id=7, race=0, hist_figure_id=12, birth_year=78, birth_time=234,
    body={physical_attrs={[0]={value=1000, max_value=2000, improve_counter=99}}},
    status={current_soul={mental_attrs={[0]={value=800, max_value=1600}}}},
}
SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 2, 3, 1, 7, 8
df = {
    global={cur_year=100, cur_year_tick=403138},
    physical_attribute_type={[0]='STRENGTH', STRENGTH=0},
    mental_attribute_type={[0]='FOCUS', FOCUS=0},
    unit={find=function(id) if loaded and id == unit.id then return unit end end},
}
local function now() return df.global.cur_year * 403200 + df.global.cur_year_tick end
local function isLoaded() return loaded end
dfhack = {
    onStateChange={}, isSiteLoaded=isLoaded, isMapLoaded=isLoaded, world={isFortressMode=isLoaded},
    printerr=function(msg) errors[#errors+1] = msg end,
    gui={getSelectedUnit=function() return unit end},
    units={
        getCitizens=function(exclude) assert(exclude); return {unit} end,
        isAlive=function(u) return not u.dead end,
        isActive=function(u) return not u.inactive end,
        getPhysicalAttrValue=function(u,i) return u.body.physical_attrs[i].value - 10 end,
        getMentalAttrValue=function(u,i) return u.status.current_soul.mental_attrs[i].value - 20 end,
    },
    persistent={
        getSiteData=function(k,default) assert(loaded); return copy(store[k]) or default end,
        saveSiteData=function(k,v) assert(loaded and not failSave); store[k] = copy(v) end,
        deleteSiteData=function(k) assert(loaded); store[k] = nil end,
    },
    timeout=function(n,mode,fn)
        assert(loaded and mode == 'ticks' and n > 0)
        serial = serial + 1
        timers[serial] = {at=now()+n, fn=fn}
        return serial
    end,
    timeout_active=function(id,fn) assert(fn == nil); timers[id] = nil end,
}
local function advance(n)
    local target = now() + n
    while true do
        local id, time = nil, target
        for i,t in pairs(timers) do if t.at <= time then id,time = i,t.at end end
        df.global.cur_year,df.global.cur_year_tick = time // 403200,time % 403200
        if not id then return end
        local timer = timers[id]
        timers[id] = nil
        timer.fn()
    end
end
function reqscript(name)
    if not modules[name] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name] = env
    end
    return modules[name]
end
local function rejects(fn,...)
    assert(type(fn)=='function' and not pcall(fn,...), 'expected rejection')
end
local function map(state)
    loaded = state
    dfhack.onStateChange.anvilweave(state and SC_MAP_LOADED or SC_MAP_UNLOADED)
end

local aw = reqscript('anvilweave')
local effects = reqscript('internal/anvilweave/effects')
map(true)
assert(#effects.snapshot()==0)
local a,b = aw.mod('alpha',1),aw.mod('beta',1)
local raw = unit.body.physical_attrs[0]
assert(a:unit(7)==unit and a:selected()==unit and a:citizens()[1]==unit)
local preview = a:preview(7,'strength','x',{add=200,mul=1.5,duration='3d'})
assert(preview.base==1000 and preview.value==1800 and preview.max==2000)
assert(preview.sources[1].expires==now()+3600 and raw.value==1000 and not next(store))
rejects(a.buff,a,99,'strength','x',{add=1})
rejects(a.stat,a,7,'bogus')
for _,opts in ipairs({{}, {add=0.5}, {mul=math.huge}, {mul=-1}, {add=1,duration='0d'}, {add=1,typo=2}}) do
    rejects(a.buff,a,7,'strength','x',opts)
end
failSave = true
rejects(a.buff,a,7,'strength','x',{add=10})
failSave = false
assert(raw.value==1000 and #a:stat(7,'strength').sources==0)
rejects(a.buffMany,a,{7,99},'strength','x',{add=100})
rejects(a.buffMany,a,{[1]=7,[3]=7},'strength','x',{add=100})
rejects(a.buff,a,nil,'strength','x',{add=100})
assert(not next(store) and raw.value==1000 and not next(timers))
assert(a:buffMany({},'strength','x',{add=100})==0)
assert(a:buffMany({7,unit,7},'strength','x',{add=100})==1)
assert(raw.value==1100)
assert(a:clearBuffs()==1 and raw.value==1000)

-- Independent clients can reuse a key. Multipliers apply after all additions.
b:buff(7,'strength','x',{mul=1.5})
a:buff(unit,'STRENGTH','x',{add=200})
local s = a:stat(7,'strength')
assert(s.value==1800 and s.effective==1790 and s.base==1000 and #s.sources==2)
local rows = effects.snapshot()
assert(#rows==2 and rows[1].owner=='alpha' and rows[2].owner=='beta')
assert(rows[1].unit_id==7 and rows[1].attr=='STRENGTH' and rows[1].key=='x')
assert(rows[1].add==200 and rows[2].mul==1.5 and rows[2].remaining==nil)
assert(rows[1].base==1000 and rows[1].value==1800 and rows[1].pending==false)
rows[1].add, rows[2].owner = 10000, 'changed'
assert(effects.snapshot()[1].add==200 and effects.snapshot()[2].owner=='beta')
a:clear()
assert(raw.value==1800)
a:buff(7,'strength','x',{add=5000})
assert(raw.value==2000 and raw.max_value==2000)
a:buff(7,'strength','x',{add=-5000})
assert(raw.value==0 and #a:stat(7,'strength').sources==2)
a:clearBuffs()
assert(raw.value==1500 and not a:unbuff(7,'strength','x'))
raw.value = raw.value + 4
failSave = true
assert(effects.snapshot()[1].value==1500 and raw.value==1504)
failSave = false
advance(60)
assert(raw.value==1506 and b:unbuff(7,'strength','x'))
assert(raw.value==1004 and raw.improve_counter==99 and not next(timers))

-- Refresh before expiry, cross a year boundary and reload the modified value.
a:set('flag',false)
a:buff(7,'strength','x',{add=10,duration='2t'})
advance(1)
a:buff(7,'strength','x',{add=15,duration='3t'})
advance(1)
assert(raw.value==1019 and df.global.cur_year_tick==0)
local savedUnit,savedData = copy(unit),copy(store)
map(false)
assert(not next(timers))
unit,store = savedUnit,savedData
raw = unit.body.physical_attrs[0]
map(true)
rejects(a.stat,a,7,'strength')
a = aw.mod('alpha',1)
assert(a:get('flag',true)==false and a:stat(7,'strength').base==1004)
assert(effects.snapshot()[1].remaining==2)
advance(1)
assert(raw.value==1019 and effects.snapshot()[1].remaining==1)
advance(1)
assert(raw.value==1004 and not next(timers) and #effects.snapshot()==0)

-- A temporarily missing soul defers restoration until it returns.
local soul = unit.status.current_soul
a:buff(7,'focus','x',{add=100,duration='2t'})
assert(a:stat(7,'focus').effective==880)
unit.status.current_soul = nil
rejects(a.stat,a,7,'focus')
advance(2)
local pending = effects.snapshot()
assert(#pending==1 and pending[1].unit_id==7 and pending[1].attr=='FOCUS')
assert(pending[1].pending and not pending[1].owner and pending[1].base==800 and pending[1].value==900)
unit.status.current_soul = soul
advance(60)
assert(soul.mental_attrs[0].value==800 and not next(timers) and #errors==0 and #effects.snapshot()==0)

-- If only one source expires while the soul is away, the untouched field
-- still contains BOTH sources when the soul returns.
b = aw.mod('beta',1)
b:buff(7,'focus','shift',{add=25})
a:buff(7,'focus','festival',{add=100,duration='2t'})
unit.status.current_soul = nil
advance(2)
assert(soul.mental_attrs[0].value==925 and #effects.snapshot()==1)
unit.status.current_soul = soul
advance(60)
assert(soul.mental_attrs[0].value==825, 'expired source still applied after soul returned')
assert(b:unbuff(7,'focus','shift') and soul.mental_attrs[0].value==800)

-- A v0.5 journal can already contain a partially pruned row after saving
-- during a transformation. Do not touch the transformed unit on load.
local journal = 'anvilweave/effects-v1'
a:buff(7,'strength','day',{add=250})
b:buff(7,'strength','night',{mul=1.5})
assert(raw.value==1881)
unit.race = 5
assert(a:unbuff(7,'strength','day'))
assert(raw.value==1881)
map(false)
store[journal]['7:STRENGTH'] = {
    id=7, attr='STRENGTH', year=78, tick=234, race=0, hf=12, base=1004, last=1881,
    cap=2000, mods={['beta/night']={add=0,mul=1.5}},
}
map(true)
a,b = aw.mod('alpha',1),aw.mod('beta',1)
assert(raw.value==1881)
unit.race = 0
advance(60)
assert(raw.value==1506 and #effects.snapshot()==1, 'stale v0.5 modifiers after load')
assert(b:unbuff(7,'strength','night') and raw.value==1004 and not next(timers))

-- Repeated updates to one attribute must not keep postponing another
-- attribute's reconciliation forever.
b:buff(7,'strength','shift',{mul=1.5})
raw.value = raw.value + 4
for _=1,6 do
    advance(10)
    a:buff(7,'focus','festival',{add=20})
end
assert(raw.value==1512, 'busy clients starved periodic reconciliation')
assert(b:clearBuffs()==1 and raw.value==1008)
assert(a:clearBuffs()==1 and soul.mental_attrs[0].value==800 and not next(timers))

-- A reload of only the effects module should not orphan its timer.
a:buff(7,'strength','day',{add=100,duration='2t'})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/effects.lua','t',effects))()
advance(2)
assert(raw.value==1008 and not next(timers), 'lost expiration during effects module reload')

-- Corrupt identity metadata is not evidence of a replacement unit. Preserve
-- the journal and field for recovery instead of dropping the record.
a:buff(7,'strength','day',{add=30,duration='20t'})
effects.stop()
local saved = store[journal]['7:STRENGTH']
for _, key in ipairs({'year','tick','race','hf','cap'}) do
    local num = saved[key]
    saved[key] = tostring(num)
    rejects(effects.start)
    assert(store[journal]['7:STRENGTH']==saved and raw.value==1038 and not next(timers))
    saved[key] = num
end
saved.mods['alpha/day'].expires = tostring(now()+20)
map(false)
map(true)
a = aw.mod('alpha',1)
assert(#errors==1 and errors[1]:find('invalid saved modifier'))
assert(a:get('flag',true)==false and not next(timers))
rejects(a.buff,a,7,'strength','day',{add=5})
assert(raw.value==1038 and store[journal]['7:STRENGTH']==saved)
saved.mods['alpha/day'].expires = now()+20
effects.start()
assert(a:clearBuffs()==1 and raw.value==1008 and not next(timers))

-- Same numeric ID, different historical figure. Do not write to the new unit.
a:buff(7,'strength','x',{add=100,duration='1t'})
unit.hist_figure_id,raw.value = 42,850
advance(1)
assert(raw.value==850 and #errors==2 and errors[2]:find('identity changed') and not next(timers))
print('AnvilWeave attribute tests passed')

-- A failed timer reservation must not commit a journal or touch the unit.
local alloc=dfhack.timeout
local save,delete=dfhack.persistent.saveSiteData,dfhack.persistent.deleteSiteData
local base=raw.value
dfhack.timeout=function() return nil end
rejects(a.buff,a,7,'strength','new',{add=9,duration='2t'})
assert(not next(timers) and raw.value==base and not store[journal])
dfhack.timeout=alloc
a:buff(7,'strength','old',{add=5,duration='18t'})
local id,old=next(timers)
dfhack.timeout=function() error('no timer available') end
rejects(a.buff,a,7,'strength','other',{add=9,duration='2t'})
assert(timers[id]==old and raw.value==base+5)
dfhack.timeout=alloc
dfhack.persistent.saveSiteData=function() return false end
rejects(a.buff,a,7,'strength','old',{add=99,duration='1t'})
assert(timers[id]==old and not next(timers,id) and raw.value==base+5)
dfhack.persistent.saveSiteData=save
dfhack.persistent.deleteSiteData=function() return false end
rejects(a.clearBuffs,a)
assert(raw.value==base+5 and store[journal] and timers[id]==old)
dfhack.persistent.deleteSiteData=delete
advance(18)
assert(raw.value==base and not next(timers))

-- A late callback from another map cannot start a second reconciliation.
map(false)
map(true)
a=aw.mod('alpha',1)
a:buff(7,'strength','new',{add=8,duration='1t'})
local current=next(timers)
old.fn()
assert(next(timers)==current and not next(timers,current))
advance(1)
assert(raw.value==base and not next(timers))

-- A running timer can also lose its next allocation. Pause/unpause retries
-- reconciliation for the existing journal even after the effect expired.
a:buff(7,'strength','running',{add=7,duration='65t'})
dfhack.timeout=function() return nil end
advance(60)
assert(not next(timers) and raw.value==base+7 and errors[#errors]:find('reconciliation pending'))
dfhack.timeout=alloc
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(next(timers))
advance(5)
assert(raw.value==base and not next(timers))
a:buff(7,'strength','overdue',{add=13,duration='1t'})
map(false)
dfhack.timeout=function() error('host temporarily unavailable') end
map(true)
advance(3)
dfhack.timeout=alloc
dfhack.onStateChange.anvilweave(SC_UNPAUSED)
assert(raw.value==base and not next(timers) and not store[journal])

-- The JSON helper returns the default for false/null. A raw value at the
-- same path means invalid data, even when the decoded result is nil.
local getter=dfhack.persistent.getSiteData
for _,payload in ipairs{'false','null','invalid'} do
    map(false)
    dfhack.persistent.getSiteDataString=function(k) if k==journal then return payload end end
    dfhack.persistent.getSiteData=function(k,default)
        if k==journal and payload=='invalid' then error('malformed JSON') end
        return getter(k,default)
    end
    local n=#errors
    map(true)
    local m=aw.mod('other',1)
    assert(#errors==n+1 and m:get('independent',72)==72)
    rejects(m.buff,m,7,'strength','no',{add=99})
    assert(raw.value==base and not store[journal] and not next(timers))
end
dfhack.persistent.getSiteData,dfhack.persistent.getSiteDataString=getter,nil
map(false)
map(true)
assert(#effects.snapshot()==0)
print('PASS attribute journal protection, timer rollback, late callbacks and recovery')
