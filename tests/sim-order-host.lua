-- Standalone Lua only. No native process or player save is opened.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,hack=aw.df,aw.dfhack
local world=df.global.world
local version,busy,calls='53.18-r1',false,0
function hack.getDFVersion() return '53.18' end
function hack.getDFHackVersion() return version end
function hack.getTickCount() return 1000 end
function hack.getOSType() return 'win64' end
function df.sizeof(row) return 0,row.stamp end
hack.gui={getCurFocus=function() return {busy and 'dwarfmode/Options' or 'dwarfmode/Default'} end}
df.global.plotinfo={site_id=3}
df.global.pause_state=true
df.job_type={[0]='ConstructBed',ConstructBed=0,attrs={[0]={}}}
df.job_skill,df.unit_labor={},{}
df.item_type={[0]='BED',BED=0}
df.workquota_frequency_type={[1]='Daily',Daily=1,OneTime=0,[0]='OneTime'}
df.logic_condition_type={[0]='LessThan'}
world.jobs={list={}}
local function make(id,n)
    return {id=id,stamp=540000+id,job_type=0,amount_total=n,amount_left=n,frequency=0,
        max_workshops=0,workshop_id=-1,status={active=false,validated=false},
        item_conditions={},order_conditions={},finished_year=-1,finished_year_tick=-1}
end
local o,peer=make(8,4),make(7,2)
o.frequency,o.status.validated=1,true
local c={stamp=720145,item_type=0,compare_type=0,compare_val=5,contains={}}
o.item_conditions={c}
local q={all={o,peer},manager_order_next_id=9}
world.manager_orders=q
local mode='ok'
function hack.run_command(cmd,job,amount,...)
    assert(cmd=='workorder' and job=='ConstructBed' and amount=='2' and select('#',...)==0)
    calls=calls+1
    local id=q.manager_order_next_id
    q.manager_order_next_id=id+1
    if mode=='error' then error('lost response') end
    q.all[#q.all+1]=make(id,tonumber(amount))
    if mode=='merge' then peer.amount_total=peer.amount_total+1 end
    return 0
end
h.enter({})
local adapter=aw.reqscript('internal/anvilweave/host-work-order')
local add={kind='order_create',job='ConstructBed',amount=2}
local edit={kind='order_condition',order_id=8,condition_index=0,expected_value=5,value=7}
local function fail(code,ok,err) assert(not ok and code==err,tostring(err)..' expected '..code) end
local w=assert(adapter.prepare(edit))
assert(w.order_id==8 and #w.proof.definition==64 and w.proof.definition:match('^%x+$'))
assert(adapter.observe(edit,w.proof)=='before')
c.stamp=900145
fail('target_changed',adapter.apply(edit,w))
c.stamp=720145
peer.item_conditions={c}
fail('ambiguous_target',adapter.apply(edit,w))
peer.item_conditions={}
peer.order_conditions={{order_id=8}}
fail('linked_order',adapter.apply(edit,w))
peer.order_conditions={}
world.jobs.list.next={item={order_id=8}}
fail('order_busy',adapter.apply(edit,w))
world.jobs.list.next=nil
o.status.active=true
fail('order_unavailable',adapter.prepare(edit))
o.status.active=false
assert(c.compare_val==5 and adapter.apply(edit,w))
assert(c.compare_val==7 and adapter.observe(edit,w.proof)=='after')
fail('state_changed',adapter.apply(edit,w))
o.stamp,c.stamp=810054,810055
assert(adapter.observe(edit,w.proof)=='after')
c.item_type=1
assert(adapter.observe(edit,w.proof)=='unknown')
c.item_type=0
for _,n in ipairs{0,1.25,100,-1,'1'} do
    fail('invalid_request',adapter.prepare{kind='order_create',job='ConstructBed',amount=n})
end
fail('invalid_request',adapter.prepare{kind='order_create',job='[]',amount=1})
local p=assert(adapter.prepare(add))
assert(p.order_id==9 and adapter.observe(add,p.proof)=='before')
df.global.pause_state=false
fail('pause_required',adapter.apply(add,p))
df.global.pause_state=true
busy=true
fail('ui_busy',adapter.apply(add,p))
busy=false
version='53.18-r2'
fail('unsupported_host',adapter.apply(add,p))
version='53.18-r1'
peer.id=8
fail('ambiguous_target',adapter.apply(add,p))
peer.id=7
c.compare_val=9
fail('target_changed',adapter.apply(add,p))
c.compare_val=7
assert(calls==0 and adapter.apply(add,p))
assert(adapter.observe(add,p.proof)=='after' and adapter.observe(edit,w.proof)=='after')
fail('target_changed',adapter.apply(add,p))
assert(calls==1 and #q.all==3)
-- A receipt can be inspected while the manager is advancing. These rows
-- are independent observations. They cannot authorize another write.
do
    local created=q.all[3]
    local function current(a,ticket,state,reason)
        local r=adapter.progress(a,ticket.proof)
        assert(r.state==state and r.reason==reason,tostring(r.state)..' '..tostring(r.reason))
        assert(r.tick==world.frame_counter and r.completed==nil and r.delivered==nil)
        return r
    end
    local r=current(add,p,'queued')
    assert(r.basis=='template' and r.target==2 and r.remaining==2 and not r.validated and not r.active)
    assert(r.jobs_complete and r.linked_jobs==0)
    r=current(edit,w,'validated')
    assert(r.basis=='definition' and r.threshold==7 and r.validated and not r.active)
    r.threshold,r.remaining=900,800
    assert(current(edit,w,'validated').threshold==7 and c.compare_val==7)
    df.global.pause_state=false
    busy=true
    created.status.validated,created.status.active=true,true
    o.status.active=true
    q.all={created,peer,o}
    q.manager_order_next_id=21
    local list=world.jobs.list
    list.next={item={order_id=9,id=28},next={next={item={order_id=8,id=92}}}}
    assert(current(add,p,'active').linked_jobs==1)
    assert(current(edit,w,'active').linked_jobs==1)
    assert(adapter.observe(add,p.proof)=='unknown' and adapter.observe(edit,w.proof)=='unknown')
    fail('ui_busy',adapter.prepare(edit))
    busy=false
    fail('pause_required',adapter.prepare(add))
    o.amount_left,created.amount_left=3,1
    r=current(edit,w,'partial')
    assert(r.active and r.remaining==3 and r.target==4 and o.status.active and c.compare_val==7)
    assert(current(add,p,'partial').remaining==1)
    list.next.next.next.item.id=28
    for _,r in ipairs{current(add,p,'partial'),current(edit,w,'partial')} do
        assert(r.linked_jobs==nil and not r.jobs_complete)
    end
    list.next.next.next.item.id=nil
    r=current(edit,w,'partial')
    assert(r.linked_jobs==nil and not r.jobs_complete)
    list.next={};list.next.next=list.next
    assert(not current(edit,w,'partial').jobs_complete)
    list.next=nil
    created.amount_left=0
    assert(current(add,p,'remaining_zero').remaining==0)
    q.all={peer,o}
    assert(current(add,p,'absent','missing_target').remaining==nil)
    o.amount_left,o.status.active,o.finished_year,o.finished_year_tick=4,false,106,100
    assert(current(edit,w,'validated').remaining==4)
    assert(o.finished_year==106 and o.finished_year_tick==100)
    c.compare_val=5
    current(edit,w,'changed','threshold_changed')
    c.compare_val,c.hidden=7,'new predicate'
    current(edit,w,'changed','definition_changed')
    c.hidden=nil
    q.all[3]=o
    current(edit,w,'unknown','ambiguous_target')
    q.all[3]=created
    created.amount_total=6
    current(add,p,'changed','quantity_changed')
    created.amount_total,created.amount_left=2,3
    current(add,p,'unknown','partial_read')
    created.amount_left,created.max_workshops=2,3
    current(add,p,'changed','definition_changed')
    q.manager_order_next_id=9
    current(add,p,'unknown','allocator_conflict')
    q.all,q.manager_order_next_id={o,peer,created},10
    created.max_workshops,created.status.validated,created.status.active=0,false,false
    o.finished_year,o.finished_year_tick=-1,-1
    df.global.pause_state=true
    assert(calls==1 and c.compare_val==7 and adapter.observe(edit,w.proof)=='after')
end
q.all[3].frequency=1
assert(adapter.observe(add,p.proof)=='unknown')
q.all[3].frequency=0
mode='error'
p=assert(adapter.prepare(add))
fail('unconfirmed',adapter.apply(add,p))
assert(q.manager_order_next_id==11 and calls==2 and adapter.observe(add,p.proof)=='unknown')
fail('target_changed',adapter.apply(add,p))
mode='merge'
p=assert(adapter.prepare(add))
fail('unconfirmed',adapter.apply(add,p))
assert(q.manager_order_next_id==12 and calls==3 and adapter.observe(add,p.proof)=='unknown')
-- DF vectors start at zero. Confirm a non-first slot changes on its own.
local function vector(a,b) return setmetatable({[0]=a,[1]=b},{__len=function() return 2 end}) end
q.all=vector(peer,o)
local other={stamp=999999,item_type=0,compare_type=0,compare_val=0,contains={}}
o.item_conditions=vector(c,other)
local last={kind='order_condition',order_id=8,condition_index=1,expected_value=0,value=9999}
local ticket=assert(adapter.prepare(last))
assert(adapter.apply(last,ticket) and adapter.observe(last,ticket.proof)=='after')
assert(c.compare_val==7 and other.compare_val==9999)
assert(adapter.progress(last,ticket.proof).threshold==9999)
other.compare_val=0
assert(adapter.progress(last,ticket.proof).reason=='threshold_changed')
print('PASS offline work order host: exact append, guarded predicate, stale witnesses, ambiguous writes')
