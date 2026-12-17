-- Only on a disposable paused QA copy. Never issues an order. Counts only.
-- Arguments: 'test-copy', optional one-based roster row, optional phase.
-- Default synchronous. 'hold' -> manual UI change -> 'inspect' -> 'review'.
local guard,selected,phase=...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(dfhack.world.isFortressMode() and dfhack.getSavePath():gsub('\\','/'):match('/QA_[%w_-]+$'))
assert(selected==nil or (math.type(selected)=='integer' and selected>0))
local aw=reqscript('anvilweave')
local a,b='qa_aw_team_one','qa_aw_team_two'
local service='compare_paused_group'
if phase=='inspect' or phase=='review' then
    local ok,r=aw.mod(b,1):call(a,service)
    assert(ok and type(r)=='table','No live baseline in this session')
    if r.unavailable then print('REVIEW ONLY: evidence unavailable');return end
    print(('AW coordination held=%s old_revision=%s roster_changed=%s orders_changed=%s equipment_changed=%s equipment_unknown=%s direct_orders=%s scheduled=%s mission=%s linked=%d exclusive=false'):format(
        tostring(r.held),r.old_revision,tostring(r.roster),tostring(r.orders),tostring(r.equipment),
        tostring(r.unknown),tostring(r.direct),tostring(r.scheduled),tostring(r.mission),r.linked))
    if phase=='review' then
        if not r.safe then
            print('REVIEW ONLY: discard QA copy without saving, no early release')
            return
        end
        aw.unregister(b)
        aw.unregister(a)
        for _,c in ipairs(aw.claims()) do assert(c.owner~=a and c.owner~=b) end
        print('PASS AW coordination review, probe claims removed')
    end
    return
end
assert(phase==nil or phase=='hold')
for _,entry in ipairs(aw.diagnose()) do assert(entry.id~=a and entry.id~=b) end
local function register(id)
    aw.register(id,{version='1.0.0',requires={anvilweave='^1.54.0'}})
    return aw.mod(id,1)
end
local function unchanged()
    local list={}
    for _,c in ipairs(aw.claims()) do
        assert(not c.resource:match('^military%.'),'Military claims in use')
        list[#list+1]=c.resource..'/'..c.owner..'/'..c.waiting
    end
    table.sort(list)
    return table.concat(list,';'),#list
end
local original,before=unchanged()
local function stale(value,code) assert(value==nil and code=='stale_revision') end
local function occupied(plan)
    assert(not plan.ok)
    for _,reason in ipairs(plan.reasons) do if reason=='occupied' then return end end
    error('Claim was not visible to military preflight')
end
-- Only real, locally present members and their assigned uniform IDs. Do not
-- turn a partial kit or a team that fails readiness into a positive sample.
local function keys(s)
    if not s.duty or s.skipped>0 or s.present==0 or s.present~=s.assigned then return end
    local squad=df.squad.find(s.id)
    if not squad or squad.assigned_army_controller_id~=-1 or #squad.orders>0 then return end
    local group={'military.squad.'..s.id}
    local items,seen={},{}
    for _,m in ipairs(s.members) do
        if not m.unit_id or not m.equipment or m.status~='present' then return end
        assert(squad.positions[m.slot].occupant==m.hf_id)
        local unit=assert(df.unit.find(m.unit_id))
        assert(unit.hist_figure_id==m.hf_id and unit.military.squad_id==s.id)
        group[#group+1]='military.hf.'..m.hf_id
        group[#group+1]='military.unit.'..m.unit_id
        for _,id in ipairs(m.equipment.assigned) do
            if seen[id] or not df.item.find(id) then return end
            seen[id]=true
            items[#items+1]='military.item.'..id
            group[#group+1]=items[#items]
        end
    end
    if #items>0 then return group,items end
end
-- Session-local QA closure. Return only anonymous evidence. No identity map
-- is persisted or sent to another install. Only the QA peer can compare.
local function keep(first,id,group,baseline)
    local frame=df.global.world.frame_counter
    assert(first:claimMany(group,2))
    local held=assert(first:observeExpedition(id,baseline))
    first:provide(service,function(_,caller)
        if caller~=b then return end
        local current=first:observeExpedition(id,baseline)
        local squad=df.squad.find(id)
        if not current or not current.duty or not squad then return {unavailable=true} end
        local plan,code=first:planExpedition(id,held.revision)
        local owns=first:ownsMany(group)
        return {held=owns,old_revision=plan and 'same' or code or 'unknown',
            roster=current.roster_changed,orders=current.orders_changed,
            equipment=current.equipment_changed,unknown=current.equipment_unknown,
            direct=#squad.orders,scheduled=current.duty.scheduled,mission=current.mission_assigned,
            linked=current.linked,safe=owns and frame==df.global.world.frame_counter
                and not current.roster_changed and #squad.orders==0
                and current.state=='local_present' and current.mission_assigned==false
                and squad.assigned_army_controller_id==-1}
    end)
    print('AW coordination HOLD: keep paused, inspect then review in this session')
    return true
end
local function run()
    local first,peer=register(a),register(b)
    local cap=assert(first:militaryCapabilities())
    assert(cap.batch_planning and cap.item_claims and cap.observe and not cap.exclusive and not cap.depart)
    local chosen,group,items,score
    for i,s in ipairs(assert(first:squadRoster()).squads) do
        if not selected or selected==i then
            local g,k=keys(s)
            local rank=s.assigned+(s.eligible==s.assigned and 1000 or 0)
            if g and (not score or rank>score) then chosen,group,items,score=s,g,k,rank end
        end
    end
    if not chosen and not selected then
        print('SKIP AW coordination: need a present squad without mission or direct orders and with assigned items')
        return
    end
    local id=assert(chosen,'Selected row does not meet the probe conditions').id
    local obs=assert(first:observeExpedition(id))
    local start=assert(first:planExpedition(id,obs.revision))
    local peer_start=assert(peer:observeExpedition(id))
    assert(unchanged()==original)

    -- Contention on equipment alone must reject the *entire* set.
    local key=items[1]
    assert(peer:claim(key,2))
    local ok,owner,err,blocked=first:claimMany(group,1)
    assert(not ok and owner==b and not err and blocked==key and not first:ownsMany(group))
    for _,k in ipairs(group) do assert(first:holder(k)==(k==key and b or nil)) end
    assert(#aw.claims()==before+1)
    stale(first:planExpedition(id,obs.revision))
    local held=assert(first:observeExpedition(id,obs.baseline))
    occupied(assert(first:planExpedition(id,held.revision)))
    assert(not held.equipment_changed and not held.orders_changed)
    assert(first:releaseMany(group) and peer:release(key) and unchanged()==original)
    stale(peer:planExpedition(id,peer_start.revision)) -- item acquired and released between reads
    stale(first:planExpedition(id,held.revision))

    -- Repeat on the same client and contest the same whole set from a peer.
    assert(first:claimMany(group,2) and first:claimMany(group,2))
    assert(first:ownsMany(group) and #aw.claims()==before+#group)
    assert(not peer:claimMany(group,1) and not peer:ownsMany(group))
    for _,k in ipairs(group) do assert(peer:holder(k)==a) end
    local current=assert(peer:observeExpedition(id,peer_start.baseline))
    occupied(assert(peer:planExpedition(id,current.revision)))
    local batch=assert(peer:planExpeditions({{squad_id=id,revision=current.revision}}))
    assert(not batch.ok and not current.exclusive_verified)
    assert(peer:releaseMany(group) and first:releaseMany(group))
    assert(not first:releaseMany(group) and unchanged()==original)
    local final=assert(first:observeExpedition(id,obs.baseline))
    assert(not final.orders_changed and not final.roster_changed and not final.equipment_changed)
    assert(final.mission_assigned==false and not final.return_verified)
    assert(assert(first:planExpedition(id,final.revision)).ok==start.ok)
    local squad=assert(df.squad.find(id))
    assert(squad.assigned_army_controller_id==-1 and #squad.orders==0)
    print(('PASS AW coordination members=%d items=%d keys=%d initially_ready=%s claims_before=%d peer_only=1 partial=0 claims_after=%d orders_added=0 exclusive=false'):format(
        chosen.assigned,#items,#group,tostring(start.ok),before,#aw.claims()))
    if phase=='hold' then return keep(first,id,group,obs.baseline) end
end
local ok,result=xpcall(run,debug.traceback)
if ok and result then return end
aw.unregister(b)
aw.unregister(a)
assert(unchanged()==original)
if not ok then error(result) end
