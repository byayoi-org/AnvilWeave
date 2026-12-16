-- Opt-in timing of callbacks dispatched by the library. One instance per runtime.
--@ module=true

local limit, failure_limit, slow_ms = 512, 32, 10

local function copy(row)
    local out = {}
    for k,v in pairs(row) do out[k] = v end
    return out
end

local function by_self(a,b)
    if a.self_ms~=b.self_ms then return a.self_ms>b.self_ms end
    if a.owner~=b.owner then return a.owner<b.owner end
    return (a.label or '')<(b.label or '')
end

local function totals()
    return {calls=0, errors=0, slow=0, self_ms=0, self_max_ms=0}
end

local function add(sum, row)
    sum.calls = sum.calls+row.calls
    sum.errors = sum.errors+row.errors
    sum.slow = sum.slow+row.slow
    sum.self_ms = sum.self_ms+row.self_ms
    sum.self_max_ms = math.max(sum.self_max_ms,row.self_max_ms)
end

function new()
    local p = {active=false, epoch=0}
    local rows, count, failures, stacks

    local function reset()
        rows, count, failures = {}, 0, {}
        stacks = setmetatable({}, {__mode='k'})
        p.epoch = p.epoch+1
    end
    reset()

    local function row_for(entry)
        local owner, label = entry.owner.id, entry.label
        local key = owner..'/'..label
        if rows[key] then return rows[key] end
        if count >= limit then
            key, owner, label = '*', '*', 'other'
            if rows[key] then return rows[key] end
        end
        local row = totals()
        row.owner, row.label, row.total_ms, row.max_ms = owner, label, 0, 0
        rows[key], count = row, count+1
        return row
    end

    function p:measure(entry, ...)
        -- If a callback resets profiling or unloads the map, the old row is
        -- no longer in the current collection. Never reinsert it on return.
        local row = row_for(entry)
        -- Subtract each immediate child's inclusive time once. Keep the
        -- original stack locally in case a nested callback resets collection.
        local stack, thread = stacks, coroutine.running()
        local parent, frame = stack[thread], {nested=0}
        stack[thread] = frame
        local start = os.clock()*1000
        local ok, result = xpcall(entry.fn, debug.traceback, ...)
        local elapsed = math.max(0, os.clock()*1000-start)
        stack[thread] = parent
        if parent then parent.nested = parent.nested+elapsed end
        local own = math.max(0, elapsed-frame.nested)
        row.calls = row.calls+1
        if not ok then row.errors = row.errors+1 end
        row.total_ms = row.total_ms+elapsed
        row.max_ms = math.max(row.max_ms, elapsed)
        row.self_ms = row.self_ms+own
        row.self_max_ms = math.max(row.self_max_ms,own)
        if own>=slow_ms then row.slow = row.slow+1 end
        return ok, result
    end

    -- The full traceback stays in the normal DFHack log. Keep only a short
    -- message and identifiers, never an error object, client or callback.
    function p:failure(entry, message)
        local owner, label, n = entry.owner.id, entry.label, 1
        for i,f in ipairs(failures) do
            if f.owner==owner and f.label==label then
                n = f.count+1
                table.remove(failures,i)
                break
            end
        end
        local line = message:sub(1,321):match('^[^\r\n]*'):gsub('%c',' ')
        if #line>320 then line = line:sub(1,317)..'...' end
        if line=='' then line = 'Callback failed without a message' end
        table.insert(failures,1,{owner=owner,label=label,count=n,message=line})
        failures[failure_limit+1] = nil
    end

    local function completed(scope)
        local out = {}
        for _, row in pairs(rows) do
            -- A callback can open the UI during its first invocation.
            if row.calls>0 and (not scope or row.owner==scope) then
                out[#out+1] = copy(row)
            end
        end
        return out
    end

    function p:performance(scope)
        local report, owners = totals(), {}
        report.scope, report.active, report.slow_ms = scope, self.active, slow_ms
        report.callbacks, report.owners, report.failures = completed(scope), {}, {}
        report.overflow = rows['*']~=nil and rows['*'].calls>0
        for _,row in ipairs(report.callbacks) do
            local owner = owners[row.owner]
            if not owner then
                owner = totals()
                owner.owner = row.owner
                owners[row.owner] = owner
                table.insert(report.owners,owner)
            end
            add(owner,row)
            add(report,row)
        end
        for _,f in ipairs(failures) do
            if not scope or f.owner==scope then table.insert(report.failures,copy(f)) end
        end
        table.sort(report.callbacks,by_self)
        table.sort(report.owners,by_self)
        return report
    end

    function p:report(action)
        if action=='start' then self.active = true
        elseif action=='stop' then self.active = false
        elseif action=='reset' then reset()
        else assert(action==nil, 'expected start, stop or reset') end
        local out = completed()
        table.sort(out, function(a,b)
            if a.total_ms~=b.total_ms then return a.total_ms>b.total_ms end
            if a.owner~=b.owner then return a.owner<b.owner end
            return a.label<b.label
        end)
        return self.active, out
    end

    function p:shutdown()
        self.active = false
        reset()
    end
    return p
end
