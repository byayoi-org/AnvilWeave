--@ module=true
-- One permission per active client. A ticket contains scalar identity evidence,
-- never a native reference. It expires on the next tick, timeout or map exit.
local h=reqscript('internal/anvilweave/hosts')
local clock=reqscript('internal/anvilweave/host-time')
local people=reqscript('internal/anvilweave/host-people')
local grants=setmetatable({},{__mode='k'})
local function eligible()
    local info=h.info()
    return h.in_fortress() and h.accepts('fortress-lua',info,info.dfhack) and people.assignment_supported()
end
function supported()
    local ok,v=pcall(eligible)
    return ok and v==true
end
local function id(n) return math.type(n)=='integer' and n>=0 and n<=2147483647 end
function signature(a)
    if type(a)~='table' or getmetatable(a) or a.kind~='burrow'
        or not id(a.unit_id) or not id(a.burrow_id) or type(a.assigned)~='boolean'
        or type(a.expected_assigned)~='boolean' or a.assigned==a.expected_assigned then
        return nil,'invalid_request'
    end
    for k in pairs(a) do
        if k~='kind' and k~='request_id' and k~='unit_id' and k~='burrow_id'
            and k~='assigned' and k~='expected_assigned' then return nil,'invalid_request' end
    end
    return table.concat({'burrow',a.unit_id,a.burrow_id,a.assigned and 'add' or 'remove'},'/')
end
function release(m) grants[m]=nil end
local function current(m)
    local p=grants[m]
    if not p then return end
    local ok,ms=pcall(clock.milliseconds)
    if not ok or type(ms)~='number' or ms<p.time or ms-p.time>=30000 or clock.tick()~=p.tick then
        release(m)
        return
    end
    return p
end
function enabled(m) return current(m)~=nil end
local function inspect(u,b)
    if not supported() then return nil,'unsupported_host' end
    local ok,r,err=pcall(people.assignment,u,b)
    if not ok then return nil,'membership_unknown' end
    return r,err
end
function permission(m,u,b,desired)
    release(m)
    if u==nil and b==nil and desired==nil then return true end
    if not id(u) or not id(b) or type(desired)~='boolean' then return nil,'invalid_request' end
    local state,e=inspect(u,b)
    if not state then return nil,e end
    if state.assigned==desired then return nil,'state_changed' end
    local ok,ms=pcall(clock.milliseconds)
    if not ok or type(ms)~='number' then return nil,'unsupported_host' end
    grants[m]={state=state,uid=u,bid=b,desired=desired,time=ms,tick=clock.tick()}
    return true
end
function preview(m,a)
    local key,e=signature(a)
    if not key then return nil,e end
    local t,err=inspect(a.unit_id,a.burrow_id)
    if not t then return nil,err end
    local p=current(m)
    local permitted=p~=nil and p.uid==a.unit_id and p.bid==a.burrow_id and p.desired==a.assigned
    if permitted and (p.state.unit~=t.unit or p.state.burrow~=t.burrow or p.state.hf~=t.hf) then
        release(m)
        return nil,'target_changed'
    end
    if a.expected_assigned~=t.assigned then
        if permitted then release(m) end
        return nil,'state_changed'
    end
    return {kind='burrow',permitted=permitted,assigned=a.assigned,expected_assigned=a.expected_assigned,
        before=t.assigned,unit_id=a.unit_id,burrow_id=a.burrow_id,reversible=false,changes_world=true}
end
function apply(m,a)
    local row,e=preview(m,a)
    if not row or not row.permitted then return nil,e or 'permission_denied' end
    local p=current(m)
    if not p then return nil,'permission_denied' end
    release(m)
    local ok,changed,err=pcall(people.assignment,p.uid,p.bid,p.state)
    if not ok then return 'failed','unconfirmed' end
    if not changed then return 'failed',err end
    return 'applied'
end
