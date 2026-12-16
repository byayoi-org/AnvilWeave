-- Versioned, typed settings for the current fortress.
--@ module=true
local host_site=reqscript('internal/anvilweave/host-site')
local storage = reqscript('internal/anvilweave/storage')

local function plain(t)
    return type(t) == 'table' and getmetatable(t) == nil
end

local function name(s)
    return type(s) == 'string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')
end

local function finite(n)
    return type(n) == 'number' and n > -math.huge and n < math.huge
end

local function scalar(v)
    return type(v) == 'boolean' or type(v) == 'string' or finite(v)
end

local function check(key, field, value)
    assert(field, 'unknown config key '..tostring(key))
    local kind = type(field.default)
    assert(scalar(value) and type(value) == kind, key..' expects a '..kind)
    if field.integer then assert(math.tointeger(value), key..' expects an integer') end
    if field.min ~= nil then assert(value >= field.min, key..' must be >= '..field.min) end
    if field.max ~= nil then assert(value <= field.max, key..' must be <= '..field.max) end
end

local function allowed(key, field, value)
    check(key, field, value)
    if field.choices then
        for _, choice in ipairs(field.choices) do
            if choice == value then return end
        end
        error('not an allowed choice for '..key)
    end
end

local options = {default=true, min=true, max=true, integer=true, choices=true,
    label=true, help=true, step=true}

-- The increment controls the slider only. Direct input and old saves keep
-- their full precision. A normalized track fits large ranges on small screens.
function range(field)
    if field.choices or not field.min or not field.max then return end
    local lo,hi = field.min,field.max
    if field.integer then lo,hi = math.ceil(lo),math.floor(hi) end
    if lo < -2^53 or hi > 2^53 then return end
    local span = hi*1.0-lo
    if span<=0 or not finite(span) then return end
    local step = field.step or (field.integer and 1)
    if not step or step>span or span/step>2^52 or lo+step==lo or hi-step==hi then return end
    return lo,hi,step
end

function sliderValue(field, fraction)
    local lo,hi,step = range(field)
    assert(lo and finite(fraction), 'invalid slider range or position')
    if fraction<=0 then return lo end
    if fraction>=1 then return hi end
    local value = lo + math.floor((hi*1.0-lo)*fraction/step+0.5)*step
    return math.max(lo,math.min(hi,value))
end

function checkValue(key, field, value)
    allowed(key, field, value)
    return value
end

-- Registration may happen on the title screen. Never touch site data here.
function validate(spec)
    assert(plain(spec), 'expected a mod definition')
    storage.validate(spec.configVersion == nil and 1 or spec.configVersion, spec.migrations)
    if spec.config == nil then return end
    assert(plain(spec.config), 'expected a config schema')
    for key, field in pairs(spec.config) do
        assert(name(key) and plain(field) and scalar(field.default),
            'invalid config key or default for '..tostring(key))
        for opt in pairs(field) do
            assert(options[opt], 'unknown option '..tostring(opt)..' for '..key)
        end
        for _, opt in ipairs{'label','help'} do
            local text = field[opt]
            if text~=nil then
                assert(type(text)=='string' and text:find('%S') and not text:find('%c'),
                    'expected single-line '..opt..' for '..key)
            end
        end
        if field.min ~= nil or field.max ~= nil or field.integer ~= nil then
            assert(finite(field.default) and (field.min == nil or finite(field.min))
                and (field.max == nil or finite(field.max))
                and (field.integer == nil or type(field.integer) == 'boolean'),
                'invalid numeric constraints for '..key)
        end
        if field.step~=nil then
            assert(finite(field.step) and field.step>0 and (not field.integer or math.tointeger(field.step))
                and range(field), 'expected a usable positive slider step and bounds for '..key)
        end
        if field.choices ~= nil then
            assert(plain(field.choices), 'expected a choices array for '..key)
            local seen, count = {}, 0
            for index, choice in pairs(field.choices) do
                assert(math.type(index) == 'integer' and index >= 1 and index <= #field.choices,
                    'invalid choice index for '..key)
                check(key, field, choice)
                assert(not seen[choice], 'duplicate choice for '..key)
                seen[choice], count = true, count+1
            end
            assert(count > 0 and count == #field.choices, 'expected a dense choices array for '..key)
        end
        allowed(key, field, field.default)
    end
end

-- Isolate stored data from migration callbacks and returned snapshots.
local function snapshot(values)
    assert(plain(values), 'expected a config values table')
    local copy = {}
    for k,v in pairs(values) do
        assert(name(k) and scalar(v), 'invalid config entry '..tostring(k))
        copy[k] = v
    end
    return copy
end

function inspect(row,spec)
    return storage.inspect(row,'values',spec.migrations,snapshot,function(values)
        for k,v in pairs(values) do allowed(k,spec.config[k],v) end
    end)
end

local function access(id, spec, operation, key, patch)
    assert(name(id) and host_site.loaded(), 'expected a mod ID and a loaded fortress')
    local schema = spec.config or {}
    if key ~= nil then assert(schema[key], 'unknown config key '..tostring(key)) end
    local path = 'anvilweave.settings/'..id
    local target = spec.configVersion or 1
    local saved = storage.read(path)
    local importing = operation == 'import'
    if importing and saved ~= nil then
        -- Never reapply an old file over settings already owned by this site.
        patch = nil
    elseif operation == 'update' or importing then
        assert(plain(patch), 'expected a config patch')
        -- A migration can capture the caller's table. Apply only validated values.
        patch = snapshot(patch)
        for k,v in pairs(patch) do allowed(k, schema[k], v) end
    end

    local state = storage.prepare(path,saved,'values',target,spec.migrations,snapshot,
        operation=='recover' or operation=='preview_recovery')
    local values = state.value or {}
    for k,v in pairs(values) do allowed(k,schema[k],v) end
    for k,field in pairs(schema) do
        if values[k] == nil or (operation == 'reset' and (key == nil or key == k)) then
            values[k] = field.default
        end
    end
    if patch then for k,v in pairs(patch) do values[k] = v end end

    -- An import can preview an older record under the current schema, but
    -- only regular config access may persist a migration of that record.
    if importing and saved ~= nil then return false, values end
    if operation=='preview' or operation=='preview_recovery' then return values end
    -- Commit once, after all migrations and the entire patch pass validation.
    if state.changed or operation ~= 'get' then
        storage.commit(state,snapshot(values))
        if on_commit then on_commit(id,values) end
    end
    if operation == 'get' and key ~= nil then return values[key] end
    if importing then return true, values end
    return values
end

function get(id, spec, key)
    return access(id, spec, 'get', key)
end

function preview(id, spec)
    return access(id,spec,'preview')
end

function recover(id, spec, apply)
    assert(apply==nil or type(apply)=='boolean', 'expected boolean apply flag')
    return access(id,spec,apply and 'recover' or 'preview_recovery')
end

function update(id, spec, patch)
    return access(id, spec, 'update', nil, patch)
end

function import(id, spec, values)
    return access(id, spec, 'import', nil, values)
end

function reset(id, spec, key)
    return access(id, spec, 'reset', key)
end
