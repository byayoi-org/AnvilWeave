--@ module=true
-- On-demand, read-only adapter for the player's government. Keep DF objects
-- inside this call, including inventory entries and schedule order pointers.
local hosts=reqscript('internal/anvilweave/hosts')
local units=reqscript('internal/anvilweave/host-units')
local clock=reqscript('internal/anvilweave/host-time')
local ammunition=reqscript('internal/anvilweave/host-ammunition')

function supported()
    local h=hosts.info()
    if hosts.accepts('military-roster-v1',h,h.dfhack) then return true end
    return false,'The military roster is unavailable on this host.'
end

local function id(v)
    return type(v)=='number' and math.tointeger(v) and v>=0 and v<=2147483647
end
local function integer(v)
    assert(type(v)=='number' and math.tointeger(v))
    return v
end
local function flag(v)
    assert(type(v)=='boolean')
    return v
end
local function add(row,reason)
    for _,r in ipairs(row.reasons) do if r==reason then return end end
    row.reasons[#row.reasons+1]=reason
end
local function check(row,reason,fn,...)
    local ok,result=pcall(fn,row,...)
    if not ok then add(row,reason) else return result end
end
local function numbers(vector)
    local out={}
    for _,n in ipairs(vector) do out[#out+1]=integer(n) end
    assert(#out==#vector)
    return out
end

-- A standing monthly duty is independent of an explicit command. Keep the
-- order type and its target even if there is only one order before and after.
local targets={
    MOVE={'point_id','pos'},KILL_LIST={'units','histfigs'},DEFEND_BURROWS={'burrows'},
    PATROL_ROUTE={'route_id'},TRAIN={},DRIVE_ENTITY_OFF_SITE={'target_civ','target_site'},
    CAUSE_TROUBLE_FOR_ENTITY={'entity_id'},KILL_HF={'histfig_id'},
    DRIVE_ARMIES_FROM_SITE={'army_civ','target_site'},RETRIEVE_ARTIFACT={'artifact_id','exit_point'},
    RAID_SITE={'site_id','exit_point'},RESCUE_HF={'rescue_hf','exit_point'},
}
local function orders(row,vector,scheduled)
    local result={}
    for _,entry in ipairs(vector) do
        local o=scheduled and assert(entry.order) or entry
        local facts={kind=integer(o:getType()),year=integer(o.year),tick=integer(o.year_tick),
            origin=integer(o.origin_army_controller),issuer=integer(o.issuer_hf),recipient=integer(o.recipient_hf)}
        for _,key in ipairs(assert(targets[df.squad_order_type[facts.kind]])) do
            local v=o[key]
            if key=='pos' or key=='exit_point' then
                facts[key]={integer(v.x),integer(v.y),integer(v.z)}
            elseif key=='units' or key=='histfigs' or key=='burrows' then
                facts[key]=numbers(v)
            else
                facts[key]=integer(v)
            end
        end
        if scheduled then
            facts.minimum=integer(entry.min_count)
            facts.positions={}
            for _,v in ipairs(entry.positions) do facts.positions[#facts.positions+1]=flag(v) end
        end
        result[#result+1]=facts
    end
    assert(#result==#vector)
    if #result>0 then add(row,scheduled and 'scheduled_duty' or 'orders_active') end
    return result
end

local function duties(row,squad)
    local e=row._evidence
    e.controller=integer(squad.assigned_army_controller_id)
    assert(e.controller>=-1)
    if e.controller>=0 then add(row,'mission_active') end
    e.orders=orders(row,squad.orders)
    e.routine=integer(squad.cur_routine_idx)
    e.month=integer(clock.year_tick())//33600
    local routines=squad.schedule.routine
    assert(id(e.routine) and e.routine<#routines and e.month>=0 and e.month<12)
    local schedule=routines[e.routine].month[e.month]
    e.uniform_mode=integer(schedule.uniform_mode)
    e.schedule=orders(row,schedule.orders,true)
    e.assignments={}
    for _,a in ipairs(schedule.order_assignments) do
        local index=integer(a.assigned_order_idx)
        if index< -1 or index>=#e.schedule then add(row,'orders_unknown') end
        e.assignments[#e.assignments+1]=index
    end
    row.duty={routine=e.routine,month=e.month,scheduled=#e.schedule,orders=#e.orders}
end

-- The position can keep positive IDs after a training session has ended.
-- Require a live event with this unit among its participants.
local function participating(activity,event,unit_id)
    local entry=df.activity_entry.find(activity)
    if not entry or entry.id~=activity or not unit_id then return false end
    for _,ev in ipairs(entry.events) do
        if ev.event_id==event and ev.activity_id==activity and not ev.flags.dismissed then
            for _,n in ipairs(ev.participants.units) do
                if n==unit_id then return true end
            end
        end
    end
    return false
end
local function position_orders(row,pos)
    local e=row._evidence
    e.orders=orders(row,pos.orders)
    e.patrol=integer(pos.current_patrol_id)
    e.activities=numbers(pos.activities)
    e.events=numbers(pos.events)
    if e.patrol>=0 then add(row,'orders_active') end
    assert(#e.activities==#e.events and e.patrol>=-1)
    local active,uncertain=false,false
    e.participating={}
    for i,activity in ipairs(e.activities) do
        local event=e.events[i]
        if activity~=-1 or event~=-1 then
            local ok,found=false,false
            if activity>=0 and event>=0 then ok,found=pcall(participating,activity,event,row.unit_id) end
            if ok and found then
                e.participating[i]=true
                active=true
                add(row,'duty_active')
            else
                uncertain=true
                add(row,'orders_unknown')
            end
        end
    end
    row.duty={orders=#e.orders,patrol=e.patrol>=0}
    if active or not uncertain then row.duty.active=active end
end

local function service(row,u)
    local e=row._evidence
    local adult,sane,citizen,controlled=hosts.service_facts(u)
    e.adult,e.sane,e.citizen,e.controlled=flag(adult),flag(sane),flag(citizen),flag(controlled)
    e.caged=flag(u.flags1.caged)
    e.chained=flag(u.flags1.chained)
    e.controller=integer(u.enemy.army_controller_id)
    if e.controller~=-1 then add(row,'army_unknown') end
    if not e.adult then add(row,'not_adult') end
    if not e.sane or not e.citizen or not e.controlled then add(row,'unfit_for_service') end
    if e.caged or e.chained then add(row,'restrained') end
    local job=units.current_job(u)
    if job then
        e.job={integer(job.id),integer(job.job_type)}
        add(row,'job_active')
    end
end

local function health(row,u)
    local e={wounds={},syndromes={}}
    row._evidence.health=e
    for _,w in ipairs(u.body.wounds) do e.wounds[#e.wounds+1]=integer(w.id) end
    for _,s in ipairs(u.syndromes.active) do e.syndromes[#e.syndromes+1]=integer(s.type) end
    e.blood=integer(u.body.blood_count)
    e.max_blood=integer(u.body.blood_max)
    if #e.wounds>0 or e.blood<e.max_blood then add(row,'injured') end
    if #e.syndromes>0 then add(row,'syndrome_active') end
    for _,key in ipairs({'has_breaks','gutted','vision_missing','breathing_problem'}) do
        e[key]=flag(u.flags2[key])
        if e[key] then add(row,'injured') end
    end
    for _,key in ipairs({'stand','grasp'}) do
        local k='limbs_'..key
        e[k]=integer(u.status2[k..'_count'])
        e[k..'_max']=integer(u.status2[k..'_max'])
        if e[k]<=0 or e[k]<e[k..'_max'] then add(row,'impaired_mobility') end
    end
    for _,key in ipairs({'unconscious','stunned','webbed','pain','winded','suffocation','nausea','dizziness'}) do
        e[key]=integer(u.counters[key])
        if e[key]>0 then add(row,'incapacitated') end
    end
    for _,key in ipairs({'paralysis','numbness','fever','exhaustion'}) do
        e[key]=integer(u.counters2[key])
        if e[key]>0 then add(row,'incapacitated') end
    end
end

-- Match actual worn/wielded item IDs, not just the number of assigned pieces.
-- Items in a pack are not evidence of wearing a uniform.
local function equipment(row,pos,u)
    local kit=pos.equipment
    local out=row.equipment
    local worn,assigned={},{}
    local e={inventory={},specs={},listed=numbers(kit.assigned_items)}
    row._evidence.kit=e
    local role=df.inv_item_role_type
    for _,entry in ipairs(u.inventory) do
        local item=assert(entry.item)
        local n,mode=item.id,integer(entry.mode)
        assert(id(n))
        local equipped=mode==role.Worn or mode==role.Weapon or mode==role.Strapped or mode==role.Flask
        local list=equipped and out.worn or out.carried
        list[#list+1]=n
        e.inventory[#e.inventory+1]={n,mode,integer(entry.body_part_id),integer(item.wear)}
        if equipped then worn[n]=true end
    end
    local function assign(n)
        assert(id(n))
        if assigned[n] then return end
        assigned[n]=true
        out.assigned[#out.assigned+1]=n
        if not worn[n] then out.missing[#out.missing+1]=n end
    end
    local category=0
    for _,specs in ipairs(kit.uniform) do
        for _,spec in ipairs(specs) do
            local item=integer(spec.item)
            assert(item>=-1)
            local req={category=category,assigned=numbers(spec.assigned),item_id=item>=0 and item or nil}
            out.requirements[#out.requirements+1]=req
            e.specs[#e.specs+1]={integer(spec.item),integer(spec.item_type),integer(spec.item_subtype),
                integer(spec.material_class),integer(spec.mattype),integer(spec.matindex),integer(spec.color),
                integer(spec.indiv_choice.whole)}
            if #req.assigned==0 then out.unfilled=out.unfilled+1 end
            for _,n in ipairs(req.assigned) do assign(n) end
        end
        category=category+1
    end
    assert(category==7)
    for _,key in ipairs({'quiver','backpack','flask'}) do
        e[key]=integer(kit[key])
        if e[key]~=-1 then assign(e[key]) end
    end
    for _,n in ipairs(e.listed) do assign(n) end
    if out.unfilled>0 or #out.missing>0 then add(row,'equipment_missing') end
    if #out.requirements==0 then add(row,'equipment_unknown') else out.unknown=false end
end

-- A squad-wide target cannot establish an individual's required quantity.
local function supplies(row,squad)
    local ammo=squad.ammo
    local e={items=numbers(ammo.ammo_items),units=numbers(ammo.ammo_units),requests={},
        food=integer(squad.supplies.carry_food),water=integer(squad.supplies.carry_water)}
    row._evidence.supplies=e
    row.ammunition=ammunition.summarize(ammo,e)
    if #e.requests>0 or #e.items>0 or #e.units>0 then add(row,'ammunition_unknown') end
end

-- Whereabouts can be stale. Require a reverse link via the army's nemesis
-- record before describing a person as travelling with it.
local function with_army(army_id,hf_id)
    local army=df.army.find(army_id)
    if not army or army.id~=army_id then return false end
    for _,member in ipairs(army.members) do
        local n=member.nemesis_id
        local record=id(n) and df.nemesis_record.find(n)
        if record and record.id==n and record.figure and record.figure.id==hf_id then return true end
    end
    return false
end

local function identify(row,sid)
    local hf=units.figure(row.hf_id)
    if not hf or hf.id~=row.hf_id then return add(row,'figure_unknown') end
    local e=row._evidence
    e.died=integer(hf.died_year)
    e.link=integer(hf.unit_id)
    if id(e.died) then row.status='dead';return add(row,'dead') end
    assert(e.died==-1 and e.link>=-1)
    local where=hf.info and hf.info.whereabouts
    local army=where and where.army_id
    if army~=-1 and not id(army) then add(row,'army_unknown') else e.army=army end
    local u
    if id(e.link) then
        u=hosts.find_unit(e.link)
        if not u or u.id~=e.link or units.figure_id(u)~=hf.id then return add(row,'unit_mismatch') end
        row.unit_id=u.id
        if flag(hosts.is_dead(u)) then row.status='dead';return add(row,'dead') end
        if not flag(hosts.is_alive(u)) then return add(row,'life_unknown') end
        e.reverse={integer(u.military.squad_id),integer(u.military.squad_position)}
        if e.reverse[1]~=sid or e.reverse[2]~=row.slot then return add(row,'assignment_mismatch') end
        e.active=flag(hosts.is_active(u))
    end
    if id(army) then
        if e.active or not with_army(army,hf.id) then return add(row,'army_unknown') end
        row.status,row.army_id='expedition',army
        return add(row,'with_army')
    end
    if not e.active then
        if army==-1 then row.status='absent';add(row,'absent') end
        return
    end
    local x,y,z=hosts.unit_position(u)
    if hosts.valid_tile(x,y,z)~=true then return add(row,'location_unknown') end
    row.status='present'
    return u
end

local function squad_read(native)
    local sid=native.id
    local ok,name=pcall(dfhack.military and dfhack.military.getSquadName,sid)
    if not ok or type(name)~='string' or not name:find('%S') then name='Squad #'..sid end
    local s={id=sid,name=name:gsub('%c',' '),skipped=0,reasons={},members={},_evidence={}}
    check(s,'orders_unknown',duties,native)
    check(s,'ammunition_unknown',supplies,native)
    local i=0
    for _,pos in ipairs(native.positions) do
        local key=pos and pos.occupant
        if id(key) then
            local row={slot=i,hf_id=key,status='unknown',reasons={},_evidence={}}
            s.members[#s.members+1]=row
            local u=check(row,'identity_unknown',identify,sid)
            check(row,'orders_unknown',position_orders,pos)
            if u then
                check(row,'service_unknown',service,u)
                check(row,'health_unknown',health,u)
                row.equipment={assigned={},requirements={},missing={},worn={},carried={},unfilled=0,unknown=true}
                check(row,'equipment_unknown',equipment,pos,u)
                local ammo,evidence=ammunition.read(u,pos.equipment,native.ammo)
                if ammo then
                    row.equipment.ammunition=ammo
                    row._evidence.ammunition=evidence
                    if evidence.mismatch then add(row,'equipment_conflict') end
                    if ammo.state=='missing' then add(row,'ammunition_missing') end
                    -- Even a compatible stack cannot attest the required share.
                    add(row,'ammunition_unknown')
                end
            end
        elseif key~=-1 then
            s.skipped=s.skipped+1
            add(s,'invalid_slot')
        end
        i=i+1
    end
    assert(i==#native.positions)
    return s
end

local function scan()
    local ok,why=supported()
    if not ok then return nil,'unsupported',why end
    if not hosts.in_fortress() then return nil,'no_fortress','Load a fortress first.' end
    local group=df.global.plotinfo.group_id
    local fort=id(group) and df.historical_entity.find(group)
    assert(fort and fort.id==group)
    local out={group_id=group,skipped=0,squads={}}
    local count=0
    for _,sid in ipairs(fort.squads) do
        local squad=id(sid) and df.squad.find(sid)
        if squad and squad.id==sid and squad.entity_id==group then
            out.squads[#out.squads+1]=squad_read(squad)
        else
            out.skipped=out.skipped+1
        end
        count=count+1
    end
    assert(count==#fort.squads)
    return out
end

function read()
    local ok,out,code,why=pcall(scan)
    if ok then return out,code,why end
    return nil,'unavailable','Could not verify the local squad records.'
end
