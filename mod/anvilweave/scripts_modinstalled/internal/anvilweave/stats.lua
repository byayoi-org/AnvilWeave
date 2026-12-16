-- Unit lookup and deterministic attribute arithmetic. No game writes.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')

local function integer(n)
    return type(n) == 'number' and math.tointeger(n) ~= nil
end

function unit_id(target)
    if type(target) == 'userdata' then
        assert(host_units.is_unit(target), 'expected a DF unit')
        target = target.id
    elseif type(target) == 'table' then
        target = target.id
    end
    assert(integer(target) and target >= 0 and target <= 2147483647, 'invalid unit ID')
    return math.tointeger(target)
end

function token(attr)
    assert(type(attr) == 'string', 'expected an attribute name')
    local key = attr:upper()
    for _, enum in ipairs({df.physical_attribute_type, df.mental_attribute_type}) do
        local index = enum[key]
        if integer(index) and index >= 0 and enum[index] == key then return key end
    end
    error('unknown attribute: '..attr)
end

function field(unit,key)
    return host_units.attribute(unit,key)
end

function effective(unit, key)
    local index = df.physical_attribute_type[key]
    if index then return host_api.physical_value(unit, index) end
    return host_api.mental_value(unit, df.mental_attribute_type[key])
end

-- Absolute game calendar time survives a save/load, unlike world.frame_counter.
function now()
    local year,tick=host_time.calendar()
    return year * 403200 + tick
end

local periods = {t=1, d=1200, m=33600, y=403200}
function effect(opts, time)
    assert(type(opts) == 'table', 'expected {add=..., mul=..., duration=...}')
    for k in pairs(opts) do
        assert(k == 'add' or k == 'mul' or k == 'duration', 'unknown buff option: '..tostring(k))
    end
    assert(opts.add ~= nil or opts.mul ~= nil, 'specify add or mul')
    local add, mul = opts.add, opts.mul
    if add == nil then add = 0 end
    if mul == nil then mul = 1 end
    assert(integer(add) and add >= -2147483647 and add <= 2147483647, 'expected integer add')
    assert(type(mul) == 'number' and mul >= 0 and mul < math.huge, 'expected nonnegative finite mul')
    local expires
    if opts.duration ~= nil then
        assert(type(opts.duration) == 'string', 'expected a duration like 3d')
        local n, suffix = opts.duration:match('^(%d+)([tdmy])$')
        n = tonumber(n)
        assert(n and n > 0 and n <= 2147483647 / periods[suffix], 'use a positive duration like 2t or 3d')
        expires = time + n * periods[suffix]
    end
    return {add=add, mul=mul, expires=expires}
end

function calculate(base, maximum, mods)
    local keys, sources = {}, {}
    for id in pairs(mods) do keys[#keys+1] = id end
    table.sort(keys)
    local add, mul = 0, 1.0
    for _, id in ipairs(keys) do
        local mod = mods[id]
        add, mul = add + mod.add, mul * mod.mul
        assert(mul < math.huge, 'combined multiplier overflow')
        local owner, key = id:match('^([^/]+)/(.+)$')
        sources[#sources+1] = {owner=owner, key=key, add=mod.add, mul=mod.mul, expires=mod.expires}
    end
    local raw = (base + add) * mul
    local value = math.floor(math.min(maximum, math.max(0, raw)) + 0.5)
    return {base=base, value=value, max=maximum, sources=sources}
end
