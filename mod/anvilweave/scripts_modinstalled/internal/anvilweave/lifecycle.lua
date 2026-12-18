-- Opt-in fortress services. No client, pending timeout or attempt counter is
-- reused across maps. Declarations live in the registry, never in save data.
--@ module=true
local synchronous=reqscript('internal/anvilweave/synchronous')
local host_time=reqscript('internal/anvilweave/host-time')
local fields={start=true,stop=true,retries=true,delay_ticks=true,recover=true}
function validate(t)
    assert(type(t)=='table' and type(t.start)=='function','lifecycle.start must be a function')
    for k in pairs(t) do assert(fields[k],'unknown lifecycle field '..tostring(k)) end
    assert(t.stop==nil or type(t.stop)=='function','expected a lifecycle.stop function')
    if t.retries~=nil then
        assert(math.type(t.retries)=='integer' and t.retries>=0 and t.retries<=5,'expected 0 to 5 retries')
    end
    if t.delay_ticks~=nil then
        assert(math.type(t.delay_ticks)=='integer' and t.delay_ticks>=1 and t.delay_ticks<=403200,
            'expected a retry delay of 1 to 403200 ticks')
    end
    assert(t.recover==nil or type(t.recover)=='boolean','expected a recover boolean')
end

local Controller={}
Controller.__index=Controller
function new(registry,ready,open,release,invoke)
    return setmetatable({registry=registry,ready=ready,open=open,release=release,invoke=invoke,
        rows={},order={},suspended={},session=0},Controller)
end
function Controller:idle()
    assert(not self.busy,'cannot change registrations or lifecycle during a lifecycle transition')
end
local function guarded(self,fn,...)
    self:idle()
    self.busy=true
    local ok,err=xpcall(fn,debug.traceback,self,...)
    self.busy=false
    if not ok then error(err,0) end
end
local function context(self,r,reason)
    return {id=r.id,session=self.session,attempt=r.attempts,reason=reason}
end
local function cancel(r)
    local token=r.timer
    r.timer=nil
    if token and token.id then host_time.cancel(token.id) end
end
local function arm(self,r,amount,unit)
    local token={}
    local function fire()
        if self.rows[r.id]~=r or r.timer~=token then return end
        r.timer=nil
        if self.ready() then self:sync() end
    end
    local ok,id=pcall(host_time.after,amount,unit,fire)
    if not ok or not id then return false end
    token.id=id
    r.timer=token
    return true
end
local function retire(self,r,reason)
    cancel(r)
    local client,rule=r.client,r.active_rule
    r.client,r.active_rule=nil,nil
    if not client then return end
    r.status='stopping'
    if rule.stop then
        local ok,err=self.invoke({owner=client,label='lifecycle/stop',fn=function(ctx)
            return synchronous.call(rule.stop,ctx)
        end},context(self,r,reason))
        if not ok then r.stop_error=err end
    end
end
local function schedule_retry(self,r)
    if arm(self,r,r.def.rule.delay_ticks or 120,'ticks') then
        r.status,r.next_reason='retrying','retry'
        return true
    end
    r.last_error=r.last_error..' (retry timer unavailable)'
    r.failed,r.status=true,'failed'
end
local function failed(self,r,message,defer)
    r.last_error=message
    local rule=r.def.rule
    if r.used<(rule.retries or 0) and self.ready() then
        if defer then r.rearm=true end
        if defer or schedule_retry(self,r) then r.used=r.used+1 end
        return
    end
    r.failed,r.status=true,'failed'
end

-- Do not tear down a callback's owner while a scheduler, listener or bus
-- dispatch is walking its entries. Coalesce concurrent failures per owner.
function Controller:fault(entry,message)
    local r=self.rows[entry.owner.id]
    if not r or entry.retry or r.client~=entry.owner or r.status~='running'
        or not r.active_rule.recover or r.pending then return end
    r.pending=entry.label..'  '..message
    if not arm(self,r,1,'frames') then
        r.last_error,r.pending=r.pending..' (recovery timer unavailable)',nil
    end
end
local function provider(def,rows,retiring)
    for _,id in ipairs(def.requires) do
        local r=rows[id]
        if (retiring and retiring[id]) or not r or r.status~='running' then return id end
    end
end
local function providers_changed(a,b)
    if #a~=#b then return true end
    for i,id in ipairs(a) do if id~=b[i] then return true end end
    return false
end
local function begin(self,r)
    local rule=r.def.rule
    r.status='starting'
    r.attempts=r.attempts+1
    local client=self.open(r.id)
    r.client,r.active_rule=client,rule
    local ctx=context(self,r,r.next_reason or 'load')
    r.next_reason=nil
    local ok,err=self.invoke({owner=client,label='lifecycle/start',fn=function()
        local result,reason=synchronous.call(rule.start,client,ctx)
        if result==false then error(reason or 'start returned false',0) end
    end})
    if ok then r.status='running';return end
    retire(self,r,'start_failed')
    self.release({[r.id]='start_failed'})
    failed(self,r,err)
end

local function reconcile(self,removed,action,target)
    local plan=self.registry.lifecycle_plan()
    if not self.ready() then
        self.release({},removed)
        return
    end
    if not self.active then self.session=self.session+1;self.active=true end
    local rows,retiring={},{}
    for id,r in pairs(self.suspended) do
        if not self.registry.has_lifecycle_source(id,r.def.origin) then self.suspended[id]=nil end
    end
    for _,def in ipairs(plan.list) do
        local id=def.id
        local old=self.rows[id] or self.suspended[id]
        self.suspended[id]=nil
        local r=old
        if not old or old.def.origin~=def.origin or old.def.version~=def.version then
            -- A late opt-in can inherit an unmanaged handle under this ID.
            -- Retire it before the first managed start.
            retiring[id]=old and 'replaced' or 'adopted'
            r={id=id,attempts=0,used=0,paused=old and old.def.origin==def.origin and old.paused,
                next_reason=old and 'replaced' or 'load'}
        elseif r.client and providers_changed(old.def.requires,def.requires) then
            -- A provider can opt out without changing its ID or version.
            retiring[id]='dependency'
        end
        r.def=def
        rows[id]=r
        if target==id then
            retiring[id]=action
            r.paused=action=='stop'
            r.pending,r.rearm=nil,nil
            if action=='restart' then
                r.failed,r.used,r.last_error,r.stop_error,r.next_reason=nil,0,nil,nil,'restart'
            end
        elseif r.pending and not r.timer then
            retiring[id]='callback_failed'
        elseif def.blocked or provider(def,rows,retiring) then
            retiring[id]='dependency'
        end
    end
    -- Stop consumers first, then release the entire batch of claims at once.
    for i=#self.order,1,-1 do
        local id=self.order[i].id
        local r=self.rows[id]
        if not rows[id] then retiring[id]='removed' end
        local reason=retiring[id]
        if reason then
            retire(self,r,reason)
            if reason=='callback_failed' then failed(self,r,r.pending) end
            if reason=='removed' and self.registry.has_lifecycle_source(id,r.def.origin) then
                -- Temporary ID collision. Preserve this source's session
                -- decisions only. Never retain a client, timer or rule.
                if r.pending then failed(self,r,r.pending,true) end
                if r.status=='retrying' then r.rearm=true end
                r.def={origin=r.def.origin,version=r.def.version}
                self.suspended[id]=r
            end
            r.pending=nil
            if reason=='dependency' then r.next_reason='dependency' end
        end
    end
    self.rows,self.order=rows,plan.list
    self.release(retiring,removed)
    for _,def in ipairs(plan.list) do
        local r=rows[def.id]
        local dependency=provider(def,rows)
        r.reason=nil
        if r.paused then r.status='stopped'
        elseif r.failed then r.status='failed'
        elseif def.blocked or dependency then
            r.status='blocked'
            r.reason=def.blocked or 'Waiting for '..dependency
            r.next_reason='dependency'
        elseif r.rearm then
            r.rearm=nil
            schedule_retry(self,r)
        elseif r.timer and not r.client then r.status='retrying'
        elseif not r.client then begin(self,r) end
    end
end
function Controller:sync(removed,action,id)
    guarded(self,reconcile,removed,action,id)
    -- Includes asynchronous starts and retries. Only expose committed owners.
    if self.on_sync then self.on_sync() end
end
function Controller:shutdown(reason)
    guarded(self,function()
        for i=#self.order,1,-1 do
            retire(self,self.rows[self.order[i].id],reason or 'shutdown')
        end
        self.active,self.rows,self.order,self.suspended=false,{},{},{}
    end)
end

function Controller:published(id)
    local row=self.rows[id]
    return not self.registry.lifecycle_plan().by_id[id] or (row and row.status=='running')
end

function Controller:allow(id)
    if not self.registry.lifecycle_plan().by_id[id] then return end
    local r=self.rows[id]
    assert(r and (r.status=='running' or r.status=='starting'),
        'AnvilWeave: managed mod '..id..' is not running. Check anvilweave lifecycle '..id)
end
function warning(row)
    if row.pending then return 'lifecycle_pending' end
    if row.status=='failed' or row.status=='retrying' then return 'lifecycle_'..row.status end
    if row.stop_error then return 'lifecycle_stop_error' end
    if row.status=='blocked' and row.dependency then return 'lifecycle_blocked' end
end
function Controller:snapshot(scope)
    local report={scope=scope,fortress=self.ready(),session=self.session,mods={},
        running=0,stopped=0,blocked=0,waiting=0,retrying=0,failed=0}
    for _,def in ipairs(self.registry.lifecycle_plan().list) do
        if not scope or scope==def.id then
            local r=self.rows[def.id] or {}
            local status=r.status or (def.blocked and 'blocked' or 'waiting')
            local row={id=def.id,version=def.version,status=status,attempts=r.attempts or 0,
                retries_used=r.used or 0,retries=def.rule.retries or 0,delay_ticks=def.rule.delay_ticks or 120,
                recover=def.rule.recover==true,reason=r.reason or def.blocked,last_error=r.pending or r.last_error,
                stop_error=r.stop_error,pending=r.pending~=nil,
                dependency=status=='blocked' and not def.blocked and provider(def,self.rows) or nil}
            report.mods[#report.mods+1]=row
            report[status]=(report[status] or 0)+1
        end
    end
    return report
end
function content(report)
    local title=('Session %d   Running %d   Retry %d   Failed %d   Blocked %d   Stopped %d   Waiting %d'):format(
        report.session,report.running,report.retrying,report.failed,report.blocked,report.stopped,report.waiting)
    local intro=title..'\nOnly mods with a lifecycle declaration are listed.'
    if #report.mods==0 then intro=intro..'\nNo managed mod found.' end
    local items={{id='summary',title='Fortress lifecycle',sub=report.fortress and 'Fortress' or 'Outside fortress',
        detail=intro}}
    for _,r in ipairs(report.mods) do
        local lines={('[%s] %s %s'):format(r.status:upper(),r.id,r.version),
            ('Starts %d   Retries %d/%d   Delay %d ticks'):format(r.attempts,r.retries_used,r.retries,r.delay_ticks),
            'Callback recovery '..(r.recover and 'on' or 'off')}
        if r.reason then lines[#lines+1]=r.reason end
        if r.pending then lines[#lines+1]='Cleanup pending' end
        if r.last_error then lines[#lines+1]='Last failure  '..r.last_error end
        if r.stop_error then lines[#lines+1]='Stop failure  '..r.stop_error end
        if report.fortress then
            lines[#lines+1]='anvilweave lifecycle '..r.id..' restart'
            lines[#lines+1]='anvilweave lifecycle '..r.id..' stop'
        end
        items[#items+1]={id='lifecycle/'..r.id,owner=r.id,title=r.id,sub=r.status,
            state=(r.status=='failed' or r.status=='blocked') and 'BLOCKED' or
                (r.pending or r.status=='retrying' or r.stop_error) and 'WARNING' or nil,
            detail=table.concat(lines,'\n')}
    end
    return items,title
end
