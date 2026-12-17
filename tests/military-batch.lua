-- Standalone Lua only. Each row is an in-memory test fixture, never a game unit.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local reads,supported,world,intercept=0,true,'same-world'
local data={group_id=41,skipped=0,squads={}}
local function member(n,slot)
    local id=n*10
    return {hf_id=n,unit_id=n+1000,slot=slot,status='present',reasons={},
        equipment={unknown=false,unfilled=0,missing={},worn={id,id+1},assigned={id,id+1},carried={id+2},
            requirements={{assigned={id}},{assigned={id+1}}}},
        _evidence={health={wounds=0},kit={wear=0}}}
end
for i=1,8 do
    data.squads[i]={id=(i-1)*7,name='Shared name',reasons={},skipped=0,
        duty={routine=1,month=1,scheduled=0,orders=0},ammunition={requests={},paired_stacks=0},
        members={member(2*i-1,0),member(2*i,4)},_evidence={controller=-1}}
end
local function open()
    local h=boot('mod/anvilweave',{
        military={supported=function() return supported end,read=function()
            reads=reads+1
            if intercept then intercept() end
            return data
        end},
        delivery={supported=function() return false end,identity=function() return {world=world,site=0} end},
        ledger=setmetatable({available=function() return false end},
            {__index=function() error('unexpected ledger access') end}),
    })
    h.enter({})
    h.aw.register('batch_test',{version='1.0.0'})
    return h,h.aw.mod('batch_test',1)
end
local function fail(expected,value,code,why)
    assert(value==nil and code==expected and type(why)=='string' and #why>0,tostring(code))
end
local function has(list,code)
    for _,v in ipairs(list) do if v==code then return true end end
end
local h,c=open()
local aw=h.aw
local cap=assert(c:militaryCapabilities())
assert(aw.API==1 and aw.MILITARY_API==1 and cap.batch_planning and cap.item_claims and reads==0)
assert(not cap.depart and not cap.recall and not cap.exclusive and not cap.return_verified)
aw.register('peer',{version='1.0.0'})
local peer=aw.mod('peer',1)
local indices={1,5,3,6,4,7,2,8}
local function pick(n,client)
    local roster=assert((client or c):squadRoster()).squads
    local selection={}
    for i=1,n do
        local squad=roster[indices[i]]
        selection[i]={squad_id=squad.id,revision=squad.revision}
    end
    return selection
end
-- Exactly one host read per batch, including blocked or stale rows.
local function batch(input)
    local count,held=reads,#aw.claims()
    local out=assert(c:planExpeditions(input))
    assert(reads==count+1 and #out.plans==#input and #aw.claims()==held and h.writes==0)
    local all=true
    for i,p in ipairs(out.plans) do
        assert(p.squad_id==input[i].squad_id and p.members==nil and not p._claims and not p._evidence)
        if not p.ok then all=false;assert(#p.reasons>0) end
        for _,reason in ipairs(p.reasons) do assert(has(out.reasons,reason)) end
    end
    assert(out.ok==all and (#out.reasons==0)==all)
    return out
end
local function refused(out,i,why)
    local p=out.plans[i]
    assert(not out.ok and not p.ok and has(p.reasons,why) and has(out.reasons,why),why)
    if why=='stale_revision' or why=='duplicate_squad' or why=='no_squad' then assert(p.revision==nil) end
end
local function compare(input)
    local result=batch(input)
    local before=reads
    for i,v in ipairs(input) do
        local old=assert(c:planExpedition(v.squad_id,v.revision))
        local p=result.plans[i]
        for _,key in ipairs{'squad_id','revision','ok','assigned','present','eligible','skipped'} do
            assert(old[key]==p[key])
        end
        assert(table.concat(old.reasons,'/')==table.concat(p.reasons,'/'))
    end
    assert(reads-before==#input)
    return result
end
for _,n in ipairs{1,4,8} do
    local input=pick(n)
    assert(compare(input).ok)
    assert(batch(input).ok)
end
local all=pick(8)
local a,b=all[1],all[8]
local before=reads
fail('invalid_argument',c:planExpeditions(nil))
local function trap() error('unexpected metamethod') end
for _,bad in ipairs{true,'x',{},{false},{[2]=a},{[0]=a},{[1]=a,[3]=b},{a,tag='x'},
        {a,a,a,a,a,a,a,a,b},setmetatable({a},{__pairs=trap}),{setmetatable({},{__index=trap})},
        {{squad_id=-1,revision=a.revision}},{{squad_id=0.5,revision=a.revision}},{{squad_id=0}},
        {{squad_id=0,revision=false}},{{squad_id=0,revision='  '}},{{squad_id=0,revision=('x'):rep(129)}}} do
    fail('invalid_argument',c:planExpeditions(bad))
end
fail('not_registered',aw.mod('unregistered'):planExpeditions(all))
supported=false
fail('unsupported',c:planExpeditions(all))
supported=true
assert(reads==before)
intercept=function() error('simulated host failure') end
fail('unavailable',c:planExpeditions(all))
local changing={a,{squad_id=b.squad_id,revision=b.revision}}
intercept=function() changing[2].squad_id=0;changing[2].revision=a.revision end
local frozen=assert(c:planExpeditions(changing))
intercept=nil
assert(frozen.ok and frozen.plans[2].squad_id==b.squad_id)
local dup=batch{a,b,a}
refused(dup,1,'duplicate_squad');refused(dup,3,'duplicate_squad')
assert(dup.plans[2].ok and #dup.reasons==1)
dup.plans[1].reasons[1]='edited'
assert(dup.plans[3].reasons[1]=='duplicate_squad' and batch(all).ok)
refused(batch{a,{squad_id=404,revision=b.revision}},2,'no_squad')
-- A comparison point cannot double as an approved revision.
local observation=assert(c:observeExpedition(0))
assert(observation.duty.orders==0 and observation.ammunition.paired_stacks==0)
observation.duty.orders=5
observation.ammunition.requests[1]={amount=999}
local refreshed=assert(c:observeExpedition(0,observation.baseline))
assert(refreshed.duty.orders==0 and #refreshed.ammunition.requests==0)
assert(refreshed.revision==observation.revision and not refreshed.orders_changed)
refused(batch{{squad_id=0,revision=observation.baseline}},1,'stale_revision')
-- The last team still has two eligible members, but a replacement invalidates the choice.
local last=data.squads[8]
local original=last.members[2]
last.members[2]=member(42,4)
local swapped=batch(all)
refused(swapped,8,'stale_revision')
assert(swapped.plans[8].assigned==2 and swapped.plans[8].eligible==2)
for i=1,7 do assert(swapped.plans[i].ok) end
last.members[2]=original
refused(batch(all),8,'stale_revision')
assert(compare(pick(8)).ok)
local one=data.squads[1].members[1]
local function clash(why)
    local rows=pick(8)
    local out=compare(rows)
    refused(out,1,why);refused(out,8,why)
    refused(batch{rows[1]},1,why) -- the conflict outside the chosen set still counts
end
original.hf_id=one.hf_id
clash('identity_conflict')
original.hf_id=16
original.unit_id=one.unit_id
clash('identity_conflict')
original.unit_id=1016
original.equipment.carried[2]=one.equipment.worn[1]
clash('equipment_conflict')
original.equipment.carried[2]=nil
local good=pick(8)
last._evidence.controller=5
last.reasons={'mission_active','orders_active'}
refused(batch(good),8,'stale_revision')
refused(compare(pick(8)),8,'mission_active')
last._evidence.controller=-1
last.reasons={}
-- A claim that comes and goes between reads must change the revision for
-- each item independently, even before the last item in the same uniform.
for _,id in ipairs{10,11,12} do
    local row=pick(1)
    local key='military.item.'..id
    assert(peer:claim(key,2) and peer:release(key))
    collectgarbage('collect')
    refused(batch(row),1,'stale_revision')
    assert(batch(pick(1)).ok)
end
one._evidence.ammunition={stacks={{id=9191,count=25,combat=true}}}
one.reasons={'ammunition_unknown'}
local selected=pick(1)
assert(peer:claim('military.item.9191',1))
refused(batch(selected),1,'stale_revision')
refused(compare(pick(1)),1,'occupied')
assert(peer:release('military.item.9191'))
one._evidence.ammunition=nil
one.reasons={}
-- AW requests are explicit. A contested final item leaves no partial ownership.
local keys={'military.squad.0','military.hf.1','military.unit.1001','military.item.10',
    'military.item.11','military.item.12','military.hf.2','military.unit.1002',
    'military.item.20','military.item.21','military.item.22'}
local contested=keys[#keys]
local prior=pick(8)
assert(peer:claim(contested,10))
local won,owner,err,conflict=c:claimMany(keys,1)
assert(not won and owner=='peer' and err==nil and conflict==contested and #aw.claims()==1)
for i=1,#keys-1 do assert(not c:holder(keys[i])) end
refused(batch(prior),1,'stale_revision')
local busy=compare(pick(8))
refused(busy,1,'occupied')
assert(busy.plans[1].eligible==1 and busy.plans[8].ok)
assert(c:releaseMany(keys) and peer:release(contested) and #aw.claims()==0)
assert(c:claimMany(keys,1) and c:claimMany(keys,1) and #aw.claims()==#keys)
local own=compare(pick(1))
refused(own,1,'occupied')
assert(own.plans[1].eligible==0)
assert(c:releaseMany(keys) and not c:releaseMany(keys) and #aw.claims()==0)
assert(batch(pick(8)).ok)
local after=assert(c:observeExpedition(0,observation.baseline))
assert(not after.equipment_changed and not after.orders_changed and not after.roster_changed)
-- The SDK must never retry an errored batch. Legacy mode gets one read
-- per plan and cannot advertise a coherent approval for the entire group.
local sdk=setmetatable({},{__index=_G})
assert(loadfile('sdk/military/batch.lua','t',sdk))()
local legacy={militaryCapabilities=function() return {planning=true} end,
    planExpedition=function(_,id,revision) return c:planExpedition(id,revision) end}
all=pick(8)
before=reads
local fast=assert(sdk.preflight(aw,c,all))
assert(reads==before+1 and fast.mode=='batch' and fast.ok and fast.item_claims)
local slow=assert(sdk.preflight(aw,legacy,all))
assert(reads==before+9 and slow.mode=='sequential' and slow.ok==nil and slow.reasons==nil)
assert(not slow.item_claims and #slow.plans==8)
for i,v in ipairs(slow.plans) do assert(v.ok and v.revision==fast.plans[i].revision) end
fail('invalid_argument',sdk.preflight(aw,legacy,{all[1],all[1]}))
fail('stale_revision',sdk.preflight(aw,legacy,{a}))
before=reads
fail('stale_session',sdk.preflight(aw,peer,all))
assert(reads==before+1)
-- One revision from a second client or same-save fork invalidates the entire request.
local other,branch=open()
local copy=pick(8,branch)
local mixed=pick(8)
mixed[8]=copy[8]
fail('stale_session',c:planExpeditions(mixed))
fail('stale_session',branch:planExpeditions(all))
assert(branch:planExpeditions(copy).ok and other.writes==0 and #other.aw.claims()==0)
other.leave()
world='different-world'
fail('stale_session',c:planExpeditions(all))
world='same-world'
fail('stale_session',c:planExpeditions(all))
local prior_session=pick(8)
h.leave()
fail('no_fortress',c:planExpeditions(prior_session))
h.enter({})
fail('stale_session',c:planExpeditions(prior_session))
c=aw.mod('batch_test',1)
fail('stale_session',c:planExpeditions(prior_session))
assert(batch(pick(8)).ok and h.writes==0 and #aw.claims()==0)
h.leave()
print('PASS military batch: 1/4/8 in one read, conflicts, item revisions, SDK fallback, fork isolation, zero writes')
