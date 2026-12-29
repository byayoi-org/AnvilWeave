--@ module=true
-- Synchronous host boundary for the transaction service. No IDs are reserved.
-- Only .proof can leave this process. A matching observation by itself never
-- establishes authorship and never permits an automatic retry.
local lib='internal/anvilweave/'
local host=reqscript(lib..'hosts')
local industry=reqscript(lib..'host-industry')
local jobs=reqscript(lib..'host-jobs')
local ui=reqscript(lib..'host-ui')
local time=reqscript(lib..'host-time')
local digest=reqscript(lib..'sha256').digest

function same(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function integer(n,max) return math.type(n)=='integer' and n>=0 and n<=max end
local function base(v) return type(v)=='table' and v[0]==nil and 1 or 0 end
local function check(a)
    if a.kind=='order_create' then
        if a.job~='ConstructBed' or not integer(a.amount,99) or a.amount==0 then return nil,'invalid_request' end
        if type(dfhack.run_command)~='function' or not integer(df.job_type.ConstructBed,2147483647)
            or not integer(df.workquota_frequency_type.OneTime,2147483647) then return nil,'unsupported_host' end
    elseif a.kind~='order_condition' or not integer(a.order_id,2147483646)
            or not integer(a.condition_index,127) or not integer(a.expected_value,9999)
            or not integer(a.value,9999) or a.expected_value==a.value then return nil,'invalid_request' end
    local h=host.info()
    if not host.in_fortress() or not host.accepts('simulation-directives-v1',h,h.dfhack)
        or not industry.directive_supported('order_amount') then return nil,'unsupported_host' end
    if not ui.input_allowed() then return nil,'ui_busy' end
    if ui.pause_state()~=true then return nil,'pause_required' end
    return true
end

-- Digest a bounded canonical description of the selected order, including
-- hidden predicates. Exclude transient identity stamps from persisted data.
local function description(record)
    local parts,budget={},65536
    local function append(s)
        budget=budget-#s
        if budget<0 then error('oversize') end
        parts[#parts+1]=s
    end
    local function write(v)
        if type(v)=='table' then
            append('{')
            local keys={}
            for k in pairs(v) do if k~='stamp' then keys[#keys+1]=k end end
            table.sort(keys,function(a,b)
                if type(a)==type(b) then return a<b end
                return type(a)<type(b)
            end)
            for _,k in ipairs(keys) do write(k);write(v[k]) end
            append('}')
        elseif type(v)=='boolean' then append(v and 'T' or 'F')
        elseif math.type(v)=='integer' then append(tostring(v)..';')
        elseif type(v)=='string' then append('s'..#v..':'..v)
        else error('unrecognized evidence') end
    end
    write(record)
    return digest(table.concat(parts))
end

-- Also check unrelated rows. Do not accidentally accept a DFHack merge,
-- replaced object, altered predicate or allocator advance without an append.
local function inspect(a,created)
    local ok,why=check(a)
    if not ok then return nil,why end
    local q=df.global.world.manager_orders
    local list,next_id=q.all,q.manager_order_next_id
    if not integer(next_id,2147483647) then return nil,'allocator_unknown' end
    local creating=a.kind=='order_create'
    local n=#list-(created and 1 or 0)
    local prior=next_id-(created and 1 or 0)
    if n<0 or n>128 then return nil,'scan_limit' end
    if prior<0 or prior>=2147483647 then return nil,'allocator_unknown' end
    local id=creating and prior or a.order_id
    local w={tick=time.tick(),order_id=id,next_id=prior,rows={}}
    if not integer(w.tick,2147483647) then return nil,'identity_unknown' end
    local first=base(list)
    local volumes,seen,conditions,budget={},{},{},512
    local target
    for i=first,first+n-1 do
        local o=list[i]
        if not integer(o.id,2147483646) or o.id>=prior then return nil,'allocator_conflict' end
        if seen[o.id] then return nil,'ambiguous_target' end
        seen[o.id]=true
        if creating then
            if math.type(o.amount_total)~='integer' or math.type(o.amount_left)~='integer' then
                return nil,'identity_unknown'
            end
            volumes[#volumes+1]=table.concat({o.id,o.amount_total,o.amount_left},':')
        end
        local links=o.order_conditions
        budget=budget-#links-#o.item_conditions
        if budget<0 or #links>128 or #o.item_conditions>128 then return nil,'scan_limit' end
        for j=base(links),base(links)+#links-1 do
            if not integer(links[j].order_id,prior-1) then return nil,'allocator_conflict' end
        end
        -- An aliased predicate would change more than one slot on assignment.
        if not creating then
            local v=o.item_conditions
            for j=base(v),base(v)+#v-1 do
                local stamp=host.instance_stamp(v[j])
                if not stamp then return nil,'identity_unknown' end
                if conditions[stamp] then return nil,'ambiguous_target' end
                conditions[stamp]=true
            end
        end
        if o.id==id then
            target=o
        else
            local tag=host.instance_stamp(o)
            local record=industry.order_evidence(o)
            if not tag or not record then return nil,'identity_unknown' end
            w.rows[#w.rows+1]={stamp=tag,record=record,total=o.amount_total,left=o.amount_left}
        end
    end
    if creating then
        local idle,err=jobs.directive_target('order',id)
        if not idle then return nil,err end
        if created then
            local o=list[first+n]
            if not o or o.id~=id or o.job_type~=df.job_type.ConstructBed
                or o.frequency~=df.workquota_frequency_type.OneTime
                or o.amount_total~=a.amount or o.amount_left~=a.amount or o.workshop_id~=-1
                or o.status.active~=false or o.status.validated~=false or o.max_workshops~=0
                or #o.item_conditions~=0 or #o.order_conditions~=0
                or not host.instance_stamp(o) then return nil,'unconfirmed' end
        end
        w.proof={kind=a.kind,order_id=id,queue=digest(table.concat(volumes,',')),job=a.job,amount=a.amount}
        return w
    end
    local idx=a.condition_index
    local row,err,state=industry.order_plan(id,idx,true)
    if not row then return nil,err end
    if not target or host.instance_stamp(target)~=state.stamp then return nil,'target_changed' end
    local v=target.item_conditions
    local slot=idx+base(v)
    local condition=v[slot]
    if host.instance_stamp(condition)~=state.conditions[idx+1] then return nil,'target_changed' end
    local value=row.conditions[idx+1].value
    local snapshot=state.evidence.item_conditions[slot]
    if not snapshot or snapshot.compare_val~=value then return nil,'partial_read' end
    snapshot.compare_val=a.expected_value
    w.target=state
    w.proof={kind=a.kind,order_id=id,condition_index=idx,expected_value=a.expected_value,
        value=a.value,amount=state.value,definition=description(state.evidence)}
    return w,nil,value,condition
end

local function before(a)
    local w,err,value,obj=inspect(a,false)
    if not w then return nil,err end
    if value~=a.expected_value then return nil,'state_changed' end
    return w,nil,obj
end
function prepare(a)
    local ok,w,err=pcall(before,a)
    if not ok then return nil,'identity_unknown' end
    return w,err
end
local function commit(a,witness)
    local w,err,condition=before(a)
    if not w then return nil,err end
    if not same(w,witness) then return nil,'target_changed' end
    local creating=a.kind=='order_create'
    if creating then
        -- Explicit positive quantity suppresses the command's merge mode.
        if dfhack.run_command('workorder','ConstructBed',tostring(a.amount))~=0 then
            return nil,'unconfirmed'
        end
    else
        condition.compare_val=a.value
    end
    local post,_,value=inspect(a,creating)
    if not same(w,post) or value~=a.value then return nil,'unconfirmed' end
    return true
end
function apply(a,witness)
    local ok,result,err=pcall(commit,a,witness)
    if not ok then return nil,'unconfirmed' end
    return result,err
end
local function lookup(a,proof)
    local created=a.kind=='order_create' and
        df.global.world.manager_orders.manager_order_next_id==proof.order_id+1
    local w,_,value=inspect(a,created)
    if not w or not same(w.proof,proof) then return 'unknown' end
    if a.kind=='order_create' then return created and 'after' or 'before' end
    if value==a.value then return 'after' end
    if value==a.expected_value then return 'before' end
    return 'unknown'
end
function observe(a,proof)
    local ok,result=pcall(lookup,a,proof)
    return ok and result or 'unknown'
end

-- This read path is deliberately separate from the authorization and exact
-- read-back paths. A running order is ineligible for a new write. It can
-- still be useful to show the player what the manager is doing with it.
local function track(a,proof)
    local tick=time.tick()
    local function result(state,reason) return {state=state,reason=reason,tick=tick} end
    local q=df.global.world.manager_orders
    local list,next_id=q.all,q.manager_order_next_id
    local id=proof.order_id
    if not integer(id,2147483646) or proof.kind~=a.kind or
            not integer(next_id,2147483647) or next_id<=id then
        return result('unknown','allocator_conflict')
    end
    if #list>4096 then return result('unknown','scan_limit') end
    local first,o=base(list)
    for i=first,first+#list-1 do
        local row=list[i]
        if not row or not integer(row.id,next_id-1) then return result('unknown','identity_unknown') end
        if row.id==id then
            if o then return result('unknown','ambiguous_target') end
            o=row
        end
    end
    -- Disappearance can be deletion, cancellation or completion. A job or
    -- physical item with a similar type cannot resolve that distinction.
    if not o then return result('absent','missing_target') end
    local total,left=o.amount_total,o.amount_left
    local active,validated=o.status.active,o.status.validated
    if not integer(total,2147483647) or not integer(left,total) or
            type(active)~='boolean' or type(validated)~='boolean' then
        return result('unknown','partial_read')
    end
    if total~=proof.amount then return result('changed','quantity_changed') end
    local basis,threshold
    if a.kind=='order_create' then
        -- A creation intent, recorded before the native append, proves only
        -- the identity and public shape of the requested one-time order.
        if proof.job~=a.job or total~=a.amount or o.job_type~=df.job_type.ConstructBed
            or o.frequency~=df.workquota_frequency_type.OneTime or o.workshop_id~=-1
            or o.max_workshops~=0 or #o.item_conditions~=0 or #o.order_conditions~=0 then
            return result('changed','definition_changed')
        end
        basis='template'
    else
        if #o.item_conditions>128 or #o.order_conditions>128 then return result('unknown','scan_limit') end
        local data=industry.order_evidence(o)
        if not data or not data.status then return result('unknown','identity_unknown') end
        local c=data.item_conditions[base(o.item_conditions)+a.condition_index]
        if not c then return result('changed','definition_changed') end
        threshold=c.compare_val
        if not integer(threshold,2147483647) then return result('unknown','partial_read') end
        -- Reconstruct the authorized idle snapshot on a detached copy. Keep
        -- the actual threshold separate and compare every other predicate.
        c.compare_val=a.expected_value
        data.status.active=false
        data.finished_year,data.finished_year_tick=-1,-1
        if description(data)~=proof.definition then return result('changed','definition_changed') end
        if threshold~=a.value then return result('changed','threshold_changed') end
        basis='definition'
    end
    local state=left==0 and 'remaining_zero' or left<total and 'partial' or
        active and 'active' or validated and 'validated' or 'queued'
    local p=result(state)
    p.basis,p.target,p.remaining,p.threshold=basis,total,left,threshold
    p.active,p.validated=active,validated
    local ok,count=pcall(jobs.order_job_count,id)
    p.jobs_complete=ok and count~=nil
    if p.jobs_complete then p.linked_jobs=count end
    return p
end
function progress(a,proof)
    local ok,row=pcall(track,a,proof)
    if ok then return row end
    return {state='unknown',reason='partial_read'}
end
