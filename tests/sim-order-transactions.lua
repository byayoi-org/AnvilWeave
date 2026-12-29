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
    local r=assert(m:workOrderReceipt(id))
    assert(r.state==state and r.observation==observation and r.reason==reason,
        tostring(r.state)..' '..tostring(r.observation)..' '..tostring(r.reason))
    assert(counters(f)==before,'receipt caused a write')
    return r
end

local add,change=create('bed'),edit('threshold')
do
    local f=fixture()
    local h,m=open(f)
    local peer=h.aw.mod('peer',1)
    local caps=m:actionCapabilities()
    assert(caps.order_create and caps.order_condition and not caps.world_writes)
    f.offline=true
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
        receipt(f,m,a.request_id,'applied','after').state='tampered'
        receipt(f,m,a.request_id,'applied','after')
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
    receipt(f,m,'threshold','needs_review','unknown','current_state_unconfirmed')
    f.value=5
    receipt(f,m,'threshold','needs_review','before','current_state_unconfirmed')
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
