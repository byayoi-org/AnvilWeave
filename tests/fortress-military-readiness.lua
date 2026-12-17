-- Run manually on paused QA_* copies only. Does not alter the game or issue
-- orders. Optional argument selects a one-based roster row for positive checks.
local guard,selected=...
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(dfhack.world.isFortressMode() and dfhack.getSavePath():gsub('\\','/'):match('/QA_[%w_-]+$'))
assert(selected==nil or (math.type(selected)=='integer' and selected>0))
local aw=reqscript('anvilweave')
local tag='qa_aw_military_readiness'
for _,entry in ipairs(aw.diagnose()) do assert(entry.id~=tag) end
local function contains(list,key)
    for _,v in ipairs(list) do if v==key then return true end end
end
local function inspect(m,s,index)
    local squad=assert(df.squad.find(s.id))
    local d=assert(s.duty)
    local schedule=squad.schedule.routine[squad.cur_routine_idx].month[df.global.cur_year_tick//33600]
    assert(squad.entity_id==df.global.plotinfo.group_id and d.scheduled==#schedule.orders)
    assert(d.orders==#squad.orders and d.routine==squad.cur_routine_idx)
    local plan=assert(m:planExpedition(s.id,s.revision))
    if selected==index then
        assert(plan.ok and s.assigned>0 and s.assigned==s.present and s.eligible==s.present)
        assert(s.skipped==0 and #s.reasons==0 and d.orders==0 and d.scheduled==0)
    end
    local counts={active=0,unverified=0,partial=0,assigned=0,worn=0,missing=0,carried=0,unknown=0}
    for _,p in ipairs(s.members) do
        assert(squad.positions[p.slot].occupant==p.hf_id)
        if p.duty and p.duty.active then
            assert(contains(p.reasons,'duty_active'))
            counts.active=counts.active+1
        elseif not p.duty or p.duty.active==nil then
            assert(contains(p.reasons,'orders_unknown'))
            counts.unverified=counts.unverified+1
        end
        if p.status=='present' then
            local u=assert(df.unit.find(p.unit_id))
            assert(u.hist_figure_id==p.hf_id and u.military.squad_id==s.id and u.military.squad_position==p.slot)
            local kit=assert(p.equipment)
            local worn={}
            for _,e in ipairs(u.inventory) do
                local r=df.inv_item_role_type
                if e.mode==r.Weapon or e.mode==r.Worn or e.mode==r.Strapped or e.mode==r.Flask then
                    worn[e.item.id]=e.item
                end
            end
            if kit.unknown or kit.unfilled>0 or #kit.missing>0 then counts.partial=counts.partial+1 end
            if selected==index then
                assert(not kit.unknown and kit.unfilled==0 and #kit.missing==0 and #kit.assigned>0)
                for _,id in ipairs(kit.assigned) do assert(dfhack.items.getHolderUnit(assert(worn[id]))==u) end
            end
            local a=kit.ammunition
            if a then
                counts[a.state]=counts[a.state]+1
                if a.quiver_assigned then counts.assigned=counts.assigned+1 end
                if a.quiver_worn then counts.worn=counts.worn+1 end
                if a.state=='missing' then assert(a.carried_rounds==0 and contains(p.reasons,'ammunition_missing')) end
                if a.state=='unknown' then assert(a.carried_rounds==nil) end
                if a.state=='carried' then assert(a.carried_rounds>0) end
                assert(not p.eligible)
            end
        end
    end
    print(('row=%d assigned=%d present=%d eligible=%d skipped=%d ok=%s scheduled=%d active=%d duty_unknown=%d equipment_incomplete=%d quiver_assigned=%d quiver_worn=%d ammo_missing=%d ammo_carried=%d ammo_unknown=%d'):format(
        index,s.assigned,s.present,s.eligible,s.skipped,tostring(plan.ok),d.scheduled,counts.active,counts.unverified,
        counts.partial,counts.assigned,counts.worn,counts.missing,counts.carried,counts.unknown))
    for i,r in ipairs(s.ammunition and s.ammunition.requests or {}) do
        local req=squad.ammo.ammunition[i-1]
        assert(r.amount==req.amount and r.combat==req.flags.use_combat and r.training==req.flags.use_training)
        assert(r.assigned_stacks==#req.assigned)
        local in_bin,total=0,0
        if r.assigned_rounds~=nil then
            for _,id in ipairs(req.assigned) do
                local it=assert(df.item.find(id))
                local container=dfhack.items.getContainer(it)
                if container and container:getType()==df.item_type.BIN then in_bin=in_bin+1 end
                total=total+it:getStackSize()
            end
            assert(total==r.assigned_rounds)
        end
        print(('request=%d target=%d assigned=%s stacks=%d stacks_in_bin=%s'):format(
            i,r.amount,tostring(r.assigned_rounds or '?'),r.assigned_stacks,tostring(r.assigned_rounds and in_bin or '?')))
    end
end
aw.register(tag,{version='1.0.0',requires={anvilweave='^1.53.0'}})
local ok,err=xpcall(function()
    local m=aw.mod(tag,1)
    local cap=assert(m:militaryCapabilities())
    assert(cap.ammunition and cap.observe and not cap.depart and not cap.recall and not cap.exclusive)
    local r=assert(m:squadRoster())
    if selected then assert(r.squads[selected]) end
    for index,s in ipairs(r.squads) do inspect(m,s,index) end
    print('PASS AW readiness rows='..#r.squads)
end,debug.traceback)
aw.unregister(tag)
if not ok then error(err) end
