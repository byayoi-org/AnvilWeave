-- One paused, anonymous screening pass. No game writes or repair calls.
-- assert(loadfile('fortress-military-evidence.lua'))('test-copy')
-- Row numbers apply only to this reading. Use a continuous sampler for comparisons.
-- mission_native reports a field comparison. Only "reciprocal" has both a
-- resolving squad reference and one matching controller back-reference.
-- direct and position are counts of immediate orders. scheduled is separate.
-- from_task counts immediate orders naming that reciprocal controller.
-- identity and army_reverse count independent round trips through the unit
-- and the army's nemesis records. A link may coexist with contradictory data.
-- same_task also resolves the army's master to this task. returning is
-- positive flags / readable flags among those members. 0/0 gives no evidence.
-- restrained counts cages and chains, not captures. holder counts confirmed
-- reverse holders / direct inventory rows. assigned_worn covers only members
-- with readable local equipment. Missing observations never establish loss.
local guard=...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and dfhack.world.isFortressMode()
    and df.global.pause_state and (dfhack.getSavePath() or ''):gsub('\\','/'):match('/QA_[%w_-]+$'),
    'paused_test_copy_required')
local aw=reqscript('anvilweave')
local tag='qa_aw_military_evidence'
for _,m in ipairs(aw.diagnose()) do assert(m.id~=tag,'id_in_use') end
local function valid(n) return math.type(n)=='integer' and n>=0 end
local function yes(v)
    if type(v)~='boolean' then return '?' end
    return v and 'yes' or 'no'
end
local function has(t,name)
    for _,v in ipairs(t) do if v==name then return true end end
end

-- Also detect reverse-only claims on the local squads. Do not export
-- controller identifiers, causes, enemy targets or world-level counts.
local function reverse_index(roster)
    local by_squad={}
    for _,s in ipairs(roster.squads) do by_squad[s.id]={count=0} end
    if #roster.squads==0 then return by_squad end
    for _,controller in ipairs(df.global.world.army_controllers.all) do
        for _,id in ipairs(controller.assigned_squads) do
            local t=by_squad[id]
            if t then t.count=t.count+1;t.id=controller.id end
        end
    end
    return by_squad
end
local function mission(s,links)
    local id=s.assigned_army_controller_id
    if not links then return 'reverse_unknown' end
    if id==-1 then return links.count==0 and 'none' or 'reverse_only' end
    if not valid(id) then return 'invalid' end
    local c=df.army_controller.find(id)
    if not c or c.id~=id then return 'unresolved' end
    if links.count~=1 or links.id~=id then return 'conflict' end
    return 'reciprocal',id
end
local function army_of(hf)
    local w=hf.info and hf.info.whereabouts
    if not w or not valid(w.army_id) then return end
    local army=df.army.find(w.army_id)
    if not army or army.id~=w.army_id then return end
    local count=0
    for _,entry in ipairs(army.members) do
        local n=entry.nemesis_id
        local r=valid(n) and df.nemesis_record.find(n)
        if r and r.id==n and r.figure and r.figure.id==hf.id then count=count+1 end
    end
    if count==1 then return army end
end
-- Only count flags on an army that joins back to this exact task. A camp
-- may use a subordinate controller. No implicit walk up a broken chain.
local function intent(army,task)
    local c=army.controller
    if not task or not c or not valid(c.id) or c.id~=army.controller_id then return false end
    if not valid(c.master_id) then return false end
    if c.master_id~=c.id then c=df.army_controller.find(c.master_id) end
    if not c or c.id~=task or c.master_id~=task then return false end
    if c.goal==df.army_controller_goal_type.SITE_INVASION then
        return true,c.data.goal_site_invasion.flag.RETURNING_HOME
    elseif c.goal==df.army_controller_goal_type.MAKE_REQUEST then
        return true,c.data.goal_make_request.flag.RETURNING_HOME
    end
    return true
end
local function inspect(m,row,index,links)
    local s=assert(df.squad.find(row.id))
    assert(s.id==row.id and s.entity_id==df.global.plotinfo.group_id)
    local o=assert(m:observeExpedition(row.id))
    assert(not o.departed_verified and not o.return_verified and not o.exclusive_verified)
    assert(o.revision==row.revision and o.assigned==#o.members)
    local relation,task=mission(s,links)
    local position_orders,ordered=0,0
    local function orders(list)
        if not task then return end
        for _,order in ipairs(list) do
            if order.origin_army_controller==task then ordered=ordered+1 end
        end
    end
    orders(s.orders)
    for _,p in ipairs(s.positions) do
        position_orders=position_orders+#p.orders
        orders(p.orders)
    end
    local people,army_links,matches,returning,readable=0,0,0,0,0
    local injured,health_unknown,restrained=0,0,0
    local held,inventory,wearing,assigned=0,0,0,0
    for _,p in ipairs(o.members) do
        local pos=s.positions[p.slot]
        local hf=pos and pos.occupant==p.hf_id and df.historical_figure.find(p.hf_id)
        if hf and hf.id==p.hf_id then
            local army=army_of(hf)
            if army then
                army_links=army_links+1
                local ok,match,flag=pcall(intent,army,task)
                if ok and match then
                    matches=matches+1
                    if type(flag)=='boolean' then
                        readable=readable+1
                        if flag then returning=returning+1 end
                    end
                end
            end
            local u=valid(hf.unit_id) and df.unit.find(hf.unit_id)
            if u and u.id==hf.unit_id and u.hist_figure_id==p.hf_id
                and u.military.squad_id==s.id and u.military.squad_position==p.slot then
                people=people+1
                if u.flags1.caged or u.flags1.chained then restrained=restrained+1 end
                if p.status=='present' and p.unit_id==u.id and p.equipment then
                    local checked={}
                    for _,v in ipairs(u.inventory) do
                        inventory=inventory+1
                        local it=v.item
                        if it and valid(it.id) and df.item.find(it.id)==it
                            and dfhack.items.getHolderUnit(it)==u and not checked[it.id] then
                            held=held+1
                            checked[it.id]=true
                        end
                    end
                    for _,id in ipairs(p.equipment.assigned) do
                        assigned=assigned+1
                        if checked[id] and has(p.equipment.worn,id) then wearing=wearing+1 end
                    end
                end
            end
        end
        if has(p.reasons,'injured') then injured=injured+1 end
        if p.status~='present' or has(p.reasons,'health_unknown') then health_unknown=health_unknown+1 end
    end
    print(('AW evidence row=%d state=%s assigned=%d present=%d eligible=%d linked=%d absent=%d dead=%d unknown=%d skipped=%d '..
        'mission_aw=%s mission_native=%s reverse=%s direct=%d position=%d scheduled=%s from_task=%s '..
        'identity=%d army_reverse=%d same_task=%d returning=%d/%d injured=%d health_unchecked=%d restrained=%d '..
        'holder=%d/%d assigned_worn=%d/%d'):format(index,o.state,o.assigned,o.present,row.eligible,o.linked,o.absent,
        o.dead,o.unknown,o.skipped,yes(o.mission_assigned),relation,links and links.count or '?',#s.orders,
        position_orders,o.duty and o.duty.scheduled or '?',task and ordered or '?',people,army_links,matches,
        returning,readable,injured,health_unknown,restrained,held,inventory,wearing,assigned))
end
aw.register(tag,{version='1.0.0',requires={anvilweave='^1.53.0'}})
local ok=pcall(function()
    local m=aw.mod(tag,1)
    local r=assert(m:squadRoster())
    local known,links=pcall(reverse_index,r)
    for i,s in ipairs(r.squads) do inspect(m,s,i,known and links[s.id]) end
    print(('AW screening rows=%d skipped=%d reverse_scan=%s'):format(#r.squads,r.skipped,
        #r.squads==0 and 'empty' or yes(known)))
end)
aw.unregister(tag)
assert(ok,'evidence_unavailable')
return true
