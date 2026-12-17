-- Paused disposable QA_* copies only. See MILITARY-TRACE.md.
-- test-copy,start,roster_index,ui_note,repair_note,scene_number
-- test-copy,sample,nil,ui_note,repair_note  /  test-copy,stop
-- Only the first roster selection is by index. All later calls re-use
-- the same AW client, squad and comparison point without scheduling work.
local guard,action,index,ui,repair,scene,extra=...
local key='qa_aw_military_trace'
local stages={before=true,assigned=true,gathering=true,partial=true,away=true,
    returning=true,partial_back=true,back=true,review=true,cancel=true,unknown=true}
local interventions={manual=true,automatic=true,both=true,none=true,unknown=true}
local function reject(code)
    print('AW trace refused '..code)
    return nil,code
end
local function copy_path()
    if not (dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state) then return end
    local path=(dfhack.getSavePath() or ''):gsub('\\','/')
    if path:match('/QA_[%w_-]+$') then return path end
end
ui,repair=ui or 'unknown',repair or 'unknown'
if guard~='test-copy' or extra~=nil or not stages[ui] or not interventions[repair]
    or not (action=='start' or action=='sample' or action=='stop')
    or (action=='start' and (math.type(index)~='integer' or index<1
        or math.type(scene)~='integer' or scene<1 or scene>999))
    or (action~='start' and (index~=nil or scene~=nil)) then return reject('invalid_argument') end
local prior=rawget(_G,key)
if action~='start' then
    if type(prior)~='function' then return reject('stale_session') end
    return prior(action,ui,repair)
end
local path=copy_path()
if not path then return reject('paused_test_copy_required') end
if prior or dfhack.onStateChange[key] then return reject('already_active') end
local aw=reqscript('anvilweave')
if aw.MILITARY_API~=1 or not aw.check('anvilweave','^1.52.0') then return reject('unsupported') end
for _,mod in ipairs(aw.diagnose()) do if mod.id==key then return reject('id_in_use') end end

local function yn(b)
    if type(b)~='boolean' then return '?' end
    return b and 'yes' or 'no'
end
local function scheduled()
    return require('repeat-util').isScheduled('control-panel/fix/stuck-squad')
end
local function ref(id)
    if not id or id<0 then return end
    local c=df.army_controller.find(id)
    if c and c.id==id then return c end
end
local function assignment(s)
    local id=s.assigned_army_controller_id
    local n,last=0
    for _,c in ipairs(df.global.world.army_controllers.all) do
        for _,sid in ipairs(c.assigned_squads) do
            if sid==s.id then n=n+1;last=c.id end
        end
    end
    if id==-1 then return n==0 and 'none' or 'reverse_only' end
    if not ref(id) then return 'unresolved' end
    if n~=1 or last~=id then return 'conflict' end
    return 'reciprocal'
end
-- AW already verifies the figure's army membership via the reverse nemesis
-- record. Now compare that army's controller to the squad's original task.
local function intent(member,hf,task)
    if not task or not hf or not hf.info or not hf.info.whereabouts
        or hf.info.whereabouts.army_id~=member.army_id then return end
    local a=df.army.find(member.army_id)
    if not a or a.id~=member.army_id or not a.controller or a.controller.id~=a.controller_id then return end
    local seen=0
    for _,member in ipairs(a.members) do
        local n=member.nemesis_id
        local rec=n>=0 and df.nemesis_record.find(n)
        if rec and rec.id==n and rec.figure and rec.figure.id==hf.id then seen=seen+1 end
    end
    if seen~=1 then return end
    local c=ref(a.controller_id)
    if not c then return end
    local root=c.master_id==c.id and c or ref(c.master_id)
    if not root or root.id~=task or root.master_id~=task then return end
    if root.goal==df.army_controller_goal_type.SITE_INVASION then
        return true,root.data.goal_site_invasion.flag.RETURNING_HOME
    elseif root.goal==df.army_controller_goal_type.MAKE_REQUEST then
        return true,root.data.goal_make_request.flag.RETURNING_HOME
    end
    return true
end
local function ground(id)
    local it=df.item.find(id)
    if not it or it.id~=id or not it.flags.on_ground or it.flags.hidden or it.flags.removed
        or it.flags.in_inventory or it.flags.garbage_collect or dfhack.items.getHolderUnit(it)
        or dfhack.items.getContainer(it) then return end
    local x,y,z=dfhack.items.getPosition(it)
    if not dfhack.maps.isValidTilePos(x,y,z) or not dfhack.maps.isTileVisible(x,y,z) then return end
    for _,n in ipairs(dfhack.maps.getTileBlock(x,y,z).items) do if n==id then return true end end
end
local function held(it,u)
    return df.item.find(it.id)==it and it.flags.in_inventory and not it.flags.removed
        and not it.flags.on_ground and not it.flags.garbage_collect
        and dfhack.items.getHolderUnit(it)==u and not dfhack.items.getContainer(it)
end
local function item(shot,id)
    local t=shot.items[id]
    if not t then t={};shot.items[id]=t end
    return t
end
local function inventory(shot,m,u)
    if m.equipment then
        for _,id in ipairs(m.equipment.assigned) do
            local t=item(shot,id)
            if t.assigned and t.assigned~=m.hf_id then t.uncertain=true end
            t.assigned=m.hf_id
        end
    end
    if not u or m.status~='present' then return end
    for _,v in ipairs(u.inventory) do
        if v.item and v.item.id>=0 then
            local t=item(shot,v.item.id)
            local ok,valid=pcall(held,v.item,u)
            if t.holder or not ok or not valid then t.uncertain=true end
            t.holder,t.mode,t.wear=m.hf_id,v.mode,v.item.wear
        else shot.gaps=shot.gaps+1 end
    end
end
local function inspect(o,s,task,r)
    local shot={people={},items={},gaps=0}
    local function count_orders(orders)
        for _,order in ipairs(orders) do
            r.orders=r.orders+1
            if task and order.origin_army_controller==task then r.task_orders=r.task_orders+1 end
        end
    end
    count_orders(s.orders)
    for _,pos in ipairs(s.positions) do count_orders(pos.orders) end
    for _,m in ipairs(o.members) do
        local pos=s.positions[m.slot]
        local hf=pos and pos.occupant==m.hf_id and df.historical_figure.find(m.hf_id)
        if not hf or hf.id~=m.hf_id then hf=nil end
        local u=hf and m.unit_id and hf.unit_id==m.unit_id and df.unit.find(m.unit_id)
        if u and (u.id~=m.unit_id or u.hist_figure_id~=m.hf_id or u.military.squad_id~=s.id
            or u.military.squad_position~=m.slot) then u=nil end
        shot.people[m.hf_id]={slot=m.slot,unit=u and u.id or nil}
        if u then r.checked=r.checked+1 end
        if m.status=='expedition' then
            local ok,linked,flag=pcall(intent,m,hf,task)
            if ok and linked then
                r.task_linked=r.task_linked+1
                if type(flag)=='boolean' then
                    r.readable=r.readable+1
                    if flag then r.returning=r.returning+1 end
                end
            end
        end
        if m.status=='present' and u then
            local unknown=false
            for _,reason in ipairs(m.reasons) do
                if reason=='injured' then r.injured=r.injured+1 end
                if reason=='restrained' then r.restrained=r.restrained+1 end
                if reason=='health_unknown' then unknown=true end
            end
            if unknown then r.health_unknown=r.health_unknown+1 end
        else r.health_unknown=r.health_unknown+1 end
        inventory(shot,m,u)
    end
    for _,t in pairs(shot.items) do
        if t.uncertain then shot.gaps=shot.gaps+1
        elseif t.holder then r.held=r.held+1 end
    end
    r.inventory_gaps=shot.gaps
    return shot
end
local function compare(a,b,r)
    r.same,r.changed,r.unresolved,r.new_people,r.old_dead=0,0,0,0,0
    for id,p in pairs(a.people) do
        local q=b.people[id]
        if not q then
            local hf=df.historical_figure.find(id)
            if hf and hf.id==id and hf.died_year>=0 then r.old_dead=r.old_dead+1 end
            if r.skipped>0 then r.unresolved=r.unresolved+1 else r.changed=r.changed+1 end
        elseif not p.unit or not q.unit then r.unresolved=r.unresolved+1
        elseif p.slot==q.slot and p.unit==q.unit then r.same=r.same+1
        else r.changed=r.changed+1 end
    end
    for id in pairs(b.people) do if not a.people[id] then r.new_people=r.new_people+1 end end
    r.same_held,r.moved,r.ground,r.unseen,r.new_items,r.wear_changed,r.reassigned=0,0,0,0,0,0,0
    for id,p in pairs(a.items) do
        local q=b.items[id]
        if p.uncertain or (q and q.uncertain) then r.unseen=r.unseen+1
        elseif q and q.holder and p.holder then
            if q.holder==p.holder and q.mode==p.mode then r.same_held=r.same_held+1
            else r.moved=r.moved+1 end
            if p.wear~=q.wear then r.wear_changed=r.wear_changed+1 end
        else
            local ok,seen=pcall(ground,id)
            if ok and seen then r.ground=r.ground+1 else r.unseen=r.unseen+1 end
        end
        if q and p.assigned and q.assigned and p.assigned~=q.assigned then r.reassigned=r.reassigned+1 end
    end
    for id in pairs(b.items) do if not a.items[id] then r.new_items=r.new_items+1 end end
end
local client,sid,baseline,first,task,tick
local number=0
local function close()
    rawset(_G,key,nil)
    dfhack.onStateChange[key]=nil
    client,sid,baseline,first,task,path=nil,nil,nil,nil,nil,nil
    aw.unregister(key)
end
local function take(note,intervention)
    if not client then
        client=aw.mod(key,1)
        local cap,err=client:militaryCapabilities()
        if not cap then return nil,err end
        if not cap.observe or not cap.roster then return nil,'unsupported' end
        local roster,code=client:squadRoster()
        if not roster then return nil,code end
        if not roster.squads[index] then return nil,'no_squad' end
        sid=roster.squads[index].id
    end
    local frame=df.global.world.frame_counter
    if tick and frame<tick then return nil,'stale_session' end
    local o,code=client:observeExpedition(sid,baseline)
    if not o then return nil,code end
    if o.squad_id~=sid or (baseline and (o.baseline~=baseline or not o.compared))
        or (not baseline and o.compared) then return nil,'stale_revision' end
    local s=assert(df.squad.find(sid))
    assert(s.id==sid and s.entity_id==df.global.plotinfo.group_id)
    local id=s.assigned_army_controller_id
    assert(id>=-1)
    if id>=0 then
        if task and task~=id then return nil,'task_changed' end
        task=id
    end
    local read,relation=pcall(assignment,s)
    if not read then relation='reverse_unknown' end
    local ok,enabled=pcall(scheduled)
    local r={scene='C'..scene,squad='S1',task=task and 'T1' or '-',sample=number+1,
        ui_note=note,repair_note=intervention,fix_scheduled=ok and yn(enabled) or '?',reload='no',
        state=o.state,relation=relation,assigned=o.assigned,present=o.present,linked=o.linked,absent=o.absent,
        dead=o.dead,unknown=o.unknown,skipped=o.skipped,checked=0,health_unknown=0,injured=0,restrained=0,
        captive='unsupported',held=0,mission_aw=yn(o.mission_assigned),mission_native=yn(id>=0),
        task_live=task and yn(ref(task)~=nil) or '-',task_linked=0,returning=0,readable=0,
        orders=0,task_orders=0,aw_busy='no',roster_changed=yn(o.roster_changed),
        equipment_changed=yn(o.equipment_changed),equipment_unknown=yn(o.equipment_unknown),
        orders_changed=yn(o.orders_changed),compared=yn(o.compared),departed_verified='no',
        return_verified='no',exclusive_verified='no'}
    for _,reason in ipairs(o.reasons) do if reason=='occupied' then r.aw_busy='yes' end end
    local now=inspect(o,s,relation=='reciprocal' and task,r)
    if first then compare(first,now,r) end
    local names,parts={}, {'AW trace'}
    for k in pairs(r) do names[#names+1]=k end
    table.sort(names)
    for _,k in ipairs(names) do parts[#parts+1]=k..'='..r[k] end
    print(table.concat(parts,' '))
    first,baseline,number,tick=first or now,o.baseline,number+1,frame
    return true,r
end
aw.register(key,{version='1.0.0',requires={anvilweave='^1.52.0'}})
dfhack.onStateChange[key]=function(event)
    if event==SC_MAP_UNLOADED or event==SC_WORLD_UNLOADED then close() end
end
local function dispatch(cmd,note,intervention)
    if rawget(_G,key)~=dispatch then return reject('stale_session') end
    if cmd=='stop' then close();return true end
    if cmd~='sample' or not stages[note] or not interventions[intervention] then return reject('invalid_argument') end
    local current=copy_path()
    if not current then return reject('paused_test_copy_required') end
    if current~=path then close();return reject('stale_session') end
    local ok,result,r=pcall(take,note,intervention)
    if ok and result then return true,r end
    close()
    return reject(r or 'unavailable')
end
rawset(_G,key,dispatch)
return dispatch('sample',ui,repair)
