-- QA_* only, paused. Run manually in the same Lua context.
-- assert(assert(loadfile('fortress-siege-events.lua'))('test-copy','start'))
-- Repeat with 'sample', then 'stop'. No commands, timers, files or reservations.
-- Each delta compares the previous sample only. Newly seen and no longer seen
-- are observations, never proof of start, completion, cancellation or failure.
local guard,action,extra=...
if not guard then
    print("Paused QA_* only. Use 'test-copy' with 'start', 'sample' or 'stop'.")
    return
end
local function reject(code)
    print('AW siege sample refused '..code)
    return nil,code
end
if guard~='test-copy' or extra~=nil or
    (action~='start' and action~='sample' and action~='stop') then return reject('invalid_argument') end
local function copy()
    if not dfhack.isSiteLoaded() or not dfhack.world.isFortressMode() or not df.global.pause_state then return end
    local path=(dfhack.getSavePath() or ''):gsub('\\','/')
    if path:match('/QA_[%w_-]+$') then return path end
end
local path=copy()
if not path then return reject('paused_test_copy_required') end
local key='qa_aw_siege_events'
local previous=rawget(_G,key)
if action~='start' then
    if type(previous)~='function' then return reject('stale_session') end
    return previous(action)
end
if previous or dfhack.onStateChange[key] then return reject('already_active') end
local aw=reqscript('anvilweave')
if aw.MILITARY_API~=1 or not aw.check('anvilweave','^1.52.0') then return reject('unsupported') end
for _,r in ipairs(aw.diagnose()) do if r.id==key then return reject('id_in_use') end end

local client,last,seq=nil,nil,0
local function close()
    dfhack.onStateChange[key]=nil
    rawset(_G,key,nil)
    client,last,path=nil,nil,nil
    aw.unregister(key)
end
local function lane(fields)
    local t={records={},fields=fields,seen=0,picks=0,great_picks=0,tool_unknown=0}
    for _,k in ipairs(fields) do t[k]=0 end
    return t
end
local function record(t,k,signature)
    assert(not t.records[k])
    t.records[k]=signature
    t.seen=t.seen+1
end
local function report(label,t,old)
    local parts={label,'seen='..t.seen}
    for _,k in ipairs(t.fields) do parts[#parts+1]=k..'='..t[k] end
    for _,k in ipairs{'picks','great_picks','tool_unknown'} do parts[#parts+1]=k..'='..t[k] end
    if old then
        local new,changed,lost=0,0,0
        for k,v in pairs(t.records) do
            if not old.records[k] then new=new+1
            elseif old.records[k]~=v then changed=changed+1 end
        end
        for k in pairs(old.records) do if not t.records[k] then lost=lost+1 end end
        parts[#parts+1]=('newly_seen=%d changed=%d no_longer_seen=%d'):format(new,changed,lost)
    end
    return table.concat(parts,' ')
end

-- A visible tile and a revealed unit are separate requirements. Never read
-- invasion paths or identify targets behind fog.
local function visible(u)
    return u and dfhack.units.isActive(u) and dfhack.units.isAlive(u)
        and dfhack.units.isVisible(u) and dfhack.units.isHidden(u)==false
        and u.flags1.hidden_in_ambush==false
end
local function target(t,x,y,z)
    if not dfhack.maps.isValidTilePos(x,y,z) or not dfhack.maps.isTileVisible(x,y,z) then return '?' end
    local tile=client:tile{x=x,y=y,z=z}
    if not tile or not tile.visible or not tile.shape then return '?' end
    t.targets=t.targets+1
    if tile.shape=='WALL' then t.walls=t.walls+1 end
    return table.concat({x,y,z,tile.shape,tile.material or '?'},'/')
end
-- Count actual weapons only, never a unit's skill, uniform or display name.
local function held(u,t)
    local seen={}
    for _,entry in ipairs(u.inventory) do
        if entry.mode==df.inv_item_role_type.Weapon then
            local w=entry.item
            if not w or w.flags.removed or w.flags.garbage_collect or dfhack.items.getHolderUnit(w)~=u then
                t.tool_unknown=t.tool_unknown+1
            elseif w:getType()==df.item_type.WEAPON and not seen[w.id] then
                local def=w.subtype
                if not def then t.tool_unknown=t.tool_unknown+1
                elseif def.skill_melee==df.job_skill.MINING then
                    if def.id=='ITEM_WEAPON_PICK' then t.picks=t.picks+1
                    elseif def.id=='ITEM_WEAPON_PICK_GREAT' then t.great_picks=t.great_picks+1
                    else t.tool_unknown=t.tool_unknown+1 end
                end
                seen[w.id]=true
            end
        end
    end
    local list={}
    for id in pairs(seen) do list[#list+1]=id end
    table.sort(list)
    return table.concat(list,',')
end
local mining={Dig=true,DigChannel=true,CarveUpwardStaircase=true,CarveDownwardStaircase=true,
    CarveUpDownStaircase=true,CarveRamp=true,RemoveStairs=true}
local function job_state(j)
    if j.flags.suspend then return 'suspended' end
    if j.flags.working then return 'working' end
    return 'assigned'
end
-- The current job belongs to a visible local actor. It is not proof that
-- the actor is executing a remote order, or that a siege target is damaged.
local function local_job(u,j,t)
    if not j or dfhack.job.getWorker(j)~=u then return '?' end
    local state=job_state(j)
    t[state]=t[state]+1
    t.jobs=t.jobs+1
    if mining[df.job_type[j.job_type]] then t.mining_jobs=t.mining_jobs+1 end
    return table.concat({j.id,j.job_type,state},'/')
end
local function civilian(u,j,t)
    if not j or not mining[df.job_type[j.job_type]] then return end
    if dfhack.job.getWorker(j)~=u then t.unresolved=t.unresolved+1;return end
    local state=job_state(j)
    t[state]=t[state]+1
    local p=j.pos
    record(t,j.id,table.concat({u.id,j.job_type,state,held(u,t),target(t,p.x,p.y,p.z)},':'))
end
local function invader(u,j,t)
    local inv=u.invasion_id>=0 and df.invasion_info.find(u.invasion_id)
    if not inv or inv.id~=u.invasion_id or not inv.flags.active or not inv.flags.siege then return end
    local role=df.army_controller_section_role_type[u.invasion_role]
    if role=='ENGINEER' then t.engineers=t.engineers+1 end
    if inv.flags.parley then t.parley=t.parley+1 end
    local plan=-1
    if u.invasion_plan_id>=0 then
        for _,p in ipairs(inv.plan) do
            if p.local_id==u.invasion_plan_id then t.plans=t.plans+1;plan=p.local_id;break end
        end
    end
    local marker,progress='?','?'
    local i=u.invasion_dig_progress_index
    if i>=0 and i<#inv.dig_progress then
        marker=target(t,inv.dig_progress_x[i],inv.dig_progress_y[i],inv.dig_progress_z[i])
        if marker~='?' then progress=inv.dig_progress[i] end
    end
    local job=local_job(u,j,t)
    record(t,u.id,table.concat({inv.id,u.invasion_role,plan,tostring(inv.flags.parley),
        marker,progress,job,held(u,t)},':'))
end
local function missions(roster,t)
    for _,s in ipairs(roster.squads) do
        local o=assert(client:observeExpedition(s.id))
        t.linked_members=t.linked_members+o.linked
        local native=assert(df.squad.find(s.id))
        assert(native.entity_id==df.global.plotinfo.group_id and native.id==s.id)
        local id=native.assigned_army_controller_id
        if o.mission_assigned==nil or o.mission_assigned~=(id>=0) then
            t.unresolved=t.unresolved+1
        elseif o.mission_assigned then
            local controller=df.army_controller.find(id)
            local site=-1
            if controller and controller.id==id then
                t.controllers=t.controllers+1
                site=controller.site_id
                if site>=0 then t.site_refs=t.site_refs+1 end
            end
            local evidence={id,site,o.revision}
            for _,p in ipairs(o.members) do
                local u=p.status=='present' and p.unit_id and df.unit.find(p.unit_id)
                if visible(u) and u.hist_figure_id==p.hf_id and u.military.squad_id==s.id
                    and u.military.squad_position==p.slot then
                    evidence[#evidence+1]=local_job(u,u.job.current_job,t)..'/'..held(u,t)
                else t.unseen_members=t.unseen_members+1 end
            end
            record(t,s.id,table.concat(evidence,':'))
        end
    end
end

local function sample()
    local roster,code=client:squadRoster()
    if not roster then return reject(code=='stale_session' and code or 'unavailable') end
    local now={
        local_mining=lane{'working','suspended','assigned','targets','walls','unresolved'},
        siege_units=lane{'engineers','plans','targets','walls','jobs','mining_jobs','parley',
            'working','suspended','assigned'},
        player_squads=lane{'controllers','site_refs','linked_members','unseen_members','unresolved',
            'jobs','mining_jobs','working','suspended','assigned'},
    }
    for _,u in ipairs(df.global.world.units.active) do
        if visible(u) then
            if u.flags1.active_invader then invader(u,u.job.current_job,now.siege_units)
            elseif dfhack.units.isCitizen(u) then civilian(u,u.job.current_job,now.local_mining) end
        end
    end
    missions(roster,now.player_squads)
    local lines={('AW siege sample=%d start_end=unverified cancellation_failure=unverified'):format(seq+1)}
    for _,k in ipairs{'local_mining','siege_units','player_squads'} do
        lines[#lines+1]=report(k,now[k],last and last[k])
    end
    last,seq=now,seq+1
    print(table.concat(lines,'\n'))
    return true
end
local function dispatch(cmd)
    if rawget(_G,key)~=dispatch then return reject('stale_session') end
    if cmd=='stop' then close();return true end
    if cmd~='sample' then return reject('invalid_argument') end
    if copy()~=path then close();return reject('stale_session') end
    local ok,result,why=pcall(sample)
    if ok and result then return true end
    close()
    if not ok then return reject('unavailable') end
    return nil,why
end
aw.register(key,{version='1.0.0',requires={anvilweave='^1.52.0'}})
client=aw.mod(key,1)
dfhack.onStateChange[key]=function(event)
    if event==SC_MAP_UNLOADED or event==SC_WORLD_UNLOADED then close() end
end
rawset(_G,key,dispatch)
return dispatch('sample')
