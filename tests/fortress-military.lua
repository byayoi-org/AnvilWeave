-- Paused, disposable fortress only. No modification of any unit, order or item.
-- Use the same Lua environment for A -> B -> A to check retired clients.
local guard,action,side,contract,example=...
assert(guard=='test-copy' and (side=='A' or side=='B') and df.global.pause_state)
assert(dfhack.isSiteLoaded() and dfhack.world.isFortressMode())
assert(dfhack.getSavePath():gsub('\\','/'):match('/QA_'..side..'$'))
local aw=reqscript('anvilweave')
local id='qa_aw_roster_test'
local state=rawget(_G,'aw_roster_test_session')
local function internal(name) return reqscript('internal/anvilweave/'..name) end
local function expect(code,v,c,why)
    assert(not v and c==code and type(why)=='string',tostring(c))
end
local function count(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' or count(a)~=count(b) then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    return true
end
local function local_counts()
    local owner=df.historical_entity.find(df.global.plotinfo.group_id)
    local filled,empty,seen=0,0,{}
    for _,sid in ipairs(owner.squads) do
        local squad=assert(df.squad.find(sid))
        assert(squad.entity_id==owner.id)
        for _,pos in ipairs(squad.positions) do
            if pos.occupant==-1 then empty=empty+1
            elseif not seen[pos.occupant] then seen[pos.occupant]=true;filled=filled+1 end
        end
    end
    return #owner.squads,filled,empty
end
local function test(m)
    local first,assigned,empty=local_counts()
    assert((side=='A' and first>0 and assigned>0) or (side=='B' and first==0))
    local caps=assert(m:militaryCapabilities())
    assert(caps.roster and caps.planning and not caps.depart and not caps.recall)
    local observer={}
    if example then
        assert(caps.observe)
        assert(loadfile(example,'t',setmetatable(observer,{__index=_G})))()
    end
    local claims=aw.claims()
    local raw=assert(internal('host-military').read())
    local r=assert(m:squadRoster())
    assert(#r.squads==first and r.assigned==assigned)
    assert(r.eligible<=r.present and r.present<=r.assigned)
    local reasons,kit,away={},0,0
    local baseline,observed,elapsed_obs,missions=nil,0,0,0
    if caps.observe then
        assert(caps.exclusive==false and caps.return_verified==false)
        if first==0 then expect('no_squad',m:observeExpedition(0)) end
    end
    for _,s in ipairs(r.squads) do
        if caps.observe then
            local start=dfhack.getTickCount()
            local a=assert(m:observeExpedition(s.id))
            local b=assert(m:observeExpedition(s.id,a.baseline))
            if example then assert(equal(b,observer.read(aw,m,s.id,a.baseline))) end
            elapsed_obs=elapsed_obs+dfhack.getTickCount()-start
            assert(not a.compared and b.compared and a.baseline==b.baseline)
            assert(not b.roster_changed and not b.orders_changed and not b.equipment_changed)
            assert(b.revision==s.revision and b.assigned==s.assigned and equal(b.members,s.members))
            assert(b.present==s.present and b.present+b.linked+b.dead+b.absent+b.unknown==s.assigned)
            assert(not b.departed_verified and not b.exclusive_verified and not b.return_verified)
            assert(b.mission_assigned==(df.squad.find(s.id).assigned_army_controller_id>=0))
            if b.mission_assigned then missions=missions+1 end
            if s.present==s.assigned and s.assigned>0 and r.skipped==0 then assert(b.state=='local_present') end
            if baseline then expect('stale_revision',m:observeExpedition(s.id,baseline)) end
            baseline=baseline or a.baseline
            observed=observed+1
        end
        local q=assert(m:planExpedition(s.id,s.revision))
        assert(q.assigned==#s.members and q.eligible==s.eligible and q.present==s.present)
        if q.ok then assert(q.eligible==q.assigned and q.assigned>0 and s.skipped==0) end
        for _,p in ipairs(s.members) do
            assert(p.hf_id==df.squad.find(s.id).positions[p.slot].occupant and not p._evidence)
            if p.status=='present' then
                local u=assert(df.unit.find(p.unit_id))
                assert(u.hist_figure_id==p.hf_id and u.military.squad_id==s.id)
                assert(u.military.squad_position==p.slot and dfhack.units.isActive(u) and dfhack.units.isAlive(u))
            elseif p.status=='expedition' then away=away+1 end
            if p.equipment and not p.equipment.unknown then kit=kit+1 end
            for _,k in ipairs(p.reasons) do reasons[k]=(reasons[k] or 0)+1 end
        end
    end
    if contract then
        local n,a,p,e=assert(loadfile(contract))().check(aw,m)
        assert(n==first and a==assigned and p==r.present and e==r.eligible)
    end
    local first_team=r.squads[1]
    local start=dfhack.getTickCount()
    local iterations=25
    for _=1,iterations do
        local t=assert(m:squadRoster())
        assert(equal(t,r),'Unstable paused observations')
        if first_team then assert(m:planExpedition(first_team.id,first_team.revision)) end
    end
    local elapsed=dfhack.getTickCount()-start
    if first_team then
        first_team.members[1].hf_id=-42
        assert(m:squadRoster().squads[1].members[1].hf_id>=0)
    end
    assert(equal(claims,aw.claims()) and equal(raw,internal('host-military').read()))
    if state then
        expect('stale_session',state.client:squadRoster())
        if state.last then expect('stale_session',m:planExpedition(state.last.id,state.last.rev)) end
        if caps.observe and state.last and state.last.baseline then
            expect('stale_session',m:observeExpedition(state.last.id,state.last.baseline))
            expect('stale_session',state.client:observeExpedition(state.last.id))
        end
    end
    local summary={}
    for k,n in pairs(reasons) do summary[#summary+1]=k..'='..n end
    table.sort(summary)
    local last=first_team and {id=first_team.id,rev=first_team.revision,baseline=baseline} or state and state.last
    _G.aw_roster_test_session={client=m,last=last}
    print(('P0 %s %s squads=%d assigned=%d present=%d eligible=%d skipped=%d vacancies=%d kit=%d away=%d roster=%d plan=%d elapsed_ms=%d stale=%s contract=%s'):format(
        dfhack.getDFHackVersion(),side,first,assigned,r.present,r.eligible,r.skipped,empty,kit,away,
        iterations,first_team and iterations or 0,elapsed,state and state.last and 'PASS' or 'initial',contract and 'PASS' or 'not_run'))
    print('P0 reasons '..table.concat(summary,' '))
    if caps.observe then
        print(('P1 %s observe_teams=%d missions=%d observe_ms=%d sdk=%s'):format(
            side,observed,missions,elapsed_obs,example and first>0 and 'PASS' or 'n/a'))
    end
end
for _,r in ipairs(aw.diagnose()) do assert(r.id~=id,'Test ID in use') end
aw.register(id,{version='1.0.0',requires={anvilweave='^1.51.0'}})
local m=aw.mod(id,1)
-- Tripwires cover AW mutation boundaries for just this synchronous call.
local restore,writes={},0
local function watch(name,method)
    local module=internal(name)
    local old=assert(module[method])
    restore[#restore+1]=function() module[method]=old end
    module[method]=function() writes=writes+1;error('Write attempted in roster test') end
end
local ok,why=xpcall(function()
    watch('host-site','write')
    watch('host-site','delete')
    watch('host-ledger','append')
    watch('host-mailbox','put')
    watch('host-mailbox','remove')
    watch('host-relay','connect')
    test(m)
    assert(writes==0)
    print('P0 PASS AW write trips=0 claims and native evidence unchanged')
end,debug.traceback)
for _,undo in ipairs(restore) do undo() end
aw.unregister(id)
if not ok then error(why) end
