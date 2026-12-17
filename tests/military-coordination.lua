-- Offline host records only. Run the actual AW allocator, military API and QA
-- probe. Never install fixtures into DF or treat a fixture as a live squad.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local sid=812643
local function member(slot,hf,item)
    return {slot=slot,hf_id=hf,unit_id=hf+10,status='present',reasons={},
        equipment={assigned={item},requirements={{assigned={item}}},worn={item,item+1},
            carried={item+2},unknown=false,missing={},unfilled=0}}
end
local function data()
    return {id=sid,name='private',members={member(0,423501,723601),member(1,423502,723611)},
        skipped=0,reasons={},duty={orders=0,scheduled=0},_evidence={controller=-1,orders={},schedule={}}}
end
local function open(record)
    local h=boot('mod/anvilweave',{
        military={supported=function() return true end,read=function()
            return {squads={record},group_id=51,skipped=0}
        end},
        delivery={supported=function() return false end,identity=function() return {world='A',site=1} end},
        ledger=setmetatable({available=function() return false end},
            {__index=function() error('unexpected ledger access') end}),
    })
    h.enter({})
    return h
end
local function client(h,id)
    h.aw.register(id,{version='1.0.0'})
    return h.aw.mod(id,1)
end
local function reject(expected,v,code) assert(v==nil and code==expected,tostring(code)) end
local function contains(t,key)
    for _,k in ipairs(t) do if k==key then return true end end
    return false
end
local function closed(m)
    local cap=assert(m:militaryCapabilities())
    assert(cap.batch_planning and cap.item_claims)
    assert(cap.depart==false and cap.recall==false and cap.exclusive==false and cap.return_verified==false)
end
local function selection(r) return {{squad_id=sid,revision=r.revision}} end
local s=data()
local h=open(s)
local a,b=client(h,'client_a'),client(h,'client_b')
closed(a)
local initial=assert(a:observeExpedition(sid))
local function current() return assert(a:observeExpedition(sid,initial.baseline)) end
local function changed(before,reason)
    reject('stale_revision',a:planExpedition(sid,before.revision))
    local batch=assert(a:planExpeditions(selection(before)))
    assert(not batch.ok and contains(batch.plans[1].reasons,'stale_revision'))
    local now=current()
    assert(not now.departed_verified and not now.return_verified and not now.exclusive_verified)
    local plan=assert(a:planExpedition(sid,now.revision))
    if reason then assert(not plan.ok and contains(plan.reasons,reason)) end
    return now
end
local function ready()
    local now=current()
    assert(a:planExpeditions(selection(now)).ok and #h.aw.claims()==0 and h.writes==0)
    return now
end
-- A short-lived claim on any key, even the first item in a long inventory,
-- must invalidate both clients' prior revisions. No false equipment change.
local keys={'military.squad.'..sid}
for _,m in ipairs(s.members) do
    keys[#keys+1]='military.hf.'..m.hf_id
    keys[#keys+1]='military.unit.'..m.unit_id
    for i=0,2 do keys[#keys+1]='military.item.'..(m.equipment.assigned[1]+i) end
end
for _,k in ipairs(keys) do
    local start=ready()
    local peer=assert(b:observeExpedition(sid))
    assert(b:claim(k,1))
    local held=changed(start,'occupied')
    assert(not held.equipment_changed and not held.roster_changed and not held.orders_changed)
    assert(b:release(k) and #h.aw.claims()==0)
    reject('stale_revision',b:planExpedition(sid,peer.revision))
    changed(held)
end
local last=s.members[2]
last._evidence={ammunition={stacks={{id=910711,count=23,combat=true}}}}
last.equipment.ammunition={state='carried',carried_rounds=23,combat_rounds=23}
last.reasons={'ammunition_unknown'}
local ammo=current()
assert(b:claim('military.item.910711',2))
local busy=changed(ammo,'occupied')
assert(contains(busy.reasons,'ammunition_unknown') and not busy.members[2]._claims)
assert(b:release('military.item.910711'))
changed(busy,'ammunition_unknown')
last._evidence,last.equipment.ammunition,last.reasons=nil,nil,{}

-- Waiting is not ownership. Removing a blocked group must prevent later
-- auto-promotion. Hand-off refusal and callback failures are whole-set vetoes.
ready()
local k=keys[#keys]
assert(b:claim(k,10))
local ok,owner,err,blocked=a:claimMany(keys,1)
assert(not ok and owner=='client_b' and err==nil and blocked==k)
for _,name in ipairs(keys) do assert(not a:owns(name)) end
assert(#h.aw.claims()==1 and h.aw.claims()[1].waiting==1)
assert(a:releaseMany(keys) and not a:releaseMany(keys) and b:release(k))
ready()
-- If a caller forgets to withdraw, a stale draft may obtain the whole group
-- automatically. Even the owner then fails preflight; ownership is not consent.
assert(b:claim(k,10) and not a:claimMany(keys,1))
local queued=current()
assert(b:release(k) and a:ownsMany(keys))
changed(queued,'occupied')
assert(a:releaseMany(keys))
ready()
local vetoes=0
local function veto()
    vetoes=vetoes+1
    if vetoes==1 then return false,'still checking' end
    error('simulated callback failure')
end
local function lost(_,_,reason)
    if reason=='preempted' then return veto() end
end
assert(a:claimMany(keys,1,lost) and a:claimMany(keys,1))
for attempt=1,2 do
    ok,owner,err=b:claim(k,10)
    assert(not ok and owner=='client_a' and err and vetoes==attempt)
    assert(a:ownsMany(keys) and not b:owns(k) and #h.aw.claims()==#keys)
end
assert(a:releaseMany(keys))
ready()
assert(a:claimMany(keys,1) and b:claim(k,2))
assert(not a:ownsMany(keys) and #h.aw.claims()==1)
assert(a:releaseMany(keys) and b:release(k))
ready()

-- Host changes remain visible during a valid AW claim. A single native
-- controller, order, duty or equipment change invalidates the old revision.
assert(b:claimMany(keys,2))
local hold=current()
s.members[2]=member(1,423503,723621)
local swapped=changed(hold,'occupied')
assert(swapped.roster_changed and swapped.equipment_unknown and b:ownsMany(keys))
s.members[2]=last
local restored=changed(swapped,'occupied')
s._evidence.schedule={{kind=1}}
s.duty.scheduled,s.reasons=1,{'scheduled_duty'}
assert(changed(restored,'scheduled_duty').orders_changed)
s._evidence.schedule,s.duty.scheduled,s.reasons={},0,{}
local idle=current()
s._evidence.orders={{kind=2}}
s.duty.orders,s.reasons=1,{'orders_active'}
assert(changed(idle,'orders_active').orders_changed)
s._evidence.orders,s.duty.orders,s.reasons={},0,{}
idle=current()
last.equipment.worn[2]=723699
assert(changed(idle,'occupied').equipment_changed)
last.equipment.worn[2]=723612
idle=current()
s._evidence.controller,s.reasons=71,{'mission_active'}
local mission=changed(idle,'mission_active')
assert(mission.mission_assigned and mission.orders_changed)
last.status='expedition'
local partial=changed(mission,'mission_active')
assert(partial.state=='partial' and partial.linked==1 and partial.equipment_unknown)
assert(b:ownsMany(keys) and #h.aw.claims()==#keys)
closed(a)

-- A new process, fork or rollback can see the same world/site ID and even
-- byte-identical records. No old token, reservation or instruction survives.
local function refuse_prior(host,m,prior)
    closed(m)
    reject('stale_session',m:observeExpedition(sid,prior.baseline))
    reject('stale_session',m:planExpedition(sid,prior.revision))
    reject('stale_session',m:planExpeditions(selection(prior)))
    assert(host.writes==0 and #host.aw.claims()==0)
end
local restart=open(s) -- deliberately before h.leave(), no shutdown callback
local p=client(restart,'client_a')
refuse_prior(restart,p,partial)
local unresolved=assert(p:observeExpedition(sid))
assert(unresolved.state=='partial' and not unresolved.return_verified)
assert(not p:planExpeditions(selection(unresolved)).ok)
restart.leave()
local rollback=open(data())
local restored_client=client(rollback,'client_a')
refuse_prior(rollback,restored_client,initial)
refuse_prior(rollback,restored_client,partial)
local new_point=assert(restored_client:observeExpedition(sid))
assert(new_point.state=='local_present' and not new_point.return_verified)
local fork=open(data())
refuse_prior(fork,client(fork,'client_a'),new_point)
fork.leave()
rollback.leave()
assert(b:ownsMany(keys) and h.writes==0)
h.leave()
reject('no_fortress',a:observeExpedition(sid))
h.enter({})
reject('stale_session',a:squadRoster())
refuse_prior(h,h.aw.mod('client_a',1),partial)
h.leave()

-- Exercise the guard, temporary registration cleanup and anonymous output
-- of the optional QA probe itself. These are still *offline* fixture rows.
local row=data()
local probe=open(row)
local messages={}
local native={assigned_army_controller_id=-1,orders={},positions={}}
local units={}
for _,m in ipairs(row.members) do
    native.positions[m.slot]={occupant=m.hf_id}
    units[m.unit_id]={hist_figure_id=m.hf_id,military={squad_id=sid}}
end
local df={global={pause_state=true,cur_year_tick=0,world={frame_counter=1}},
    squad={find=function(id) if id==sid then return native end end},
    unit={find=function(id) return units[id] end},item={find=function(id) return {id=id} end}}
local env=setmetatable({df=df,reqscript=function(name) assert(name=='anvilweave');return probe.aw end,
    dfhack={isSiteLoaded=function() return true end,world={isFortressMode=function() return true end},
        getSavePath=function() return 'offline/save/QA_sandbox' end},
    print=function(line)
        assert(not line:find('private') and not line:find('%d%d%d%d%d'))
        messages[#messages+1]=line
    end},{__index=_G})
local function run(phase)
    assert(loadfile('tests/fortress-military-coordination.lua','t',env))('test-copy',1,phase)
    return messages[#messages]
end
df.global.pause_state=false
assert(not pcall(run))
df.global.pause_state=true
assert(run():find('partial=0') and #probe.aw.claims()==0)
assert(run('hold'):find('HOLD') and #probe.aw.claims()==7)
local original=row.members[2]
row.members[2]=member(1,423503,723621)
assert(run('review'):find('REVIEW ONLY') and #probe.aw.claims()==7)
row.members[2]=original
native.orders={{kind=1}}
assert(run('review'):find('REVIEW ONLY') and #probe.aw.claims()==7)
native.orders={}
row._evidence.schedule={{kind=2}}
row.duty.scheduled=1
assert(run('inspect'):find('orders_changed=true'))
row.members[1].equipment.worn[2]=723699
assert(run('inspect'):find('equipment_changed=true'))
assert(run('review'):find('claims removed') and #probe.aw.claims()==0)
assert(run('hold'):find('HOLD'))
row._evidence.controller,native.assigned_army_controller_id=7,7
assert(run('review'):find('REVIEW ONLY') and #probe.aw.claims()==7)
assert(probe.writes==0)
while #probe.errors>0 do
    assert(table.remove(probe.errors):match('^%[AnvilWeave%] stopped qa_aw_team_%a+: registration removed$'))
end
probe.leave()
print('PASS offline AW military coordination, atomic contention, hostile changes, interrupted host, reload, rollback, fork and QA cleanup')
