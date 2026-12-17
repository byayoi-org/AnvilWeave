-- Read-only QA, called manually from Lua in one paused QA_* test copy.
-- assert(loadfile('fortress-military-sample.lua'))('test-copy','start',1,'local')
-- assert(loadfile('fortress-military-sample.lua'))('test-copy','sample',nil,'unknown')
-- assert(loadfile('fortress-military-sample.lua'))('test-copy','stop')
-- The number selects a 1-based roster row ONCE. All comparisons use that
-- squad and the first reading. Labels are manual notes, never proof of a phase.
local guard,action,index,ui,repair=...
if not guard then
    print("QA_* only. Use 'test-copy','start',1 then 'test-copy','sample' and 'test-copy','stop'.")
    return
end
local function reject(code)
    print('AW sample refused '..code)
    return nil,code
end
local stages={['local']=true,assigned=true,gathering=true,partial=true,away=true,
    returning=true,back=true,unknown=true}
local interventions={manual=true,automatic=true,none=true,unknown=true}
ui,repair=ui or 'unknown',repair or 'unknown'
if guard~='test-copy' or not stages[ui] or not interventions[repair]
    or (action~='start' and action~='sample' and action~='stop')
    or (action=='start' and (math.type(index)~='integer' or index<1))
    or (action~='start' and index~=nil) then return reject('invalid_argument') end
local function paused_copy()
    return dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state
        and (dfhack.getSavePath() or ''):gsub('\\','/'):match('/QA_[%w_-]+$')
end
if not paused_copy() then return reject('paused_test_copy_required') end
local key='qa_aw_military_sampler'
local session=rawget(_G,key)
if action~='start' then
    if type(session)~='function' then return reject('stale_session') end
    return session(action,ui,repair)
end
if session or dfhack.onStateChange[key] then return reject('already_active') end
local aw=reqscript('anvilweave')
if aw.MILITARY_API~=1 or not aw.check('anvilweave','^1.52.0') then return reject('unsupported') end
for _,mod in ipairs(aw.diagnose()) do
    if mod.id==key then return reject('id_in_use') end
end

local function yes(value)
    if value==nil then return '?' end
    return value and 'yes' or 'no'
end
local function scheduled()
    return require('repeat-util').isScheduled('control-panel/fix/stuck-squad')
end
-- These two known controller flags express intent only. Do not load or
-- execute any repair script, infer rescue from scheduling, or infer arrival.
local function returning(id)
    local army=df.army.find(id)
    local c=army and army.controller
    if not c then return end
    if c.master_id~=c.id then c=df.army_controller.find(c.master_id) end
    if not c then return end
    if c.goal==df.army_controller_goal_type.SITE_INVASION then
        return c.data.goal_site_invasion.flag.RETURNING_HOME
    elseif c.goal==df.army_controller_goal_type.MAKE_REQUEST then
        return c.data.goal_make_request.flag.RETURNING_HOME
    end
end
local function ground(id)
    local item=df.item.find(id)
    return item and item.id==id and item.flags.on_ground and not item.flags.in_inventory
        and not item.flags.garbage_collect and dfhack.maps.isValidTilePos(item.pos)
end
local function verify(s,p)
    local pos=s.positions[p.slot]
    local hf=df.historical_figure.find(p.hf_id)
    if not pos or pos.occupant~=p.hf_id or not hf or hf.id~=p.hf_id then return end
    if p.status=='expedition' and p.army_id then
        local where=hf.info and hf.info.whereabouts
        if not where or where.army_id~=p.army_id then return end
    end
    if p.unit_id==nil or hf.unit_id~=p.unit_id then return end
    local u=df.unit.find(p.unit_id)
    if not u or u.id~=p.unit_id or u.hist_figure_id~=p.hf_id
        or u.military.squad_id~=s.id or u.military.squad_position~=p.slot then return end
    return u
end
-- Index direct inventory and assigned kit separately. An assignment alone
-- cannot tell us who carries an item. Keep native references inside this call.
local function inspect(obs)
    local s=assert(df.squad.find(obs.squad_id))
    assert(s.id==obs.squad_id and s.entity_id==df.global.plotinfo.group_id)
    local shot={people={},items={},checked=0,flags=0,readable=0,incomplete=obs.skipped>0}
    if s.assigned_army_controller_id>=-1 then shot.mission=s.assigned_army_controller_id>=0 end
    local function track(id,field,hf,mode)
        local item=shot.items[id] or {}
        if item[field] and item[field]~=hf then item.conflict=true end
        item[field]=hf
        if mode then item.mode=mode end
        shot.items[id]=item
    end
    for _,p in ipairs(obs.members) do
        local u=verify(s,p)
        shot.people[p.hf_id]={slot=p.slot,unit=p.unit_id,checked=u~=nil}
        if u then shot.checked=shot.checked+1 end
        if p.status=='present' and u then
            for _,v in ipairs(u.inventory) do
                if v.item then track(v.item.id,'holder',p.hf_id,v.mode) end
            end
        end
        if p.equipment then
            for _,id in ipairs(p.equipment.assigned) do track(id,'assigned',p.hf_id) end
        end
        if p.status=='expedition' and p.army_id then
            local ok,flag=pcall(returning,p.army_id)
            if ok and type(flag)=='boolean' then
                shot.readable=shot.readable+1
                if flag then shot.flags=shot.flags+1 end
            end
        end
    end
    return shot
end
local function compare(first,now)
    local same,changed,unresolved=0,0,0
    for hf,a in pairs(first.people) do
        local b=now.people[hf]
        if not b and now.incomplete then unresolved=unresolved+1
        elseif not b then changed=changed+1
        elseif not a.checked or not b.checked then unresolved=unresolved+1
        elseif a.unit==b.unit and a.slot==b.slot then same=same+1
        else changed=changed+1 end
    end
    local held,moved,floor,unseen,reassigned,added=0,0,0,0,0,0
    for id,a in pairs(first.items) do
        local b=now.items[id]
        if a.conflict or (b and b.conflict) then unseen=unseen+1
        elseif b and b.holder then
            if b.holder==a.holder and b.mode==a.mode then held=held+1
            else moved=moved+1 end
        else
            local ok,on_ground=pcall(ground,id)
            if ok and on_ground then floor=floor+1 else unseen=unseen+1 end
        end
        if b and b.assigned and a.assigned and b.assigned~=a.assigned then reassigned=reassigned+1 end
    end
    for id in pairs(now.items) do if not first.items[id] then added=added+1 end end
    return ('identity_same=%d changed=%d unresolved=%d held_same=%d holder_or_mode_changed=%d ground=%d unseen=%d reassigned=%d new_items=%d')
        :format(same,changed,unresolved,held,moved,floor,unseen,reassigned,added)
end

-- Keep only the initial comparison in a private closure. Each invocation
-- prints aggregate evidence and returns no local IDs, tokens or player data.
local client,sid,baseline,first
local number=0
local function close()
    dfhack.onStateChange[key]=nil
    rawset(_G,key,nil)
    client,sid,baseline,first=nil,nil,nil,nil
    aw.unregister(key)
end
local function take(stage,intervention)
    if not client then
        client=aw.mod(key,1)
        local caps,err=client:militaryCapabilities()
        if not caps then return nil,err end
        if not (caps.observe and caps.roster) then return nil,'unsupported' end
        local roster,code=client:squadRoster()
        if not roster then return nil,code end
        if not roster.squads[index] then return nil,'no_squad' end
        sid=roster.squads[index].id
    end
    local o,code=client:observeExpedition(sid,baseline)
    if not o then return nil,code end
    if o.squad_id~=sid or (baseline and (o.baseline~=baseline or not o.compared))
        or (not baseline and o.compared) then return nil,'stale_revision' end
    local now=inspect(o)
    local ok,enabled=pcall(scheduled)
    local line=('AW sample=%d ui_note=%s state=%s assigned=%d present=%d linked=%d absent=%d dead=%d unknown=%d skipped=%d '..
        'mission_aw=%s mission_native=%s returning_flags=%d/%d fix_scheduled=%s repair_note=%s checked=%d '..
        'compared=%s roster_changed=%s equipment_changed=%s equipment_unknown=%s orders_changed=%s')
        :format(number+1,stage,o.state,o.assigned,o.present,o.linked,o.absent,o.dead,o.unknown,o.skipped,
            yes(o.mission_assigned),yes(now.mission),now.flags,now.readable,ok and yes(enabled) or '?',
            intervention,now.checked,yes(o.compared),yes(o.roster_changed),yes(o.equipment_changed),
            yes(o.equipment_unknown),yes(o.orders_changed))
    print(line)
    if first then print('AW baseline comparison '..compare(first,now)) end
    first,baseline,number=first or now,o.baseline,number+1
    return true
end
aw.register(key,{version='1.0.0',requires={anvilweave='^1.52.0'}})
dfhack.onStateChange[key]=function(event)
    if event==SC_MAP_UNLOADED or event==SC_WORLD_UNLOADED then close() end
end
local function dispatch(command,stage,intervention)
    if rawget(_G,key)~=dispatch then return reject('stale_session') end
    if not paused_copy() then return reject('paused_test_copy_required') end
    if command=='stop' then close();return true end
    if command~='sample' or not stages[stage] or not interventions[intervention] then
        return reject('invalid_argument')
    end
    local ok,result,code=pcall(take,stage,intervention)
    if ok and result then return true end
    close()
    return reject(code or 'unavailable')
end
rawset(_G,key,dispatch)
return dispatch('sample',ui,repair)
