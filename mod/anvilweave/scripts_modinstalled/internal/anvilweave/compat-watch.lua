--@ module=true
-- Automatic checks never write. The only persistent operation is a player
-- explicitly remembering or forgetting this fortress's reference point.
local registry=reqscript('internal/anvilweave/registry')
local model=reqscript('internal/anvilweave/watch-model')
local hosts=reqscript('internal/anvilweave/hosts')
local site=reqscript('internal/anvilweave/host-site')
local data=reqscript('internal/anvilweave/data')
local key='anvilweave.ui/compat-watch'
local base,saved,current,result,ticket,observed,problem
local cooldown,delay=0,2

function reset()
    cooldown,delay=0,2
    base,saved,current,result,ticket,observed,problem=nil,nil,nil,nil,nil,nil,nil
end

local function read()
    local ok,value=pcall(data.read,key)
    if not ok then return nil,'storage_unavailable' end
    if value~=nil and (not model.valid(value) or not value.host.df or not value.host.dfhack) then
        return nil,'invalid_baseline'
    end
    return value
end

-- A lookup for repair advice must not establish a session baseline, consume
-- an alert or change a pending confirmation. Copy only known ready versions.
function reference()
    local versions={}
    if not hosts.in_fortress() or not site.loaded() then return versions end
    local snapshot=base or read()
    for id,entry in pairs(snapshot and snapshot.mods or {}) do
        if entry.ready and entry.version~='?' then versions[id]=entry.version end
    end
    return versions
end

local function inspect(auto)
    if not hosts.in_fortress() or not site.loaded() then
        reset()
        return nil,'fortress_required'
    end
    local sample=registry.watch_source()
    if not sample then return nil,'registry_unavailable' end
    -- Require two identical launcher observations before publishing an alert
    -- so registration batches do not produce transient missing dependencies.
    if observed~=sample then
        observed=sample
        if auto then return end
    end
    if current==sample and result then return result,nil,ticket end
    -- A transient read failure must not suppress the entire session. Use the
    -- existing launcher cadence with a capped delay. Explicit requests retry now.
    if current==sample and auto and problem then
        if problem~='storage_unavailable' then return nil,problem end
        if cooldown>0 then cooldown=cooldown-1;return nil,problem end
    end
    if not model.valid(sample) then return nil,'snapshot_limit' end
    if not base then
        local value,why=read()
        if why then
            current,problem=sample,why
            if why=='storage_unavailable' then
                cooldown,delay=delay-1,math.min(delay*2,60)
            end
            return nil,why
        end
        cooldown,delay=0,2
        base,saved=value or sample,value~=nil
    end
    if saved and (not sample.host.df or not sample.host.dfhack) then return nil,'host_unknown' end
    -- A provider can change its dependency range without a version bump.
    -- A fresh registry projection must recheck the current graph even when
    -- the stored schema-1 comparison itself would be identical.
    local same=current and result and model.equal(current,sample)
    local next_report=same and result or model.compare(base,sample,saved)
    local ok,review=pcall(registry.watch_review,sample,next_report)
    if not ok then review={unavailable=true,items={},counts={blocked=0,lost=0,check=0}} end
    if same and model.equal(result.review,review) then
        current=sample
        return result,nil,ticket
    end
    result=next_report
    result.review=review
    current,ticket,problem=sample,{},nil
    result.pending=result.changed
    return result,nil,ticket
end

local function safe(auto)
    local ok,r,why,stamp=pcall(inspect,auto)
    if not ok then return nil,'check_failed' end
    return r,why,stamp
end

function pending(auto)
    local r=safe(auto)
    -- Only a successful automatic observation can lend the launcher
    -- its current graph for the badge in this update.
    if auto and r then return r.pending,current end
    return r and r.pending or false
end

local function copy(t)
    if type(t)~='table' then return t end
    local val={}
    for k,v in pairs(t) do val[k]=copy(v) end
    return val
end

-- Keep the dashboard cheap even for a large graph. No per-mod copies.
function notice()
    local r=safe(false)
    if r and r.pending then
        return {counts=copy(r.review.counts),unavailable=r.review.unavailable,
            changes=#r.mods+#r.host}
    end
end

-- The stamp is an opaque reference for UI confirmations, never exported to mods.
function report()
    local r,why,stamp=safe(false)
    return copy(r),why,stamp
end

function is_current(stamp)
    local report,_,now=safe(false)
    return report~=nil and stamp~=nil and stamp==now
end

function dismiss(stamp)
    local r,why,now=safe(false)
    if not r then return nil,why end
    if stamp and stamp~=now then return nil,'stale' end
    r.pending=false
    return true
end

local function commit(forget,stamp)
    local r,why,now=safe(false)
    if not r then return nil,why end
    if stamp and stamp~=now then return nil,'stale' end
    if not forget and (not current.host.df or not current.host.dfhack) then return nil,'host_unknown' end
    -- Recheck the durable value before any operation. Never replace a damaged,
    -- newer or independently changed baseline, even with an old dialog open.
    local prior,err=read()
    if err then return nil,err end
    if not model.equal(prior,saved and base or nil) then
        reset()
        return nil,'stale'
    end
    local target
    if not forget then target=current end
    if not model.equal(prior,target) then
        local ok,ret
        if forget then ok,ret=pcall(data.delete,key)
        else ok,ret=pcall(data.write,key,target) end
        if not ok or ret==false then return nil,'write_failed' end
        local checked,reason=read()
        if reason or not model.equal(checked,target) then reset();return nil,'readback_failed' end
    end
    base,saved,result,ticket=current,not forget,nil,nil
    return true
end
function accept(stamp) return commit(false,stamp) end
function forget(stamp) return commit(true,stamp) end
