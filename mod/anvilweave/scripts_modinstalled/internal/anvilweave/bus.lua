-- Synchronous, fortress-local messages and services. No DF objects cross the bus.
--@ module=true

local Bus = {}
Bus.__index = Bus

local MAX_VALUES, MAX_DEPTH = 4096, 32
local MAX_CALLS, MAX_NESTING = 4096, 16

local function scalar(v)
    local kind = type(v)
    if kind == 'number' then
        assert(v > -math.huge and v < math.huge, 'expected a finite number')
    else
        assert(kind == 'nil' or kind == 'boolean' or kind == 'string', 'expected plain message data')
    end
    return v
end

-- Validate even undeliverable messages, including the expanded size of
-- repeated references. Build private copies only for actual recipients.
local function visit(v,depth,path,remaining,validate_only)
    remaining = remaining - 1
    if remaining < 0 then error('message exceeds '..MAX_VALUES..' values') end
    if type(v) ~= 'table' then return scalar(v),remaining end
    assert(getmetatable(v) == nil, 'expected plain message data')
    assert(not path[v] and depth < MAX_DEPTH, 'cyclic or deeply nested message')
    path[v] = true
    local result, count, last, fields = not validate_only and {}, 0, 0, false
    for key, child in pairs(v) do
        if type(key) == 'string' then
            fields = true
        else
            assert(math.type(key) == 'integer' and key > 0, 'invalid array index')
            count, last = count + 1, math.max(last, key)
        end
        local data
        data,remaining = visit(child,depth+1,path,remaining,validate_only)
        if result then result[key] = data end
    end
    assert(count == last and not (fields and count > 0), 'mixed or sparse message table')
    path[v] = nil
    return result,remaining
end

local function snapshot(value)
    if type(value) ~= 'table' then return scalar(value) end
    return (visit(value,0,{},MAX_VALUES,false))
end

local function validate(value)
    if type(value) ~= 'table' then scalar(value)
    else visit(value,0,{},MAX_VALUES,true) end
end

-- Queued messages need the same validation at submission time.
copy_message = snapshot

-- Only called on the validated snapshot, never the caller's original table.
local function clone(value)
    if type(value) ~= 'table' then return value end
    local t = {}
    for k, v in pairs(value) do t[k] = clone(v) end
    return t
end

function Bus:shutdown()
    self.events, self.services = {}, {}
    self.chains = setmetatable({}, {__mode='k'})
    self.spare = nil
end

function new(name, invoke, journal)
    local bus=setmetatable({name=name, invoke=invoke, journal=journal}, Bus)
    bus:shutdown()
    return bus
end

-- Names cannot contain slashes. A publisher can emit only under its own ID.
local function channel(self, source, topic)
    return self.name(source)..'/'..self.name(topic)
end

-- A suspended listener cannot block unrelated senders or carry a recursion
-- budget across saves. A synchronously resumed child still shares its
-- caller's budget and cannot re-enter the caller's active routes.
local function enter(self, route)
    local thread=coroutine.running()
    local chain=self.chains[thread]
    if not chain then
        local parent
        for other, active in pairs(self.chains) do
            if coroutine.status(other)=='normal' and (not parent or active.depth>parent.depth) then
                parent=active
            end
        end
        -- Descendant coroutines charge the original chain, even across yields.
        if parent then
            local root=parent.root or parent
            root.shared=true
            chain={active={},depth=parent.depth,parent=parent,root=root}
        elseif self.spare then
            chain,self.spare=self.spare,nil
        else
            chain={active={},depth=0,calls=0}
        end
    end
    local ancestor=chain
    while ancestor do
        if ancestor.active[route] then return nil,'recursive delivery: '..route end
        ancestor=ancestor.parent
    end
    if chain.depth >= MAX_NESTING then return nil,'message nesting limit reached' end
    if (chain.root or chain).calls >= MAX_CALLS then return nil,'message callback limit reached' end
    self.chains[thread]=chain
    chain.active[route],chain.depth=true,chain.depth+1
    return chain
end

local function leave(self, chain, route)
    chain.active[route],chain.depth=nil,chain.depth-1
    local thread=coroutine.running()
    if self.chains[thread]==chain and not next(chain.active) then
        self.chains[thread]=nil
        -- Keep at most one empty root. A yielded child may still reference
        -- a shared ancestor's routes and budget after that ancestor returns.
        if not chain.parent and not chain.shared then
            chain.calls=0
            self.spare=chain
        end
    end
end

function Bus:listen(client, source, topic, key, fn)
    local route = channel(self, source, topic)
    local id = channel(self, client.id, key)
    assert(type(fn)=='function', 'expected a listener')
    local bucket = self.events[route] or {entries={}}
    self.events[route] = bucket
    bucket.entries[id] = {owner=client, id=id, label='listen/'..route..'/'..key, fn=fn, bus=true}
    bucket.batch = nil
end

local function remove(self, route, bucket, id)
    bucket.entries[id], bucket.batch = nil, nil
    if not next(bucket.entries) then self.events[route] = nil end
end

function Bus:unlisten(client, source, topic, key)
    local route = channel(self, source, topic)
    local id = channel(self, client.id, key)
    local bucket = self.events[route]
    local entry = bucket and bucket.entries[id]
    if not entry or entry.owner ~= client then return false end
    remove(self, route, bucket, id)
    return true
end

local function by_id(a,b) return a.id < b.id end
function Bus:emit(client, topic, payload)
    local sender = client.id
    local route = channel(self, sender, topic)
    local bucket = self.events[route]
    if not bucket then
        validate(payload)
        if self.journal and self.journal.tracing then self.journal:event(sender,'emit/'..topic,'unhandled',true) end
        return 0, 0
    end
    local message = snapshot(payload)
    local address = 'event/'..route
    local chain, reason = enter(self, address)
    if reason then
        if self.journal and self.journal.tracing then self.journal:event(sender,'emit/'..topic,'blocked',true,reason) end
        return 0, 1, reason
    end
    local batch = bucket.batch
    if not batch then
        batch = {}
        for _, entry in pairs(bucket.entries) do batch[#batch+1] = entry end
        if #batch>1 then table.sort(batch,by_id) end
        bucket.batch = batch
    end
    local delivered, failed = 0, 0
    local budget=chain.root or chain
    for i=1,#batch do
        local entry=batch[i]
        if self.events[route]~=bucket then break end
        if bucket.entries[entry.id] == entry then
            if budget.calls >= MAX_CALLS then
                failed, reason = failed + 1, 'message callback limit reached'
                break
            end
            budget.calls = budget.calls + 1
            -- The last recipient can take the original private snapshot.
            local data = message
            if i < #batch then data = clone(message) end
            if self.invoke(entry, data, sender) then
                delivered = delivered + 1
            else
                failed = failed + 1
                if self.events[route]==bucket and bucket.entries[entry.id]==entry then
                    remove(self, route, bucket, entry.id)
                end
            end
        end
    end
    leave(self, chain, address)
    if reason then
        if self.journal and self.journal.tracing then self.journal:event(sender,'emit/'..topic,'partial',true,reason) end
        return delivered, failed, reason
    end
    return delivered, failed
end

function Bus:provide(client, service, fn)
    local route = channel(self, client.id, service)
    assert(type(fn)=='function', 'expected a service callback')
    -- Validate the result inside invoke, so invalid replies are attributed
    -- to the provider and isolated exactly like a thrown callback error.
    self.services[route] = {owner=client, label='service/'..service, bus=true,
        fn=function(request, caller) return snapshot(fn(request, caller)) end}
end

function Bus:withdraw(client, service)
    local route = channel(self, client.id, service)
    local entry = self.services[route]
    if not entry or entry.owner ~= client then return false end
    self.services[route] = nil
    return true
end

function Bus:call(client, provider, service, request)
    local route = channel(self, provider, service)
    local entry = self.services[route]
    if not entry then
        validate(request)
        if self.journal and self.journal.tracing then self.journal:event(client.id,'call/'..route,'unavailable',true) end
        return false, 'service unavailable: '..route
    end
    local data = snapshot(request)
    local address = 'service/'..route
    local chain, reason = enter(self, address)
    if reason then
        if self.journal and self.journal.tracing then self.journal:event(client.id,'call/'..route,'blocked',true,reason) end
        return false, reason
    end
    local budget=chain.root or chain
    budget.calls = budget.calls + 1
    local ok, reply = self.invoke(entry, data, client.id)
    leave(self, chain, address)
    if ok then return true, reply end
    if self.services[route] == entry then self.services[route] = nil end
    return false, 'service failed: '..route
end

function Bus:clear(client)
    for route, bucket in pairs(self.events) do
        for id, entry in pairs(bucket.entries) do
            if entry.owner == client then remove(self, route, bucket, id) end
        end
    end
    for route, entry in pairs(self.services) do
        if entry.owner == client then self.services[route] = nil end
    end
end

function Bus:labels(client)
    local items = {}
    for _, bucket in pairs(self.events) do
        for _, entry in pairs(bucket.entries) do
            if entry.owner == client then items[#items+1] = entry.label end
        end
    end
    for _, entry in pairs(self.services) do
        if entry.owner == client then items[#items+1] = entry.label end
    end
    table.sort(items)
    return items
end
