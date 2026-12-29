-- Shared events, timers and fortress data for DFHack mods.
--@ module=true
local host_api=reqscript('internal/anvilweave/hosts')

VERSION = '1.54.24'
SIMULATION_API = 1
API = 1
BUFF_API = 1
REGISTRY_API = 1
IMPACT_API = 1
WATCH_API = 1
REPAIR_API = 1
REPAIR_PLANS_API = 1
UI_API = 1
INDUSTRY_API = 1
COOP_API = 1
CLAIM_API = 1
CLAIM_MANY_API = 1
HANDOFF_API = 1
AVAILABILITY_API = 1
SETTINGS_API = 1
DIAGNOSTICS_API = 1
PERFORMANCE_API = 1
WORK_API = 1
BEHAVIOR_API = 1
LIFE_API = 1
SOCIAL_API = 1
RELATIONSHIP_API = 1
MEMORY_API = 1
SPATIAL_API = 1
NEEDS_API = 1
PERSONALITY_API = 1
SKILLS_API = 1
DISPATCH_API = 1
TRIGGER_API = 1
SAMPLING_API = 1
INTERACTION_API = 1
AUDIT_API = 1
PLUGIN_API = 1
PLUGIN_CENTER_API = 1
STORAGE_API = 1
NOTIFICATION_API = 1
HOTKEY_API = 1
LOCALIZATION_API = 1
PANEL_API = 1
DEBUG_API = 1
WORLD_API = 1
INVENTORY_API = 1
BUILDING_API = 1
JOB_API = 1
TERRAIN_API = 1
AGRICULTURE_API = 1
COMPAT_API = 1
LIFECYCLE_API = 1
HOST_API = 1
OBJECT_API = 1
RENDER_API = 1
INPUT_API = 1
HUD_API = 1
WINDOW_API = 1
ASSET_API = 1
ANIMATION_API = 1
AUDIO_API = 1
RESOURCE_API = 1
PACK_MANAGER_API = 1
INTEROP_API = 1
DELIVERY_API = 1
REMOTE_API = 1
MESSAGE_API = 1
DISCOVERY_API = 1
CONFLICTS_API = 1
SCRIPT_INFO_API = 1
CARGO_API = 1
MILITARY_API = 1
COMPONENT_API = 1
local registry = reqscript('internal/anvilweave/registry')
registry.init(VERSION)
local runtime = reqscript('internal/anvilweave/runtime')

-- A protected call adds a C frame. Do not merge unrelated pcall users under
-- the same "=[C]" origin.
local function caller()
    local level = 3
    while true do
        local info = assert(debug.getinfo(level, 'S'), 'cannot identify declaring script')
        if info.what ~= 'C' then return (info.source:gsub('\\', '/')) end
        level = level + 1
    end
end

function register(id, spec)
    runtime.check_registration()
    local ok, err = registry.declare(id, spec, caller())
    runtime.recheck()
    assert(ok, err)
    return true
end

function unregister(id)
    runtime.check_registration()
    if not registry.forget(id, caller()) then return false end
    runtime.recheck(id)
    return true
end

function check(id, range)
    return registry.check(id, range)
end

function compatibilityWatch()
    local report,why=reqscript('internal/anvilweave/compat-watch').report()
    return report,why
end

function repairPlans(candidates)
    return reqscript('internal/anvilweave/repair-plans').report(candidates)
end

function repairAdvice(candidates)
    return reqscript('internal/anvilweave/repair').report(candidates)
end

function updateImpact(changes)
    return registry.update_impact(changes)
end

function diagnose()
    return registry.diagnose()
end

-- On demand only. A package filter never grants access or implies an AW ID.
function conflicts(id)
    return reqscript('internal/anvilweave/conflict-center').snapshot(id)
end

function discovery(id)
    return reqscript('internal/anvilweave/discovery').snapshot(id)
end

function scriptInfo(id,name)
    return reqscript('internal/anvilweave/discovery').script_info(id,name)
end

function fortressIdentity()
    return runtime.fortress_identity()
end

function lifecycle(id)
    return runtime.lifecycle_report(id)
end

function restart(id)
    return runtime.manage(id,'restart')
end

function stop(id)
    return runtime.manage(id,'stop')
end

function hostProfiles()
    return reqscript('internal/anvilweave/hosts').profiles()
end

function components()
    return reqscript('internal/anvilweave/components').report()
end

function isFortressLoaded()
    return runtime.ready()
end

function mapSize()
    if not runtime.ready() then return nil,'Load a fortress first' end
    local ok,x,y,z=pcall(reqscript('internal/anvilweave/hosts').dimensions)
    if not ok then return nil,tostring(x) end
    return {x=x,y=y,z=z}
end

function smoothMovement()
    local host=reqscript('internal/anvilweave/compat').host()
    return reqscript('internal/anvilweave/hosts').movement(host)
end

function probe(rule)
    return reqscript('internal/anvilweave/compat').probe(rule)
end

function compatibility(id,previous_dfhack)
    local report=reqscript('internal/anvilweave/compat').snapshot(id,previous_dfhack)
    return report
end

function diagnostics(id)
    return reqscript('internal/anvilweave/diagnostics').snapshot(id)
end

function audit(id)
    return reqscript('internal/anvilweave/audit').snapshot(id)
end

function storage(id)
    return reqscript('internal/anvilweave/records').snapshot(id)
end

function notifications(id,filter)
    return runtime.notifications(id,filter)
end

function resourceStatus(id)
    return runtime.resource_status(id)
end

function audioStatus(id)
    return runtime.audio_status(id)
end

function animationStatus(id)
    return runtime.animation_status(id)
end

function assetStatus(id)
    return runtime.asset_status(id)
end

function windowStatus(id)
    return runtime.window_status(id)
end

function hudStatus(id)
    return runtime.hud_status(id)
end

function inputStatus(id)
    return runtime.input_status(id)
end

function renderStatus(id)
    return runtime.render_status(id)
end

function hotkeys(id)
    return runtime.hotkeys(id)
end

function language()
    return runtime.language()
end

function setLanguage(tag)
    return runtime.set_language(tag)
end

function languages(id,tag)
    return runtime.languages(id,tag)
end

function pluginStatus(name, expected)
    return reqscript('internal/anvilweave/native').status(name, expected)
end

function plugins(id)
    return reqscript('internal/anvilweave/native').center(id)
end

function panels()
    return runtime.panel_index()
end

function debugSnapshot(id,opts)
    return runtime.debug_snapshot(id,opts)
end

function setTrace(on,id)
    return runtime.set_trace(on,id)
end

function debugReport(id)
    return reqscript('internal/anvilweave/debugview').report(id)
end

function show(page, id, section)
    return reqscript('internal/anvilweave/manager').show(page, id, section)
end

function mod(id, api)
    assert(api == nil or api == API, 'AnvilWeave: unsupported API '..tostring(api)..' (installed: '..API..')')
    return runtime.open(id)
end

function tryMod(id, api)
    local ok, result = pcall(mod, id, api)
    if ok then return result end
    return nil, tostring(result)
end

function claims()
    return runtime.claims()
end

function profile(action)
    return runtime.profile(action)
end

function performance(id)
    return runtime.performance(id)
end

function triggerStats(owner)
    return runtime.trigger_stats(owner)
end

function interactions(owner)
    return runtime.interaction_status(owner)
end

function dispatchStats(owner)
    return runtime.dispatch_stats(owner)
end

function workload()
    return runtime.workload()
end

function behavior()
    return runtime.behavior_status()
end

function world()
    return runtime.world_status()
end

function inventory()
    return runtime.inventory_status()
end

function buildingStatus()
    return runtime.building_status()
end

function jobStatus()
    return runtime.job_status()
end

function terrainStatus(pos)
    return runtime.terrain_status(pos)
end

function agriculture()
    return runtime.farm_status()
end

function invalidateCache()
    return runtime.invalidateCache()
end

if dfhack_flags.module then return end

local function parseSetting(value, example)
    if type(example)=='boolean' then
        assert(value=='true' or value=='false', 'Expected true or false')
        return value=='true'
    elseif type(example)=='number' then
        return assert(tonumber(value), 'Expected a number')
    end
    return value
end

local function numeric(s)
    if type(s)=='string' and #s<=10 and s:match('^%d+$') and tonumber(s)<=2147483647 then
        return tonumber(s)
    end
end
local command, id, key, value, extra, desired = ...
if not command or command == 'status' then
    print(('AnvilWeave %s | API %d | %s'):format(VERSION, API,
        runtime.ready() and 'fortress' or 'waiting for fortress'))
    runtime.status()
elseif command=='camera' or command=='pause' then
    if not id or (key~='allow' and key~='deny') or value then
        qerror('Usage: anvilweave '..command..' <active-mod-id> allow|deny')
    end
    local ok,err=runtime.action_permission(id,command=='camera' and 'locate' or 'pause',key=='allow')
    if not ok then qerror(command..' permission: '..err) end
    print('AnvilWeave '..command..' permission ('..id..', current fortress session): '..key)
elseif command=='work-order' then
    local n,a=select('#',...)
    if id and n==6 and key=='create' then
        a={kind='order_create',request_id=value,job=extra,amount=numeric(desired)}
    elseif id and n==8 and key=='condition' then
        local expected,new=select(7,...)
        a={kind='order_condition',request_id=value,order_id=numeric(extra),condition_index=numeric(desired),
            expected_value=numeric(expected),value=numeric(new)}
    elseif not (id and n==3 and key=='deny') then
        qerror('Usage: anvilweave work-order <mod> create <request> ConstructBed <amount> | condition <request> <order> <index> <old> <new> | deny')
    end
    local ok,err=runtime.work_order_permission(id,a)
    if not ok then qerror('work-order permission: '..err) end
    print('AnvilWeave work-order ('..id..'): '..(a and 'one '..key..' '..value or 'deny'))
elseif command=='priority' or command=='order' then
    local ok,err
    local n=select('#',...)
    if id and n==3 and key=='deny' then
        ok,err=runtime.directive_permission(id,command)
    elseif id and command=='priority' and n==4 and numeric(key) and (value=='urgent' or value=='normal') then
        ok,err=runtime.directive_permission(id,command,numeric(key),value=='normal',value=='urgent')
    elseif id and command=='order' and n==5 and numeric(key) and numeric(value) and numeric(extra) then
        ok,err=runtime.directive_permission(id,command,numeric(key),numeric(value),numeric(extra))
    elseif id and command=='order' and n==6 and numeric(key) and value=='amount' and numeric(extra) and numeric(desired) then
        ok,err=runtime.directive_permission(id,command,numeric(key),numeric(extra),numeric(desired),'amount')
    else
        local args=command=='priority' and '<job-id> urgent|normal'
            or '<order-id> (<old-limit> <new-limit> | amount <old> <new>)'
        qerror('Usage: anvilweave '..command..' <active-mod-id> '..args..' OR anvilweave '..command..' <active-mod-id> deny')
    end
    if not ok then qerror(command..' permission: '..tostring(err)) end
    local detail=key=='deny' and 'revoked' or 'one '..key..' '..value..(extra and ' -> '..extra or '')
    if value=='amount' then detail='one '..key..' amount '..extra..' -> '..desired end
    print('AnvilWeave '..command..' permission ('..id..'): '..detail)
elseif command=='burrow' then
    local unit_id,burrow_id=numeric(key),numeric(value)
    local ok,err
    if id and key=='deny' and select('#',...)==3 then
        ok,err=runtime.assignment_permission(id,nil)
    elseif id and unit_id and burrow_id and (extra=='add' or extra=='remove') and select('#',...)==5 then
        ok,err=runtime.assignment_permission(id,unit_id,burrow_id,extra=='add')
    else
        qerror('Usage: anvilweave burrow <active-mod-id> <unit-id> <burrow-id> add|remove OR anvilweave burrow <active-mod-id> deny')
    end
    if not ok then qerror('Burrow permission: '..tostring(err)) end
    print('AnvilWeave burrow permission ('..id..'): '..(extra and 'one '..extra or 'revoked'))
elseif command == 'ui' then
    show(id, key, id=='panels' and value or nil)
elseif command=='icon' then
    if key or (id and id~='show' and id~='hide') then qerror('Usage: anvilweave icon [show|hide]') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    if not id then
        reqscript('internal/anvilweave/launcher-menu').show()
    else
        local ok,err=reqscript('internal/anvilweave/launcher').set('shown',id=='show')
        if not ok then qerror(err) end
    end
elseif command=='world' then
    if id then qerror('Usage: anvilweave world') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local rows=reqscript('internal/anvilweave/world').content(world())
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='farms' then
    if key or (id and (not id:match('^%d+$') or tonumber(id)>2147483647)) then
        qerror('Usage: anvilweave farms [plot_id]')
    end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local rows=reqscript('internal/anvilweave/agriculture').content(agriculture(),tonumber(id))
    if #rows==0 then print('No farm plot with this ID.') end
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='terrain' then
    if not runtime.ready() then qerror('Load a fortress first.') end
    local terrain=reqscript('internal/anvilweave/terrain')
    local p
    if id then
        if extra or not key or not value or not id:match('^%d+$') or not key:match('^%d+$')
                or not value:match('^%d+$') then qerror('Usage: anvilweave terrain [x y z]') end
        p={x=tonumber(id),y=tonumber(key),z=tonumber(value)}
    end
    local rows=terrain.content(terrainStatus(p or terrain.focus()))
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='jobs' then
    if key or (id and (not id:match('^%d+$') or tonumber(id)>2147483647)) then
        qerror('Usage: anvilweave jobs [id]')
    end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local rows=reqscript('internal/anvilweave/jobs').content(jobStatus(),tonumber(id))
    if #rows==0 then print('No active job with this ID.') end
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='buildings' then
    if id then qerror('Usage: anvilweave buildings') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local rows=reqscript('internal/anvilweave/workshops').content(buildingStatus())
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='inventory' then
    if id then qerror('Usage: anvilweave inventory') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local rows=reqscript('internal/anvilweave/inventory').content(inventory())
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='logs' or command=='watch' or command=='trace' or command=='report' then
    if not runtime.ready() then qerror('Load a fortress first.') end
    local view=reqscript('internal/anvilweave/debugview')
    if command=='report' then
        if key then qerror('Usage: anvilweave report [id]') end
        local ok,path=pcall(view.export,id)
        if not ok then qerror(tostring(path)) end
        print('Saved '..path..'  Review messages and watched values before sharing.')
    elseif command=='trace' and (id=='on' or id=='off') then
        if value or id=='off' and key then qerror('Usage: anvilweave trace on [id] | off') end
        print('Callback tracing '..(setTrace(id=='on',key) and 'on  '..(key or 'all mods') or 'off'))
    else
        if value or command=='watch' and key or command=='trace' and id and id~='show' then
            qerror('Usage: anvilweave logs [id|* [level]] | watch [id] | trace [show [id]]')
        end
        if command=='trace' then id,key=key,nil end
        if id=='*' then id=nil end
        local kind=command=='logs' and 'log' or command
        local ok,s=pcall(debugSnapshot,id,{kind=kind,level=key})
        if not ok then qerror(tostring(s)) end
        for _,line in ipairs(view.lines(s)) do print(line) end
    end
elseif command=='panels' then
    if id then qerror('Usage: anvilweave panels') end
    local list=panels()
    print(('Mod panels  %d'):format(#list))
    for _,r in ipairs(list) do print(('%s / %s    %d controls'):format(r.owner,r.page,r.count)) end
elseif command == 'personality' or command == 'skills' then
    if key or not id or not id:match('^%d+$') then qerror('Usage: anvilweave '..command..' <unit_id>') end
    local catalog=reqscript('internal/anvilweave/catalog')
    local ok,rows,heading=pcall(command=='skills' and catalog.skill_items or catalog.personality_items,tonumber(id))
    if not ok then qerror(tostring(rows)) end
    print(heading)
    for _,r in ipairs(rows) do print((r.detail:gsub('\n','  |  '))) end
elseif command == 'needs' then
    if key or not id or not id:match('^%d+$') then qerror('Usage: anvilweave needs <unit_id>') end
    local ok,rows,heading=pcall(reqscript('internal/anvilweave/catalog').need_items,tonumber(id))
    if not ok then qerror(tostring(rows)) end
    print(heading)
    for _,r in ipairs(rows) do print((r.detail:gsub('\n','  |  '))) end
elseif command == 'nearby' then
    if value or not id or not id:match('^%d+$') or key and not key:match('^%d+$') then
        qerror('Usage: anvilweave nearby <unit_id> [radius]')
    end
    local ok,s=pcall(runtime.surroundings,tonumber(id),tonumber(key) or 5)
    if not ok then qerror(tostring(s)) end
    print(('Near #%s  (%d,%d,%d)  Same floor  Radius %s'):format(id,s.position.x,s.position.y,s.position.z,key or '5'))
    for _,z in ipairs(s.zones) do
        print(('%s #%d  %s  %s  %s'):format(z.room and 'Room' or 'Zone',z.id,z.type,z.location or '-',
            z.active and 'active' or 'inactive'))
    end
    for _,u in ipairs(s.units) do
        print(('Citizen #%d  %d tiles'):format(u.id,u.distance))
    end
    print(('Nearest buildings (up to 12): %d'):format(#s.buildings))
    for _,b in ipairs(s.buildings) do
        print(('Building #%d  %s  %d tiles'):format(b.id,b.name,b.distance))
    end
elseif command == 'memories' then
    if value or not id or not id:match('^%d+$') then qerror('Usage: anvilweave memories <unit_id> [kind]') end
    local ok,rows=pcall(runtime.memory_list,tonumber(id),{kind=key})
    if not ok then qerror(tostring(rows)) end
    print(('Unit #%s  Memories %d'):format(id,#rows))
    for _,r in ipairs(rows) do
        print(('%d/%d  %s  %s  %s  %d ticks ago'):format(r.year,r.year_tick,r.source,r.kind,
            r.other_id and (r.role=='actor' and 'to #' or 'from #')..r.other_id or 'solo',r.age))
    end
elseif command == 'relations' then
    if value or not id or not id:match('^%d+$') then qerror('Usage: anvilweave relations <unit_id> [kind]') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local ok,rows=pcall(runtime.relationships,tonumber(id),key)
    if not ok then qerror(tostring(rows)) end
    local relations=reqscript('internal/anvilweave/relationships')
    print(('Citizen #%s  %s  Matches %d'):format(id,key or 'relationships',#rows))
    for _,row in ipairs(rows) do
        local u=host_api.find_unit(row.unit_id)
        print(('#%d  %s  %s%s'):format(row.unit_id,u and host_api.unit_name(u) or '',
            relations.label(row),row.contact_age and ('  Last contact %d ticks ago'):format(row.contact_age) or ''))
    end
elseif command == 'behavior' then
    if key or (id and not id:match('^%d+$')) then qerror('Usage: anvilweave behavior [unit_id]') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local status,states = behavior(),runtime.citizen_states()
    local moving,working,selected = 0,0
    local life={eating=0,drinking=0,sleeping=0,resting=0}
    local talking,socializing=0,0
    for _,s in ipairs(states) do
        if s.life then life[s.life]=life[s.life]+1 end
        if s.talking then talking=talking+1 end
        if s.socializing then socializing=socializing+1 end
        if s.moving then moving=moving+1 end
        if s.working then working=working+1 end
        if id and tonumber(id)==s.id then selected=s end
    end
    if id and not selected then qerror('Citizen unavailable: '..id) end
    print(('Citizens %d  Moving %d  Working %d  Sampling %s  Samples %d  Changes %d'):format(
        #states,moving,working,status.active and status.interval..' ticks' or 'off',status.samples,status.events))
    print(('Eating %d  Drinking %d  Sleeping %d  Resting %d'):format(
        life.eating,life.drinking,life.sleeping,life.resting))
    print(('Talking %d  Socializing %d  Emotion sampling %s'):format(
        talking,socializing,status.emotions and 'on' or 'off'))
    if selected then
        local s,p = selected,selected.position
        print(('#%d  %s  (%d,%d,%d)  direction %s  job %s  id %s  category %s  tick %d'):format(
            s.id,s.activity,p.x,p.y,p.z,s.direction or '-',s.job or '-',s.job_id or '-',s.category or '-',s.tick))
        local social=reqscript('internal/anvilweave/social')
        print(social.details(s))
        print(social.emotion_line(runtime.latest_emotion(s.id)))
    end
elseif command == 'events' or command == 'triggers' or command == 'interactions' then
    if key then qerror('Usage: anvilweave '..command..' [id]') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local catalog=reqscript('internal/anvilweave/catalog')
    local view=command=='events' and catalog.event_items or command=='triggers' and catalog.trigger_items
        or catalog.interaction_items
    local items,heading=view(id)
    print(heading)
    for _,r in ipairs(items) do print((r.detail:gsub('\n','  |  '))) end
elseif command == 'work' then
    if id then qerror('Usage: anvilweave work') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local r = workload()
    local c = r.cache
    print(('Work  %d pending  %d steps  %d completed  %d cancelled  %d failed'):format(
        r.pending,r.steps,r.completed,r.cancelled,r.failed))
    print(('Cache  %d/%d entries  %d hits  %d misses  %d evictions'):format(
        c.entries,c.capacity,c.hits,c.misses,c.evictions))
    print(('Inventory  %d scans  %d joined  %d slices  %d restarts'):format(
        c.scans,c.joined,c.slices,c.restarts))
    for _,task in ipairs(r.tasks) do print(('%s  %d steps'):format(task.id,task.steps)) end
elseif command == 'performance' then
    if key then qerror('Usage: anvilweave performance [id]') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local view = reqscript('internal/anvilweave/performance')
    for _,line in ipairs(view.lines(performance(id))) do print(line) end
elseif command == 'profile' or command == 'claims' then
    if not runtime.ready() then qerror('Load a fortress first.') end
    if command == 'claims' then
        if id then qerror('Usage: anvilweave claims') end
        local list = claims()
        local diag = reqscript('internal/anvilweave/diagnostics')
        if #list==0 then print('No resources claimed.') end
        for _, r in ipairs(list) do
            print(('%s  %s  priority %d  waiting %d'):format(r.resource, r.owner, r.priority, r.waiting))
            if r.resources then print('  '..diag.group_detail(r)) end
            for i, waiter in ipairs(r.waiters) do
                print(('  %d. %s  priority %d'):format(i,waiter.id,waiter.priority))
                if waiter.resources then print('     '..diag.group_detail(waiter)) end
            end
        end
    else
        if key or (id and id~='start' and id~='stop' and id~='reset') then
            qerror('Usage: anvilweave profile [start|stop|reset]')
        end
        local active, rows = profile(id)
        print(('Callback profiling %s | %d rows | inclusive ms'):format(active and 'on' or 'off', #rows))
        for _, row in ipairs(rows) do
            print(('%s/%s  %d calls  %d errors  %.3f total  %.3f max'):format(
                row.owner, row.label, row.calls, row.errors, row.total_ms, row.max_ms))
        end
    end
elseif command == 'feature' then
    if not id or not key or extra or (value and value~='on' and value~='off') then
        qerror('Usage: anvilweave feature <id> <key> [on|off]')
    end
    local ok, result = pcall(function()
        local client = mod(id)
        if value then return client:setEnabled(key, value=='on') end
        return client:enabled(key)
    end)
    if not ok then qerror(tostring(result)) end
    print(id..'/'..key..' = '..(result and 'on' or 'off'))
elseif command == 'clear' and id then
    if key then qerror('Usage: anvilweave clear <id>') end
    print(runtime.clear(id) and 'Stopped callbacks for '..id or 'No client: '..id)
elseif command == 'buffs' or command == 'purge' then
    if command == 'buffs' and id then qerror('Usage: anvilweave buffs') end
    if command == 'purge' and (not id or key) then qerror('Usage: anvilweave purge <id|--all>') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local ok, err = pcall(runtime.buffs, id)
    if not ok then qerror('AnvilWeave buffs: '..tostring(err)) end
elseif command=='language' then
    if key then qerror('Usage: anvilweave language [tag]') end
    print('AnvilWeave language  '..(id and setLanguage(id) or language()))
elseif command=='languages' then
    if value then qerror('Usage: anvilweave languages [id [tag]]') end
    local view=reqscript('internal/anvilweave/localization')
    for _,line in ipairs(view.lines(languages(id,key))) do print(line) end
elseif command=='_hotkey' then
    if id and not key and id:match('^%d+$') then runtime.dispatch_hotkey(tonumber(id)) end
elseif command=='hotkeys' then
    if key then qerror('Usage: anvilweave hotkeys [id|--refresh]') end
    local view=reqscript('internal/anvilweave/hotkeys')
    local report=id=='--refresh' and runtime.hotkeys(nil,true) or hotkeys(id)
    for _,line in ipairs(view.lines(report)) do print(line) end
elseif command=='bind' then
    if not value or extra then qerror('Usage: anvilweave bind <id> <action> <combo|off|default>') end
    local ok,r=pcall(runtime.set_hotkey,id,key,value)
    if not ok then qerror(tostring(r)) end
    print(r.id..'  '..r.combo..'  '..r.state..(r.reason and '  '..r.reason or ''))
elseif command=='notifications' then
    if key then qerror('Usage: anvilweave notifications [id]') end
    local view=reqscript('internal/anvilweave/notifications')
    for _,line in ipairs(view.lines(notifications(id))) do print(line) end
elseif command=='locate' then
    if not id or not id:match('^%d+$') or key then qerror('Usage: anvilweave locate <message-id>') end
    local ok,reason=runtime.locate_notification(tonumber(id))
    if not ok then qerror(reason) end
elseif command == 'storage' then
    if key then qerror('Usage: anvilweave storage [id]') end
    local view=reqscript('internal/anvilweave/records')
    for _,line in ipairs(view.lines(storage(id))) do print(line) end
elseif command=='migrate' or command=='recover' then
    local data=key=='data'
    local flag=data and extra or nil
    if not data then flag=value end
    if not id or (not data and key~='config') or (data and not value)
            or (flag and flag~='--apply') or select('#',...)>(data and 5 or 4) then
        qerror('Usage: anvilweave '..command..' <id> config|data <key> [--apply]')
    end
    local view=reqscript('internal/anvilweave/records')
    local ok,result=pcall(view.run,id,key,data and value or nil,command=='recover',flag=='--apply')
    if not ok then qerror(tostring(result)) end
    print(result)
    if not flag and command=='recover' then
        print('Applying recovery replaces changes since the backup. Back up the save first.')
    end
elseif command=='remote' then
    if not id or value then qerror('Usage: anvilweave remote mod [delivery]') end
    local m,why=tryMod(id,1)
    if not m then qerror(why) end
    local status=m:relayStatus()
    print(('AWX1 / AWX2  %s  messaging=%s  online=%s  trusted=%s  writable=%s  %s'):format(
        id,status.messaging,status.online,status.trusted,status.writable,status.reason or 'ready'))
    local rows,code=m:remoteStatus(key)
    if not rows then print('  '..code..'  Check relay configuration and the installation witness.');return end
    for _,r in ipairs(key and {rows} or rows) do
        print(('  %s %s %s %s  retry=%s  %s'):format(r.id,r.role,r.state,
            r.reason or r.conflict or '-',r.retryable,r.next))
        if r.protocol=='AWX2' then
            print(('    AWX2  failed object=%s'):format(r.failed_index or '-'))
            for _,line in ipairs(r.lines) do
                print(('    %s %s  total=%d processed=%d unknown=%d remaining=%d mismatch=%s'):format(
                    line.type,line.material,line.objects,line.processed,line.unknown,line.remaining,line.mismatch or '-'))
            end
        end
    end
elseif command=='delivery' then
    if value then qerror('Usage: anvilweave delivery [mod [operation]]') end
    for _,line in ipairs(runtime.delivery_lines(id,key)) do print(line) end
elseif command=='lifecycle' then
    if value or (key and key~='stop' and key~='restart') then
        qerror('Usage: anvilweave lifecycle [id [stop|restart]]')
    end
    if key then runtime.manage(id,key) end
    local rows=reqscript('internal/anvilweave/lifecycle').content(lifecycle(id))
    for _,row in ipairs(rows) do print(row.detail) end
elseif command=='compat' then
    if value then qerror('Usage: anvilweave compat [id|*] [previous-dfhack]') end
    if id=='*' then id=nil end
    local rows=reqscript('internal/anvilweave/compat').content(compatibility(id,key))
    for _,row in ipairs(rows) do print(row.detail) end
elseif command == 'audit' then
    if key then qerror('Usage: anvilweave audit [id]') end
    local view = reqscript('internal/anvilweave/audit')
    for _, line in ipairs(view.lines(audit(id))) do print(line) end
elseif command == 'plugins' then
    if key then qerror('Usage: anvilweave plugins [id]') end
    local view = reqscript('internal/anvilweave/plugins')
    for _,line in ipairs(view.lines(plugins(id))) do print(line) end
elseif command == 'plugin' then
    if not id or value then qerror('Usage: anvilweave plugin <name> [dfhack-version]') end
    local view = reqscript('internal/anvilweave/native')
    print(view.describe(pluginStatus(id, key)))
elseif command=='pack' then
    local valid=(id=='enable' or id=='disable') and key and not value
        or id=='priority' and key and value and value:match('^%d+$')
        or id=='choose' and key and value or id=='reset' and not key
    if not valid or extra then
        qerror('Usage: anvilweave pack enable|disable <id> | priority <id> <0..999> | choose <path> <id|--auto> | reset')
    end
    if id=='priority' then value=tonumber(value) end
    if id=='choose' and value=='--auto' then value=nil end
    local ok,result,changed,failed=pcall(runtime.change_pack,id,key,value)
    if not ok then qerror(tostring(result)) end
    print(('Packs updated. Refreshed %d bindings, %d need attention. Save to keep changes.'):format(changed,failed))
elseif command == 'packs' then
    if key then qerror('Usage: anvilweave packs [id]') end
    local s=resourceStatus(id)
    print(('Resources  %d declarations, %d bindings, %d catalogs, %d issues'):format(
        #s.entries,#s.bindings,#s.translations,#s.issues))
    if s.preference_error then print('[warning] Preferences unreadable. Using defaults.') end
    for _,p in ipairs(s.providers) do
        print(('[%s] %s  priority=%d  %s'):format(p.enabled and 'on' or 'off',p.id,p.priority,
            table.concat(p.targets,', ')))
    end
    for _,r in ipairs(s.entries) do
        print(('[plan] %s/%s/%s <- %s%s%s'):format(r.target,r.kind,r.key,r.source,
            r.reason and ' ('..r.reason..')' or '',r.choice and ' pinned='..r.choice or ''))
    end
    for _,r in ipairs(s.bindings) do
        print(('[%s] %s/%s/%s <- %s%s%s%s'):format(r.state,r.owner,r.kind,r.key,r.source,
            r.fallback and ' fallback='..r.fallback..(r.attempted and ' from '..r.attempted or '') or '',
            r.reason and ' reason='..r.reason or '',
            r.retained and ' retained' or ''))
    end
    for _,r in ipairs(s.translations) do
        print(('[text] %s  %d keys  %s'):format(r.target,r.keys,table.concat(r.languages,', ')))
    end
    for _,f in ipairs(s.issues) do print('['..f.code..'] '..f.message) end
elseif command == 'audio' then
    if key then qerror('Usage: anvilweave audio [id]') end
    local s=audioStatus(id)
    print(('Audio [%s]  %d active, %d samples, %d bytes, %d bindings, %d reuses, %d plays, %d rejected')
        :format(s.backend,s.active,s.samples,s.bytes,s.bindings,s.reuses,s.plays,s.rejected))
    for _,r in ipairs(s.entries) do
        print(('%s/%s [%s] %s  %s %d ms  %d Hz x%d  refs=%d  volume=%.2f client=%.2f gain=%.3f  plays=%d rejected=%d%s%s')
            :format(r.owner,r.key,r.state,r.path,r.bus,r.duration,r.rate,r.channels,r.refs,
                r.volume,r.client_volume,r.gain,r.plays,r.rejected,r.last_error and ' last='..r.last_error or '',
                r.reload_error and ' reload='..r.reload_error or ''))
    end
elseif command == 'animations' then
    if key then qerror('Usage: anvilweave animations [id]') end
    local rows=animationStatus(id)
    if #rows==0 then print('No registered animations.') end
    for _,r in ipairs(rows) do
        print(('%s/%s [%s] %s %d/%d %s cycle=%d frame=%d tile=%s offset=(%d,%d) alpha=%.3f draws=%d fallbacks=%d%s')
            :format(r.owner,r.key,r.state,r.image,r.elapsed,r.duration,r.clock,r.cycle,r.frame,
                r.tile or 'all',r.dx,r.dy,r.opacity,r.draws,r.fallbacks,r.last_error and ' '..r.last_error or ''))
    end
elseif command == 'assets' then
    if key then qerror('Usage: anvilweave assets [id]') end
    local status=assetStatus(id)
    local c=status.cache
    print(('Shared cache: %d sheets, %d tiles, %d pixels, %d retiring, %d uploads, %d reuses, %d released, %d release errors')
        :format(c.sheets,c.tiles,c.pixels,c.retiring,c.uploads,c.reuses,c.released,c.release_errors))
    print(('Texture lifetime: %s, retired %d, retained %d sheets, %d tiles, %d pixels')
        :format(c.lifetime,c.retired,c.retained_sheets,c.retained_tiles,c.retained_pixels))
    for _,r in ipairs(status.entries) do
        print(('%s/%s  %s  %s  %dx%d  refs=%d  draws=%d  fallbacks=%d%s%s%s'):format(
            r.owner,r.key,r.path,r.state,r.columns,r.rows,r.refs,r.draws,r.fallbacks,
            r.reason and ' reason='..r.reason or '',r.reload_error and ' reload='..r.reload_error or '',
            r.last_fallback and ' last='..r.last_fallback or ''))
    end
elseif command == 'windows' then
    if key then qerror('Usage: anvilweave windows [id]') end
    local rows=windowStatus(id)
    if #rows==0 then print('No registered windows.') end
    for _,r in ipairs(rows) do
        print(('%s/%s [%s] tab=%d/%d%s%s'):format(r.owner,r.key,r.state,r.tab,r.tab_count,
            r.x and (' (%d,%d) %dx%d'):format(r.x,r.y,r.width,r.height) or '',
            r.front and ' front' or ''))
        for _,p in ipairs(r.panes) do
            print(('  %s %s (%d,%d) %dx%d rows=%d-%d/%d'):format(p.page,p.section,
                p.x,p.y,p.width,p.height,p.first,p.last,p.total))
        end
        if r.save_error then print('  '..r.save_error) end
        if r.last_error then print('  '..r.last_error) end
    end
elseif command == 'hud' then
    if key then qerror('Usage: anvilweave hud [id]') end
    local rows=hudStatus(id)
    if #rows==0 then print('No HUD pages registered.') end
    for _,r in ipairs(rows) do
        print(('%s/%s [%s] %s%s%s'):format(r.owner,r.page,r.state,r.section,
            r.section_key and '/'..r.section_key or '',
            r.x and (' (%d,%d) %dx%d rows=%d-%d/%d'):format(
                r.x,r.y,r.width,r.height,r.first,r.last,r.total) or ''))
        if r.last_error then print('  '..r.last_error) end
    end
elseif command == 'input' then
    if key then qerror('Usage: anvilweave input [id]') end
    local rows=inputStatus(id)
    if #rows==0 then print('No published input regions.') end
    for _,r in ipairs(rows) do
        print(('%s/%s/%s [%s] (%d,%d) %dx%d events=%d%s%s%s'):format(
            r.owner,r.layer_key,r.key,r.state,r.x,r.y,r.width,r.height,r.events,
            r.hovered and ' hover' or '',r.focused and ' focus' or '',r.captured and ' drag' or ''))
        if r.last_error then print('  '..r.last_error) end
    end
elseif command == 'render' then
    if key then qerror('Usage: anvilweave render [id]') end
    local rows=renderStatus(id)
    if #rows==0 then print('No registered render layers.') end
    for _,r in ipairs(rows) do
        print(('%s/%s [%s] layer=%d frames=%d fallbacks=%d%s'):format(
            r.owner,r.key,r.state,r.layer,r.frames,r.fallbacks,r.resource and ' resource='..r.resource or ''))
        if r.last_error then print('  '..r.last_error) end
    end
elseif command=='script-info' then
    if not key or value then qerror('Usage: anvilweave script-info package_id entry') end
    local r,why=scriptInfo(id,key)
    if not r then qerror('Cannot identify entry ('..why..'). Check anvilweave discover.') end
    print(('%s %s  build=%s  %s/%s  %s  %d bytes'):format(
        r.id,r.version or '?',r.numeric_version or '?',r.scope,r.name,r.state,r.bytes))
    print('SHA-256  '..r.sha256)
elseif command=='plans' then
    local plans=reqscript('internal/anvilweave/repair-plans')
    local candidates=plans.parse(select(2,...))
    if not candidates then qerror('Usage: anvilweave plans [<id> <x.y.z> ...]') end
    local report,code,subject=repairPlans(candidates)
    if not report then qerror('Repair plans: '..code..(subject and ' ('..subject..')' or '')) end
    print(plans.format(report))
elseif command=='repair' then
    local repair=reqscript('internal/anvilweave/repair')
    local candidates=repair.parse(select(2,...))
    if not candidates then qerror('Usage: anvilweave repair [<id> <x.y.z> ...]') end
    local report,code,subject=repairAdvice(candidates)
    if not report then qerror('Repair advice: '..code..(subject and ' ('..subject..')' or '')) end
    print(repair.format(report))
elseif command=='version-watch' then
    if select('#',...)>2 or (id and id~='accept' and id~='forget') then
        qerror('Usage: anvilweave version-watch [accept|forget]')
    end
    local watch=reqscript('internal/anvilweave/compat-watch')
    if id then
        local ok,why=watch[id]()
        if not ok then qerror('Version watch: '..why) end
        print('Save this fortress to retain the change.')
    end
    local r,why=compatibilityWatch()
    if not r then qerror('Version watch: '..why) end
    print(reqscript('internal/anvilweave/watch-view').format(r))
elseif command=='impact' then
    local preview=reqscript('internal/anvilweave/impact')
    local changes=preview.parse(select(2,...))
    if not changes then qerror('Usage: anvilweave impact <id> <x.y.z|remove> [<id> <x.y.z|remove> ...]') end
    local report,code,subject=updateImpact(changes)
    if not report then qerror('Impact: '..code..(subject and ' ('..subject..')' or '')) end
    print(preview.format(report))
elseif command=='review-export' then
    if select('#',...)~=1 then qerror('Usage: anvilweave review-export') end
    local name=reqscript('internal/anvilweave/conflict-center').export(VERSION)
    print('Saved '..name..' in the game directory. Review package IDs before sharing.')
elseif command=='review' then
    if key then qerror('Usage: anvilweave review [package_id]') end
    print(reqscript('internal/anvilweave/conflict-center').format(conflicts(id)))
elseif command=='conflicts' then
    if key then qerror('Usage: anvilweave conflicts [package_id]') end
    print(reqscript('internal/anvilweave/discovery').format(discovery(id),true))
elseif command=='discover' then
    if key then qerror('Usage: anvilweave discover [package_id]') end
    local view=reqscript('internal/anvilweave/discovery')
    print(view.format(discovery(id)))
elseif command == 'diagnostics' then
    if key then qerror('Usage: anvilweave diagnostics [id]') end
    local diag = reqscript('internal/anvilweave/diagnostics')
    local report = diagnostics(id)
    print('AnvilWeave '..VERSION..'  /  '..diag.heading(report))
    if #report.issues==0 then print(diag.summary(report)) end
    for _, f in ipairs(report.issues) do
        print(('[%s] %s\n%s'):format(f.severity:upper(), f.code, diag.detail(f)))
    end
    for _, s in ipairs(report.shared) do
        if s.waiting then print('[WAITING] '..s.message..'  '..s.advice) end
    end
    for _, link in ipairs(report.dependencies) do
        print(('[%s] %s'):format(link.state:upper(), (diag.dependency(link):gsub('\n','  '))))
    end
    for _, slot in ipairs(report.claims) do
        print('[INFO] '..slot.resource..'\n'..diag.resource(slot))
    end
elseif command == 'doctor' then
    local host=reqscript('internal/anvilweave/compat').host()
    print(('AnvilWeave %s | API %d | DF %s | DFHack %s | %s'):format(
        VERSION, API, host.df_raw or '?', host.dfhack or '?',
        runtime.ready() and 'fortress' or 'title or outside fortress'))
    if not id then print('Registered mods only. Run anvilweave discover to compare DF packages and script paths.') end
    local found, blocked, warnings = 0, 0, 0
    for _, row in ipairs(diagnose()) do
        if not id or id == row.id then
            found = found + 1
            if not row.ok then blocked = blocked + 1 end
            warnings = warnings + #row.warnings
            print(('[%s] %s %s'):format(row.ok and 'OK' or 'BLOCKED', row.id, row.version or '?'))
            for _, line in ipairs(row.errors) do print('  ERROR '..line) end
            for _, line in ipairs(row.warnings) do print('  WARN '..line) end
        end
    end
    if found == 0 then qerror('Not registered: '..tostring(id)..'. Check installation, host version and startup logs. Compare package IDs with anvilweave discover.') end
    local services=reqscript('internal/anvilweave/lifecycle')
    for _,mod in ipairs(lifecycle(id).mods) do
        if services.warning(mod) then
            warnings=warnings+1
            print(('  WARN %s lifecycle %s  Run anvilweave lifecycle %s'):format(mod.id,mod.status,mod.id))
        end
    end
    for _,mod in ipairs(compatibility(id).mods) do
        if mod.status=='degraded' then
            for _,f in ipairs(mod.features) do
                if not f.ok then
                    warnings=warnings+1
                    print(('  WARN %s/%s  %s'):format(mod.id,f.key,f.reason))
                end
            end
        end
    end
    if runtime.ready() then
        for _,r in ipairs(hotkeys(id).entries) do
            if r.reason then
                warnings=warnings+1
                print('  WARN Hotkey '..r.id..'  '..r.combo..'  '..r.reason)
            end
        end
    end
    print(('Registered: %d | blocked: %d | warnings: %d'):format(found, blocked, warnings))
    if blocked+warnings>0 then print('For next steps run anvilweave diagnostics'..(id and ' '..id or '')) end
elseif command=='option' or command=='reset-option' then
    if not id or not key or extra or (command=='reset-option' and value) then
        qerror('Usage: anvilweave option <id> <key> [value] | reset-option <id> <key>')
    end
    local ok,result=pcall(function()
        local client=mod(id)
        if command=='reset-option' then return client:resetOption(key) end
        local before=client:optionValue(key)
        if value==nil then return before end
        return client:setOption(key,parseSetting(value,before))
    end)
    if not ok then qerror(tostring(result)) end
    print(id..'/'..key..' = '..tostring(result))
elseif (command == 'config' or command == 'reset-config') and id then
    if extra or (command == 'reset-config' and value) then qerror('Unexpected arguments') end
    if not runtime.ready() then qerror('Load a fortress first.') end
    local ok, err = pcall(function()
        local spec = registry.schema(id)
        local client = mod(id)
        if command == 'reset-config' then
            client:resetConfig(key)
        elseif value ~= nil then
            local entry = assert(spec.config and spec.config[key], 'Unknown setting: '..key)
            client:configure({[key]=parseSetting(value,entry.default)})
        end
        if key then
            print(id..'.'..key..' = '..tostring(client:config(key)))
        else
            local values, keys = client:config(), {}
            for k in pairs(values) do keys[#keys+1] = k end
            table.sort(keys)
            for _, k in ipairs(keys) do print(id..'.'..k..' = '..tostring(values[k])) end
            if #keys == 0 then print('No settings declared for '..id) end
        end
    end)
    if not ok then qerror(('AnvilWeave config [%s] %s'):format(id, tostring(err):gsub('^.-%.lua:%d+: ', ''))) end
else
    print('Usage: anvilweave [status | doctor [id] | clear <id> | buffs | purge <id|--all>]')
    print('       anvilweave script-info package_id entry')
    print('       anvilweave ui [home | mods | settings | buffs | features | runtime | diagnostics | performance | work | behavior | events | triggers | interactions | plugins | storage | notifications | hotkeys | languages | panels | debug | world | inventory | buildings | jobs | terrain | farms | compat | lifecycle | packs | discovery | conflicts | impact | watch | repair | plans] [id]')
    print('       anvilweave world | inventory | buildings')
    print('       anvilweave jobs [id]')
    print('       anvilweave terrain [x y z]')
    print('       anvilweave farms [plot_id]')
    print('       anvilweave logs [id|* [debug|info|warn|error]] | watch [id] | report [id]')
    print('       anvilweave trace on [id] | trace off | trace show [id]')
    print('       anvilweave panels | ui panels [id [section]]')
    print('       anvilweave language [tag] | languages [id [tag]]')
    print('       anvilweave interactions [id]')
    print('       anvilweave triggers [id]')
    print('       anvilweave events [id]')
    print('       anvilweave behavior [unit_id]')
    print('       anvilweave nearby <unit_id> [radius]')
    print('       anvilweave needs <unit_id>')
    print('       anvilweave personality <unit_id>')
    print('       anvilweave skills <unit_id>')
    print('       anvilweave memories <unit_id> [kind]')
    print('       anvilweave relations <unit_id> [friend | enemy | family | partner | recent]')
    print('       Other filters include mother, father, child, sibling, spouse and lover.')
    print('       anvilweave work')
    print('       anvilweave performance [id]')
    print('       anvilweave discover [package_id]')
    print('       anvilweave conflicts [package_id]')
    print('       anvilweave review [package_id]')
    print('       anvilweave plans [<id> <x.y.z> ...]')
    print('       anvilweave repair [<id> <x.y.z> ...]')
    print('       anvilweave version-watch [accept|forget]')
    print('       anvilweave impact <id> <x.y.z|remove> [<id> <x.y.z|remove> ...]')
    print('       anvilweave review-export')
    print('       anvilweave diagnostics [id]')
    print('       anvilweave render [id]')
    print('       anvilweave input [id]')
    print('       anvilweave hud [id]')
    print('       anvilweave packs [id] | ui packs [id]')
    print('       anvilweave pack enable|disable <id> | priority <id> <0..999>')
    print('       anvilweave pack choose <path> <id|--auto> | reset')
    print('       anvilweave audio [id]')
    print('       anvilweave animations [id]')
    print('       anvilweave assets [id]')
    print('       anvilweave windows [id]')
    print('       anvilweave audit [id]')
    print('       anvilweave compat [id|*] [previous-dfhack]')
    print('       anvilweave delivery [mod [operation]] | remote mod [delivery]')
    print('       anvilweave lifecycle [id [stop|restart]]')
    print('       anvilweave storage [id]')
    print('       anvilweave notifications [id] | locate <message-id>')
    print('       anvilweave hotkeys [id|--refresh] | bind <id> <action> <combo|off|default>')
    print('       anvilweave migrate|recover <id> config [--apply]')
    print('       anvilweave migrate|recover <id> data <key> [--apply]')
    print('       anvilweave plugin <name> [dfhack-version]')
    print('       anvilweave plugins [id]')
    print('       anvilweave claims | profile [start|stop|reset] | feature <id> <key> [on|off]')
    print('       anvilweave config <id> [key [value]] | reset-config <id> [key]')
    print('       anvilweave option <id> <key> [value] | reset-option <id> <key>')
end
