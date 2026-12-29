-- Resource requests are immutable. Only plan changes allocate a new queue.
--@ module=true

local Claims = {}
Claims.__index = Claims

-- The standalone worldgen allocator never attaches handoff callbacks.
-- Only a host supplying the synchronous guard can register them.
function new(name, report, call)
    assert(not report or type(call)=='function','missing synchronous callback guard')
    return setmetatable({name=name,report=report,call=call,queue={},index={},owners={},blocked={},pins={}},Claims)
end

function Claims:assert_idle()
    assert(not self.notifying, 'cannot change ownership during onLost')
end

-- Optional local change marker for a read-only observer. No claims or
-- callbacks are installed. Unobserved keys disappear with the last snapshot.
function Claims:change_marker(key)
    self.markers=self.markers or setmetatable({},{__mode='v'})
    local marker=self.markers[key]
    if not marker then marker={n=0};self.markers[key]=marker end
    return marker
end

local function group(self, values)
    assert(type(values)=='table' and not getmetatable(values), 'expected a resource list')
    local names = {}
    for i,value in pairs(values) do
        assert(type(i)=='number' and math.tointeger(i) and i>=1, 'expected a dense resource list')
        self.name(value)
        names[#names+1]=value
    end
    assert(#names>0,'expected at least one resource')
    for i=1,#names do assert(values[i]~=nil, 'expected a dense resource list') end
    table.sort(names)
    for i=2,#names do assert(names[i]~=names[i-1], 'duplicate resource: '..names[i]) end
    return names
end

local function higher(a,b)
    if a.priority~=b.priority then return a.priority>b.priority end
    if a.client.id~=b.client.id then return a.client.id<b.client.id end
    return a.names[1]<b.names[1]
end

local function first_block(owners,req)
    for _,name in ipairs(req.names) do
        if owners[name] and owners[name]~=req then return name end
    end
end

-- A blocked request never reserves a subset. A lower ranked request can
-- therefore use a free member until the entire higher ranked set is available.
local function plan(queue,pins)
    local owners,blocked={},{}
    for r in pairs(pins) do
        for _,name in ipairs(r.names) do owners[name]=r end
    end
    for _,r in ipairs(queue) do
        local conflict=first_block(owners,r)
        if conflict then blocked[r]=conflict
        else
            for _,name in ipairs(r.names) do owners[name]=r end
        end
    end
    return owners,blocked
end

local function holder(owners,name)
    local req=owners[name]
    return req and req.client.id
end

-- A grouped callback runs once, against the old state, with private copies.
local function notify(self,r,owners,reason,fn,label)
    fn=fn or r.onLost
    if not fn then return end
    local resource=r.names[1]
    local nextOwner=holder(owners,resource)
    if r.many then
        resource,nextOwner={},{}
        for i,name in ipairs(r.names) do
            resource[i],nextOwner[name]=name,holder(owners,name)
        end
    end
    -- Never suspend a handoff with the shared queue locked. A yielded
    -- preemption is a veto; mandatory release and unload still complete.
    self.notifying=true
    local ok,result,detail=pcall(self.call,fn,resource,nextOwner,reason)
    local failure
    if not ok or result==false then
        if not ok then detail=result end
        local readable,message=pcall(tostring,detail or 'handoff declined')
        failure=('[AnvilWeave/%s] %s(%s, %s): %s'):format(
            r.client.id,label or (r.rollback and 'release' or 'onLost'),table.concat(r.names,','),reason,readable and message or 'unprintable error')
    end
    self.notifying=false
    return failure
end

local function report(self,err)
    if not err or not self.report then return end
    self.notifying=true
    pcall(self.call,self.report,err)
    self.notifying=false
end

local function changed(self,key)
    local marker=self.markers and self.markers[key]
    if marker then marker.n=marker.n+1 end
    local stock=self.markers and self.markers['@inventory']
    if self.item_signal or stock then
        local id=key:match('^item%.(%d+)$') or key:match('^military%.item%.(%d+)$')
        if id then
            if stock then stock.n=stock.n+1 end
            if self.item_signal then pcall(self.item_signal,tonumber(id)) end
        end
    end
end
-- Commit only after every preemption has been accepted. On mandatory removal
-- another holder may veto an indirect takeover. Keep it in place, recompute
-- the remaining winners, and retry on the next claim touching that holder.
local function change(self,remove,add,reason)
    local queue,index,pins={},{},{}
    if add then queue[1]=add end
    for _,r in ipairs(self.queue) do
        if not remove[r] then
            queue[#queue+1]=r
            if self.pins[r] then pins[r]=true end
        end
    end
    table.sort(queue,higher)
    for _,r in ipairs(queue) do
        local row=index[r.client] or {}
        index[r.client]=row
        for _,name in ipairs(r.names) do row[name]=r end
    end
    if add then
        for _,name in ipairs(add.names) do
            local r=self.owners[name]
            if r then pins[r]=nil end
        end
    end
    local owners,blocked=plan(queue,pins)
    local notified={}
    while true do
        local losing,released={},{}
        for _,old in ipairs(self.queue) do
            local name=old.names[1]
            local nextReq=owners[name]
            if self.owners[name]==old and not notified[old] and (add or not remove[old])
                    and (not nextReq or nextReq.client~=old.client) then
                losing[#losing+1]=old
            end
        end
        local refused,failure
        -- Preflight the whole plan before any holder detaches.
        for _,r in ipairs(losing) do
            if r.prepare then
                failure=notify(self,r,owners,'preempted',r.prepare,'prepare')
                if failure then refused=r break end
            end
        end
        if not refused then
            for _,r in ipairs(losing) do
                notified[r]=true
                -- The failing callback may already have detached part of a group.
                if r.rollback then released[#released+1]=r end
                failure=notify(self,r,owners,'preempted')
                if failure then refused=r break end
            end
        end
        if not refused then break end
        for i=#released,1,-1 do
            local r=released[i]
            report(self,notify(self,r,owners,'aborted',r.rollback,'rollback'))
            notified[r]=nil
        end
        if add then return failure,refused end
        report(self,failure)
        pins[refused]=true
        owners,blocked=plan(queue,pins)
    end
    if not add then
        for _,old in ipairs(self.queue) do
            if remove[old] and self.owners[old.names[1]]==old then
                report(self,notify(self,old,owners,reason))
            end
        end
    end
    if self.markers or self.item_signal then
        for key,old in pairs(self.owners) do
            if owners[key]~=old then changed(self,key) end
        end
        for key in pairs(owners) do
            if not self.owners[key] then changed(self,key) end
        end
    end
    self.queue,self.index,self.owners,self.blocked,self.pins=queue,index,owners,blocked,pins
end

-- Overlapping requests from different clients compete. A single client must
-- explicitly withdraw an old request before changing its membership.
local function lookup(self,client,names,many)
    local row=self.index[client]
    if not row then return end
    local old=row[names[1]]
    for _,name in ipairs(names) do
        if old~=row[name] then return nil,true end
    end
    if old and (#old.names~=#names or old.many~=many) then return nil,true end
    return old
end

local function request(self,client,names,many,priority,onLost)
    if priority==nil then priority=0 end
    priority=assert(type(priority)=='number' and math.tointeger(priority),'expected an integer priority')
    assert(onLost==nil or self.call,'missing synchronous callback guard')
    local prepare,rollback
    if type(onLost)=='table' then
        assert(not getmetatable(onLost),'expected a plain handoff table')
        for key in pairs(onLost) do
            assert(key=='prepare' or key=='release' or key=='rollback','unknown handoff key')
        end
        prepare,rollback,onLost=onLost.prepare,onLost.rollback,onLost.release
        assert(prepare==nil or type(prepare)=='function','expected a prepare callback')
        assert(type(onLost)=='function' and type(rollback)=='function','expected release and rollback callbacks')
    else
        assert(onLost==nil or type(onLost)=='function','expected an onLost callback')
    end
    local old,overlap=lookup(self,client,names,many)
    assert(not overlap,'overlapping request from this mod: release the previous request first')
    if old and not onLost then
        onLost,prepare,rollback=old.onLost,old.prepare,old.rollback
    end
    local r=old
    if not old or old.priority~=priority or old.onLost~=onLost
            or old.prepare~=prepare or old.rollback~=rollback or next(self.pins) then
        r={client=client,names=names,many=many,priority=priority,onLost=onLost,
            prepare=prepare,rollback=rollback}
        local remove={}
        if old then remove[old]=true end
        local failure,refused=change(self,remove,r)
        if failure then return false,refused.client.id,failure end
    end
    local conflict=self.blocked[r]
    if many then
        return not conflict,holder(self.owners,conflict or names[1]),nil,conflict
    end
    return not conflict,holder(self.owners,names[1])
end

function Claims:claim(client,resource,priority,onLost)
    self:assert_idle()
    self.name(resource)
    return request(self,client,{resource},false,priority,onLost)
end

function Claims:claimMany(client,resources,priority,onLost)
    self:assert_idle()
    return request(self,client,group(self,resources),true,priority,onLost)
end

local function withdraw(self,client,names,many)
    local old=lookup(self,client,names,many)
    if not old then return false end
    change(self,{[old]=true},nil,'released')
    return true
end

function Claims:release(client,resource)
    self:assert_idle()
    self.name(resource)
    return withdraw(self,client,{resource},false)
end

function Claims:releaseMany(client,resources)
    self:assert_idle()
    return withdraw(self,client,group(self,resources),true)
end

function Claims:item_owners(id)
    local owners=self.owners
    if not next(owners) then return end
    return holder(owners,'item.'..id),holder(owners,'military.item.'..id)
end

function Claims:holder(_,resource)
    self.name(resource)
    return holder(self.owners,resource)
end

function Claims:owns(client,resource)
    self.name(resource)
    local r=self.owners[resource]
    return r~=nil and r.client==client
end

function Claims:ownsMany(client,resources)
    -- Reused, sorted arrays are common in per-frame rendering callbacks.
    -- Check every key (including extras) without constructing a new list.
    local row=self.index[client]
    if row and type(resources)=='table' and not getmetatable(resources) then
        local old=row[resources[1]]
        if old and old.many then
            local n=0
            for i,name in pairs(resources) do
                if old.names[i]~=name then n=-1; break end
                n=n+1
            end
            if n==#old.names then return not self.blocked[old] end
        end
    end
    local r=lookup(self,client,group(self,resources),true)
    return r~=nil and not self.blocked[r]
end

function Claims:clear(client)
    self:clear_clients({[client]=true})
end

function Claims:clear_clients(excluded)
    self:assert_idle()
    local remove={}
    for _,r in ipairs(self.queue) do
        if not excluded or excluded[r.client] then remove[r]=true end
    end
    if next(remove) then change(self,remove,nil,'cleared') end
end

function Claims:labels(client)
    local result={}
    for _,r in ipairs(self.queue) do
        if r.client==client then
            local conflict=self.blocked[r]
            local state=conflict and 'waiting for '..holder(self.owners,conflict) or 'held'
            if conflict and r.many then state=state..' on '..conflict end
            result[#result+1]='claim/'..table.concat(r.names,'+')..' ('..state..')'
        end
    end
    table.sort(result)
    return result
end

local function members(r)
    if not r.many then return end
    local names={}
    for i,name in ipairs(r.names) do names[i]=name end
    return names
end

function Claims:snapshot()
    local result,rows={},{}
    for name,r in pairs(self.owners) do
        local row={resource=name,owner=r.client.id,priority=r.priority,waiting=0,waiters={},
            resources=members(r)}
        rows[name]=row
        result[#result+1]=row
    end
    for _,r in ipairs(self.queue) do
        local conflict=self.blocked[r]
        if conflict then
            for _,name in ipairs(r.names) do
                local row=rows[name]
                if row then
                    row.waiting=row.waiting+1
                    row.waiters[row.waiting]={id=r.client.id,priority=r.priority,resources=members(r),
                        blocked_resource=r.many and conflict or nil,
                        blocked_by=r.many and holder(self.owners,conflict) or nil}
                end
            end
        end
    end
    table.sort(result,function(a,b) return a.resource<b.resource end)
    return result
end
