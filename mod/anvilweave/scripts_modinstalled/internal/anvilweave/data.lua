-- Fortress-local JSON records.
--@ module=true
local host_site=reqscript('internal/anvilweave/host-site')

local storage = reqscript('internal/anvilweave/storage')

local function clone(value, seen, depth)
    local kind = type(value)
    if kind == 'string' or kind == 'boolean' then return value end
    if kind == 'number' then
        assert(math.abs(value) < math.huge, 'expected a finite number')
        return value
    end
    assert(kind == 'table' and not getmetatable(value), 'expected a plain JSON value')
    assert(not seen[value] and depth < 32, 'cyclic or excessively nested data')
    seen[value] = true
    local out = {}
    local count, max, fields = 0, 0, false
    for key, child in pairs(value) do
        if type(key) == 'string' then
            fields = true
        else
            assert(math.type(key) == 'integer' and key > 0, 'invalid array index')
            count, max = count + 1, math.max(max, key)
        end
        out[key] = clone(child, seen, depth + 1)
    end
    assert(count == max and not (fields and count > 0), 'mixed or sparse table')
    seen[value] = nil
    return out
end

local function copy(value)
    return clone(value,{},0)
end

function validate(spec)
    assert(type(spec)=='table', 'expected a data record declaration')
    for key in pairs(spec) do
        assert(key=='version' or key=='default' or key=='migrations' or key=='validate',
            'unknown data record field '..tostring(key))
    end
    storage.validate(spec.version,spec.migrations)
    if spec.default~=nil then copy(spec.default) end
    assert(spec.validate==nil or type(spec.validate)=='function', 'expected a data validator')
end

function inspect(row,spec)
    return storage.inspect(row,'value',spec.migrations,copy)
end

local function check(path,spec,value)
    if spec.validate then
        assert(storage.callback(path,spec.validate,copy(value))==true, 'data validation failed for '..path)
    end
end

local function existing(path,spec)
    local record=storage.read(path)
    if record~=nil then
        assert(type(record)=='table', 'invalid data at '..path)
        assert(spec or record.version==nil, 'versioned data needs a record declaration for '..path)
    end
    return record
end

function read(path, default, spec, mode)
    local saved=existing(path,spec)
    if not spec then
        assert(not mode, 'expected a declared data record for '..path)
        if saved==nil then return default end
        assert(saved.value~=nil, 'invalid data at '..path)
        -- Some backends return a cached table. Callers must explicitly set
        -- a changed value, just as with a freshly decoded JSON record.
        return copy(saved.value)
    end
    local state=storage.prepare(path,saved,'value',spec.version,spec.migrations,copy,
        mode=='recover' or mode=='preview_recovery')
    if not saved then
        if default~=nil then return default end
        if spec.default==nil then return nil end
        state.value=copy(spec.default)
    end
    check(path,spec,state.value)
    if state.changed and (not mode or mode=='recover') then storage.commit(state,copy(state.value)) end
    return state.value
end

function write(path, value, spec)
    storage.writable()
    local next_value=copy(value)
    local saved=existing(path,spec)
    if not spec then
        -- Keep the original wrapper, including for a top-level false.
        assert(host_site.write(path,{value=next_value})~=false,'data write failed for '..path)
        return
    end
    local state=storage.prepare(path,saved,'value',spec.version,spec.migrations,copy)
    if state.changed then check(path,spec,state.value) end
    check(path,spec,next_value)
    storage.commit(state,next_value)
end

function delete(path,spec)
    storage.writable()
    local saved=existing(path,spec)
    if saved and saved.version~=nil then
        assert(storage.version(saved.version)<=spec.version,'refusing storage downgrade for '..path)
    end
    return host_site.delete(path)
end
