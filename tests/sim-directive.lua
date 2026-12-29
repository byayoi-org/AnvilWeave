-- Offline only. API 1, real CLI parser and Lua adapters, synthetic native records.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,hack=aw.df,aw.dfhack
local world=df.global.world
local now,version,visible,busy=1000,'53.18-r1',true,false
function hack.getDFVersion() return '53.18' end
function hack.getDFHackVersion() return version end
function hack.getTickCount() return now end
function hack.getOSType() return 'win64' end
function df.sizeof(row) return 0,row.stamp end
hack.gui={getCurFocus=function() return {busy and 'dwarfmode/Options' or 'dwarfmode/Default'} end}
hack.maps={isValidTilePos=function() return true end,isTileVisible=function()return visible end}
hack.job={getWorker=function(j)return j.worker end,getHolder=function() end}
df.global.plotinfo={site_id=3}
df.global.pause_state=true
df.job_type={[0]='PlantSeeds',PlantSeeds=0,attrs={[0]={}}}
df.job_skill,df.unit_labor,df.item_type={},{},{}
df.workquota_frequency_type={[1]='Daily'}
local j={id=8,job_type=0,pos={x=5,y=2,z=1},stamp=134,posting_index=0,
    order_id=-1,flags={special=false,working=false,fetching=false,do_now=false,item_lost=false,suspend=false},
    reaction_name='',job_items={elements={}},items={}}
local p={idx=0,job=j,flags={dead=false}}
local node={item=j}
world.jobs={list={next=node},postings=setmetatable({[0]=p},{__len=function()return 1 end})}
local o={id=8,stamp=135,job_type=0,amount_total=4,amount_left=4,frequency=1,
    max_workshops=0,workshop_id=-1,status={active=false,validated=true},item_conditions={},order_conditions={}}
world.manager_orders={all={o}}
local function fail(expected,r,e)
    assert(not r and e==expected,tostring(e)..' expected '..expected)
end
h.enter({})
local m,n=aw.mod('direct',1),aw.mod('peer',1)
local function priority(value) h.command('priority','direct','8',value) end
local function order(old,new) h.command('order','direct','8',tostring(old),tostring(new)) end
local up={kind='priority',job_id=8,expected_do_now=false,do_now=true,request_id='urgent'}
local down={kind='priority',job_id=8,expected_do_now=true,do_now=false,request_id='normal'}
local limit={kind='order',order_id=8,expected_max_workshops=0,max_workshops=1,request_id='cap'}
local clear={kind='order',order_id=8,expected_max_workshops=1,max_workshops=0,request_id='reset'}
local caps=m:actionCapabilities()
assert(caps.priority and caps.order and not caps.world_writes)
assert(not m:previewAction(up).permitted and not m:previewAction(limit).permitted)
fail('permission_denied',m:enableActions{order=true})
fail('permission_denied',m:executeAction(up))
for _,args in ipairs{{'priority','direct','8','urgent','extra'},{'order','direct','8','0','1','extra'},
    {'order','direct','8','-1','2'},{'order','direct','8','0','17'},{'order','direct','8','0','0'},
    {'order','direct','8','1','2'},{'priority','direct','8','normal'}} do
    assert(not pcall(h.command,table.unpack(args)))
end
fail('invalid_request',m:previewAction{kind='priority',job_id=8,expected_do_now=0,do_now=true})
fail('invalid_request',m:previewAction{kind='order',order_id=8,expected_max_workshops=0,max_workshops=17})
fail('invalid_request',m:previewAction{kind='order',order_id=8,expected_max_workshops=0,max_workshops=1,active=true})
visible=false
fail('hidden_target',m:previewAction(up))
visible=true
p.flags.dead=true
fail('job_unavailable',m:previewAction(up))
p.flags.dead=false
p.job={id=8}
fail('job_unavailable',m:previewAction(up))
p.job=j
j.worker={id=0}
fail('job_unavailable',m:previewAction(up))
j.worker=nil
for _,flag in ipairs{'suspend','working','fetching','special','item_lost'} do
    j.flags[flag]=true
    fail('job_unavailable',m:previewAction(up))
    j.flags[flag]=false
end
node.next={item=j}
fail('ambiguous_target',m:previewAction(up))
node.next={};node.next.next=node.next
fail('scan_limit',m:previewAction(up))
node.next=nil
world.manager_orders.all[2]=o
fail('ambiguous_target',m:previewAction(limit))
world.manager_orders.all[2]=nil
j.order_id=o.id
fail('order_busy',m:previewAction(limit))
j.order_id=-1
o.status.active=true
fail('order_unavailable',m:previewAction(limit))
o.status.active=false
o.workshop_id=5
fail('order_unavailable',m:previewAction(limit))
o.workshop_id=-1
o.amount_left=3
fail('order_unavailable',m:previewAction(limit))
o.amount_left=4
df.global.pause_state=false
fail('pause_required',m:previewAction(up))
assert(not pcall(order,0,1))
df.global.pause_state=true
busy=true
assert(not pcall(priority,'urgent'))
busy=false
version='53.18-r2'
assert(not m:actionCapabilities().order and not m:actionCapabilities().priority)
assert(not pcall(order,0,1))
version='53.18-r1'
priority('urgent')
assert(m:enableActions{priority=true})
world.frame_counter=world.frame_counter+1
fail('permission_denied',m:executeAction(up))
priority('urgent')
assert(m:enableActions{priority=true})
now=now+30000
fail('permission_denied',m:executeAction(up))
priority('urgent')
assert(m:enableActions{priority=true})
j.stamp=j.stamp+1
fail('target_changed',m:executeAction(up))
fail('permission_denied',m:executeAction(up))
order(0,1)
assert(m:enableActions{order=true})
o.amount_total,o.amount_left=5,5
fail('target_changed',m:executeAction(limit))
order(0,1)
assert(m:enableActions{order=true})
o.max_workshops=1
fail('state_changed',m:executeAction(limit))
o.max_workshops=0
order(0,1)
priority('urgent')
fail('permission_denied',n:enableActions{priority=true,order=true})
fail('permission_denied',m:executeAction(up))
assert(m:enableActions{priority=true,order=true})
assert(m:actionCapabilities().world_writes)
limit.max_workshops=3
fail('permission_denied',m:executeAction(limit))
limit.max_workshops=1
assert(m:previewAction(limit).permitted and m:validateAction(up).permitted)
assert(not j.flags.do_now and o.max_workshops==0)
local old=assert(m:createSnapshot{time=true})
local r=assert(m:executeAction(up))
assert(r.before==false and r.after==true and r.state=='applied' and r.changes_world)
assert(j.flags.do_now and m:jobRequirements(8).do_now)
fail('resync_required',m:snapshotStatus(old.revision))
assert(m:actionCapabilities().order_enabled and not m:actionCapabilities().priority_enabled)
limit.request_id='urgent'
fail('request_conflict',m:executeAction(limit))
limit.request_id='cap'
r=assert(m:executeAction(limit))
assert(r.before==0 and r.after==1 and r.state=='applied' and m:workOrderInfo(8).max_workshops==1)
assert(not m:actionCapabilities().world_writes)
local fresh=assert(m:createSnapshot{time=true})
assert(m:executeAction(up).replayed and m:executeAction(limit).replayed)
assert(m:snapshotStatus(fresh.revision))
fail('permission_denied',m:executeAction(clear))
order(1,0)
priority('normal')
fail('permission_denied',m:executeAction(down))
assert(m:enableActions{priority=true,order=true})
assert(m:executeAction(clear).after==0 and m:executeAction(down).after==false)
assert(m:executeAction(up).replayed and m:executeAction(limit).replayed)
assert(o.max_workshops==0 and not j.flags.do_now)
h.command('priority','direct','deny')
fail('permission_denied',m:executeAction(up))
assert(m:actionStatus('urgent').state=='applied')
-- Lose the host reply after the actual field change. The result must remain
-- uncertain, invalidate caches and never reach the host twice on replay.
order(0,1)
assert(m:enableActions{order=true})
local ctl=aw.reqscript('internal/anvilweave/host-industry')
local previous,writes=ctl.directive,0
ctl.directive=function(kind,key,grant,desired)
    if not grant then return previous(kind,key) end
    assert(previous(kind,key,grant,desired))
    writes=writes+1
    error('lost reply')
end
limit.request_id='lost'
fresh=assert(m:createSnapshot{time=true})
r=assert(m:executeAction(limit))
assert(r.state=='failed' and r.reason=='unconfirmed' and o.max_workshops==1)
assert(m:executeAction(limit).replayed and writes==1)
fail('resync_required',m:snapshotStatus(fresh.revision))
ctl.directive=previous
-- Old and new order edits share one ticket slot, but a ticket for one
-- field cannot be used to change the other, even with identical values.
local function quantity(old,new)
    h.command('order','direct','8','amount',tostring(old),tostring(new))
end
local function resize(old,new,id)
    return {kind='order',order_id=8,expected_amount=old,amount=new,request_id=id}
end
o.finished_year,o.finished_year_tick=-1,-1
o.amount_left,o.amount_total=1,1
o.items={elements={{flags1={wood=true},flags2={},flags3={},contains={},
    job_details_flags={},job_details_item_flags2={}}}}
o.specflag={construct_building_flags={},clean_patient_flags={},clean_self_flags={},
    place_track_vehicle_flags={},gather_flags={},drink_item_flags={},interrogation_flags={},
    weave_cloth_flags={},link_building_to_trigger_flags={},carve_track_flags={},encrust_flags={}}
o.specdata={}
o.art_spec={type=-1,id=-1,subid=-1}
o.material_category={wood=true}
o.item_conditions={{item_type=8,compare_type=3,compare_val=5,flags1={empty=true},contains={}}}
-- A plan never consumes a grant, reserves an ID, or returns host objects.
df.logic_condition_type={[3]='LessThan'}
df.item_type[8]='BED'
world.manager_orders.manager_order_next_id=31
o.item_conditions[1].stamp=711
local create={kind='create',template_id=8,amount=3}
local threshold={kind='condition',order_id=8,condition_index=0,expected_value=5,value=6}
local function plans()
    local caps=m:actionCapabilities()
    assert(caps.order_planning and caps.order_create==false and caps.order_condition==false)
    local a=assert(m:planWorkOrder(create))
    assert(a.read_only and a.executable==false and a.reason=='execution_disabled')
    assert(a.kind=='create' and a.source_id==8 and a.source.target==1 and a.source.remaining==1)
    assert(a.tick==world.frame_counter and a.amount==3 and not a.order_id)
    assert(a.source.conditions[1].value==5 and a.source.conditions[1].index==0)
    a.source.target=1234
    a.source.conditions[1].value=32
    local b=assert(n:planWorkOrder(threshold))
    assert(b.read_only and b.executable==false and b.before==5 and b.after==6)
    assert(b.comparison=='LessThan' and b.condition_index==0 and b.threshold_met=='unknown')
    assert(b.source.target==1 and b.source.conditions[1].value==5 and o.item_conditions[1].compare_val==5)
    assert(o.amount_total==1 and #world.manager_orders.all==1 and world.manager_orders.manager_order_next_id==31)
    fail('unsupported_action',m:previewAction(create))
    fail('unsupported_action',m:validateAction(threshold))
end
plans()
local function pending(client,request)
    request.review=true
    local draft=assert(client:planWorkOrder(request))
    request.review=nil
    assert(draft.read_only and not draft.executable and type(draft.review_token)=='table')
    draft.source.conditions[1].value=99
    return {kind='review',review_token=draft.review_token}
end
do
    assert(m:actionCapabilities().order_plan_review)
    local token=pending(m,create)
    create.amount=31
    fail('unknown_review',n:planWorkOrder(token))
    fail('unknown_review',m:planWorkOrder{kind='review',review_token={}})
    fail('invalid_plan',m:planWorkOrder{kind='review',review_token=token.review_token,value=4})
    fail('unsupported_action',m:executeAction(token))
    local peer=pending(n,threshold)
    fail('unsupported_action',n:previewAction(peer))
    fail('permission_denied',n:executeAction(peer))
    local first=assert(m:planWorkOrder(token))
    assert(first.kind=='create' and first.amount==3 and first.reviewed and not first.replayed)
    assert(first.source.conditions[1].value==5 and not first.executable and not first.review_token)
    first.source.conditions[1].value=200
    o.item_conditions[1].compare_val=6
    local previous=assert(m:planWorkOrder(token))
    assert(previous.replayed and previous.reviewed and previous.source.conditions[1].value==5)
    fail('state_changed',n:planWorkOrder(peer))
    o.item_conditions[1].compare_val=5
    fail('unknown_review',n:planWorkOrder(peer))
    create.amount=3
    local second=pending(m,threshold)
    fail('unknown_review',m:planWorkOrder(token))
    assert(m:planWorkOrder(second).after==6)
    local function drift(reason,field,key,new)
        local before=pending(m,threshold)
        local original=field[key]
        field[key]=new
        fail(reason,m:planWorkOrder(before))
        field[key]=original
        fail('unknown_review',m:planWorkOrder(before))
    end
    local manager=world.manager_orders
    drift('target_changed',manager,'manager_order_next_id',32)
    drift('allocator_conflict',manager,'manager_order_next_id',o.id)
    drift('allocator_unknown',manager,'manager_order_next_id',nil)
    drift('allocator_unknown',manager,'manager_order_next_id',2147483647)
    drift('target_changed',o.item_conditions[1],'stamp',712)
    drift('identity_unknown',o.item_conditions[1],'stamp',nil)
    local create_token=pending(m,create)
    o.item_conditions[1].compare_type=9999
    assert(m:planWorkOrder(create))
    fail('unsupported_condition',m:planWorkOrder(create_token))
    o.item_conditions[1].compare_type=3
    drift('target_changed',o.item_conditions[1].flags1,'empty',false)
    drift('target_changed',o.items.elements[1].flags1,'wood',false)
    drift('target_changed',o,'stamp',136)
    drift('order_unavailable',o.status,'active',true)
    drift('order_busy',j,'order_id',o.id)
    drift('linked_order',manager.all,2,{id=9,order_conditions={{order_id=8}}})
    drift('allocator_conflict',manager.all,2,{id=9,order_conditions={{order_id=31}}})
    drift('identity_unknown',manager.all,2,{id=9,order_conditions={{}}})
    drift('target_changed',manager.all,2,{id=9,order_conditions={}})
    drift('scan_limit',manager.all,2,{id=9,order_conditions=setmetatable({},{__len=function()return 129 end})})
    drift('pause_required',df.global,'pause_state',false)
    drift('review_expired',world,'frame_counter',world.frame_counter+1)
    local pause=pending(m,create)
    busy=true
    fail('ui_busy',m:planWorkOrder(pause))
    assert(m:planWorkOrder(create))
    busy=false
    pause=pending(m,create)
    now=now-1
    fail('review_expired',m:planWorkOrder(pause))
    pause=pending(m,create)
    now=now+30000
    fail('review_expired',m:planWorkOrder(pause))
    assert(not m:actionCapabilities().world_writes and o.item_conditions[1].compare_val==5)
end
fail('invalid_plan',m:planWorkOrder(setmetatable({},{__index=threshold})))
fail('unsupported_plan',m:planWorkOrder{kind='priority'})
fail('invalid_plan',m:planWorkOrder{kind='create',template_id=8,amount=3,request_id='secret'})
fail('invalid_plan',m:planWorkOrder{kind='create',template_id=8,amount=3,order_id=8})
fail('invalid_id',m:planWorkOrder{kind='create',amount=3})
fail('invalid_amount',m:planWorkOrder{kind='create',template_id=8,amount=0})
fail('invalid_amount',m:planWorkOrder{kind='create',template_id=8,amount=10000})
fail('missing_target',m:planWorkOrder{kind='create',template_id=9,amount=1})
threshold.value=5
fail('invalid_threshold',m:planWorkOrder(threshold))
threshold.value=6
threshold.condition_index=1
fail('condition_not_found',m:planWorkOrder(threshold))
threshold.condition_index=-1
fail('invalid_condition_index',m:planWorkOrder(threshold))
threshold.condition_index=0
o.item_conditions[1].compare_val=4
fail('state_changed',m:planWorkOrder(threshold))
o.item_conditions[1].compare_val=5
o.item_conditions[1].contains={1}
fail('unsupported_condition',m:planWorkOrder(threshold))
o.item_conditions[1].contains={}
o.order_conditions={{order_id=2}}
fail('linked_order',m:planWorkOrder(create))
o.order_conditions={}
o.status.active=true
fail('order_unavailable',m:planWorkOrder(threshold))
o.status.active=false
j.order_id=o.id
fail('order_busy',m:planWorkOrder(create))
j.order_id=-1
version='53.18-r2'
assert(not m:actionCapabilities().order_planning)
fail('unsupported_host',m:planWorkOrder(create))
version='53.18-r1'
local first=resize(1,2,'more')
assert(m:actionCapabilities().order_amount and not m:actionCapabilities().order_amount_enabled)
assert(not m:previewAction(first).permitted)
for _,pair in ipairs{{0,2},{1,0},{1,10000},{1,1},{10000,1},{1.2,2}} do
    fail('invalid_request',m:previewAction(resize(pair[1],pair[2],'bad')))
    assert(not pcall(quantity,pair[1],pair[2]))
end
assert(not pcall(h.command,'order','direct','8','amount','1','2','extra'))
local mixed=resize(1,2,'bad')
mixed.expected_max_workshops,mixed.max_workshops=1,2
fail('invalid_request',m:previewAction(mixed))
for _,change in ipairs{{'amount_left',0},{'amount_total',2},{'finished_year',100},
        {'finished_year_tick',42},{'workshop_id',5}} do
    local k,v=table.unpack(change)
    local backup=o[k]
    o[k]=v
    fail('order_unavailable',m:previewAction(first))
    o[k]=backup
end
o.amount_total,o.amount_left=0,0
fail('order_unavailable',m:previewAction(first))
o.amount_total,o.amount_left=1,1
o.status.validated=false
fail('order_unavailable',m:previewAction(first))
o.status.validated=true
o.status.active=true
fail('order_unavailable',m:previewAction(first))
o.status.active=false
j.order_id=o.id
fail('order_busy',m:previewAction(first))
j.order_id=-1
local by_cap={kind='order',order_id=8,expected_max_workshops=1,max_workshops=2,request_id='more'}
order(1,2)
assert(m:enableActions{order=true})
fail('permission_denied',m:executeAction(first))
quantity(1,2)
fail('permission_denied',m:executeAction(first))
assert(m:enableActions{order=true})
fail('permission_denied',m:executeAction(by_cap))
caps=m:actionCapabilities()
assert(caps.order_amount_enabled and not caps.order_enabled and caps.world_writes)
o.item_conditions[1].compare_val=6
fail('target_changed',m:executeAction(first))
o.item_conditions[1].compare_val=5
fail('permission_denied',m:executeAction(first))
quantity(1,2)
assert(m:enableActions{order=true})
o.items.elements[1].flags1.wood=false
fail('target_changed',m:executeAction(first))
o.items.elements[1].flags1.wood=true
o.unknown_attachment={}
fail('identity_unknown',m:previewAction(first))
o.unknown_attachment=nil
quantity(1,2)
assert(m:enableActions{order=true})
o.max_workshops=2
fail('target_changed',m:executeAction(first))
o.max_workshops=1
quantity(1,2)
assert(m:enableActions{order=true} and m:validateAction(first).permitted)
plans()
local amount_review=pending(m,threshold)
fail('unsupported_action',m:executeAction(create))
fail('unsupported_action',m:executeAction(threshold))
assert(m:validateAction(first).permitted)
assert(o.amount_left==1 and o.amount_total==1)
fresh=assert(m:createSnapshot{time=true})
r=assert(m:executeAction(first))
assert(r.before==1 and r.after==2 and r.state=='applied' and r.amount==2 and r.expected_amount==1)
assert(o.amount_left==2 and o.amount_total==2 and o.max_workshops==1)
fail('target_changed',m:planWorkOrder(amount_review))
assert(m:workOrderInfo(8).remaining==2 and m:workOrderInfo(8).target==2)
fail('resync_required',m:snapshotStatus(fresh.revision))
fail('request_conflict',m:executeAction(by_cap))
assert(m:executeAction(first).replayed and not m:actionCapabilities().order_amount_enabled)
fail('permission_denied',m:executeAction(resize(2,1,'less')))
quantity(2,1)
assert(m:enableActions{order=true})
assert(m:executeAction(resize(2,1,'less')).after==1)
assert(m:executeAction(first).replayed and o.amount_total==1 and o.amount_left==1)
-- The proxy injects native setter failures. Never leave left > total and
-- never compensate if non-quantity evidence drifted during the edit.
local function interrupted(old,new,mode,reason)
    local attempts=0
    o.amount_left,o.amount_total=old,old
    local proxy=setmetatable({},{__index=o,__pairs=function() return pairs(o) end,
        __newindex=function(_,k,v)
            attempts=attempts+1
            if mode=='blocked' then error('first write rejected') end
            if attempts==2 and mode~='first' then
                if mode=='drift' then o.item_conditions[1].flags1.empty=false end
                if mode=='after' then o[k]=v end
                error('reply lost')
            end
            if mode=='rollback_failed' and attempts==3 then error('recovery blocked') end
            o[k]=v
            assert(o.amount_left>0 and o.amount_left<=o.amount_total)
            if mode=='first' and attempts==1 then error('first setter failed after write') end
        end})
    world.manager_orders.all[1]=proxy
    quantity(old,new)
    assert(m:enableActions{order=true})
    local action=resize(old,new,'partial_'..mode)
    local receipt=assert(m:executeAction(action))
    assert(receipt.reason==reason and receipt.state==(reason and 'failed' or 'applied'),mode)
    local count=attempts
    assert(m:executeAction(action).replayed and attempts==count)
    if reason=='unconfirmed' then
        assert(o.amount_total~=o.amount_left)
        if mode=='drift' then assert(attempts==2) end
    else
        local expected=reason and old or new
        assert(o.amount_total==expected and o.amount_left==expected)
    end
    world.manager_orders.all[1]=o
    o.item_conditions[1].flags1.empty=true
end
interrupted(2,5,'grow','rolled_back')
interrupted(5,2,'shrink','rolled_back')
interrupted(2,5,'blocked','write_not_applied')
interrupted(2,5,'first','rolled_back')
interrupted(5,2,'rollback_failed','unconfirmed')
interrupted(5,2,'drift','unconfirmed')
interrupted(2,5,'after',nil)
priority('urgent')
assert(m:enableActions{priority=true})
local old_review=pending(m,create)
h.leave()
h.enter({})
fail('stale_session',m:executeAction(up))
fail('stale_session',m:planWorkOrder(create))
local again=aw.mod('direct',1)
fail('stale_session',m:planWorkOrder(old_review))
fail('unknown_review',again:planWorkOrder(old_review))
fail('permission_denied',again:enableActions{priority=true})
fail('unknown_request',again:actionStatus('lost'))
h.leave()
assert(h.writes==0)
print('PASS native directives on mock records: targeting, UI, expiry, reload, order quantities, rollback, plans and one-shot reviews')
