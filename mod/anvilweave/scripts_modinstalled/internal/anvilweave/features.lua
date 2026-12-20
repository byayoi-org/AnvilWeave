-- Switches and typed options delegate to the owner's existing state.
--@ module=true
local settings = reqscript('internal/anvilweave/settings')

local function read(client, key, entry, group)
    local value = entry.read(client)
    if entry.field then settings.checkValue(key, entry.field, value)
    else assert(type(value)=='boolean', 'feature reader must return true or false') end
    assert(client[group][key]==entry, 'control changed during read')
    return value
end

local function access(client, key, entry, target, group, previous)
    if target~=nil and entry.field then settings.checkValue(key, entry.field, target) end
    local before = read(client, key, entry, group)
    assert(previous==nil or previous==before, 'Value changed. Press Ctrl-R to refresh.')
    if target==nil or target==before then return before end
    entry.write(client, target)
    assert(client[group][key]==entry, 'control changed during update')
    assert(read(client, key, entry, group)==target, 'control did not accept the new state')
    return target
end

function run(client, key, target, expected, group, previous)
    group = group or 'features'
    local entry = assert(client[group][key], 'unknown control '..key)
    assert(not entry.busy, 'recursive control access: '..key)
    assert(not expected or expected==entry, 'Control replaced. Press Ctrl-R to refresh.')
    entry.busy = true
    local ok, value = pcall(access, client, key, entry, target, group, previous)
    entry.busy = false
    if not ok then
        local readable, message = pcall(tostring, value)
        error(readable and message or 'unprintable feature error', 0)
    end
    return value
end

function define(client, key, label, reader, writer)
    assert(type(label)=='string' and label:find('%S') and not label:find('%c'), 'invalid feature label')
    assert(type(reader)=='function' and type(writer)=='function', 'expected feature reader and writer')
    client.features[key] = {label=label, read=reader, write=writer}
end

function option(client, key, field, reader, writer)
    assert(type(reader)=='function' and type(writer)=='function', 'expected option reader and writer')
    settings.validate{config={[key]=field}}
    local copy = {}
    for k,v in pairs(field) do copy[k]=v end
    if field.choices then
        copy.choices={}
        for i,v in ipairs(field.choices) do copy.choices[i]=v end
    end
    client.options[key]={label=copy.label or key,field=copy,read=reader,write=writer}
end

function list(clients, group, scope)
    group = group or 'features'
    -- Snapshot registrations before calling any external code. A broken
    -- reader must not prevent other mods' switches from being displayed.
    local rows = {}
    local function collect(id, client)
        for key, entry in pairs(client[group]) do
            rows[#rows+1] = {id=id..'/'..key,owner=id,key=key,label=entry.label,entry=entry}
        end
    end
    if scope~=nil then
        if clients[scope] then collect(scope,clients[scope]) end
    else
        for id,client in pairs(clients) do collect(id,client) end
    end
    table.sort(rows,function(a,b) return a.id<b.id end)
    for _, row in ipairs(rows) do
        local client = clients[row.owner]
        if client and client[group][row.key]==row.entry then
            local ok, result = pcall(run,client,row.key,nil,row.entry,group)
            if not ok then row.error=tostring(result)
            elseif group=='features' then row.enabled=result
            else row.value=result end
        else
            row.error = 'Control no longer available'
        end
    end
    return rows
end
