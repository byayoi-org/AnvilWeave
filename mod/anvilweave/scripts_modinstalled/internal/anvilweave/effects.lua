-- Persistent per-fortress modifiers. Never keep unit pointers between calls.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local host_site=reqscript('internal/anvilweave/host-site')

local stats = reqscript('internal/anvilweave/stats')
local reloading = rawget(_ENV, 'stop') ~= nil
if reloading then stop() end
local storage = 'anvilweave/effects-v1'
local rows, timer
local refresh

local function index(id, attr)
    return tostring(id)..':'..attr
end

local function same_unit(row, unit)
    return host_units.birth_year(unit) == row.year and host_units.birth_time(unit) == row.tick
        and host_units.figure_id(unit) == row.hf
end

local function copy(t)
    local result = {}
    for k,v in pairs(t) do result[k] = v end
    return result
end

local function integer(value)
    return type(value) == 'number' and math.tointeger(value) ~= nil
end

local function check_saved(records)
    assert(type(records) == 'table', 'invalid AnvilWeave journal')
    for key, row in pairs(records) do
        -- Malformed identity fields must not be treated as a different unit:
        -- refresh would otherwise discard the only restoration record.
        assert(type(row)=='table' and integer(row.id) and stats.token(row.attr)==row.attr
            and index(stats.unit_id(row.id), row.attr)==key and type(row.mods)=='table'
            and integer(row.year) and integer(row.tick) and integer(row.race) and integer(row.hf)
            and integer(row.base) and row.base >= 0 and row.base <= 2147483647
            and integer(row.last) and row.last >= 0 and row.last <= 2147483647
            and (row.cap == nil or (integer(row.cap) and row.cap >= math.max(row.base, row.last)
                and row.cap <= 2147483647)), 'invalid saved attribute record: '..tostring(key))
        for name, mod in pairs(row.mods) do
            assert(type(name)=='string' and name:match('^[^/]+/[^/]+$') and type(mod)=='table'
                and mod.add and mod.mul and (mod.expires == nil or integer(mod.expires)),
                'invalid saved modifier: '..tostring(key)..' '..tostring(name))
            stats.effect({add=mod.add, mul=mod.mul}, 0)
        end
        -- Older journals could retain the cached cap after one of several
        -- sources expired while the target was unavailable. Invalidate that
        -- cache so refresh will reconcile the remaining sources on return.
        if row.cap and next(row.mods) and stats.calculate(row.base, row.cap, row.mods).value ~= row.last then
            row.cap = nil
        end
    end
end

-- Stage every write before committing. The previous journal remains intact if
-- serialization fails. No callbacks can interleave in a DFHack Lua call.
local function commit(records, writes)
    assert(host_site.loaded(), 'AnvilWeave: no active site')
    if next(records) then
        assert(host_site.write(storage,records)~=false,'attribute journal write failed')
    else
        assert(host_site.delete(storage)~=false,'attribute journal removal failed')
    end
    rows = records
    for _, w in ipairs(writes) do w.field.value = w.value end
end

local function cancel(token)
    if token then host_time.cancel(token.id) end
end

local function replace(token)
    local old=timer
    timer=token
    if old~=token then cancel(old) end
end

-- Reserve an earlier check without disturbing an existing one. Only the
-- committed token may access the journal, even after a map or script reload.
local schedule
local function reserve(records,added)
    if not next(records) then return nil end
    if timer and (not added or not added.expires or timer.due<=added.expires) then return timer end
    local time=stats.now()
    local delay=60
    for _,row in pairs(records) do
        for _,mod in pairs(row.mods) do
            if mod.expires then delay=math.min(delay,math.max(1,mod.expires-time)) end
        end
    end
    local token={due=time+delay}
    token.id=assert(host_time.after(delay,'ticks',function()
        if timer~=token then return end
        timer=nil
        if not rows or not host_site.loaded() then return end
        local ok,err=pcall(refresh)
        if not ok then dfhack.printerr('[AnvilWeave] buff update failed: '..tostring(err)) end
        schedule()
    end),'AnvilWeave: cannot schedule attribute reconciliation')
    return token
end

-- An existing journal must remain available for inspection and removal even
-- when the host cannot allocate its timer. Retry at a safe state change.
local pending
schedule=function()
    local ok,next_timer=pcall(reserve,rows)
    if not ok then
        if not pending then
            dfhack.printerr('[AnvilWeave] attribute reconciliation pending: '..tostring(next_timer))
        end
        pending=true
        return
    end
    pending=nil
    replace(next_timer)
end

function retry_pending()
    if not pending or not rows or timer or not host_site.loaded() then return end
    local ok,err=pcall(refresh)
    if not ok then dfhack.printerr('[AnvilWeave] buff update failed: '..tostring(err)) end
    schedule()
end

function stop()
    pending,rows=nil,nil
    replace(nil)
end

-- A native change of +N while our bonus is active also changes the baseline
-- by +N. Restoration therefore subtracts only our previously applied delta.
local function baseline(row, field)
    if not row then return field.value end
    return row.base + (field.value - row.last)
end

local function stage(records, writes, key, unit, attr, field, mods)
    local row = records[key]
    local base = baseline(row, field)
    assert(base >= 0 and base <= field.max_value, 'attribute changed outside its normal range')
    local result = stats.calculate(base, field.max_value, mods)
    if result.value ~= field.value then
        writes[#writes+1] = {field=field, value=result.value}
    end
    if next(mods) then
        records[key] = {id=unit.id, attr=attr, year=host_units.birth_year(unit), tick=host_units.birth_time(unit),
            race=unit.race, hf=host_units.figure_id(unit), base=base, last=result.value,
            cap=field.max_value, mods=mods}
    else
        records[key] = nil
    end
    return result
end

local function prune(mods, time, owner, key)
    local changed, removed = nil, 0
    for id, mod in pairs(mods) do
        local match = owner == '*' or (owner and id:match('^([^/]+)/') == owner
            and (not key or id == owner..'/'..key))
        if match or (mod.expires and mod.expires <= time) then
            changed = changed or copy(mods)
            changed[id] = nil
            if match then removed = removed + 1 end
        end
    end
    return changed, removed
end

-- Walk only tracked attributes. A missing unit/soul can return later, so keep a
-- pending restoration record even when the final source has expired.
refresh = function(owner, slot, source)
    if not next(rows) then return 0, 0 end
    local time, records, writes = stats.now(), nil, {}
    local removed, pending = 0, 0
    for key, row in pairs(rows) do
        local mods, count = prune(row.mods, time, (not slot or key == slot) and owner, source)
        removed = removed + count
        local unit = host_api.find_unit(row.id)
        local field = unit and stats.field(unit, row.attr)
        local base = field and baseline(row, field)
        if unit and not same_unit(row, unit) then
            records = records or copy(rows)
            records[key] = nil
            dfhack.printerr('[AnvilWeave] identity changed, left attribute untouched: '..key)
        elseif not field or unit.race ~= row.race or base < 0 or base > field.max_value then
            pending = pending + 1
            if mods then
                records = records or copy(rows)
                records[key] = copy(row)
                records[key].mods = mods
                -- The field still includes the removed sources. Keep last
                -- for baseline arithmetic, but force the next valid stage.
                records[key].cap = nil
            end
        else
            if not host_api.is_alive(unit) then mods = {} end
            if mods or not next(row.mods) or field.value ~= row.last or field.max_value ~= row.cap then
                records = records or copy(rows)
                stage(records, writes, key, unit, row.attr, field, mods or row.mods)
            end
        end
    end
    if records then commit(records, writes) end
    return removed, pending
end

function start()
    if rows then return end
    assert(host_site.loaded(), 'AnvilWeave: load a fortress first')
    local saved = reqscript('internal/anvilweave/storage').read(storage)
    if saved==nil then saved={} end
    check_saved(saved)
    rows = saved
    local ok, err = pcall(refresh)
    if not ok then rows = nil; error(err) end
    schedule()
end

-- A broken journal must not disable unrelated API clients. Explicit attribute
-- access still uses start() and propagates the error instead of overwriting it.
function start_safe()
    local ok, err = pcall(start)
    if not ok then dfhack.printerr('[AnvilWeave] cannot initialize saved buffs: '..tostring(err)) end
    return ok
end

local function lookup(id, token)
    local unit = assert(host_api.find_unit(id), 'unit not found: '..id)
    local field = assert(stats.field(unit, token), 'unit has no current soul: '..id)
    local slot = index(id, token)
    local row = rows[slot]
    assert(not row or same_unit(row, unit), 'unit identity changed')
    assert(not row or unit.race == row.race, 'unit transformed, attribute update suspended')
    return slot, unit, field, baseline(row, field), row and row.mods or {}
end

local function updated(unit, field, base, mods, time, source, effect)
    assert(host_api.is_active(unit) and host_api.is_alive(unit), 'expected a living active unit: '..unit.id)
    assert(base >= 0 and base <= field.max_value, 'attribute changed outside its normal range')
    local new = prune(mods, time) or copy(mods)
    new[source] = effect
    return new
end

function inspect(target, attr, owner, key, opts)
    start()
    local token = stats.token(attr)
    local _, unit, field, base, mods = lookup(stats.unit_id(target), token)
    if not owner then
        local result = stats.calculate(base, field.max_value, mods)
        result.value = field.value
        result.effective = stats.effective(unit, token)
        return result
    end
    local time = stats.now()
    local new = updated(unit, field, base, mods, time, owner..'/'..key, stats.effect(opts, time))
    return stats.calculate(base, field.max_value, new)
end

-- One journal write and one timer reschedule for the whole group. A bad target
-- aborts before committing anything. Duplicate unit IDs count only once.
function apply(targets, attr, owner, key, opts)
    start()
    assert(type(targets) == 'table', 'expected an array of units or IDs')
    local token, time = stats.token(attr), stats.now()
    local source, effect = owner..'/'..key, stats.effect(opts, time)
    local records, writes, seen = copy(rows), {}, {}
    local count, length, result = 0, 0, nil
    for k in pairs(targets) do
        assert(math.type(k) == 'integer' and k >= 1 and k <= #targets, 'expected an array of units or IDs')
        length = length + 1
    end
    assert(length == #targets, 'missing target in unit array')
    for _, target in ipairs(targets) do
        local id = stats.unit_id(target)
        if not seen[id] then
            local slot, unit, field, base, mods = lookup(id, token)
            local new = updated(unit, field, base, mods, time, source, effect)
            result = stage(records, writes, slot, unit, token, field, new)
            seen[id], count = true, count + 1
        end
    end
    if count == 0 then return 0 end
    -- No timer means no new modifier. A failed save cannot cancel the old timer.
    local token=reserve(records,effect)
    local ok,err=pcall(commit,records,writes)
    if not ok then
        if token~=timer then cancel(token) end
        error(err,0)
    end
    pending=nil
    replace(token)
    return count, result
end

function remove(owner, target, attr, key)
    start()
    local slot = index(stats.unit_id(target), stats.token(attr))
    local count = refresh(owner, slot, key)
    schedule()
    return count > 0
end

function purge(owner)
    start()
    local removed, pending = refresh(owner)
    schedule()
    return removed, pending
end

-- Copy journal scalars only. Opening the UI must not reapply an effect or
-- trigger a second reconciliation pass, even when a unit is unavailable.
function snapshot()
    start()
    local entries = {}
    local time = stats.now()
    for _, row in pairs(rows) do
        if not next(row.mods) then
            entries[#entries+1] = {unit_id=row.id, attr=row.attr, base=row.base,
                value=row.last, pending=true}
        end
        for source, mod in pairs(row.mods) do
            local owner, key = source:match('^([^/]+)/([^/]+)$')
            entries[#entries+1] = {unit_id=row.id, attr=row.attr, base=row.base,
                value=row.last, pending=false, owner=owner, key=key, add=mod.add,
                mul=mod.mul, remaining=mod.expires and math.max(0, mod.expires-time)}
        end
    end
    table.sort(entries, function(a,b)
        if a.unit_id ~= b.unit_id then return a.unit_id < b.unit_id end
        if a.attr ~= b.attr then return a.attr < b.attr end
        if a.owner ~= b.owner then return a.owner < b.owner end
        return (a.key or '') < (b.key or '')
    end)
    return entries
end

function list()
    local entries = snapshot()
    if #entries == 0 then print('No tracked attributes.') end
    for _, e in ipairs(entries) do
        local slot = index(e.unit_id, e.attr)
        if e.pending then
            print(slot..' pending restoration')
        else
            local duration = e.remaining and e.remaining..' ticks left' or 'until removed'
            print(('%s %s/%s %+d x%g (%s)'):format(slot, e.owner, e.key, e.add, e.mul, duration))
        end
    end
end

-- Editing this module alone does not trigger SC_MAP_LOADED or reload runtime.
if reloading and host_site.loaded() and host_api.fortress_mode() then start_safe() end
