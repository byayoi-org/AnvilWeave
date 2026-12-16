--@ module=true
-- Fortress-local publications. Readers receive detached values, never a
-- provider callback or a reference to its configuration or saved records.
local registry=reqscript('internal/anvilweave/registry')
local versions=reqscript('internal/anvilweave/versions')
local copy=reqscript('internal/anvilweave/bus').copy_message
local settings=reqscript('internal/anvilweave/settings')
local storage=reqscript('internal/anvilweave/storage')
local Shared={}
Shared.__index=Shared

local function sorted(t)
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end

local function constraint(range)
    if range~=nil then return versions.check_range(range) end
end

function Shared:reset()
    self.exports,self.listeners,self.pending,self.draining={},{},{},false
    self.failures,self.failure_order={},{}
end

function new(name,invoke,busy,published)
    local self=setmetatable({name=name,invoke=invoke,busy=busy,published=published},Shared)
    self:reset()
    return self
end

-- A provider may inspect its own staged data, but other mods must never
-- observe the output of an incomplete start or an obsolete config schema.
local function visible(self,reader,provider)
    if reader.id~=provider and not self.published(provider) then return end
    return registry.schema(provider)
end

local function valid(row,spec,key)
    return row and spec and row.mod_version==spec.version and
        (row.kind~='config' or (spec.config==row.schema and spec.config[key]))
end

local function lookup(self,reader,provider,key,range,entry)
    local ok,reason=registry.shared_access(reader.id,provider)
    if not ok then return nil,reason end
    local items=self.exports[provider]
    local row=items and items[key]
    if not valid(row,visible(self,reader,provider),key) then return nil,'not_shared' end
    if range then
        -- A listener's range is immutable. Cache only that comparison, never
        -- access rights, publication state, the export itself or its value.
        local matches
        if entry and entry.checked==row.version then
            matches=entry.accepted
        else
            matches=versions.matches(row.version,range)
            if entry then entry.checked,entry.accepted=row.version,matches end
        end
        if not matches then return nil,'interface_version',row.version end
    end
    return row
end

-- Only removed callbacks and suppressed notifications need history. Live
-- availability is computed at query time, even when its stamp stayed false.
local MAX_FAILURES=32
local function summary(entry,reason)
    return {id=entry.owner.id,provider=entry.provider,key=entry.key,listener=entry.listener,reason=reason}
end

local function forget(self,ref)
    if not self.failures[ref] then return end
    self.failures[ref]=nil
    for i,key in ipairs(self.failure_order) do
        if key==ref then table.remove(self.failure_order,i) return end
    end
end

local function record(self,entry,reason)
    forget(self,entry.ref)
    if #self.failure_order==MAX_FAILURES then
        self.failures[table.remove(self.failure_order,1)]=nil
    end
    self.failure_order[#self.failure_order+1]=entry.ref
    self.failures[entry.ref]=summary(entry,reason)
end

function Shared:issues(scope)
    local rows={}
    for _,ref in ipairs(self.failure_order) do
        local fault=self.failures[ref]
        if not scope or fault.id==scope then
            rows[#rows+1]={id=fault.id,provider=fault.provider,key=fault.key,
                listener=fault.listener,reason=fault.reason}
        end
    end
    for _,route in ipairs(sorted(self.listeners)) do
        local bucket=self.listeners[route]
        for _,id in ipairs(sorted(bucket)) do
            local entry=bucket[id]
            if (not scope or entry.owner.id==scope) and not self.failures[entry.ref] then
                local _,reason,actual=lookup(self,entry.owner,entry.provider,entry.key,entry.range,entry)
                if reason then
                    local row=summary(entry,reason)
                    if reason=='interface_version' then
                        row.expected,row.actual=entry.range,actual
                    elseif reason=='mod_version' then
                        local spec=registry.schema(row.id)
                        row.expected=spec.requires[row.provider] or spec.optional[row.provider]
                        row.actual=registry.schema(row.provider).version
                    end
                    rows[#rows+1]=row
                end
            end
        end
    end
    return rows
end

function Shared:readShared(reader,provider,key,range)
    local row,reason=lookup(self,reader,self.name(provider),self.name(key),constraint(range))
    if not row then return false,reason end
    return true,copy(row.value),row.version
end

function Shared:sharedKeys(reader,provider,range)
    constraint(range)
    local result={}
    for _,id in ipairs(provider~=nil and {self.name(provider)} or sorted(self.exports)) do
        if registry.shared_access(reader.id,id) then
            local items=self.exports[id] or {}
            local spec=visible(self,reader,id)
            for _,key in ipairs(sorted(items)) do
                local row=items[key]
                if valid(row,spec,key) and (not range or versions.matches(row.version,range)) then
                    result[#result+1]={provider=id,key=key,kind=row.kind,version=row.version}
                end
            end
        end
    end
    return result
end

local function notify(self,bucket,entry,route)
    local row,reason=lookup(self,entry.owner,entry.provider,entry.key,entry.range,entry)
    -- Keep only a small identity token on subscriptions, not an old payload.
    local stamp=row and row.stamp or false
    if entry.last==stamp then
        -- A suppressed publication may have been withdrawn before retry.
        forget(self,entry.ref)
        return
    end
    entry.last=stamp
    local event={provider=entry.provider,key=entry.key,available=row~=nil,reason=reason}
    if row then
        event.kind,event.version,event.value=row.kind,row.version,copy(row.value)
    end
    -- An older coroutine may fail after a newer value has already succeeded.
    local serial=(entry.serial or 0)+1
    entry.serial=serial
    local ok=self.invoke(entry,event,entry.provider)
    if entry.serial~=serial or self.listeners[route]~=bucket or bucket[entry.id]~=entry then return end
    if ok then
        forget(self,entry.ref)
    else
        record(self,entry,'listener_error')
        bucket[entry.id]=nil
        if not next(bucket) and self.listeners[route]==bucket then self.listeners[route]=nil end
    end
end

local function limited(self,route,targets)
    local bucket=self.listeners[route]
    if not bucket then return end
    for _,id in ipairs(sorted(targets==true and bucket or targets)) do
        local entry=bucket[id]
        if entry then
            local row=lookup(self,entry.owner,entry.provider,entry.key,entry.range,entry)
            if entry.last~=(row and row.stamp or false) then record(self,entry,'feedback_limit') end
        end
    end
end

-- Lifecycle transitions publish once after successful startup or rollback.
-- Limit repeated feedback on each route independently. A second bound
-- covers callbacks that continuously create fresh routes.
local MAX_VISITS,MAX_PASSES=16,256
local function drain(self,dispatch)
    local visits,blocked={},nil
    for pass=1,MAX_PASSES do
        if not next(self.pending) then break end
        local batch=self.pending
        dispatch.batch=batch
        self.pending={}
        for _,route in ipairs(sorted(batch)) do
            local bucket,targets=self.listeners[route],batch[route]
            -- Adding distinct listeners does not feed a value back to its source.
            if targets==true then visits[route]=(visits[route] or 0)+1 end
            if targets==true and visits[route]>MAX_VISITS then
                blocked=blocked or route
                limited(self,route,targets)
            elseif bucket then
                for _,id in ipairs(sorted(targets==true and bucket or targets)) do
                    local entry=bucket[id]
                    if self.listeners[route]==bucket and entry then notify(self,bucket,entry,route) end
                    -- A new save or another coroutine may now own delivery.
                    if self.draining~=dispatch then return end
                end
            end
            batch[route]=nil
        end
    end
    if next(self.pending) then
        blocked=next(self.pending)
        for route,targets in pairs(self.pending) do limited(self,route,targets) end
        self.pending={}
    end
    if blocked then
        dfhack.printerr('[AnvilWeave] Shared data notification limit reached on '..blocked..'. Check for a feedback loop.')
    end
end

function Shared:flush()
    if self.busy() then return end
    local previous=self.draining
    if previous then
        -- Leave nested calls to the active dispatcher. A suspended observer,
        -- however, must not block other publishers in the same fortress.
        if coroutine.status(previous.thread)~='suspended' then return end
        -- Replay unfinished routes. Per-listener stamps skip delivered values.
        for route in pairs(previous.batch) do self.pending[route]=true end
    end
    if not next(self.pending) then return end
    local dispatch={thread=coroutine.running()}
    self.draining=dispatch
    local ok,err=pcall(drain,self,dispatch)
    if self.draining==dispatch then self.draining=false end
    if not ok then error(err,0) end
end

local function mark(self,provider,key)
    local route=provider..'/'..key
    if self.listeners[route] then self.pending[route]=true end
end

local function publish(self,owner,key,kind,value,version)
    self.name(key)
    local spec=registry.schema(owner.id)
    if version==nil then version='1.0.0' end
    versions.validate(version)
    assert(value~=nil,'expected a shared value')
    value=copy(value)
    local items=self.exports[owner.id] or {}
    local prev=items[key]
    if valid(prev,spec,key) and prev.kind==kind and prev.version==version and prev.value==value then
        return true,false
    end
    self.exports[owner.id]=items
    items[key]={kind=kind,value=value,version=version,mod_version=spec.version,stamp={},
        schema=kind=='config' and spec.config or nil}
    mark(self,owner.id,key)
    self:flush()
    return true,true
end

function Shared:shareData(owner,key,value,version)
    storage.writable()
    return publish(self,owner,key,'data',value,version)
end

function Shared:shareConfig(owner,key,version)
    storage.writable()
    local config=registry.schema(owner.id).config
    assert(config and config[self.name(key)],'expected a declared AW configuration key')
    return publish(self,owner,key,'config',owner:previewConfig()[key],version)
end

function Shared:unshare(owner,key)
    storage.writable()
    self.name(key)
    local items=self.exports[owner.id]
    if not items or not items[key] then return false end
    items[key]=nil
    if not next(items) then self.exports[owner.id]=nil end
    mark(self,owner.id,key)
    self:flush()
    return true
end

function Shared:onShared(reader,provider,key,listener,fn,range)
    storage.writable()
    local route=self.name(provider)..'/'..self.name(key)
    local id=reader.id..'/'..self.name(listener)
    local _,reason=registry.shared_access(reader.id,provider)
    assert(reason~='undeclared' and reason~='not_registered','declare a direct dependency before subscribing')
    assert(type(fn)=='function','expected a shared data listener')
    local bucket=self.listeners[route] or {}
    bucket[id]={id=id,owner=reader,provider=provider,key=key,range=constraint(range),
        listener=listener,ref=route..'/'..id,fn=fn,bus=true,label='shared/'..route..'/'..listener}
    forget(self,bucket[id].ref)
    self.listeners[route]=bucket
    -- Initial delivery is local to the new listener unless publication or
    -- reconciliation already requested a refresh of the entire route.
    local targets=self.pending[route]
    if targets~=true then
        targets=targets or {}
        targets[id]=true
        self.pending[route]=targets
    end
    self:flush()
    return true
end

function Shared:offShared(reader,provider,key,listener)
    storage.writable()
    local route=self.name(provider)..'/'..self.name(key)
    local id=reader.id..'/'..self.name(listener)
    forget(self,route..'/'..id)
    local bucket=self.listeners[route]
    if not bucket or not bucket[id] then return false end
    bucket[id]=nil
    if not next(bucket) then self.listeners[route]=nil end
    return true
end

-- One complete, validated patch is visible before the first notification.
function Shared:configured(id,values)
    local items=self.exports[id]
    if not items then return end
    for key,row in pairs(items) do
        if row.kind=='config' and values[key]~=row.value then
            row.value,row.stamp=values[key],{}
            mark(self,id,key)
        end
    end
    self:flush()
end

function Shared:clear(owner)
    for i=#self.failure_order,1,-1 do
        local ref=self.failure_order[i]
        if self.failures[ref].id==owner.id then forget(self,ref) end
    end
    for route,bucket in pairs(self.listeners) do
        for id,entry in pairs(bucket) do
            if entry.owner==owner then bucket[id]=nil end
        end
        if not next(bucket) then self.listeners[route]=nil end
    end
    for key in pairs(self.exports[owner.id] or {}) do mark(self,owner.id,key) end
    self.exports[owner.id]=nil
end

function Shared:reconcile()
    for id,items in pairs(self.exports) do
        local spec=registry.check(id) and registry.schema(id)
        local values
        for key,row in pairs(items) do
            if not spec or spec.version~=row.mod_version then
                items[key]=nil
            elseif row.kind=='config' and spec.config~=row.schema then
                -- A same-version redeclaration may change a default or remove a
                -- key. Never expose a stale value or persist a migration here.
                if not values then
                    local ok,result=pcall(settings.preview,id,spec)
                    if items~=self.exports[id] then return end
                    values=ok and result or {}
                end
                if values[key]==nil or not (spec.config and spec.config[key]) then
                    items[key]=nil
                else
                    row.schema=spec.config
                    if row.value~=values[key] then row.value,row.stamp=values[key],{} end
                end
            end
        end
        if not next(items) then self.exports[id]=nil end
    end
    -- An optional dependency's accepted range may have changed without
    -- stopping its consumer. Re-evaluate access even for unchanged values.
    for route in pairs(self.listeners) do self.pending[route]=true end
    self:flush()
end

function Shared:labels(owner)
    local labels={}
    for key,row in pairs(self.exports[owner.id] or {}) do
        labels[#labels+1]='share/'..row.kind..'/'..key..'@'..row.version
    end
    for _,bucket in pairs(self.listeners) do
        for _,entry in pairs(bucket) do
            if entry.owner==owner then labels[#labels+1]=entry.label end
        end
    end
    return labels
end
