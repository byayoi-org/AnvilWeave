-- QA-only, local and paused. Input is a command, never a unit, item or tile.
-- This is a research probe, not a public API or an authorization mechanism.
local guard,action=...
local function same(a,b)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function count(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local function kind(token,mining)
    if not mining then return 'other' end
    if token=='ITEM_WEAPON_PICK' then return 'pick' end
    if token=='ITEM_WEAPON_PICK_GREAT' then return 'great' end
    return 'unverified'
end
-- One entry per physical item across every list. Repeated evidence for
-- the same person is fine. Conflicting claimants invalidate the whole row.
local function reference(t,key,who,field)
    local r=t[key] or {}
    t[key]=r
    r.people=r.people or {}
    r.people[who]=true
    if r.person and who~=r.person then r.conflict=true end
    r.person=who
    r[field]=true
end
local function evidence(r)
    if r.conflict then return 'conflict' end
    if r.uncertain or r.kind=='unverified' then return 'unknown' end
    if r.weapon then return 'wielded' end
    if r.inventory then return 'carried' end
    if r.assigned then return 'assigned_only' end
    if r.stockpile then return 'stored' end
    return 'unlocated'
end
local function reason(p)
    if not p.verified then return 'unknown' end
    if p.conflict then return 'duplicate_tool' end
    if p.blocked then return 'busy' end
    if p.mismatch then return 'equipment_unknown' end
    if p.pick then return 'tool_observed' end
    if p.carried then return 'not_wielded' end
    if p.assigned then return 'assigned_only' end
    if p.other then return 'wrong_weapon' end
    if p.trained then return 'skill_only' end
    return 'no_pick'
end
local function diff(a,b)
    if not a then return 'initial' end
    if not same(a,b) then return 'stale' end
    return 'unchanged'
end
if guard=='offline' and select('#',...)==1 then
    return {kind=kind,reference=reference,reason=reason,evidence=evidence,diff=diff,count=count}
end
local function paused()
    return dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state
        and (dfhack.getSavePath() or ''):gsub('\\','/'):match('/QA_[%w_-]+$')
end
if guard~='test-copy' or select('#',...)~=2 or
    (action~='start' and action~='sample' and action~='stop') then return nil,'invalid_argument' end
if not paused() then return nil,'paused_test_copy_required' end
local aw=reqscript('anvilweave')
local tag='qa_aw_local_tool_probe'
local session=rawget(_G,tag)
if action~='start' then
    if type(session)~='function' then return nil,'stale_session' end
    return session(action)
end
if session or dfhack.onStateChange[tag] then return nil,'already_active' end
if aw.MILITARY_API~=1 or not aw.check('anvilweave','^1.52.0') then return nil,'unsupported' end
for _,entry in ipairs(aw.diagnose()) do if entry.id==tag then return nil,'id_in_use' end end

local function bump(out,key,n) out[key]=(out[key] or 0)+(n or 1) end
local function visible(it)
    if not it or it.flags.hidden or it.flags.removed or it.flags.garbage_collect then return false end
    local x,y,z=dfhack.items.getPosition(it)
    return dfhack.maps.isValidTilePos(x,y,z) and dfhack.maps.isTileVisible(x,y,z)
end
local function in_pile(it)
    if not it or not it.flags.on_ground or not visible(it) then return false end
    local x,y,z=dfhack.items.getPosition(it)
    for _,b in ipairs(df.global.world.buildings.other.STOCKPILE) do
        if b.z==z and dfhack.buildings.containsTile(b,x,y) then return true end
    end
    return false
end
local function task(job)
    if not job then return end
    local v=job.job_type
    local k=df.job_type[v]
    if k=='BringItemToDepot' or k=='TradeAtDepot' then return 'trade' end
    if k=='PickupEquipment' or k=='StoreSquadEquipmentItem' then return 'equip' end
    local family=df.job_type_class[df.job_type.attrs[v].type]
    if family=='Hauling' then return 'haul' end
    if family=='Digging' then return 'dig' end
    return 'other'
end
local function check_job(it,r)
    if not it then return end
    r.trade=r.trade or it.flags.trader
    r.forbidden=r.forbidden or it.flags.forbid or it.flags.dump or it.flags.melt
    local ref=dfhack.items.getSpecificRef(it,df.specific_ref_type.JOB)
    local j=ref and ref.data.job
    if j then
        r.jobs[j.id]=j.job_type
        r[task(j)]=true
    end
    if it.flags.in_job and not j then r.job_unknown=true end
    if it.flags.in_job or j then r.busy=true end
end
local function member_info(m,u,detail)
    local p={hf=u.hist_figure_id,unit=u.id,verified=false,inventory={}}
    local skill,prof=m:skill(u,'MINING'),m:profession(u)
    if not skill or not prof or skill.unit_id~=u.id or prof.unit_id~=u.id or
        skill.histfig_id~=p.hf or prof.histfig_id~=p.hf then return p end
    p.trained,p.level,p.effective=skill.trained,skill.level,skill.effective
    p.miner,p.occupation=prof.profession_id==df.profession.MINER,prof.profession_id
    p.enabled=u.status.labors[df.unit_labor.MINE]
    p.permitted=dfhack.units.isValidLabor(u,df.unit_labor.MINE)
    p.detail=detail[u.id]
    local job=u.job.current_job
    p.task=task(job)
    if job then p.work={job.id,job.job_type} end
    p.verified=type(p.enabled)=='boolean' and type(p.permitted)=='boolean'
    return p
end
local function snapshot(m)
    local roster=assert(m:squadRoster())
    local s={roster=roster,claims=aw.claims(),people={},picks={},out={}}
    local out,tools,people=s.out,s.picks,s.people
    out.soldiers,out.eligible,out.present,out.skipped=roster.assigned,roster.eligible,roster.present,roster.skipped
    local slots,detail={},{}
    for _,d in ipairs(df.global.plotinfo.labor_info.work_details) do
        if d.allowed_labors[df.unit_labor.MINE] then
            for _,n in ipairs(d.assigned_units) do detail[n]=d.flags.mode end
        end
    end
    for _,squad in ipairs(roster.squads) do
        for _,row in ipairs(squad.members) do
            if row.status=='present' and row.unit_id then slots[row.unit_id]=row end
        end
    end
    for _,u in ipairs(m:citizens()) do
        if dfhack.units.isVisible(u) and not dfhack.units.isHidden(u) and dfhack.maps.isTileVisible(u.pos) then
            local p=member_info(m,u,detail)
            local row=slots[u.id]
            if row and row.hf_id~=p.hf then p.verified=false end
            p.soldier=row~=nil or u.military.squad_id>=0
            if p.soldier and not row then p.verified=false end
            people[u.id]=p
            local seen={}
            for _,e in ipairs(u.inventory) do
                local it=e.item
                if not it or not visible(it) then
                    p.mismatch=true
                elseif it:getType()==df.item_type.WEAPON then
                    p.inventory[it.id]=e.mode
                    local def=it.subtype
                    local k=def and kind(def.id,def.skill_melee==df.job_skill.MINING) or 'unverified'
                    if k~='other' then
                        reference(tools,it.id,u.id,'inventory')
                        local t=tools[it.id]
                        t.kind=k
                        if seen[it.id] or not visible(it) or dfhack.items.getHolderUnit(it)~=u
                                or dfhack.items.getContainer(it) then t.uncertain=true end
                        t.weapon=e.mode==df.inv_item_role_type.Weapon
                        t.mode=e.mode
                        t.haul=e.mode==df.inv_item_role_type.Hauled
                        if t.weapon and p.task=='dig' then t.dig=true end
                    elseif e.mode==df.inv_item_role_type.Weapon then p.other=true end
                    seen[it.id]=true
                end
            end
        end
    end
    -- Only inspect local, known weapons. Stockpile location alone is not
    -- possession. Exclude unseen holders and items in unseen containers.
    for _,it in ipairs(df.global.world.items.other.WEAPON) do
        if visible(it) then
            local holder=dfhack.items.getHolderUnit(it)
            local parent=dfhack.items.getContainer(it)
            if (not holder or people[holder.id]) and (not parent or visible(parent)) then
                local def=it.subtype
                local k=def and kind(def.id,def.skill_melee==df.job_skill.MINING)
                if k and k~='other' then
                    local t=tools[it.id] or {}
                    tools[it.id]=t
                    t.kind=k
                    local info=m:itemInfo(it.id)
                    if not info or info.type~='WEAPON' or not info.material then t.uncertain=true
                    else t.material,t.wear=info.material,info.wear end
                    t.container=parent and parent.id or nil
                    t.stockpile=not holder and in_pile(parent or it)
                    t.jobs={}
                    check_job(it,t)
                    check_job(parent,t)
                    if holder and (holder.id~=t.person or not t.inventory) then t.uncertain=true end
                    if parent and (dfhack.items.getHolderUnit(parent) or dfhack.items.getContainer(parent)) then
                        t.uncertain=true
                    end
                    if it.flags.in_inventory and not holder and not parent then t.uncertain=true end
                    -- These item key conventions are opt-in. Lack of a holder
                    -- cannot exclude an unrelated mod's private reservation.
                    t.claimed=m:holder('item.'..it.id)~=nil or m:holder('military.item.'..it.id)~=nil
                end
            end
        end
    end
    for id,row in pairs(slots) do
        if row.equipment then
            for _,n in ipairs(row.equipment.assigned) do
                if tools[n] then reference(tools,n,id,'assigned')
                elseif people[id] and not visible(df.item.find(n)) then people[id].mismatch=true end
            end
        end
    end
    for _,t in pairs(tools) do
        if not t.material then t.uncertain=true end
        local state=evidence(t)
        bump(out,state)
        bump(out,t.kind=='pick' and 'ordinary' or t.kind=='great' and 'great' or 'other_mining')
        if t.material=='INORGANIC:IRON' then bump(out,'iron') end
        if t.material=='INORGANIC:STEEL' then bump(out,'steel') end
        for _,k in ipairs{'haul','dig','trade','equip','claimed','busy','job_unknown','forbidden'} do
            if t[k] then bump(out,k) end
        end
        if t.conflict then
            for id in pairs(t.people) do if people[id] then people[id].conflict=true end end
        end
        local p=people[t.person]
        if p and not t.conflict then
            if t.busy or t.haul or t.dig or t.claimed or t.trade or t.forbidden then p.blocked=true end
            if t.uncertain or t.kind=='unverified' then p.mismatch=true end
            if state=='wielded' then p.pick=true end
            if state=='carried' then p.carried=true end
            if state=='assigned_only' then p.assigned=true end
        end
    end
    for id,p in pairs(people) do
        local group=p.soldier and 'military_' or 'civilian_'
        bump(out,group..'checked')
        local row=slots[id]
        if row then
            local kit=row.equipment
            if not kit or kit.unknown then p.mismatch=true
            else
                local known={}
                for _,k in ipairs{'worn','carried'} do for _,n in ipairs(kit[k]) do known[n]=true end end
                for n in pairs(p.inventory) do if not known[n] then p.mismatch=true end end
                if kit.unfilled>0 or #kit.missing>0 then bump(out,'kit_missing') end
            end
            for _,v in ipairs(row.reasons) do
                if v=='injured' or v=='scheduled_duty' or v=='duty_active' or v=='occupied'
                    or v=='health_unknown' or v=='orders_unknown' or v=='incapacitated' then bump(out,v) end
                if v=='occupied' then p.blocked=true end
            end
        end
        for _,k in ipairs{'trained','enabled','permitted','miner','other','pick','mismatch'} do
            if p[k] then bump(out,group..k) end
        end
        if p.work then bump(out,group..'working') end
        if p.detail then bump(out,group..'detail') end
        if p.trained and not p.pick and not p.carried and not p.assigned and not p.mismatch
            and not p.conflict and p.verified then
            bump(out,group..'trained_without_pick')
        end
        bump(out,group..'reason_'..reason(p))
    end
    -- A stock list contains held items too. Expose its count only while
    -- the operator has opened the unfiltered Weapons page locally.
    local stock=df.global.game.main_interface.stocks
    if stock.open and stock.current_type==df.item_type.WEAPON and stock.item_filter=='' then
        local ui={}
        for _,it in ipairs(stock.current_type_i_list) do if tools[it.id] then ui[it.id]=true end end
        s.ui=count(ui)
    end
    s.tick=df.global.world.frame_counter
    return s
end
local function summary(out,group,names)
    local parts={}
    for label in names:gmatch('%S+') do parts[#parts+1]=label..'='..(out[group..label] or 0) end
    print('AW tools '..group..table.concat(parts,' '))
end
local m,last
local function stop()
    dfhack.onStateChange[tag]=nil
    rawset(_G,tag,nil)
    m,last=nil,nil
    aw.unregister(tag)
end
local function take()
    local now=snapshot(m)
    local follow=snapshot(m)
    assert(same(now,follow))
    local out=now.out
    print('AW tools sample='..diff(last,now)..' ui_weapon_matches='..tostring(now.ui or 'unchecked'))
    summary(out,'','soldiers present eligible skipped scheduled_duty duty_active orders_unknown injured incapacitated health_unknown occupied kit_missing')
    summary(out,'','ordinary great other_mining iron steel stored assigned_only carried wielded unknown conflict unlocated')
    summary(out,'','busy dig haul trade equip job_unknown forbidden claimed')
    for _,group in ipairs{'military_','civilian_'} do
        summary(out,group,'checked trained enabled permitted detail miner working pick other trained_without_pick mismatch reason_unknown reason_duplicate_tool reason_busy reason_wrong_weapon reason_skill_only')
    end
    print('PASS AW tools unchanged engineering=unknown authorization=false private_claims=unknown')
    last=now
    return true
end
local function dispatch(command)
    if rawget(_G,tag)~=dispatch then return nil,'stale_session' end
    if not paused() then return nil,'paused_test_copy_required' end
    if command=='stop' then stop();return true end
    if command~='sample' then return nil,'invalid_argument' end
    local ok,value=pcall(take)
    if not ok then stop();return nil,'unverified_or_changed' end
    return value
end
aw.register(tag,{version='1.0.0',requires={anvilweave='^1.52.0'}})
m=aw.mod(tag,1)
dfhack.onStateChange[tag]=function(event)
    if event==SC_MAP_UNLOADED or event==SC_WORLD_UNLOADED then stop() end
end
rawset(_G,tag,dispatch)
return dispatch('sample')
