--@ module=true
-- Camera and simulation pause have independent local opt-ins. Native edits
-- require a one-shot authorization for the exact target and transition.
local lib='internal/anvilweave/'
local ui=reqscript(lib..'host-ui')
local host=reqscript(lib..'hosts')
local copy=reqscript(lib..'queries').copySnapshot
local allowed={unit=true,item=true,building=true,position=true}
local function valid(id)
    return type(id)=='string' and #id<=64 and id:match('^[%w_.%-]+$')
end
local function check_position(p)
    if type(p)~='table' then return end
    for _,k in ipairs{'x','y','z'} do
        if math.type(p[k])~='integer' or p[k]<0 or p[k]>32767 then return end
    end
    if host.valid_tile(p.x,p.y,p.z) and host.tile_visible(p.x,p.y,p.z) then
        return {x=p.x,y=p.y,z=p.z}
    end
end
local function plain(t) return type(t)=='table' and getmetatable(t)==nil end
local function pause_supported()
    local h=host.info()
    return host.accepts('fortress-lua',h,h.dfhack) and host.in_fortress()
        and type((ui.pause_state()))=='boolean'
end
local assignment
local function assignments()
    assignment=assignment or reqscript(lib..'sim-assignment')
    return assignment
end
local directive
local function directives()
    directive=directive or reqscript(lib..'sim-directive')
    return directive
end
local function is_directive(kind) return kind=='priority' or kind=='order' end
local tx
local function transactions()
    tx=tx or reqscript(lib..'sim-order')
    return tx
end
local function persistent(k) return k=='order_create' or k=='order_condition' end
local keys={locate={kind=true,target=true,id=true,pos=true,request_id=true},
    priority={kind=true,job_id=true,do_now=true,expected_do_now=true,request_id=true},
    order={kind=true,order_id=true,max_workshops=true,expected_max_workshops=true,
        amount=true,expected_amount=true,request_id=true},
    burrow={kind=true,unit_id=true,burrow_id=true,assigned=true,expected_assigned=true,request_id=true},
    pause={kind=true,paused=true,expected_paused=true,request_id=true}}
local function parse(a,preview)
    if not plain(a) then return nil,'invalid_request' end
    local fields=keys[a.kind]
    if not fields then return nil,'unsupported_action' end
    for k in pairs(a) do if not fields[k] then return nil,'invalid_request' end end
    if (not preview or a.request_id~=nil) and not valid(a.request_id) then return nil,'invalid_request' end
    if is_directive(a.kind) then return directives().signature(a) end
    if a.kind=='burrow' then
        local sig,err=assignments().signature(a)
        if not sig then return nil,err end
        return 'burrow/'..sig
    elseif a.kind=='pause' then
        if type(a.paused)~='boolean' or type(a.expected_paused)~='boolean' then return nil,'invalid_request' end
        return 'pause/'..tostring(a.expected_paused)..'/'..tostring(a.paused)
    end
    if not allowed[a.target] then return nil,'unsupported_action' end
    if a.target=='position' then
        local p=a.pos
        if not plain(p) or a.id~=nil then return nil,'invalid_position' end
        for k in pairs(p) do if k~='x' and k~='y' and k~='z' then return nil,'invalid_position' end end
        for _,key in ipairs{'x','y','z'} do
            if math.type(p[key])~='integer' or p[key]<0 or p[key]>32767 then return nil,'invalid_position' end
        end
        return table.concat({'locate','position',p.x,p.y,p.z},'/')
    end
    if a.pos~=nil or math.type(a.id)~='integer' or a.id<0 or a.id>2147483647 then return nil,'invalid_id' end
    -- Object coordinates can change between retries. Match the command as
    -- received and return the previous receipt, without chasing the target.
    return 'locate/'..a.target..'/'..a.id
end
local function target(m,a)
    if is_directive(a.kind) then return directives().preview(m,a) end
    if a.kind=='burrow' then return assignments().preview(m,a) end
    if a.kind=='pause' then
        if not pause_supported() then return nil,'unsupported_host' end
        local before=ui.pause_state()
        return {kind='pause',paused=a.paused,expected_paused=a.expected_paused,before=before,
            matches=before==a.expected_paused,reversible=false,changes_world=false}
    end
    local p,token
    if a.target=='position' then p=a.pos
    else
        token=m:objectRef(a.target,a.id)
        if not token then return nil,'missing_target' end
        local row=m:resolveRef(token)
        if not row then return nil,'missing_target' end
        if a.target=='unit' and not host.sim_visible(host.find_unit(a.id)) then return nil,'hidden_target' end
        if a.target=='item' then
            local it=m:item(a.id)
            if not it or it.flags.hidden then return nil,'hidden_target' end
        end
        p=row.pos
    end
    local pos=check_position(p)
    if not pos then return nil,'hidden_target' end
    return {kind='locate',target=a.target,id=a.id,pos=pos,reversible=false,changes_world=false},token
end
function new()
    local states={}
    local service={}
    function service.release(m)
        states[m]=nil
        if tx then tx.release(m) end
        if directive then directive.release(m) end
    end
    function service.workOrderReceipt(m,id,options)
        local max_lines
        if options~=nil then
            if not plain(options) then return nil,'invalid_request' end
            for k in pairs(options) do
                if k~='max_lines' then return nil,'invalid_request' end
            end
            max_lines=options.max_lines
            if math.type(max_lines)~='integer' or max_lines<1 or max_lines>128 then
                return nil,'invalid_request'
            end
        end
        return transactions().status(m,id,max_lines)
    end
    function service.planWorkOrder(m,request)
        return directives().plan(request,m)
    end
    function service.actionCapabilities(m)
        local s=states[m]
        local ok,supported=pcall(pause_supported)
        local available,burrow=pcall(function() return assignments().supported() end)
        local active=not not (s and s.burrow and assignments().enabled(m))
        local d=directives()
        local priority=not not (s and s.priority and d.enabled(m,'priority'))
        local order=not not (s and s.order and d.enabled(m,'order','order'))
        local amount=not not (s and s.order and d.enabled(m,'order','order_amount'))
        local can_plan=d.supported('order_amount')
        local durable=can_plan and transactions().supported()
        local create=not not (durable and s and s.order_create and tx.enabled(m,'order_create'))
        local condition=not not (durable and s and s.order_condition and tx.enabled(m,'order_condition'))
        return {locate=true,enabled=not not (s and s.locate),
            world_writes=active or priority or order or amount or create or condition,
            priority=d.supported('priority'),priority_enabled=priority,
            order=d.supported('order'),order_enabled=order,
            order_amount=can_plan,order_amount_enabled=amount,
            order_planning=can_plan,order_plan_review=can_plan,order_create=durable,order_condition=durable,
            order_receipt_paging=durable,order_progress=durable,
            order_create_enabled=create,order_condition_enabled=condition,
            burrow=available and burrow==true,burrow_enabled=active,
            pause=ok and supported==true,pause_enabled=not not (s and s.pause),
            batch=false,request_limit=64,permission='local_session',undo=false}
    end
    function service.enableActions(m,p)
        if not plain(p) or not next(p) then return nil,'invalid_permission' end
        for k,v in pairs(p) do
            if (not keys[k] and not persistent(k)) or type(v)~='boolean' then return nil,'invalid_permission' end
            if v and persistent(k) and not transactions().enabled(m,k) then return nil,'permission_denied' end
            if v and is_directive(k) and not directives().enabled(m,k) then return nil,'permission_denied' end
        end
        if p.pause and not pause_supported() then return nil,'unsupported_host' end
        if p.burrow and not assignments().enabled(m) then return nil,'permission_denied' end
        local s=states[m] or {requests={},count=0}
        for k,v in pairs(p) do s[k]=v end
        states[m]=s
        return true
    end
    function service.previewAction(m,a)
        if plain(a) and persistent(a.kind) then
            return transactions().action(m,a,'preview',states[m] and states[m][a.kind])
        end
        local key,why=parse(a,true)
        if not key then return nil,why end
        local r,err=target(m,a)
        if not r then return nil,err end
        r.permitted=not not (states[m] and states[m][a.kind] and (not r.changes_world or r.permitted))
        return r
    end
    local function prepare(m,a,execute)
        if plain(a) and persistent(a.kind) then
            local s=states[m]
            if not s or not s[a.kind] then return nil,'permission_denied' end
            local prev=s.requests[a.request_id]
            if prev and not prev.durable then return nil,'request_conflict' end
            if not prev and s.count>=64 then return nil,'request_limit' end
            local r,err=transactions().action(m,a,execute and 'execute' or 'validate',true)
            if execute and r and not prev then
                s.requests[a.request_id]={durable=true,result=copy(r)}
                s.count=s.count+1
            end
            return r,err
        end
        local key,why=parse(a)
        if not key then return nil,why end
        local state=states[m]
        if not state or not state[a.kind] then return nil,'permission_denied' end
        local prev=state.requests[a.request_id]
        if execute and prev then
            if prev.key~=key then return nil,'request_conflict' end
            local reply=copy(prev.result)
            reply.replayed=true
            return reply
        end
        if not prev and state.count>=64 then return nil,'request_limit' end
        if a.kind=='burrow' and not assignments().enabled(m) then return nil,'permission_denied' end
        if is_directive(a.kind) and not directives().enabled(m,a.kind) then return nil,'permission_denied' end
        if not ui.input_allowed() then return nil,'ui_busy' end
        local r,ref=target(m,a)
        if not r then return nil,ref end
        if prev and prev.key~=key then return nil,'request_conflict' end
        if r.changes_world and not r.permitted then return nil,'permission_denied' end
        if r.matches==false then return nil,'state_changed' end
        r.permitted=true
        if not execute then return r end
        if a.kind=='locate' and ref and not m:resolveRef(ref) then return nil,'target_changed' end
        if r.kind=='locate' and not check_position(r.pos) then return nil,'target_changed' end
        r.request_id=a.request_id
        r.state='pending'
        state.requests[a.request_id]={key=key,result=r}
        state.count=state.count+1
        if is_directive(r.kind) then
            local ok,status,reason,after=pcall(directives().apply,m,a)
            directives().release(m,r.kind)
            if ok and status=='applied' then
                r.state,r.after='applied',after
            else
                r.state,r.reason='failed',ok and reason or 'readback_failed'
            end
        elseif r.kind=='burrow' then
            local ok,status,reason=pcall(assignments().apply,m,a)
            assignments().release(m)
            if ok and status=='applied' then
                r.state='applied'
                r.after=a.assigned
            else
                r.state='failed'
                r.reason=ok and reason or 'readback_failed'
            end
        elseif r.kind=='pause' then
            local ok,after,reason=pcall(ui.set_pause,r.expected_paused,r.paused)
            if ok and type(after)=='boolean' then r.after=after end
            if r.after==r.paused then
                r.state=r.before==r.after and 'unchanged' or 'applied'
            else
                r.state='failed'
                r.reason=ok and reason or 'readback_failed'
            end
        else
            local p=r.pos
            local ok,status=pcall(ui.reveal,p.x,p.y,p.z)
            r.state=ok and status~=false and 'requested' or 'failed'
        end
        return copy(r)
    end
    function service.validateAction(m,a)
        return prepare(m,a,false)
    end
    function service.actionStatus(m,key)
        local row=states[m] and states[m].requests[key]
        if not row then return nil,'unknown_request' end
        if row.durable then return transactions().status(m,key) end
        return copy(row.result)
    end
    function service.executeAction(m,a)
        return prepare(m,a,true)
    end
    return service
end
