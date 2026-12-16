-- A site record and its pre-migration snapshot share one persistent write.
--@ module=true
local synchronous=reqscript('internal/anvilweave/synchronous')
local host_site=reqscript('internal/anvilweave/host-site')
local running, depth, generation = {}, 0, 0

function version(n)
    assert(type(n)=='number' and math.tointeger(n) and n>=1 and n<=2147483647,
        'expected a positive integer storage version')
    return math.tointeger(n)
end

function validate(target, steps)
    version(target)
    if steps==nil then return end
    assert(type(steps)=='table' and not getmetatable(steps), 'expected migration steps')
    for step,fn in pairs(steps) do
        assert(version(step)>=2 and step<=target and type(fn)=='function',
            'invalid migration to version '..tostring(step))
    end
end

function invalidate()
    generation=generation+1
    running,depth={},0
end

function writable()
    assert(depth==0, 'cannot change AW storage or registrations inside a migration or validator')
end

function read(path)
    assert(not running[path], 'recursive config access or data access during migration for '..path)
    return host_site.read(path)
end

function callback(path, fn, input)
    assert(not running[path], 'recursive storage access for '..path)
    local started=generation
    running[path],depth=true,depth+1
    local ok,result=pcall(synchronous.call,fn,input)
    assert(started==generation, 'fortress changed during migration for '..path)
    running[path],depth=nil,depth-1
    if not ok then error(result,0) end
    return result
end

local function stored(record, field)
    assert(type(record)=='table' and not getmetatable(record), 'expected a saved record')
    -- Before 1.15 ordinary m:set() wrote {value=...}, with no version field.
    if field=='value' and record.version==nil then return 1 end
    return version(record.version)
end

local function first_gap(from,target,steps)
    for step=from+1,target do
        if not steps or not steps[step] then return step end
    end
end

local function snapshot(record,field,copy)
    return {version=stored(record,field),[field]=copy(record[field])}
end

-- Preflight only inspects data and declarations. Never run a mod callback here.
function inspect(row, field, steps, copy, check)
    local saved=read(row.path)
    if saved==nil then return 'empty' end
    row.stored=stored(saved,field)
    if row.stored>row.target then return 'newer' end
    if saved.backup~=nil then
        local backup=snapshot(saved.backup,field,copy)
        assert(backup.version<row.stored, 'invalid migration backup')
        row.backup=backup.version
        row.recoverable=not first_gap(row.backup,row.target,steps)
    end
    local value=copy(saved[field])
    row.missing=first_gap(row.stored,row.target,steps)
    if row.missing then return 'gap' end
    if row.stored<row.target then return 'pending' end
    if check then check(value) end
    return 'current'
end

-- All steps operate on detached snapshots. A preview and an actual read use
-- exactly the same transformation. A failed step never publishes partial data.
function prepare(path, saved, field, target, steps, copy, recover)
    local state={path=path,field=field,target=target}
    if saved==nil then
        assert(not recover, 'no migration backup for '..path)
        return state
    end
    local current=stored(saved,field)
    assert(current<=target, 'refusing storage downgrade for '..path)
    if saved.backup~=nil then
        state.backup=snapshot(saved.backup,field,copy)
        assert(state.backup.version<current, 'invalid migration backup for '..path)
    end
    local source=saved
    if recover then
        source=assert(state.backup, 'no migration backup for '..path)
    end
    local from=stored(source,field)
    local gap=first_gap(from,target,steps)
    assert(not gap, 'missing migration for '..path..' to version '..tostring(gap))
    state.value=copy(source[field])
    if from<target then
        state.changed=true
        state.backup=snapshot(source,field,copy)
        for step=from+1,target do
            state.value=copy(callback(path,steps[step],state.value))
        end
    end
    return state
end

function commit(state, value)
    writable()
    local record={version=state.target,[state.field]=value,backup=state.backup}
    assert(host_site.write(state.path,record)~=false, 'storage write failed for '..state.path)
end
