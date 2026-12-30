--@ module=true
-- One local confirmation per client. No persistent permissions.
local lib='internal/anvilweave/'
local journal=reqscript(lib..'order-ledger')
local native=reqscript(lib..'host-work-order')
local clock=reqscript(lib..'host-time')
local directive=reqscript(lib..'sim-directive')
local copy=reqscript(lib..'queries').copySnapshot
local tickets=setmetatable({},{__mode='k'})
-- A failed first append can leave both stores empty. Keep a bounded record
-- per client (sim-control limits requests to 64). A revoked grant must not
-- erase this evidence or silently make the ID available for another write.
local failures=setmetatable({},{__mode='k'})
local fields={
    order_create={kind=true,request_id=true,job=true,amount=true},
    order_condition={kind=true,request_id=true,order_id=true,condition_index=true,expected_value=true,value=true},
}
local function valid(id)
    return type(id)=='string' and #id<=64 and id:match('^[%w_.%-]+$')
end
local function number(x,max) return math.type(x)=='integer' and x>=0 and x<=max end
local function accepts(a)
    if type(a)~='table' or getmetatable(a) or not valid(a.request_id) then return false end
    local spec=fields[a.kind]
    if not spec then return false end
    for k in pairs(a) do if not spec[k] then return false end end
    if a.kind=='order_create' then
        return a.job=='ConstructBed' and number(a.amount,99) and a.amount>0
    end
    return number(a.order_id,2147483646) and number(a.condition_index,127)
        and number(a.expected_value,9999) and number(a.value,9999) and a.value~=a.expected_value
end
function supported()
    local ok,active=pcall(journal.available)
    return ok and active and directive.supported('order_amount')
end
function release(m) tickets[m]=nil end
function clear(m)
    release(m)
    failures[m]=nil
end
local function current(t)
    if not t or t.tick~=clock.tick() then return false end
    local elapsed=clock.milliseconds()-t.ms
    return elapsed>=0 and elapsed<30000
end
function enabled(m,kind)
    local t=tickets[m]
    if not t or t.kind~=kind then return false end
    local ok,active=pcall(current,t)
    if not ok or not active then release(m);return false end
    return true
end
local function inspect(m,id,a,max_lines)
    if not supported() then return nil,'unsupported_host' end
    local key=journal.identify(m,id)
    local sig=a and journal.signature(a)
    local failed=failures[m] and failures[m][id]
    if failed and failed.key~=key then return nil,'identity_unknown' end
    if failed and sig and failed.sig~=sig then return nil,'request_conflict' end
    local r,err,p,checking=journal.lookup(key,sig or failed and failed.sig,max_lines)
    -- Only a completed check of two empty records permits this fallback.
    -- Never mask a torn journal, a pending lookup or fresh durable evidence.
    if not r and not err and failed then
        r={state='needs_review',observation='unknown',kind=failed.kind,
            order_id=failed.order_id,reason=failed.reason,session_only=true}
    end
    if r then
        r.request_id=id
        -- The two durable records describe the past. A later production step
        -- can invalidate the exact post-write snapshot, never the spent ID.
        r.transaction=r.session_only and 'incomplete' or r.state=='applied' and 'committed' or r.reason
        if p then
            assert(accepts(p.action) and p.action.request_id==id)
            r.kind=p.action.kind
            r.observation=native.observe(p.action,p.proof)
            if r.state=='applied' and r.observation~='after' then
                r.state,r.reason='needs_review','current_state_unconfirmed'
            end
        end
        if not a then
            if p and r.transaction=='committed' then
                local ok,progress=pcall(native.progress,p.action,p.proof)
                r.progress=ok and progress or {state='unknown',reason='partial_read'}
            else
                r.progress={state='unknown',reason=r.reason}
            end
        end
    end
    return r,err,key,sig,checking
end
function status(m,id,max_lines)
    if not valid(id) then return nil,'invalid_request' end
    local ok,r,err,_,_,checking=pcall(inspect,m,id,nil,max_lines)
    if not ok then return nil,'journal_unavailable' end
    if err=='journal_checking' then return nil,err,checking end
    if not r then return nil,err or 'unknown_request' end
    return r
end
local function process(m,a,mode,on)
    if not accepts(a) then return nil,'invalid_request' end
    local ok,r,err,key,sig=pcall(inspect,m,a.request_id,a)
    if not ok then return nil,'journal_unavailable' end
    if err then return nil,err end
    if r then
        if mode=='execute' and on then
            r.replayed,r.changes_world,r.reversible=true,false,false
            return r
        end
        return nil,r.state=='needs_review' and 'needs_review' or 'request_spent'
    end
    local witness,why=native.prepare(a)
    if not witness then
        if mode=='execute' then release(m) end
        return nil,why
    end
    if mode=='confirm' then
        tickets[m]={kind=a.kind,key=key,sig=sig,witness=witness,tick=clock.tick(),ms=clock.milliseconds()}
        return true
    end
    local t=tickets[m]
    local permitted=on and enabled(m,a.kind) and t.key==key and t.sig==sig
    local matches=permitted and native.same(t.witness,witness)
    local result=copy(a)
    result.order_id=witness.order_id
    result.permitted=not not matches
    result.changes_world,result.reversible=true,false
    if mode=='preview' then return result end
    if not permitted then return nil,'permission_denied' end
    if not matches then release(m);return nil,'target_changed' end
    if mode~='execute' then return result end
    release(m)
    local function apply(request,proof)
        if not current(t) or journal.identify(m,a.request_id)~=key then return nil,'expired' end
        return native.apply(request,proof)
    end
    local ran,applied,reason=pcall(journal.commit,key,copy(a),witness,apply)
    if ran and applied then
        result.state,result.observation='applied','after'
    else
        result.state,result.observation='needs_review','unknown'
        result.reason=ran and reason or 'journal_unavailable'
        failures[m]=failures[m] or {}
        failures[m][a.request_id]={key=key,sig=sig,kind=a.kind,
            order_id=witness.order_id,reason=result.reason}
    end
    return result
end
function action(m,a,mode,on)
    local ok,result,err=pcall(process,m,a,mode,on)
    if not ok then release(m);return nil,'identity_unknown' end
    return result,err
end
function permission(m,a)
    release(m)
    if a==nil then return true end
    return action(m,a,'confirm',false)
end
