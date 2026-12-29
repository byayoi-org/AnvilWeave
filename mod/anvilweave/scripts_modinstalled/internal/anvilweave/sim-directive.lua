--@ module=true
-- One independent, short-lived confirmation for each client and operation.
-- Only detached evidence is retained between calls. Never retry a native write.
local lib='internal/anvilweave/'
local host=reqscript(lib..'hosts')
local time=reqscript(lib..'host-time')
local industry=reqscript(lib..'host-industry')
local specs={
    priority={'job_id','expected_do_now','do_now'},
    order={'order_id','expected_max_workshops','max_workshops'},
    order_amount={'order_id','expected_amount','amount'},
}
local function operation(a)
    if a.kind=='order' and (a.expected_amount~=nil or a.amount~=nil) then
        if a.expected_max_workshops~=nil or a.max_workshops~=nil then return nil end
        return 'order_amount'
    end
    return a.kind
end
local tickets=setmetatable({},{__mode='k'})
local function integer(n,limit) return math.type(n)=='integer' and n>=0 and n<=limit end
local function valid(kind,key,old,new)
    if not integer(key,2147483647) or old==new then return false end
    return kind=='priority' and type(old)=='boolean' and type(new)=='boolean'
        or kind=='order' and integer(old,16) and integer(new,16)
        or kind=='order_amount' and integer(old,9999) and old>0 and integer(new,9999) and new>0
end
function signature(a)
    local op=operation(a)
    local names=specs[op]
    if not names then return nil,'invalid_request' end
    local key,old,new=a[names[1]],a[names[2]],a[names[3]]
    if not valid(op,key,old,new) then return nil,'invalid_request' end
    return table.concat({op,key,tostring(old),tostring(new)},'/')
end
local function eligible(kind)
    local h=host.info()
    return host.in_fortress() and host.accepts('simulation-directives-v1',h,h.dfhack)
        and industry.directive_supported(kind)
end
function supported(kind)
    local ok,value=pcall(eligible,kind)
    return ok and value==true
end
-- Deliberately disjoint from the action parser and authorization tickets.
-- Plans have no execution path and do not reserve a native ID.
local reviews=setmetatable({},{__mode='k'})
local copy=reqscript(lib..'queries').copySnapshot
local plan_fields={
    create={kind=true,template_id=true,amount=true,review=true},
    condition={kind=true,order_id=true,condition_index=true,expected_value=true,value=true,review=true},
    review={kind=true,review_token=true},
}
local function inspect_plan(a)
    local key=a.template_id or a.order_id
    if not integer(key,2147483647) then return nil,'invalid_id' end
    if a.kind=='create' then
        if not integer(a.amount,9999) or a.amount<1 then return nil,'invalid_amount' end
    else
        if not integer(a.condition_index,127) then return nil,'invalid_condition_index' end
        if not integer(a.expected_value,9999) or not integer(a.value,9999)
                or a.value==a.expected_value then return nil,'invalid_threshold' end
    end
    if not supported('order_amount') then return nil,'unsupported_host' end
    local tick=time.tick()
    local ok,source,err,state=pcall(industry.order_plan,key,a.condition_index,a.review)
    if not ok then return nil,'identity_unknown' end
    if not source then return nil,err end
    if math.type(tick)~='integer' or tick<0 or time.tick()~=tick then return nil,'stale_source' end
    source.tick=tick
    local result={kind=a.kind,source_id=key,tick=tick,read_only=true,executable=false,
        reason='execution_disabled',source=source}
    if a.kind=='condition' then
        local c=source.conditions[a.condition_index+1]
        if c.value~=a.expected_value then return nil,'state_changed' end
        result.condition_index=a.condition_index
        result.before,result.after=c.value,a.value
        result.comparison=c.comparison
        result.threshold_met='unknown'
    else
        result.amount=a.amount
    end
    if a.review and not state then return nil,'identity_unknown' end
    return result,nil,state
end
function release(m,kind)
    if not kind then reviews[m]=nil end
    local active=tickets[m]
    if not active then return end
    if kind then active[kind]=nil end
    if not kind or not next(active) then tickets[m]=nil end
end
local function stamp()
    local ok,tick,ms=pcall(function() return time.tick(),time.milliseconds() end)
    if ok and math.type(tick)=='integer' and type(ms)=='number' and ms>=0 and ms<math.huge then
        return tick,ms
    end
end
-- One pending review or historical receipt per client. Opaque token identity
-- prevents collisions across clients, reloads and independent Lua runtimes.
-- No untrusted fields or native handles are stored. Never refresh on replay.
local function review(m,token)
    local p=reviews[m]
    if not p or type(token)~='table' or not rawequal(p.ref[1],token) then return nil,'unknown_review' end
    local tick,ms=stamp()
    if p.tick~=tick or ms<p.ms or ms-p.ms>=30000 then
        reviews[m]=nil
        return nil,'review_expired'
    end
    if p.receipt then
        local replay=copy(p.receipt)
        replay.replayed=true
        return replay
    end
    reviews[m]=nil
    local result,why,current=inspect_plan(p.request)
    if not result then return nil,why end
    local final,finish=stamp()
    if final~=p.tick or finish<ms or finish-p.ms>=30000 then return nil,'review_expired' end
    if current.value~=p.state.value or not industry.same_directive(current,p.state) then
        return nil,'target_changed'
    end
    result.reviewed,result.replayed=true,false
    p.receipt,p.state,p.request=copy(result),nil,nil
    reviews[m]=p
    return result
end
function plan(a,m)
    if type(a)~='table' or getmetatable(a)~=nil then return nil,'invalid_plan' end
    local fields=plan_fields[a.kind]
    if not fields then return nil,'unsupported_plan' end
    for k in pairs(a) do if not fields[k] then return nil,'invalid_plan' end end
    if a.kind=='review' then return review(m,a.review_token) end
    if a.review~=nil and type(a.review)~='boolean' then return nil,'invalid_plan' end
    if not a.review then
        local row,why=inspect_plan(a)
        return row,why
    end
    if not m then return nil,'stale_session' end
    reviews[m]=nil
    local row,why,state=inspect_plan(a)
    if not row then return nil,why end
    local tick,ms=stamp()
    if tick~=row.tick then return nil,'stale_source' end
    row.review_token={}
    reviews[m]={request=copy(a),state=state,tick=tick,ms=ms,
        ref=setmetatable({row.review_token},{__mode='v'})}
    return row
end
local function current(m,kind)
    local p=tickets[m] and tickets[m][kind]
    if not p then return end
    local tick,ms=stamp()
    if p.tick~=tick or ms<p.ms or ms-p.ms>=30000 then release(m,kind);return end
    return p
end
function enabled(m,kind,op)
    local p=current(m,kind)
    return p~=nil and (not op or p.op==op)
end
local function inspect(kind,key)
    if not supported(kind) then return nil,'unsupported_host' end
    local ok,state,err=pcall(industry.directive,kind,key)
    if not ok then return nil,'identity_unknown' end
    return state,err
end
function permission(m,kind,key,old,new,field)
    if not specs[kind] then return nil,'invalid_permission' end
    release(m,kind)
    if field~=nil and (field~='amount' or kind~='order') then return nil,'invalid_permission' end
    local op=field=='amount' and 'order_amount' or kind
    if key==nil and old==nil and new==nil then return true end
    if not valid(op,key,old,new) then return nil,'invalid_request' end
    local state,err=inspect(op,key)
    if not state then return nil,err end
    if state.value~=old then return nil,'state_changed' end
    local tick,ms=stamp()
    if not tick then return nil,'unsupported_host' end
    tickets[m]=tickets[m] or {}
    tickets[m][kind]={tick=tick,ms=ms,state=state,key=key,desired=new,op=op}
    return true
end
function preview(m,a)
    local kind=a.kind
    local op=operation(a)
    local names=specs[op]
    local key,old,new=a[names[1]],a[names[2]],a[names[3]]
    local p=current(m,kind)
    local match=p and p.op==op and p.key==key and p.desired==new and p.state.value==old
    local state,err=inspect(op,key)
    if not state then
        if match then release(m,kind) end
        return nil,err
    end
    if match and not industry.same_directive(p.state,state) then
        release(m,kind)
        return nil,'target_changed'
    end
    if state.value~=old then
        if match then release(m,kind) end
        return nil,'state_changed'
    end
    return {kind=kind,[names[1]]=key,[names[2]]=old,[names[3]]=new,
        permitted=not not match,before=old,reversible=false,changes_world=true}
end
function apply(m,a)
    local kind=a.kind
    local p=current(m,kind)
    release(m,kind)
    if not p or p.op~=operation(a) then return 'failed','permission_denied' end
    local names=specs[p.op]
    if p.key~=a[names[1]] or p.state.value~=a[names[2]] or p.desired~=a[names[3]] then
        return 'failed','permission_denied'
    end
    if not supported(p.op) then return 'failed','unsupported_host' end
    local ok,result,why=pcall(industry.directive,p.op,p.key,p.state,p.desired)
    if not ok then return 'failed','unconfirmed' end
    if result~=true then return 'failed',why or 'unconfirmed' end
    return 'applied',nil,p.desired
end
