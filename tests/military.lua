-- Pure schema fixtures only. These tables never enter a running game or issue an order.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local supported,world,reads=true,'world-A',0
local data={group_id=41,skipped=0,squads={}}
local function squad(id)
    local s={id=id,name='Shared name',members={},reasons={},skipped=0,_evidence={order=-1}}
    data.squads[#data.squads+1]=s
    return s
end
local function member(s,hf,slot,status)
    local m={hf_id=hf,unit_id=hf+60,slot=slot,status=status or 'present',reasons={},
        _evidence={health={wounds=0},equipment={hf},duty=0},equipment={worn={hf},unknown=false,
            assigned={hf},missing={},unfilled=0,requirements={{assigned={hf}}}}}
    s.members[#s.members+1]=m
    return m
end
local function new()
    local h=boot('mod/anvilweave',{
        military={supported=function() return supported end,read=function()
            reads=reads+1
            assert(data)
            return data
        end},
        delivery={supported=function() return false end,identity=function() return {world=world,site=0} end},
        ledger=setmetatable({available=function() return false end},
            {__index=function() error('military accessed ledger') end}),
    })
    h.enter({})
    h.aw.register('army_test',{version='1.0.0'})
    return h,h.aw.mod('army_test',1)
end
local function failure(expected,v,code,why)
    assert(v==nil and code==expected and type(why)=='string' and why~='',tostring(code))
end
local function has(t,reason)
    for _,r in ipairs(t) do if r==reason then return true end end
end
local h,c=new()
local aw=h.aw
assert(aw.MILITARY_API==1 and aw.API==1)
local cap=assert(c:militaryCapabilities())
assert(cap.planning and cap.roster and cap.depart==false and cap.recall==false and reads==0)
assert(cap.observe and cap.ammunition and cap.exclusive==false and cap.return_verified==false)
cap.depart=true
assert(not c:militaryCapabilities().depart)
failure('not_registered',aw.mod('no_registration'):squadRoster())
supported=false
failure('unsupported',c:militaryCapabilities())
failure('unsupported',c:squadRoster())
failure('unsupported',c:observeExpedition(0))
supported=true
local r=assert(c:squadRoster())
assert(#r.squads==0 and r.assigned==0 and r.present==0 and r.eligible==0 and r.skipped==0)
local s=squad(0)
local function top() return assert(c:squadRoster()).squads[1] end
local p=assert(c:planExpedition(0,top().revision))
assert(not p.ok and has(p.reasons,'empty_squad'))
local one,two=member(s,10,0),member(s,20,4)
local aux=squad(1)
local absent=member(aux,30,1,'absent')
absent.unit_id=nil
member(aux,32,2,'expedition')
member(aux,33,3,'dead')
member(aux,34,4,'unknown')
local injured=member(aux,35,5)
injured.reasons={'injured'}
r=assert(c:squadRoster())
assert(r.assigned==7 and r.present==3 and r.eligible==2 and r.squads[2].eligible==0)
local rev=r.squads[1].revision
assert(not r.squads[1]._evidence and not r.squads[1].members[1]._evidence)
r.squads[1].members[1].equipment.worn[1]=999
r.squads[1].name='Edited'
assert(top().members[1].equipment.worn[1]==10 and top().name==s.name)
local plan=assert(c:planExpedition(0,rev))
assert(plan.ok and plan.assigned==2 and plan.eligible==2 and plan.revision==rev)
assert(c:planExpedition(0,rev).ok and #aw.claims()==0)
failure('invalid_argument',c:planExpedition(-1,rev))
failure('invalid_argument',c:planExpedition(0.5,rev))
failure('invalid_argument',c:planExpedition(0,{}))
failure('invalid_argument',c:planExpedition(0,''))
failure('no_squad',c:planExpedition(99,rev))
failure('stale_revision',c:planExpedition(1,rev))
local function stale()
    failure('stale_revision',c:planExpedition(0,rev))
    rev=top().revision
end
-- Observation is a read, even for a squad with a successful preflight.
local observer={}
assert(loadfile('sdk/military/observe.lua','t',setmetatable(observer,{__index=_G})))()
local first=assert(observer.read(aw,c,0))
local base=first.baseline
assert(not first.compared and first.state=='local_present' and first.revision==rev)
assert(not first.departed_verified and not first.exclusive_verified and not first.return_verified)
assert(not first.equipment_changed and not first.equipment_unknown and not first.orders_changed)
assert(not first.members[1]._evidence and not first.members[1]._claims)
first.members[1].equipment.worn[1]=-99
local same=assert(c:observeExpedition(0))
assert(same.compared and same.baseline==base and same.members[1].equipment.worn[1]==10)
failure('invalid_argument',c:observeExpedition(0,false))
failure('invalid_argument',c:observeExpedition(-1))
failure('invalid_argument',c:observeExpedition(0,' '))
failure('no_squad',c:observeExpedition(99))
failure('stale_revision',observer.read(aw,c,0,rev))
failure('stale_revision',c:planExpedition(0,base))
failure('stale_revision',c:observeExpedition(1,base))
local mixed=assert(c:observeExpedition(1))
assert(mixed.state=='unresolved' and mixed.unknown==1 and mixed.absent==1 and mixed.dead==1
    and mixed.present==1 and mixed.linked==1 and mixed.equipment_unknown and mixed.baseline~=base)
aw.register('observer_peer',{version='1.0.0'})
local peer=aw.mod('observer_peer')
failure('stale_session',peer:observeExpedition(0,base))
local blank=squad(42)
local empty=assert(c:observeExpedition(42))
assert(empty.state=='empty' and empty.assigned==0)
table.remove(data.squads)
failure('no_squad',c:observeExpedition(42))
data.squads[3]=blank
failure('stale_revision',c:observeExpedition(42,empty.baseline))
table.remove(data.squads)
local function compare()
    local o=assert(c:observeExpedition(0,base))
    assert(o.compared and o.baseline==base and not o.departed_verified and not o.return_verified)
    return o
end
-- A stack can retain its ID while its quantity or permitted use changes.
one._evidence.ammunition={stacks={{id=102,count=25,combat=true}}}
one.equipment.ammunition={state='carried',carried_rounds=25,combat_rounds=25}
one.reasons={'ammunition_unknown'}
local loaded=compare()
assert(loaded.equipment_changed and loaded.equipment_unknown)
assert(not c:planExpedition(0,loaded.revision).ok)
one._evidence.ammunition.stacks[1].count=24
failure('stale_revision',c:planExpedition(0,loaded.revision))
local fewer=compare()
one._evidence.ammunition.stacks[1].combat=false
failure('stale_revision',c:planExpedition(0,fewer.revision))
injured.equipment.carried={102}
assert(has(top().members[1].reasons,'equipment_conflict'))
injured.equipment.carried=nil
one._evidence.ammunition=nil
one.equipment.ammunition=nil
one.reasons={}
assert(not compare().equipment_changed)
one._evidence.kit={wear=1}
assert(compare().equipment_changed)
one._evidence.kit=nil
one._evidence.orders={{kind=2}}
assert(compare().orders_changed)
one._evidence.orders=nil
s._evidence.controller=41
one.status='expedition'
local partial=compare()
assert(partial.state=='partial' and partial.linked==1 and partial.present==1 and partial.mission_assigned)
assert(partial.equipment_unknown and not partial.equipment_changed and partial.orders_changed)
two.status='expedition'
assert(compare().state=='army_linked')
s._evidence.controller=nil
one.status,two.status='present','present'
assert(compare().state=='local_present' and not compare().orders_changed)
rev=top().revision
two.hf_id,two.unit_id=21,81
stale()
assert(compare().roster_changed and compare().equipment_unknown)
one._evidence.health.wounds=1
one.reasons={'injured'}
stale()
assert(not c:planExpedition(0,rev).ok)
one.reasons={}
one._evidence.health.wounds=0
stale()
one.equipment.worn[1]=11
stale()
one.equipment.worn[1]=10
one.equipment.requirements[2]={assigned={10}}
stale()
assert(has(c:planExpedition(0,rev).reasons,'equipment_conflict'))
one.equipment.requirements[2]=nil
one.equipment.requirements[1].item_id=92
stale()
assert(not c:planExpedition(0,rev).ok)
one.equipment.requirements[1].item_id=nil
two.equipment.worn[1]=10
stale()
assert(top().eligible==0)
two.equipment.worn[1]=20
stale()
assert(top().eligible==2)
injured.equipment.unknown=true
injured.equipment.assigned[2]=10
stale()
assert(has(c:planExpedition(0,rev).reasons,'equipment_conflict'))
injured.equipment.assigned[2]=nil
injured.equipment.unknown=false
injured.equipment.carried={20}
stale()
assert(has(c:planExpedition(0,rev).reasons,'equipment_conflict'))
injured.equipment.carried=nil
stale()
assert(c:planExpedition(0,rev).ok)
absent._evidence.link=one.unit_id
stale()
assert(has(c:planExpedition(0,rev).reasons,'identity_conflict'))
data.squads={aux,s}
assert(c:squadRoster().squads[2].members[1].status=='unknown')
data.squads={s,aux}
absent._evidence.link=nil
stale()
s._evidence.order=2
s.reasons={'orders_active'}
stale()
assert(top().eligible==0 and has(c:planExpedition(0,rev).reasons,'orders_active'))
s.reasons={}
stale()
local other=aw.mod('other')
assert(other:claim('military.hf.10',1))
stale()
assert(top().eligible==1 and has(c:planExpedition(0,rev).reasons,'occupied'))
other:release('military.hf.10')
stale()
assert(other:claim('military.hf.10',1))
other:release('military.hf.10')
stale()
assert(c:planExpedition(0,rev).ok)
assert(c:claimMany({'military.squad.0','military.unit.70'},1))
stale()
assert(top().eligible==0)
c:releaseMany({'military.squad.0','military.unit.70'})
stale()
local dup=member(aux,10,7)
stale()
r=c:squadRoster()
assert(r.assigned==7 and r.skipped==1 and r.squads[1].members[1].status=='unknown')
for _,t in ipairs(r.squads) do
    local q=assert(c:planExpedition(t.id,t.revision))
    assert(not q.ok and has(q.reasons,'identity_conflict'))
end
table.remove(aux.members)
stale()
local old=data
data=nil
failure('unavailable',c:squadRoster())
data={group_id=41,skipped=1,squads={}}
failure('unavailable',c:squadRoster())
data=old
s._evidence.callback=function() end
failure('unavailable',c:squadRoster())
s._evidence.callback=nil
world='world-B'
failure('stale_session',c:observeExpedition(0,base))
failure('stale_session',c:planExpedition(0,rev))
local rev2=top().revision
local base2=c:observeExpedition(0).baseline
local copy,client=new()
failure('stale_session',client:observeExpedition(0,base2))
failure('stale_session',client:planExpedition(0,rev2))
assert(client:planExpedition(0,client:squadRoster().squads[1].revision).ok)
copy.leave()
assert(h.writes==0 and copy.writes==0 and #aw.claims()==0)
h.leave()
failure('no_fortress',c:squadRoster())
h.enter({})
failure('stale_session',c:squadRoster())
c=aw.mod('army_test')
failure('stale_session',c:observeExpedition(0,base2))
failure('stale_session',c:planExpedition(0,rev2))
local contract=os.getenv('AW_MILITARY_CONTRACT')
if contract then
    local n,a,b,e=assert(loadfile(contract))().check(aw,c)
    assert(n==2 and a==7 and b==3 and e==2)
end
assert(h.writes==0 and #aw.claims()==0)
h.leave()
print('PASS P0 offline roster shapes, conflicts, ownership, same-size changes, session and fork isolation, zero writes')
print('PASS P1 offline observation, SDK, token isolation, no verification grants')
