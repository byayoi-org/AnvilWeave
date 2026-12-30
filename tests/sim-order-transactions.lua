-- Offline. Exercise the real CLI, API, site adapter and ledger. A fresh boot
-- drops every Lua cache and grant. Only plain site data and log bytes survive.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local function create(id,amount)
    return {kind='order_create',job='ConstructBed',amount=amount or 1,request_id=id}
end
local function edit(id,value)
    return {kind='order_condition',order_id=8,condition_index=0,expected_value=5,value=value or 6,request_id=id}
end
local function fail(expected,result,why)
    assert(not result and why==expected,tostring(why)..' expected '..expected)
end
local function fixture()
    return {save={},bytes='',calls=0,appends=0,writes=0,now=1000,site_id=3,seed='world-a',
        next_id=11,value=5,orders={}}
end
local function open(f)
    local log,native={},{}
    function log.available() return not f.offline end
    function log.read(limit)
        if f.fault=='read' or #f.bytes>limit then return nil end
        return f.bytes
    end
    function log.append(line)
        f.appends=f.appends+1
        if f.fault=='append'..f.appends then return false end
        if f.fault=='partial'..f.appends then
            f.bytes=f.bytes..line:sub(1,#line//2)
            return true -- falsely successful short write must fail read-back
        end
        f.bytes=f.bytes..line
        return true
    end
    function native.prepare(a)
        if a.kind=='order_condition' and f.value~=a.expected_value then return nil,'state_changed' end
        local id=a.order_id or f.next_id
        return {order_id=id,proof={kind=a.kind,order_id=id}}
    end
    function native.same(a,b) return a.order_id==b.order_id and a.proof.kind==b.proof.kind end
    function native.apply(a,w)
        f.calls=f.calls+1
        -- At the host boundary the durable intent and its matching save
        -- marker must already exist. A missing marker must prevent this call.
        local pending=false
        for _,entry in pairs(f.save) do
            if entry.state=='pending' and entry.payload.action.request_id==a.request_id then pending=true end
        end
        f.ordered=pending and f.bytes:match(' P %x+\n$')~=nil
        if f.fault=='before' then error('host rejected before write') end
        if a.kind=='order_create' then
            f.orders[w.order_id]=a.amount
            f.next_id=f.next_id+1
        else
            f.value=a.value
        end
        if f.fault=='after' then error('lost reply after write') end
        return true
    end
    function native.observe(a,proof)
        if f.fault=='observe' then error('readback unavailable') end
        if proof.kind~=a.kind then return 'unknown' end
        if a.kind=='order_create' then
            if f.next_id==proof.order_id then return 'before' end
            if f.orders[proof.order_id]==a.amount then return 'after' end
        else
            if f.value==a.value then return 'after' end
            if f.value==a.expected_value then return 'before' end
        end
        return 'unknown'
    end
    function native.progress(a,proof)
        f.samples=(f.samples or 0)+1
        if f.fault=='progress' then error('live progress unavailable') end
        if a.kind=='order_create' then
            local left=f.orders[proof.order_id]
            if not left then return {state='absent',reason='missing_target'} end
            return {state='queued',remaining=left}
        end
        if f.value~=a.value then return {state='changed',reason='threshold_changed'} end
        return {state='validated',threshold=f.value}
    end
    local h=boot('mod/anvilweave',{['work-order']=native,['order-log']=log})
    local aw=h.aw
    local df,hack=aw.df,aw.dfhack
    function hack.getDFVersion() return '53.18' end
    function hack.getDFHackVersion() return '53.18-r1' end
    function hack.getTickCount() return f.now end
    function hack.getOSType() return 'win64' end
    hack.gui={getCurFocus=function() return {'dwarfmode/Default'} end}
    df.global.plotinfo={site_id=f.site_id}
    df.global.pause_state=true
    df.global.world.jobs={list={}}
    df.global.world.manager_orders={all={}}
    df.global.world.worldgen={worldgen_parms={seed=f.seed,history_seed='b',
        name_seed='c',creature_seed='d',dim_x=65,dim_y=65}}
    local write=hack.persistent.saveSiteData
    function hack.persistent.saveSiteData(k,v)
        f.writes=f.writes+1
        if f.fault=='site'..f.writes then return false end
        local result=write(k,v)
        if f.fault=='expire' then f.now=f.now+30000 end
        if f.fault=='lost'..f.writes then error('site write reply lost') end
        return result
    end
    h.enter(f.save)
    local m=aw.mod('direct',1)
    function h.grant(a)
        if a.kind=='order_create' then
            h.command('work-order','direct','create',a.request_id,a.job,tostring(a.amount))
        else
            h.command('work-order','direct','condition',a.request_id,tostring(a.order_id),
                tostring(a.condition_index),tostring(a.expected_value),tostring(a.value))
        end
        assert(m:enableActions{[a.kind]=true})
    end
    return h,m
end
local function counters(f)
    return table.concat({f.calls,f.appends,f.writes,#f.bytes},'/')
end
local function receipt(f,m,id,state,observation,reason)
    local before=counters(f)
    local samples=f.samples or 0
    local r=assert(m:workOrderReceipt(id))
    assert(r.state==state and r.observation==observation and r.reason==reason,
        tostring(r.state)..' '..tostring(r.observation)..' '..tostring(r.reason))
    assert(counters(f)==before,'receipt caused a write')
    if reason==nil or reason=='current_state_unconfirmed' then
        assert(r.transaction=='committed' and f.samples==samples+1 and r.progress.state)
    else
        assert(r.transaction==reason and r.progress.state=='unknown' and r.progress.reason==reason)
        assert((f.samples or 0)==samples,'native production inferred from an incomplete transaction')
    end
    return r
end

local add,change=create('bed'),edit('threshold')
do
    local f=fixture()
    local h,m=open(f)
    local peer=h.aw.mod('peer',1)
    local caps=m:actionCapabilities()
    assert(caps.order_create and caps.order_condition and not caps.world_writes)
    assert(caps.order_receipt_paging and caps.order_progress)
    f.offline=true
    assert(not m:actionCapabilities().order_receipt_paging and not m:actionCapabilities().order_progress)
    assert(not m:actionCapabilities().order_create and not pcall(h.grant,add))
    f.offline=false
    fail('invalid_request',m:workOrderReceipt('../bad'))
    fail('invalid_request',m:previewAction(create('bed',100)))
    local mixed=edit('mix')
    mixed.amount=1
    fail('invalid_request',m:previewAction(mixed))
    fail('unknown_request',m:workOrderReceipt('bed'))
    fail('permission_denied',m:enableActions{order_create=true})
    fail('permission_denied',m:executeAction(add))
    assert(not m:previewAction(add).permitted)
    for _,args in ipairs{{'create','bed','ConstructBed','1','extra'},
            {'create','bed','ConstructBed','0'},{'create','bed','ConstructDoor','1'},
            {'condition','threshold','8','0','5','5'},{'condition','threshold','8','0','5'}} do
        assert(not pcall(h.command,'work-order','direct',table.unpack(args)))
    end
    h.grant(add)
    fail('permission_denied',peer:enableActions{order_create=true})
    fail('permission_denied',m:executeAction(create('other')))
    fail('permission_denied',m:executeAction(create('bed',2)))
    h.command('work-order','direct','deny')
    fail('permission_denied',m:executeAction(add))
    h.grant(add)
    f.now=f.now+30000
    fail('permission_denied',m:executeAction(add))
    h.grant(add)
    h.aw.df.global.world.frame_counter=1
    fail('permission_denied',m:executeAction(add))
    h.grant(add)
    f.next_id=12
    fail('target_changed',m:executeAction(add))
    f.next_id=11
    fail('permission_denied',m:executeAction(add))
    h.grant(add)
    f.fault='read'
    fail('journal_unavailable',m:workOrderReceipt('bed'))
    fail('journal_unavailable',m:executeAction(add))
    f.fault=nil
    assert(counters(f)=='0/0/0/0')
    for _,a in ipairs{add,change} do
        h.grant(a)
        local before=counters(f)
        assert(m:previewAction(a).permitted and m:validateAction(a).permitted)
        assert(m:actionCapabilities().world_writes)
        assert(counters(f)==before)
        local snap=assert(m:createSnapshot{time=true})
        local r=assert(m:executeAction(a))
        assert(r.state=='applied' and not r.replayed and f.ordered)
        fail('resync_required',m:snapshotStatus(snap.revision))
        assert(not m:actionCapabilities().world_writes)
        before=counters(f)
        r.state='tampered'
        local fresh=assert(m:createSnapshot{time=true})
        assert(m:executeAction(a).replayed)
        assert(m:snapshotStatus(fresh.revision))
        fail('request_conflict',m:executeAction(a==add and create('bed',2) or edit('threshold',7)))
        local sample=receipt(f,m,a.request_id,'applied','after')
        sample.state,sample.progress.state='tampered','tampered'
        local row=receipt(f,m,a.request_id,'applied','after')
        assert(row.progress.state==(a==add and 'queued' or 'validated'))
        fail('unknown_request',peer:workOrderReceipt(a.request_id))
        assert(counters(f)==before)
    end
    assert(f.calls==2 and f.next_id==12 and f.orders[11]==1 and f.value==6)
    local before=counters(f)
    h.leave()
    fail('stale_session',m:workOrderReceipt('bed'))
    h,m=open(f)
    for _,a in ipairs{add,change} do
        fail('permission_denied',m:executeAction(a))
        receipt(f,m,a.request_id,'applied','after')
        assert(not pcall(h.grant,a),'spent ID rearmed')
    end
    assert(not pcall(h.grant,create('bed',2)))
    f.value=4
    local drift=receipt(f,m,'threshold','needs_review','unknown','current_state_unconfirmed')
    assert(drift.progress.state=='changed' and drift.progress.reason=='threshold_changed')
    f.value=5
    receipt(f,m,'threshold','needs_review','before','current_state_unconfirmed')
    f.fault='progress'
    local bad=receipt(f,m,'bed','applied','after')
    assert(bad.progress.state=='unknown' and bad.progress.reason=='partial_read')
    f.fault=nil
    f.orders[11]=nil
    local absent=receipt(f,m,'bed','needs_review','unknown','current_state_unconfirmed')
    assert(absent.progress.state=='absent' and absent.progress.remaining==nil)
    assert(not pcall(h.grant,add))
    fail('permission_denied',m:executeAction(add))
    f.fault='observe'
    fail('journal_unavailable',m:workOrderReceipt('bed'))
    f.fault=nil
    h.leave()
    -- Same site number in another world, or another site in this world.
    for _,pair in ipairs{{3,'world-b'},{7,'world-a'}} do
        f.site_id,f.seed=table.unpack(pair)
        h,m=open(f)
        fail('unknown_request',m:workOrderReceipt('bed'))
        h.leave()
    end
    assert(counters(f)==before)
end

-- A cold read advances only when requested. Checked prefixes are shared,
-- but no partial receipt, native sample or grant may escape during a scan.
local function cold()
    local f=fixture()
    local h,m=open(f)
    for _,a in ipairs{add,change} do
        h.grant(a)
        assert(m:executeAction(a).state=='applied')
    end
    h.leave()
    h,m=open(f)
    return f,h,m,counters(f)
end
local function waiting(m,id,lines,expected)
    local value,why,scan=m:workOrderReceipt(id,{max_lines=lines})
    assert(value==nil and why=='journal_checking' and type(scan)=='table')
    assert(scan.checked_lines==expected and scan.total_lines==4)
    for k in pairs(scan) do assert(k=='checked_lines' or k=='total_lines') end
    scan.checked_lines,scan.total_lines=-1,0
end
do
    local f,h,m,before=cold()
    local peer=h.aw.mod('second',1)
    waiting(m,'bed',1,1)
    waiting(peer,'bed',1,2)
    waiting(m,'threshold',1,3)
    assert((f.samples or 0)==0)
    fail('permission_denied',m:executeAction(add))
    local r=assert(m:workOrderReceipt('bed',{max_lines=1}))
    assert(r.transaction=='committed' and r.progress.remaining==1 and f.samples==1)
    local calls=m:scanMetrics().calls.workOrderReceipt
    assert(calls.count==4 and calls.errors==0)
    fail('unknown_request',peer:workOrderReceipt('bed',{max_lines=128}))
    assert(m:scanMetrics().calls.workOrderReceipt.errors==1)
    local s=assert(m:workOrderReceipt('threshold',{max_lines=128}))
    assert(s.progress.threshold==6 and counters(f)==before)
    for _,opt in ipairs{false,1,{}, {max_lines=0},{max_lines=129},{max_lines=1.5},
            {max_lines='1'},{max_lines=1,mode='skip'},setmetatable({max_lines=1},{})} do
        fail('invalid_request',m:workOrderReceipt('bed',opt))
    end
    assert(counters(f)==before)
    h.leave()
end
do
    local f,h,m,before=cold()
    waiting(m,'bed',2,2)
    -- Even when the desired key is in the checked prefix, confirmation has
    -- to verify the rest of the ledger first. The old ID stays spent.
    assert(not pcall(h.grant,add))
    receipt(f,m,'bed','applied','after')
    assert(counters(f)==before)
    h.leave()
end
for _,fault in ipairs{'replace','short','read'} do
    local f,h,m=cold()
    waiting(m,'bed',3,3)
    local bytes=f.bytes
    if fault=='replace' then
        f.bytes=(bytes:sub(1,1)=='0' and '1' or '0')..bytes:sub(2)
    elseif fault=='short' then
        f.bytes=bytes:sub(1,-4)
    else f.fault='read' end
    local before=counters(f)
    fail('journal_unavailable',m:workOrderReceipt('bed',{max_lines=1}))
    assert(not pcall(h.grant,add) and not pcall(h.grant,create('fresh')))
    assert((f.samples or 0)==0 and counters(f)==before)
    f.bytes,f.fault=bytes,nil
    waiting(m,'bed',1,1)
    receipt(f,m,'bed','applied','after')
    assert(f.calls==2)
    h.leave()
end

-- The installation and the save can each move backwards independently.
-- No reader may infer a successful transaction from the native row alone.
for _,lost in ipairs{'save','log'} do
    local f=fixture()
    local h,m=open(f)
    h.grant(add)
    assert(m:executeAction(add).state=='applied')
    h.leave()
    if lost=='save' then
        f.save,f.orders,f.next_id={},{},11
    else
        f.bytes=''
    end
    local before=counters(f)
    h,m=open(f)
    receipt(f,m,'bed','needs_review',lost=='save' and 'unknown' or 'after',
        lost=='save' and 'missing_receipt' or 'missing_journal')
    assert(not pcall(h.grant,add))
    fail('permission_denied',m:executeAction(add))
    assert(counters(f)==before and f.calls==1)
    h.leave()
end

-- Faults at the pending marker, native boundary and final acknowledgment.
-- Rejection before the *first* byte is different from a torn journal.
-- Both durable stores still look unused, but this client has seen failure.
for _,action in ipairs{add,change} do
    local f=fixture()
    local h,m=open(f)
    local id=action.request_id
    local altered=action==add and create(id,2) or edit(id,7)
    local other=action==add and edit(id) or create(id)
    h.grant(action)
    f.fault='append1'
    local failed=assert(m:executeAction(action))
    assert(failed.state=='needs_review' and failed.reason=='journal_unavailable')
    assert(counters(f)=='0/1/0/0' and not next(f.save) and not m:actionCapabilities().world_writes)
    failed.state,failed.order_id='applied',999
    f.fault=nil
    local function check(r)
        assert(r.state=='needs_review' and r.observation=='unknown' and r.session_only)
        assert(r.reason=='journal_unavailable' and r.transaction=='incomplete')
        assert(r.request_id==id and r.order_id==(action==add and 11 or 8) and r.kind==action.kind)
    end
    local first=assert(m:actionStatus(id))
    check(first)
    first.state,first.progress.state='applied','queued'
    local second=assert(m:workOrderReceipt(id,{max_lines=1}))
    check(second)
    assert(second.progress.state=='unknown' and second.progress.reason=='journal_unavailable')
    local replay=assert(m:executeAction(action))
    check(replay)
    assert(replay.replayed and not replay.changes_world and not replay.reversible)
    fail('needs_review',m:validateAction(action))
    fail('request_conflict',m:executeAction(altered))
    fail('request_conflict',m:previewAction(other))
    fail('unknown_request',h.aw.mod('other',1):workOrderReceipt(id))
    f.fault='read'
    fail('journal_unavailable',m:workOrderReceipt(id))
    f.fault=nil
    h.command('pause','direct','allow')
    assert(m:enableActions{pause=true})
    fail('request_conflict',m:executeAction{kind='pause',paused=false,expected_paused=true,request_id=id})
    h.command('work-order','direct','deny')
    fail('permission_denied',m:executeAction(action))
    for _,req in ipairs{action,altered,other} do
        local ok,err=pcall(h.grant,req)
        assert(not ok and tostring(err):find(req==action and 'needs_review' or 'request_conflict',1,true))
    end
    check(assert(m:workOrderReceipt(id)))
    assert(counters(f)=='0/1/0/0' and (f.samples or 0)==0 and not next(f.save))
    -- An unrelated request may still proceed. The failed create's candidate
    -- order ID is reused, but cannot turn the earlier failure into success.
    local fresh=create('fresh')
    h.grant(fresh)
    assert(m:executeAction(fresh).state=='applied' and f.calls==1)
    check(assert(m:actionStatus(id)))
    h.leave()
    fail('stale_session',m:workOrderReceipt(id))
    h,m=open(f)
    fail('unknown_request',m:workOrderReceipt(id))
    fail('permission_denied',m:executeAction(action))
    receipt(f,m,'fresh','applied','after')
    assert(f.calls==1)
    h.leave()
end
print('PASS first append rejection: session-only receipt, immutable request, permission and restart isolation')
local function interrupted(action,case)
    local fault,calls,observation,reason=table.unpack(case)
    local f=fixture()
    local h,m=open(f)
    h.grant(action)
    f.fault=fault
    local r=assert(m:executeAction(action))
    assert(r.state=='needs_review' and f.calls==calls,fault)
    local before=counters(f)
    assert(m:executeAction(action).replayed)
    h.leave()
    f.fault=nil
    h,m=open(f)
    receipt(f,m,action.request_id,'needs_review',observation,reason)
    assert(not pcall(h.grant,action))
    fail('permission_denied',m:executeAction(action))
    assert(counters(f)==before,fault)
    h.leave()
end
for _,case in ipairs{
        {'expire',0,'before','incomplete'},
        {'site1',0,'unknown','missing_receipt'},{'lost1',0,'before','incomplete'},
        {'before',1,'before','incomplete'},{'after',1,'after','incomplete'},
        {'site2',1,'after','incomplete'},{'lost2',1,'after','incomplete'},
        {'append2',1,'after','incomplete'}} do
    interrupted(add,case)
    interrupted(change,case)
end
for _,fault in ipairs{'partial1','partial2'} do
    local f=fixture()
    local h,m=open(f)
    h.grant(add)
    f.fault=fault
    assert(m:executeAction(add).state=='needs_review')
    assert(f.calls==(fault=='partial1' and 0 or 1))
    fail('journal_unavailable',m:workOrderReceipt('bed'))
    h.leave()
    f.fault=nil
    local before=counters(f)
    h,m=open(f)
    fail('journal_unavailable',m:workOrderReceipt('bed'))
    assert(not pcall(h.grant,add) and not pcall(h.grant,create('other')))
    assert(counters(f)==before)
    h.leave()
end
print('PASS offline work-order transactions: grants, replay, restart, rollback, faults and isolation')
print('PASS receipt paging, shared progress, error counts, pending preflight and interrupted revalidation')
