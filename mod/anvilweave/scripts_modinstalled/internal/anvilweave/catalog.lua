-- Screen data, rebuilt on page changes and explicit refreshes, not every frame.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local registry = reqscript('internal/anvilweave/registry')
local runtime = reqscript('internal/anvilweave/runtime')
local effects = reqscript('internal/anvilweave/effects')
local schema = reqscript('internal/anvilweave/settings')
local diag = reqscript('internal/anvilweave/diagnostics')

function pages()
    local result = {{id='mods',title='Mods'}, {id='settings',title='Settings'}, {id='buffs',title='Buffs'},
        {id='features',title='Features'}, {id='runtime',title='Runtime'},
        {id='diagnostics',title='Diagnostics'}, {id='performance',title='Performance'},
        {id='work',title='Work'}, {id='behavior',title='Behavior'}, {id='events',title='Events'},
        {id='triggers',title='Triggers'}, {id='interactions',title='Interactions'},
        {id='plugins',title='Plugins'}, {id='storage',title='Storage'},
        {id='notifications',title='Notifications'},{id='hotkeys',title='Hotkeys'},
        {id='languages',title='Languages'},{id='panels',title='Panels'},{id='debug',title='Debug'},
        {id='world',title='World'},{id='inventory',title='Inventory'},{id='buildings',title='Buildings'},
        {id='jobs',title='Jobs'},{id='terrain',title='Terrain'},{id='farms',title='Farms'},
        {id='compat',title='Compatibility'},{id='lifecycle',title='Lifecycle'},{id='packs',title='Packs'},
        {id='discovery',title='Discovery'}, {id='conflicts',title='Conflict center'},
        {id='impact',title='Update preview'}, {id='watch',title='Version watch'},
        {id='repair',title='Repair advice'}, {id='plans',title='Repair plans'}}
    for _, tab in ipairs(runtime.tabs()) do result[#result+1] = tab end
    return result
end

local function dependencies(lines, kind, map)
    local ids = {}
    for id in pairs(map) do ids[#ids+1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do lines[#lines+1] = kind..'  '..id..' '..map[id] end
end

local function mods()
    local rows,totals=diag.center_clients()
    local items={}
    for _, r in ipairs(rows) do
        local state = not r.ok and 'BLOCKED' or #r.warnings>0 and 'WARNING' or 'READY'
        local lines = {'Version  '..(r.version or '?')..'    '..state, ''}
        for _, err in ipairs(r.errors) do lines[#lines+1] = 'Error: '..err end
        for _, warn in ipairs(r.warnings) do lines[#lines+1] = 'Warning: '..warn end
        if state == 'READY' then lines[#lines+1] = 'No declared conflicts.' end
        lines[#lines+1] = ''
        dependencies(lines, 'Requires', r.requires)
        dependencies(lines, 'Optional', r.optional)
        dependencies(lines, 'Conflicts', r.conflicts)
        for _, resource in ipairs(r.exclusive) do lines[#lines+1] = 'Exclusive  '..resource end
        if r.id == 'anvilweave' then
            lines[#lines+1] = 'Shared library for registered mods. Select a mod to inspect its dependencies. Open Discovery for packages without declarations.'
        elseif #r.configKeys > 0 then
            lines[#lines+1] = 'Settings  '..table.concat(r.configKeys, ', ')
        end
        local configurable = runtime.ready() and r.ok and (#r.configKeys>0 or runtime.has_options(r.id))
        items[#items+1] = {id=r.id, owner=r.id, title=r.id, sub=state..'   '..(r.version or '?'),
            state=state, report=r, summary=totals, detail=table.concat(lines,'\n'),
            action=configurable and 'Settings' or state~='READY' and 'Diagnose' or nil}
    end
    return items, ('%d registered     %d blocked     %d warnings'):format(
        totals.registered,totals.blocked,totals.warnings)
end

local function diagnostics(scope)
    local report, items = diag.snapshot(scope), {}
    if #report.issues==0 then
        local known = report.registered>0
        -- Follow an exact package hint only on explicit submit. This never
        -- runs package discovery from the dependency resolver itself.
        local lookup=not known and scope and #scope<=255 and scope:match('^[%w_%.%-]+$') and scope or nil
        items[1] = {id='summary', title=known and 'Dependencies OK' or 'Mod not registered',
            sub=scope or 'Registered mods', state=known and 'READY' or nil,
            detail=diag.summary(report), owner=scope, package_hint=lookup,
            action=lookup and 'Inspect' or known and scope and 'View mod' or nil}
    end
    for _, f in ipairs(report.issues) do
        local state = f.severity=='error' and 'BLOCKED' or 'WARNING'
        local path=f.pack_path or f.code:match('^resource_') and f.resource
        items[#items+1] = {id=f.id, title=f.title, sub=state..'  '..f.affected[1], state=state, issue=f,
            owner=path and path:match('^([^/]+)/') or f.cause_owner or scope or f.affected[1], detail=diag.detail(f),
            pack_issue=path,package_hint=f.code=='missing' and f.target or nil,
            action=f.code=='missing' and 'Inspect' or path and 'Packs' or f.language and 'Languages' or f.hotkey and 'Hotkeys' or f.cause_owner and 'Cause' or 'View mod',
            hotkey_id=f.hotkey,translation=f.language}
    end
    for _,s in ipairs(report.shared) do
        if s.waiting then
            local route=s.provider..'/'..s.key
            items[#items+1]={id='waiting/'..s.id..'/'..s.listener..'/'..route,
                title=route,sub='Waiting  '..s.id,owner=s.id,action='View mod',
                detail=s.message..'\n\n'..s.advice}
        end
    end
    for _, slot in ipairs(report.claims) do
        items[#items+1] = {id='claim/'..slot.resource, title=slot.resource,
            sub=('Queue %d  %s'):format(slot.waiting,slot.owner),
            owner=slot.owner, detail=diag.resource(slot)}
    end
    for _,link in ipairs(report.dependencies) do
        -- Failed links are already explained in the actionable rows above.
        if link.state=='ready' or link.state=='absent' then
            local ok = link.state=='ready'
            local kind = link.optional and 'Optional' or 'Required'
            items[#items+1] = {id=kind..'/'..link.owner..'/'..link.target, owner=link.owner,
                title=link.owner, sub=(ok and 'OK  ' or 'Skipped  ')..link.target,
                state=ok and 'READY' or nil, action='View mod', detail=diag.dependency(link)
                    ..(ok and '\n\nCompatible version.' or '\n\nOptional. No action needed.')}
        end
    end
    return items, diag.heading(report,true)
end

local function setting(owner,key,field,value,option)
    local label = field.label or key
    local id = owner..'/'..key
    if option and option.error then
        return {id='option/'..id, owner=owner, title=label, state='BLOCKED',
            sub=owner, detail=id..'\n\n'..option.error..'\n\nPress Ctrl-R to refresh.'}
    end
    local action = field.choices and 'Choose' or type(value)=='boolean' and 'Toggle'
        or schema.range(field) and 'Adjust' or 'Edit'
    local lines = {id, '', 'Current    '..tostring(value), 'Default    '..tostring(field.default)}
    if field.help then lines[#lines+1]='\n'..field.help end
    if field.min or field.max then
        lines[#lines+1]='Bounds     '..(field.min or '...')..' to '..(field.max or '...')
    end
    if field.choices then
        local labels = {}
        for i,choice in ipairs(field.choices) do labels[i]=tostring(choice) end
        lines[#lines+1]='Options    '..table.concat(labels, ', ')
    end
    lines[#lines+1] = option and '\nManaged by the mod. Ctrl-D restores this option.'
        or '\nThis fortress only. Save the game to keep changes.'
    return {id=option and 'option/'..id or id, owner=owner, label=label, title=label..' = '..tostring(value),
        sub=owner, detail=table.concat(lines,'\n'), field=field, setting=key, value=value,
        option=option, action=action}
end

local function settings(scope)
    local items = {}
    -- Restrict reads before opening a client. Reading its saved configuration
    -- can run migrations, and live option readers belong to the provider.
    local selected
    for _, r in ipairs(registry.diagnose()) do
        if r.id==scope then selected=r end
        if (scope==nil or r.id==scope) and r.ok and #r.configKeys > 0 then
            local ok, values = pcall(function() return runtime.open(r.id):config() end)
            if not ok then
                items[#items+1] = {id=r.id, owner=r.id, title=r.id, sub='Config unavailable',
                    detail=tostring(values), state='BLOCKED'}
            else
                local config = registry.schema(r.id).config
                for _, key in ipairs(r.configKeys) do
                    items[#items+1] = setting(r.id,key,config[key],values[key])
                end
            end
        end
    end
    for _,row in ipairs(runtime.option_list(scope)) do
        items[#items+1]=setting(row.owner,row.key,row.entry.field,row.value,row)
    end
    table.sort(items,function(a,b)
        if a.owner~=b.owner then return a.owner<b.owner end
        if (a.option~=nil)~=(b.option~=nil) then return not a.option end
        return a.id<b.id
    end)
    local heading='Settings'
    local empty='No available mod has declared settings.'
    if scope then
        heading=heading..'   /   '..scope
        if not selected then empty=scope..' is unavailable. Press Ctrl-R to refresh.'
        elseif not selected.ok then empty=scope..' is blocked. Check dependency diagnostics.'
        else empty=scope..' has no settings.' end
    end
    return items, heading..'   /   Enter to edit   /   Ctrl-D for default', empty
end

local function buffs()
    local items = {}
    for _, r in ipairs(effects.snapshot()) do
        local u = host_api.find_unit(r.unit_id)
        local label = u and host_api.unit_name(u) or 'Unit unavailable'
        local source = r.owner and r.owner..'/'..r.key or 'Pending restoration'
        local duration = 'Until removed'
        if r.pending then duration = 'Waiting for safe restoration'
        elseif r.remaining then duration = ('%d ticks (%.2f days)'):format(r.remaining, r.remaining/1200) end
        local lines = {label..'  #'..r.unit_id, '', r.attr, 'Base          '..r.base,
            'Last applied  '..r.value, '', 'Source  '..source}
        if r.owner then lines[#lines+1] = ('Modifier  %+d  x%g'):format(r.add, r.mul) end
        lines[#lines+1] = duration
        items[#items+1] = {id=r.unit_id..'/'..r.attr..'/'..source, owner=r.owner,
            title='#'..r.unit_id..'  '..r.attr, sub=source, detail=table.concat(lines,'\n'),
            state=r.pending and 'WARNING' or nil}
    end
    return items, ('Tracked effects: %d   /   Ctrl-R to refresh'):format(#items),
        'No active AnvilWeave effects in this fortress.'
end

local function switches()
    local items = {}
    for _, row in ipairs(runtime.feature_list()) do
        local state = row.error and 'ERROR' or row.enabled and 'ON' or 'OFF'
        local text = row.owner..' / '..row.key..'\n\n'..(row.error or
            ('Current state  '..state..'\n\nThis switch uses the owning mod settings. Press Ctrl-R to refresh.'))
        items[#items+1] = {id=row.id, title=row.label, owner=row.owner, feature=row,
            sub=state..'  '..row.owner, detail=text, state=row.error and 'BLOCKED' or row.enabled and 'READY',
            action=not row.error and (row.enabled and 'Disable' or 'Enable') or nil}
    end
    return items, 'Feature controls', 'No mod has registered a switch on this map.'
end

local function activity()
    local active, rows = runtime.profile()
    local items = {
        {id='profile', title='Callback profiling', sub=active and 'ON' or 'OFF',
         operation=active and 'stop' or 'start', action=active and 'Stop' or 'Start',
         detail='Time events, timers and services for this map. Includes nested calls. Press Ctrl-R for a new snapshot.'},
        {id='reset', title='Clear measurements', sub='Current map only', operation='reset', action='Clear',
         detail='Reset all callback counts, times and recent errors for this map. Monitoring keeps its current state.'},
    }
    local claims = runtime.claims()
    for _, r in ipairs(claims) do
        items[#items+1] = {id='claim/'..r.resource, title=r.resource, sub='Held by '..r.owner, owner=r.owner,
            detail=diag.resource(r)}
    end
    for _, r in ipairs(rows) do
        items[#items+1] = {id='profile/'..r.owner..'/'..r.label, title=r.label, owner=r.owner,
            sub=('%.2f ms  %s'):format(r.total_ms,r.owner), state=r.errors>0 and 'WARNING' or nil,
            detail=('%s / %s\n\nCalls      %d\nErrors     %d\nTotal      %.3f ms\nMean       %.3f ms\nLongest    %.3f ms'):format(
                r.owner, r.label, r.calls, r.errors, r.total_ms, r.total_ms/r.calls, r.max_ms)}
    end
    return items, ('%d resources   /   %d callback records   /   Ctrl-R to refresh'):format(#claims,#rows)
end

local function work()
    local r = runtime.workload()
    local c = r.cache
    local items = {
        {id='queue',title='Frame queue',sub=('%d pending'):format(r.pending),
            state=r.failed>0 and 'WARNING' or nil,
            detail=('Frames      %d\nSteps       %d\nCompleted   %d\nCancelled   %d\nFailed      %d\n\n'..
                'Up to %d steps per frame with a %d ms soft budget. A running step cannot be interrupted. '..
                'See Performance for callback errors.'):format(
                r.frames,r.steps,r.completed,r.cancelled,r.failed,r.max_steps,r.budget_ms)},
        {id='cache',title='Shared queries',sub=('%d hits  %d misses'):format(c.hits,c.misses),
            detail=('Stored      %d / %d\nHits        %d\nMisses      %d\nEvictions   %d\n\n'..
                'Counts and IDs are shared on this map. Each caller sets its own maximum age.'):format(
                c.entries,c.capacity,c.hits,c.misses,c.evictions)},
        {id='inventory',title='Inventory scans',sub=('%d joined'):format(c.joined),
            detail=('Scans       %d\nJoined      %d\nSlices      %d\nRestarts    %d\n\n'..
                'Up to %d items per slice. Requests with the same filter share a scan.'):format(
                c.scans,c.joined,c.slices,c.restarts,c.slice)},
    }
    for _,task in ipairs(r.tasks) do
        items[#items+1] = {id='task/'..task.id,owner=task.owner,title=task.key,sub=task.owner,
            detail=task.id..'\n\nSteps started   '..task.steps..'\n\nPress Ctrl-R to refresh.'}
    end
    return items, ('Work  /  %d pending   %d completed   %d failed   Ctrl-R to refresh'):format(
        r.pending,r.completed,r.failed)
end

local function citizens()
    local social = reqscript('internal/anvilweave/social')
    local items,moving,working = {},0,0
    local monitor = runtime.behavior_status()
    for _,s in ipairs(runtime.citizen_states()) do
        local unit = host_api.find_unit(s.id)
        local label = '#'..s.id..'  '..(unit and host_api.unit_name(unit) or 'Citizen')
        local p = s.position
        if s.moving then moving=moving+1 end
        if s.working then working=working+1 end
        local detail = {
            ('Position    %d, %d, %d'):format(p.x,p.y,p.z),
            'Activity    '..s.activity, 'Direction   '..(s.direction or '-'),
            'Job         '..(s.job or '-'), 'Job ID      '..(s.job_id or '-'),
            'Category    '..(s.category or '-'), 'Game tick   '..s.tick,
            social.details(s,true),
        }
        if s.assigned and not s.working and not s.life then
            detail[#detail+1] = '\nA job is assigned. No active work observed.'
        end
        local tag=s.talking and 'talking' or s.socializing and 'socializing'
        items[#items+1] = {id='citizen/'..s.id,owner=tostring(s.id),title=label,citizen_id=s.id,action='Relations',
            sub=(tag and tag..'  ' or '')..s.activity..(s.job and '  '..s.job or ''),detail=table.concat(detail,'\n'),
            state=s.working and 'READY' or nil}
    end
    return items, ('Citizens %d   Moving %d   Working %d   Sampling %s'):format(
        #items,moving,working,monitor.active and monitor.interval..' ticks' or 'off'),
        'No citizens with a valid map position.'
end

local function relations(id)
    local graph=reqscript('internal/anvilweave/relationships')
    local items={}
    local function name(uid)
        local u=host_api.find_unit(uid)
        return '#'..uid..'  '..(u and host_api.unit_name(u) or 'Citizen')
    end
    local subject=name(id)
    for _,row in ipairs(runtime.relationships(id)) do
        local label=graph.label(row)
        local detail={
            'Relation to '..subject,
            label,'',
            'Score #'..id..' to #'..row.unit_id..'   '..(row.score or '-'),
            'Score #'..row.unit_id..' to #'..id..'   '..(row.reverse_score or '-'),
            'Last contact   '..(row.contact_age and row.contact_age..' ticks ago' or 'Unconfirmed'),
            '',
            'A contact can include others in the same group.',
        }
        items[#items+1]={id='relation/'..row.unit_id,owner=tostring(row.unit_id),title=name(row.unit_id),
            sub=label,detail=table.concat(detail,'\n'),action='Citizen'}
    end
    return items, ('Relations %d   /   %s'):format(#items,subject),
        'No confirmed relationships or contacts in the past day with other citizens. Ctrl-G returns to the citizen.'
end

local function memories(id)
    local items={}
    for i,r in ipairs(runtime.memory_list(id)) do
        local peer='Solo'
        if r.other_id then
            local u=host_api.find_unit(r.other_id)
            local name=u and host_units.figure_id(u)==r.other_hf and host_api.unit_name(u) or 'Unavailable'
            peer=(r.role=='actor' and 'To ' or 'From ')..'#'..r.other_id..'  '..name
        end
        local detail={peer,'Source    '..r.source,('Year %d   Tick %d'):format(r.year,r.year_tick),
            'Age       '..r.age..' ticks','Actor     #'..r.actor_id}
        if r.target_id then detail[#detail+1]='Target    #'..r.target_id end
        if r.tag then detail[#detail+1]='Tag       '..r.tag end
        if r.value~=nil then detail[#detail+1]='Value     '..r.value end
        items[i]={id='memory/'..i,owner=r.source,title=r.kind,sub=peer,detail=table.concat(detail,'\n')}
    end
    return items, ('Memories %d   /   #%d   /   Latest first'):format(#items,id),
        'No mod has recorded a memory for this citizen. Ctrl-G returns to the citizen.'
end

function skill_items(id)
    local p,skills=runtime.citizen_skills(id)
    local items={{id='profession',title=p.title or p.profession,sub='Profession',
        detail=table.concat({'Current  '..p.profession,'Secondary  '..(p.profession2 or '-'),
            'Custom title  '..(p.custom~='' and p.custom or '-'),
            skills and 'Skills by trained level' or 'No skill data available.'},'\n')}}
    for _,s in ipairs(skills or {}) do
        local lines={s.skill,'Level  '..s.level..(s.rank and '  '..s.rank or ''),
            'Effective  '..s.effective..'   Rust  '..s.rusty,
            'XP this level  '..s.experience..(s.next_xp and ' / '..s.next_xp or ''),
            'Total XP  '..s.total_experience}
        items[#items+1]={id='skill/'..s.skill,title=s.label or s.skill,
            sub=('Level %d  /  Effective %d'):format(s.level,s.effective),detail=table.concat(lines,'\n')}
    end
    return items,('Skills #%d   /   %s   /   Ctrl-F filter'):format(id,p.title or p.profession)
end

function personality_items(id)
    local s,prefs=runtime.citizen_profile(id)
    local items,traits={},{}
    for _,p in ipairs(prefs or {}) do
        local direction=p.opinion=='like' and 'Likes' or 'Dislikes'
        local lines={direction..'  '..p.kind,p.label,'Token  '..p.token,
            'Record  '..p.type..'  #'..p.index}
        if p.item_type then lines[#lines+1]='Item type  '..p.item_type end
        items[#items+1]={id='pref/'..p.index,title=p.label,sub=direction..'  '..p.kind,
            detail=table.concat(lines,'\n')}
    end
    for key in pairs(s.base) do traits[#traits+1]=key end
    table.sort(traits)
    for _,key in ipairs(traits) do
        local value=s.traits[key] or 'Unavailable'
        local lines={key,'Effective  '..value,'Base  '..s.base[key],
            ('Temporary  %+d'):format(s.modifiers[key])}
        if not s.traits[key] then lines[#lines+1]='Outside the 0 to 100 range.' end
        items[#items+1]={id='trait/'..key,title=key,sub='Trait  '..value,detail=table.concat(lines,'\n')}
    end
    return items,('Personality #%d   /   %d traits   /   %s preferences   /   Ctrl-F filter'):format(
        id,#traits,prefs and #prefs or 'Unavailable'),'No personality or visible preferences available.'
end

function need_items(id)
    local s=runtime.citizen_needs(id)
    local items={}
    for _,spec in ipairs{
        {'hunger','Hunger','hunger_timer'}, {'thirst','Thirst','thirst_timer'},
        {'fatigue','Sleepiness','sleepiness_timer'}, {'exhaustion','Exertion','exhaustion'},
        {'social','Social company','Socialize focus deficit'},
        {'entertainment','Entertainment','MakeMerry focus deficit'},
        {'stress','Stress','Personality stress'},
    } do
        local key,label,source=table.unpack(spec)
        local text=tostring(s[key] or 'Unavailable')
        local lines={label..'  '..text,'Source  '..source}
        if key=='stress' then lines[#lines+1]='Stress category  '..(s.stress_category or '-') end
        if key=='social' or key=='entertainment' then
            lines[#lines+1]='Negative focus is shown as a positive deficit. An absent or ambiguous need has no value.'
        end
        items[#items+1]={id='need/'..key,title=label,sub=text,detail=table.concat(lines,'\n')}
    end
    for _,e in ipairs(s.entries or {}) do
        local label=e.token or ('Need #'..e.id)
        local detail={label,'Focus  '..e.focus_level,'Need strength  '..e.need_level}
        if e.deity_id and e.deity_id>=0 then detail[#detail+1]='Deity  #'..e.deity_id end
        items[#items+1]={id='focus/'..e.index,title=label,sub='Focus '..e.focus_level,
            detail=table.concat(detail,'\n')}
    end
    return items,('Needs   /   #%d   /   Tick %d   /   Ctrl-R refresh'):format(id,s.tick)
end

local function nearby(id)
    local items={}
    local s=runtime.surroundings(id,5)
    local function point(p) return ('(%d, %d, %d)'):format(p.x,p.y,p.z) end
    local function add(key,title,sub,detail)
        items[#items+1]={id=key,title=title,sub=sub,detail=detail}
    end
    for _,z in ipairs(s.zones) do
        local label=(z.room and 'Room' or 'Zone')..' #'..z.id
        add('zone/'..z.id,z.location or z.type,label..'  '..z.type,table.concat({
            label,'Type     '..z.type, 'Active   '..tostring(z.active),
            'Location '..(z.location or '-')..(z.location_id and '  #'..z.location_id or ''),
            'Contains citizen #'..id..' at '..point(s.position)},'\n'))
    end
    for _,row in ipairs(s.units) do
        local u=host_api.find_unit(row.id)
        local name=u and host_api.unit_name(u) or 'Citizen'
        add('unit/'..row.id,'#'..row.id..'  '..name,'Citizen  '..row.distance..' tiles',
            'Position  '..point(row.position)..'\nTile distance  '..row.distance..'\nSame floor as #'..id)
    end
    for _,b in ipairs(s.buildings) do
        add('building/'..b.id,b.name,b.type..'  '..b.distance..' tiles',table.concat({
            'Building #'..b.id, b.subtype or b.type,'Center  '..point(b.pos),
            'Nearest tile  '..b.distance,'Complete  '..tostring(b.complete)},'\n'))
    end
    return items,('Near #%d   /   5 tiles   /   %d zones   %d citizens   %d buildings shown'):format(
        id,#s.zones,#s.units,#s.buildings),'Nothing nearby on this floor. Ctrl-G returns to the citizen.'
end

local function event_line(label,r)
    local note=r.reason and '  '..r.reason or ''
    local block=r.blocked and '  blocked by '..r.blocked or ''
    return ('%s  %s%s  %d %s%s%s'):format(label,r.outcome,note,r.age,r.unit,block,r.key and '  #'..r.key or '')
end
function interaction_items(owner)
    local report=runtime.interaction_status(owner)
    local items={}
    local function add(r,active,index)
        local stage=active and 'active' or r.reason or 'started'
        local title=r.kind..(r.id and ' #'..r.id or '')
        local lines={r.owner..' / '..title,stage..'  tick '..r.tick}
        if r.participant_ids then
            lines[#lines+1]='Citizens  '..table.concat(r.participant_ids,', ')
            lines[#lines+1]=('Radius %d   Duration %d   Cooldown %d'):format(r.radius,r.duration,r.cooldown)
            if active then lines[#lines+1]='Ticks remaining  '..math.max(0,r.expires-report.tick) end
        end
        if r.reason_unit then lines[#lines+1]='Affected citizen  #'..r.reason_unit end
        if r.blocked_by then lines[#lines+1]='Held by '..r.blocked_by..' #'..r.blocking_id end
        items[#items+1]={id=active and 'active/'..r.id or 'recent/'..index,
            title=title,sub=stage..'  '..r.owner,owner=r.owner,detail=table.concat(lines,'\n'),
            state=active and 'READY' or r.event=='interaction.rejected' and 'WARNING' or nil}
    end
    for _,r in ipairs(report.active) do add(r,true) end
    for i,r in ipairs(report.recent) do add(r,false,i) end
    local c=report.counts
    return items,('%s  Active %d  Done %d  Interrupted %d  Rejected %d'):format(
        owner or 'All mods',#report.active,c.completed,c.interrupted,c.rejected),
        'No recent interactions. Try anvilweave-demo interactions.'
end

function trigger_items(owner)
    local items,total={},0
    for _,r in ipairs(runtime.trigger_stats(owner)) do
        total=total+r.fired
        local last=r.last
        local lines={r.owner..' / '..r.key,r.description,
            ('Hold %d   Cooldown %d   Every %d ticks'):format(r.hold,r.cooldown,r.interval),
            ('Matched %d   Waiting %d   Cooling %d'):format(r.matched,r.waiting,r.cooling),
            ('Latched %d   Total fired %d   Sample %d'):format(r.latched,r.fired,r.tick)}
        local c=r.cost
        lines[#lines+1]=('%d citizens   %d part(s)   Next %d'):format(r.population,r.parts,r.next_tick)
        lines[#lines+1]=('Checked %d   Reused %d   Batches %d'):format(c.checked,c.reused,c.batches)
        if c.timed>0 then
            lines[#lines+1]=('Avg %.2f ms   Peak %.2f ms   >=%d ms  %d'):format(
                c.total_ms/c.timed,c.peak_ms,c.slow_ms,c.slow)
        else lines[#lines+1]='Run anvilweave profile start for timing.' end
        if r.advice then lines[#lines+1]=r.advice end
        if last then
            lines[#lines+1]=('Last  #%d%s at %d after %d ticks'):format(last.unit_id,
                last.partner_id and ' with #'..last.partner_id or '',last.tick,last.duration)
        end
        items[#items+1]={id=r.owner..'/'..r.key,title=r.key,sub=r.owner..'  x'..r.fired,
            owner=r.owner,detail=table.concat(lines,'\n'),state=r.advice and 'WARNING' or r.matched>0 and 'READY' or nil}
    end
    return items,('%s  /  Rules %d  /  Fired %d  /  Ctrl-F filter'):format(
        owner or 'All mods',#items,total),'No active rules. Try anvilweave-demo triggers.'
end

function event_items(owner)
    local stats=runtime.dispatch_stats(owner)
    local items,reported={},nil
    for i,r in ipairs(stats.pending) do
        items[#items+1]={id='pending/'..i,title=r.topic,sub='P'..r.priority..'  '..r.owner,
            detail=('%s / %s\nPending  %d / %d ticks\nPriority  %d\nKey  %s'):format(
                r.owner,r.topic,r.age,r.ttl,r.priority,r.key or '-'),owner=r.owner,state='READY'}
    end
    for i=#stats.topics,1,-1 do
        local r=stats.topics[i]
        local counts={}
        for k,v in pairs(r.counts) do counts[#counts+1]=k..' '..v end
        table.sort(counts)
        local lines={r.owner..' / '..r.topic}
        if r.last.pending then
            reported=(reported or 0)+r.last.pending
            lines[#lines+1]='Last reported pending  '..r.last.pending
        end
        local same=r.last_drop and r.last.seq==r.last_drop.seq
        lines[#lines+1]=event_line(same and 'Last loss' or 'Last',r.last)
        if r.last_drop and not same then lines[#lines+1]=event_line('Last loss',r.last_drop) end
        lines[#lines+1]=table.concat(counts,'  ')
        items[#items+1]={id=r.owner..'/'..r.topic..'/'..r.unit,title=r.topic,
            sub=r.owner..'  '..r.last.outcome,owner=r.owner,detail=table.concat(lines,'\n'),
            state=r.last_drop and r.last.seq==r.last_drop.seq and 'WARNING' or nil}
    end
    local depth=reported and ('  Reported '..reported) or ''
    return items,('%s  /  Pending  AW %d%s  /  Topics %d  /  Ctrl-F filter'):format(
        owner or 'All mods',#stats.pending,depth,#stats.topics),'No queued events or reported outcomes yet.'
end

function content(page, scope, unread, category, panel, query, debug_mode, plan)
    if page.id=='plans' then return reqscript('internal/anvilweave/plans-view').content(plan) end
    if page.id=='repair' then return reqscript('internal/anvilweave/repair-view').content() end
    if page.id=='watch' then return reqscript('internal/anvilweave/watch-view').content() end
    if page.id=='impact' then return reqscript('internal/anvilweave/impact-view').content(plan) end
    if page.id == 'mods' then return mods() end
    if page.id=='conflicts' then return reqscript('internal/anvilweave/conflict-center').content(scope,category) end
    if page.id=='discovery' then return reqscript('internal/anvilweave/discovery').content(scope) end
    if page.id == 'diagnostics' then return diagnostics(scope) end
    if page.id == 'plugins' then return reqscript('internal/anvilweave/plugins').content(scope) end
    if page.id=='compat' then
        local compat=reqscript('internal/anvilweave/compat')
        return compat.content(compat.snapshot(scope))
    end
    if page.id=='lifecycle' then
        return reqscript('internal/anvilweave/lifecycle').content(runtime.lifecycle_report(scope))
    end
    if page.id == 'storage' then return reqscript('internal/anvilweave/records').content(scope) end
    if not runtime.ready() then return {}, page.title, 'Load a fortress to use this page.' end
    if page.id=='world' then return reqscript('internal/anvilweave/world').content(runtime.world_status()) end
    if page.id=='inventory' then return reqscript('internal/anvilweave/inventory').content(runtime.inventory_status()) end
    if page.id=='buildings' then return reqscript('internal/anvilweave/workshops').content(runtime.building_status()) end
    if page.id=='jobs' then return reqscript('internal/anvilweave/jobs').content(runtime.job_status()) end
    if page.id=='farms' then return reqscript('internal/anvilweave/agriculture').content(runtime.farm_status()) end
    if page.id=='terrain' then
        local terrain=reqscript('internal/anvilweave/terrain')
        return terrain.content(runtime.terrain_status(terrain.focus()))
    end
    if page.id=='debug' then return reqscript('internal/anvilweave/debugview').content(scope,debug_mode) end
    if page.id=='panels' then return runtime.panel_content(scope,panel,query) end
    if page.id=='packs' then return reqscript('internal/anvilweave/pack-view').content(scope) end
    if page.id=='languages' then
        return reqscript('internal/anvilweave/localization').content(runtime.languages(scope))
    end
    if page.id=='hotkeys' then
        return reqscript('internal/anvilweave/hotkeys').content(runtime.hotkeys(scope))
    end
    if page.id=='notifications' then
        local filter={unread=unread or nil,category=category}
        return reqscript('internal/anvilweave/notifications').content(
            runtime.notifications(scope,filter),unread,category)
    end
    if page.id == 'settings' then return settings(scope) end
    if page.id == 'buffs' then return buffs() end
    if page.id == 'features' then return switches() end
    if page.id == 'runtime' then return activity() end
    if page.id == 'work' then return work() end
    if page.id == 'events' then return event_items(scope) end
    if page.id == 'triggers' then return trigger_items(scope) end
    if page.id == 'interactions' then return interaction_items(scope) end
    if page.id == 'behavior' then
        if type(scope)=='table' then
            if scope.personality then return personality_items(scope.personality) end
            if scope.skills then return skill_items(scope.skills) end
            if scope.needs then return need_items(scope.needs) end
            if scope.nearby then return nearby(scope.nearby) end
            return memories(scope.memory)
        end
        if scope then return relations(scope) end
        return citizens()
    end
    if page.id == 'performance' then
        return reqscript('internal/anvilweave/performance').content(runtime.performance(scope))
    end
    local active = false
    for _, tab in ipairs(runtime.tabs()) do
        if tab.id == page.id and tab.body == page.body then active = true; break end
    end
    assert(active, 'Tab changed. Press Ctrl-R to refresh.')
    local body = page.body
    if type(body)=='function' then body = body(runtime.open(page.owner)) end
    assert(body == nil or type(body)=='string', 'tab body must return text')
    local items = {}
    for i, button in ipairs(page.buttons) do
        items[i] = {id=page.id..'/'..i, title=button.label, sub=page.owner, owner=page.owner,
            detail=(body or '')..(button.help and '\n\n'..button.help or ''), action='Run',
            callback=button.action, index=i}
    end
    return items, page.owner..'   /   '..page.title, body or 'No actions available.'
end
