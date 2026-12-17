-- Stock reports, production tracking, job counting and a strength bonus.
--@ module=true
local ok, aw = pcall(reqscript, 'anvilweave')
if not ok then qerror('Install AnvilWeave before using this demo. '..tostring(aw)) end
if aw.INDUSTRY_API ~= 1 then qerror('AnvilWeave 1.x required') end
local ID = 'anvilweave_demo'

local function stock(m)
    if aw.WORK_API==1 then
        local drinks,stacks = m:cachedCountItems{type='DRINK'}
        return {drinks=drinks,stacks=stacks,
            workshops=#m:cachedBuildingIds{type='Workshop',complete=true}}
    end
    local drinks, stacks = m:countItems{type='DRINK'}
    local workshops = m:buildings{type='Workshop', complete=true}
    return {drinks=drinks, stacks=stacks, workshops=#workshops}
end

local function formatStock(s)
    return ('Drinks          %d in %d stacks\nBuilt workshops %d'):format(s.drinks, s.stacks, s.workshops)
end

local function inventory(m)
    return formatStock(stock(m))
end

local function stockAsync(m,key)
    m:countItemsAsync(key,{type='DRINK'},function(drinks,stacks,err,rolling)
        if err then m:log(err); return end
        local workshops = m:cachedBuildingIds{type='Workshop',complete=true}
        m:log((rolling and 'Rolling count\n' or '')..
            formatStock{drinks=drinks,stacks=stacks,workshops=#workshops})
    end)
end

local observed = {'unit.move.start','unit.move.stop','unit.move.step','unit.move.turn',
    'unit.move.zchange','unit.job.change','unit.work.start','unit.work.stop',
    'unit.work.change','unit.work.complete'}
if aw.LIFE_API==1 then
    for _,verb in ipairs{'eat','drink','sleep','rest'} do
        observed[#observed+1]='unit.'..verb..'.start'
        observed[#observed+1]='unit.'..verb..'.stop'
    end
end

if aw.SOCIAL_API==1 then
    for _,event in ipairs{'unit.talk.start','unit.talk.stop','unit.social.start','unit.social.change',
            'unit.social.stop','unit.stress.change','unit.stress.category','unit.emotion.new'} do
        observed[#observed+1]=event
    end
end

local function detail(e)
    if e.mode then return e.mode..(e.target_id and ' to #'..e.target_id or '')..'  '..(e.choice or '') end
    if e.participant_ids then return 'group #'..e.activity_id..'  '..#e.participant_ids..' members' end
    if e.stress then return ('%d -> %d  level %d'):format(e.previous_stress,e.stress,e.stress_category) end
    if e.emotion then return e.emotion..'  '..(e.thought or '-') end
    return (e.job or '-')..'  '..(e.direction or '-')
end

local function watch(m,id)
    local target = id and tonumber(id) or nil
    if not id then
        local selected = m:selected()
        target = selected and selected.id
    end
    if not target or not m:unitState(target) then qerror('Select a citizen or provide a citizen ID.') end
    for _,event in ipairs(observed) do
        m:on(event,'watch',function(e)
            if e.unit_id~=target then return end
            m:log(('#%d  %s  %s  tick %d'):format(e.unit_id,e.event,detail(e),e.tick))
        end)
    end
    m:log('Watching citizen #'..target..'. Run anvilweave-demo unwatch to stop.')
end

local function reportIndustry(m)
    local production = m:get('industry', {})
    local products = m:get('products', {})
    return ('Production jobs %d\nLast job        %s\nBuilding ID     %s\n\nProduct events  %d\nLast reaction   %s'):format(
        production.count or 0, production.last_job or '-', tostring(production.building_id or '-'),
        products.count or 0, products.reaction or '-')
end

local function monitor(m)
    m:onProduction('industry', function(event)
        local total = m:get('industry', {}).count or 0
        m:set('industry', {count=total+1, last_job=event.job, building_id=event.building_id})
        m:emit('produced', event)
    end)
    m:on('reaction.product', 'products', function(event)
        local total = m:get('products', {}).count or 0
        m:set('products', {count=total+1, reaction=event.reaction})
    end)
    return 'Production tracking started.'
end

local function stopMonitor(m)
    m:off('production.completed', 'industry')
    m:off('reaction.product', 'products')
    return 'Production tracking stopped.'
end

local function link(m)
    m:provide('stock', function() return stock(m) end)
    m:feature('tracking', 'Track production',
        function(c) return c:isListening('production.completed','industry') end,
        function(c, enabled)
            if enabled then monitor(c) else stopMonitor(c) end
        end)
    m:feature('reports','Daily job report',
        function(c) return c:config('dailyReport') end,
        function(c, enabled) c:configure{dailyReport=enabled} end)
    monitor(m)
    return 'Stock service and tracking on. See Features.'
end

local function unlink(m)
    stopMonitor(m)
    m:withdraw('stock')
    m:removeFeature('tracking')
    m:removeFeature('reports')
    m:removeOption('talkSeconds')
    m:removeOption('talkPacing')
    return 'Stock service and production tracking stopped.'
end

-- Explicit opt-in. Only use DwarfTalk's own two preferences and setters.
-- No DwarfTalk module is loaded on the normal demo path.
local function talkSettings(m)
    if not dfhack.findScript('dwarf-talk') then qerror('Install DwarfTalk 0.70 to use this example.') end
    local t=reqscript('dwarf-talk')
    if not t.config or not t.set_speech_bubble_seconds or not t.set_pacing then
        qerror('DwarfTalk settings unavailable.')
    end
    m:option('talkSeconds',{label='Bubble duration',default=3,min=2,max=30,integer=true,
        help='DwarfTalk seconds per speech bubble. Shared across fortresses.'},
        function() return t.config.speech_bubble_seconds end,
        function(_,n)
            local previous=t.config.speech_bubble_seconds
            if not t.set_speech_bubble_seconds(n) then
                t.config.speech_bubble_seconds=previous
                error('DwarfTalk could not save the duration.')
            end
        end)
    m:option('talkPacing',{label='Conversation pace',default='balanced',
        choices={'quiet','balanced','lively'},help='DwarfTalk pacing. Shared across fortresses.'},
        function() return t.config.pacing end,
        function(_,value)
            local previous=t.config.pacing
            t.set_pacing(value)
            if t.state.settings_save_failed then
                t.set_pacing(previous)
                error('DwarfTalk could not save the pace.')
            end
        end)
    m:openSettings('talkSeconds')
end

aw.register(ID, {
    version='1.54.1',
    requires={anvilweave='^1.54.1'},
    resources={
        images={badge={path='art/03.png',tile_width=17,tile_height=17,tiles=4,fallback='03'}},
        sounds={notice={path='sounds/chime.wav',bus='ui',volume=0.45,cooldown=350}},
        animations={wave={image='badge',x=42,y=18,dx=12,duration=2400,loop=true,
            easing='smooth',fade_in=400,fade_out=400}},
    },
    translations={
        en={jobs='Completed jobs recorded: {count}',food_low='Food supplies are low. Only {count} remaining.',
            target='Stock target',stacks='Count stacks',supply='Supply type',drink='Drinks',
            food='Prepared meals',seeds='Seeds',fill='Stock progress',stock='Stock status',
            low='Below target',enough='Target reached',citizens='Citizens',
            refresh='Refresh snapshot',refresh_hint='Run Refresh snapshot to update stock and citizens.'},
        zh={jobs='已完成的工作数量为 {count}。',food_low='食物库存不足，仅剩 {count} 份。',
            target='库存目标',stacks='按堆计数',supply='物资类型',drink='饮品',
            food='成品餐',seeds='种子',fill='库存进度',stock='库存状态',
            low='低于目标',enough='已达目标',citizens='要塞公民',
            refresh='刷新快照',refresh_hint='点击刷新快照，更新库存和公民名单。'},
    },
    plugin_checks={eventful={optional=true}}, -- job and production events
    compatibility=aw.COMPAT_API==1 and {features={
        dimensions={dfhack='>=53.17-r1 <53.18-r1',lua={'dfhack.maps.getTileSize'}},
    }} or nil,
    records={
        industry={version=2,default={count=0},
            migrations={[2]=function(old)
                old.last_job,old.job=old.job,nil
                return old
            end},
            validate=function(v)
                return type(v)=='table' and type(v.count)=='number'
                    and math.tointeger(v.count)~=nil and v.count>=0
            end},
    },
    config={
        bonus={default=100, integer=true, min=1, max=500, label='Strength bonus',
            help='Points added by the next demo boost.'},
        days={default=1, integer=true, min=1, max=28, label='Duration in days',
            help='How long the next boost lasts.'},
        dailyReport={default=true, label='Daily report'},
        reportStyle={default='jobs', choices={'jobs','stock','both'}, label='Report contents',
            help='Applies to status and the daily report.'},
    },
    ui={industry={
        title='Industry',
        body=reportIndustry,
        buttons={
            {label='Stock report',help='Count drinks in play and completed workshops on demand.',
                action=function(m) m:window('Fortress stock', inventory(m)) end},
            {label='Start tracking',help='Track production jobs and reaction products separately.',
                action=monitor},
            {label='Stop tracking',help='Keep recorded totals. The general job counter is independent.',
                action=stopMonitor},
            {label='Connect mods',help='Share stock, track production and show two switches on Features.',
                action=link},
            {label='Disconnect mods',help='Stop production tracking, remove switches and withdraw the stock service.',
                action=unlink},
        },
    },tools={
        title='Workshop',
        body=function(m)
            local cfg = m:config()
            return ('Jobs recorded   %d\nStrength bonus  +%d\nDuration        %d day(s)'):format(
                m:get('jobs',0), cfg.bonus, cfg.days)
        end,
        buttons={
            {label='Start counting', help='Track completed jobs until stopped or the map unloads.',
                action=function() dfhack.run_script('anvilweave-demo','start'); return 'Job counter started.' end},
            {label='Stop counting', help='Keep the saved count.',
                action=function() dfhack.run_script('anvilweave-demo','stop'); return 'Job counter stopped.' end},
            {label='Job report', action=function(m)
                m:window('Workshop report', 'Completed jobs recorded: '..m:get('jobs',0))
            end},
            {label='Open settings', action=function(m) m:openSettings() end},
        },
    }},
})
if dfhack_flags.module then return end
local available, reason = aw.check(ID)
if not available then qerror(reason) end
if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror('Load a fortress before running anvilweave-demo.')
end
local demo = aw.mod(ID, 1)
local function report(daily)
    local style=demo:config('reportStyle')
    if style~='stock' then demo:log('Completed jobs recorded: '..demo:get('jobs', 0)) end
    if style~='jobs' then
        if daily and aw.WORK_API==1 then stockAsync(demo,'daily_stock')
        else demo:log(inventory(demo)) end
    end
end

-- Use an existing Socialize roster and an active tavern zone. Nearby
-- citizens outside that group are never inferred to be participants.
local function tavern(id)
    for _,zone in ipairs(demo:zonesAt(id)) do
        if zone.active and zone.location=='INN_TAVERN' then
            return zone.location_id
        end
    end
end

local function gathering(e)
    local place=tavern(e.unit_id)
    if not place then return end
    local state=demo:unitState(e.unit_id)
    for _,group in ipairs(state and state.social_groups or {}) do
        local ids={e.unit_id}
        for _,id in ipairs(group.participant_ids) do
            if id~=e.unit_id and (demo:distance(id,e.unit_id) or math.huge)<=2
                    and tavern(id)==place then
                ids[#ids+1]=id
                if #ids==6 then break end
            end
        end
        if #ids>=3 then
            demo:interact('tavern',ids,{duration=60,cooldown=300})
            return
        end
    end
end

local function stop_interactions()
    for _,key in ipairs{'greeting','comfort','lesson','tavern'} do demo:untrigger('social.'..key) end
    demo:off('interaction.start','social')
    for _,r in ipairs(aw.interactions(ID).active) do demo:cancelInteraction(r.id) end
end

-- Read the world only on request. Redrawing the panel never scans the fortress.
local function stock_panel(m)
    local count,stacks
    local function update(c)
        local n=c:controlValue('by_stack') and stacks or count
        local target=c:controlValue('stock_target')
        c:progress('fill','@fill',math.min(n,target),target,{help='@refresh_hint'})
        c:status('stock','@stock',n>=target and '@enough' or '@low',n>=target and 'ok' or 'warning',
            {help=c:controlValue('supply')..'   '..n..' / '..target})
    end
    local function scan(c)
        count,stacks=c:countItems{type=c:controlValue('supply')}
        update(c)
    end
    local function refresh(c)
        scan(c)
        local rows={}
        for _,u in ipairs(c:citizens()) do
            local job=u.job.current_job
            rows[#rows+1]={id=u.id,label=dfhack.df2utf(dfhack.units.getReadableName(u)),
                group=job and 'Assigned' or 'Unassigned',
                detail=('#%d  %s'):format(u.id,job and df.job_type[job.job_type] or 'No job')}
        end
        c:list('citizens','@citizens',rows,function(owner,id)
            owner:notify('Citizen #'..id,{category='example',unit_id=id,silent=true})
            return 'See Inbox for citizen #'..id
        end,{page='Residents',help='@refresh_hint'})
        return 'Snapshot refreshed.'
    end
    m:slider('stock_target','@target',1,300,{integer=true,default=60,changed=update})
    m:toggle('by_stack','@stacks',{changed=update})
    m:dropdown('supply','@supply',{'DRINK','FOOD','SEEDS'},
        {labels={DRINK='@drink',FOOD='@food',SEEDS='@seeds'},changed=scan})
    refresh(m)
    m:button('stock_refresh','@refresh',refresh,'@refresh_hint','General')
    local view,why=m:showPanel()
    if not view then m:log('Panel registered. Open anvilweave ui panels ('..tostring(why)..').') end
end

local command, id, x, y, z, extra = ...
if command == 'ui' then
    demo:showTab('tools')
elseif command=='lifecycle' then
    if id then qerror('Usage: anvilweave-demo lifecycle') end
    aw.show('lifecycle')
elseif command=='compat' then
    if id then qerror('Usage: anvilweave-demo compat') end
    demo:withFeature('dimensions',function(m)
        local w,h,z=dfhack.maps.getTileSize()
        m:log(('Map size %d x %d x %d'):format(w,h,z))
    end,function(m,why)
        m:log('Map dimensions unavailable. '..why)
    end)
    aw.show('compat',ID)
elseif command=='farms' then
    if x or (id and id~='start' and id~='stop') then qerror('Usage: anvilweave-demo farms [start|stop]') end
    if id=='stop' then
        demo:off('crop.mature','ripe')
        demo:off('crop.harvested','harvest')
        demo:unwatchPlants('grove')
        demo:log('Farm and plant reports stopped.')
        return
    elseif id=='start' then
        demo:onFarm('crop.mature','ripe',function(e)
            demo:log(('Mature %s  farm #%d  item #%d'):format(e.species,e.plot_id,e.id))
        end)
        demo:onFarm('crop.harvested','harvest',function(e)
            demo:log(('Harvested %s  farm #%d  job #%d'):format(e.species,e.plot_id,e.job_id))
        end)
        demo:watchPlants('grove',demo:areaAround(demo:mapFocus(),5),function(e)
            demo:log(('Tree %s  %s at (%d,%d,%d)'):format(e.species,
                e.changes.felled and 'felled' or 'matured',e.pos.x,e.pos.y,e.pos.z))
        end,{kind='tree',changes={'felled','matured'}})
        demo:log('Watching all farm plots and trees around the map cursor.')
    end
    aw.show('farms')
elseif command=='terrain' then
    if extra or (id and id~='start' and id~='stop') or (x and (id~='start' or not z)) then
        qerror('Usage: anvilweave-demo terrain [start [x y z]|stop]')
    end
    if id=='stop' then
        demo:unwatchArea('land')
        demo:log('Terrain reports stopped.')
        return
    end
    if id=='start' then
        local pos
        if x then
            pos={x=tonumber(x),y=tonumber(y),z=tonumber(z)}
        else
            pos=demo:mapFocus()
        end
        local next_log={}
        demo:watchArea('land',demo:areaAround(pos,4),function(e)
            local labels={}
            for k,v in pairs(e.crossings) do
                local label=k..' '..v
                if e.tick>=(next_log[label] or 0) then
                    labels[#labels+1]=label
                    next_log[label]=e.tick+100
                end
            end
            if e.changes.excavated then labels[#labels+1]='excavated' end
            if #labels==0 then return end
            table.sort(labels)
            demo:log(('Tile (%d,%d,%d)  %s'):format(e.pos.x,e.pos.y,e.pos.z,table.concat(labels,', ')))
        end,{changes={'flood','magma','excavated'},water_at=4})
        demo:log(('Watching terrain around (%d,%d,%d).'):format(pos.x,pos.y,pos.z))
    end
    aw.show('terrain')
elseif command=='jobs' then
    if id=='stop' then
        demo:off('haul.delivered','delivery')
        demo:off('job.stalled','delays')
        demo:off('job.cancelled','cancel')
        demo:log('Job reports stopped.')
        return
    end
    if id and id~='start' then qerror('Usage: anvilweave-demo jobs [start|stop]') end
    if id=='start' then
        demo:onJob('haul.delivered','delivery',function(e)
            demo:log(('Delivery #%d  items %s'):format(e.id,table.concat(e.delivered_ids,', ')))
        end)
        demo:onJob('job.stalled','delays',{after=1200},function(e)
            demo:log(('Job #%d unchanged for %d ticks'):format(e.id,e.current.unchanged_ticks))
        end)
        demo:onJob('job.cancelled','cancel',function(e)
            demo:log(('Possible cancellation #%d  %s'):format(e.id,e.reason))
        end)
        demo:log('Job reports started.')
    end
    aw.show('jobs')
elseif command=='buildings' then
    if id=='stop' then
        demo:off('building.completed','finished')
        demo:off('workshop.start','started')
        demo:off('workshop.idle','idle')
        demo:log('Building reports stopped.')
        return
    end
    if id and id~='start' then qerror('Usage: anvilweave-demo buildings [start|stop]') end
    if id=='start' then
        demo:onBuilding('building.completed','finished',function(e)
            demo:log(('Finished #%d  %s'):format(e.id,e.building.name))
        end)
        demo:onBuilding('workshop.start','started',function(e)
            demo:log(('Building #%d started job #%d with worker #%d'):format(e.id,e.job_id,e.worker_id))
        end)
        demo:onBuilding('workshop.idle','idle',{type='Workshop'},function(e)
            demo:log(('Workshop #%d is idle'):format(e.id))
        end)
        demo:log('Building reports started.')
    end
    aw.show('buildings')
elseif command=='inventory' then
    if id=='stop' then
        demo:offStock('drink_supply')
        demo:off('item.consumed','drink_used')
        demo:off('item.rotten','food_spoiled')
        demo:log('Inventory reports stopped.')
        return
    end
    if id and id~='start' then qerror('Usage: anvilweave-demo inventory [start|stop]') end
    if id=='start' then
        demo:watchStock('drink_supply',{type='DRINK',rotten=false},50,function(e)
            demo:log(('Drink stock %s  %d -> %d'):format(e.direction,e.previous,e.units))
        end)
        demo:onItem('item.consumed','drink_used',{type='DRINK'},function(e)
            demo:log(('Citizen %d drank from stack %d'):format(e.worker_id,e.id))
        end)
        demo:onItem('item.rotten','food_spoiled',{type='FOOD'},function(e)
            demo:log('Prepared meal spoiled  '..e.id)
        end)
        demo:log('Inventory reports started.')
    end
    aw.show('inventory')
elseif command=='world' then
    if id=='stop' then
        demo:offDate('morning')
        demo:off('time.season','season')
        demo:off('weather.change','weather')
        demo:log('Calendar and weather reports stopped.')
        return
    end
    if id and id~='start' then qerror('Usage: anvilweave-demo world [start|stop]') end
    if id=='start' then
        demo:onDate('morning',{hour=6},function(c)
            demo:log(('Morning of %d %s, %d'):format(c.day,c.month_name,c.year))
        end)
        demo:on('time.season','season',function(c) demo:log('Season  '..c.season) end)
        demo:on('weather.change','weather',function(w)
            demo:log('Weather  '..w.previous..' -> '..w.kind)
        end)
        demo:log('Calendar and weather reports started.')
    end
    aw.show('world')
elseif command=='debug' then
    if id=='off' then
        demo:unwatch('citizens')
        demo:unwatch('drinks')
        return
    end
    if id then qerror('Usage: anvilweave-demo debug [off]') end
    -- A single, on-demand sample. Trace is controlled by the player.
    local sample={citizens=#demo:citizens(),drinks=demo:countItems{type='DRINK'}}
    demo:listen(ID,'stock_sample','debug_sample',function(sample)
        demo:watch('citizens',sample.citizens)
        demo:watch('drinks',sample.drinks)
        demo:logAt('debug','Sample received')
        demo:logAt(sample.drinks==0 and 'warn' or 'info',
            ('Fortress stock: %d drinks for %d citizens'):format(sample.drinks,sample.citizens))
    end)
    demo:emit('stock_sample',sample)
    demo:unlisten(ID,'stock_sample','debug_sample')
    aw.show('debug',ID)
elseif command=='pack' then
    if x or (id and id~='off') then qerror('Usage: anvilweave-demo pack [off]') end
    if id=='off' then
        demo:releaseResources()
    else
        local report,why=demo:useResources()
        if not report then qerror(why) end
        local playing,reason=demo:playAnimation('wave')
        if not playing then demo:log('Animation unavailable ('..reason..').') end
        local played,err=demo:playSound('notice')
        demo:log(('Resources ready %d, failed %d, fallback %d. Sound %s. Run anvilweave packs.'):
            format(report.ready,report.failed,report.fallbacks,played and 'started' or err))
    end
elseif command=='sound' then
    if x or (id and id~='off' and id~='pause') then qerror('Usage: anvilweave-demo sound [pause|off]') end
    if id=='off' then
        demo:off('map.paused','chime')
        demo:removeSound('chime')
    else
        local ok,why=demo:registerSound('chime','sounds/chime.wav',{bus='ui',volume=0.45,cooldown=350})
        if not ok then qerror('Sound registration failed ('..why..').') end
        if id=='pause' then
            demo:on('map.paused','chime',function() demo:playSound('chime') end)
            demo:log('Pause chime enabled. Use anvilweave-demo sound off to disable it.')
        else
            local played,reason=demo:playSound('chime')
            if not played then demo:log('Sound unavailable ('..reason..'). Run anvilweave audio.') end
        end
    end
elseif command=='animation' then
    local usage='Usage: anvilweave-demo animation [pause|resume|seek <ms>|off]'
    if y or (id~='seek' and x) then qerror(usage) end
    if id=='off' then
        demo:stopAnimation('drift')
        demo:removeImage('moving_logo')
    elseif id=='pause' then demo:pauseAnimation('drift')
    elseif id=='resume' then demo:resumeAnimation('drift')
    elseif id=='seek' then
        local ms=math.tointeger(tonumber(x))
        if not ms or ms<0 or ms>2400 then qerror(usage) end
        demo:seekAnimation('drift',ms)
    elseif id then qerror(usage)
    else
        local ok,why=demo:registerImage('moving_logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})
        if not ok then demo:log('Using text for the animation ('..why..').') end
        local playing,reason=demo:playAnimation('drift',{image='moving_logo',x=42,y=18,dx=12,
            duration=2400,loop=true,easing='smooth',fade_in=400,fade_out=400})
        if not playing then qerror('Cannot start animation ('..reason..').') end
    end
elseif command=='image' then
    if id=='off' then
        demo:offRender('image')
        demo:removeImage('logo')
    elseif id then qerror('Usage: anvilweave-demo image [off]')
    else
        local ok,why=demo:registerImage('logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})
        if not ok then demo:log('Using text for the logo ('..why..').') end
        demo:onRender('image',function(f)
            f:imageButton('about',32,14,'logo',function(e)
                if e.kind=='click' or e.kind=='activate' then
                    demo:window('AnvilWeave','03 / byayoi.org')
                end
            end,{tooltip='About AnvilWeave',keyboard=true})
        end)
    end
elseif command=='panel' then
    if id=='off' then
        for _,key in ipairs{'stock_target','by_stack','supply','fill','stock','citizens'} do
            demo:removeControl(key)
        end
        demo:removeButton('stock_refresh')
    elseif id then qerror('Usage: anvilweave-demo panel [off]')
    else stock_panel(demo) end
elseif command=='hotkey' then
    if id=='off' then demo:removeHotkey('tools');return end
    if id then qerror('Usage: anvilweave-demo hotkey [off]') end
    local r=demo:hotkey('tools','Ctrl+Shift+Y',function() demo:showTab('tools') end,
        {label='Open demo tools'})
    demo:log(r.combo..'  '..r.state..'  '..(r.reason or 'See anvilweave ui hotkeys.'))
elseif command=='translate' then
    if id and id~='window' then qerror('Usage: anvilweave-demo translate [window]') end
    -- Fixed example value, independent of actual supplies.
    local message=demo:t('food_low',{count=12})
    if id then demo:window('AnvilWeave Demo',message)
    else demo:notify(message,{category='example'}) end
elseif command=='notify' then
    if id then qerror('Usage: anvilweave-demo notify') end
    local u=demo:selected()
    local b=not u and demo:selectedBuilding()
    local options={category='work',key='jobs',priority=2}
    if u then options.unit_id=u.id elseif b then options.building_id=b.id end
    local message=demo:t('jobs',{count=demo:get('jobs',0)})
    local number,state=demo:notify(message,options)
    demo:log(('Notification %s  %s. Open anvilweave ui notifications.'):format(number or '-',state))
elseif command=='interactions' then
    demo:on('interaction.start','social',function(e)
        if e.owner==ID then demo:log(e.kind..'  '..table.concat(e.participant_ids,', ')) end
    end)
    local function pair(kind,rule)
        rule.spread=true
        demo:trigger('social.'..kind,rule,function(e)
            demo:interact(kind,e,{duration=60,cooldown=300})
        end)
    end
    pair('greeting',{near={radius=4,relation='friend'},hold=30,cooldown=300})
    pair('comfort',{stress={min=50000},near={radius=3,relation='friend'},hold=30,cooldown=300})
    pair('lesson',{working=true,job='PrepareMeal',skill={name='COOK',min=6},hold=30,
        near={radius=4,working=true,job='PrepareMeal',skill={name='COOK',max=2}}})
    demo:trigger('social.tavern',{socializing=true,spread=true,hold=30,cooldown=300},gathering)
    demo:log('Watching social opportunities. Run anvilweave ui interactions or anvilweave-demo uninteract.')
elseif command=='uninteract' then
    stop_interactions()
    demo:log('Social interactions stopped.')
elseif command=='triggers' then
    if id and not id:match('^%d+$') then qerror('Expected a citizen ID.') end
    demo:trigger('rest_hint',{unit=tonumber(id),spread=id==nil,working=true,fatigue={min=10000},
        hold=60,cooldown=1200},function(e)
        demo:log(('Rest hint for #%d after %d ticks of sampled fatigue at work.'):format(
            e.unit_id,e.duration))
    end)
    demo:log('Watching fatigue at work. Run anvilweave ui triggers anvilweave_demo to inspect.')
elseif command=='untrigger' then
    demo:untrigger('rest_hint')
    demo:log('Rest hints stopped.')
elseif command=='events' then
    demo:listen(demo.id,'batch','count',function(total)
        demo:log(('Merged %d updates. Run anvilweave events %s'):format(total,demo.id))
        demo:unlisten(demo.id,'batch','count')
    end)
    for _=1,3 do
        assert(demo:post('batch',1,{key='stock',mode='sum',priority=2,ttl=60}))
    end
    demo:log('Advance one tick to deliver the batch.')
elseif command=='skills' then
    local target=not id and demo:selected() or tonumber(id)
    local p=target and demo:profession(target)
    if not p then qerror('Select a unit or provide a unit ID.') end
    local best=demo:bestSkill(target)
    demo:log(p.title..'  '..(best and best.skill..' level '..best.level or 'No skill data'))
    for _,r in ipairs(demo:workersFor(demo:jobSkill('PrepareMeal'),3)) do
        demo:log(('Cooking  #%d  effective %d  total XP %d'):format(r.unit_id,r.effective,r.total_experience))
    end
elseif command=='personality' then
    local target=not id and demo:selected() or tonumber(id)
    local s=target and demo:personality(target,{'CURIOUS','GREGARIOUSNESS','ANGER_PROPENSITY'})
    if not s then qerror('Select a unit with a personality or provide a unit ID.') end
    for _,key in ipairs{'CURIOUS','GREGARIOUSNESS','ANGER_PROPENSITY'} do
        demo:log(key..'  '..(s.traits[key] or '-'))
    end
    for _,p in ipairs(demo:preferences(target) or {}) do
        demo:log(p.opinion..'  '..p.kind..'  '..p.token..'  '..p.label)
    end
elseif command=='needs' or command=='watch-need' then
    local target=not id and demo:selected() or tonumber(id)
    local s=target and demo:needs(target)
    if not s then qerror('Select a citizen or provide a citizen ID.') end
    for _,key in ipairs{'hunger','thirst','fatigue','exhaustion','social','entertainment','stress'} do
        demo:log(key..'  '..(s[key] or '-'))
    end
    if command=='watch-need' then
        demo:watchNeed('sleep','fatigue',50000,function(e)
            demo:log(('%s  #%d  sleepiness %d'):format(e.event,e.unit_id,e.value))
        end,{unit=s.unit_id,reset=30000})
        demo:log('Sleepiness alert at 50000, recovery at 30000. Run anvilweave-demo unwatch-need to stop.')
    end
elseif command=='unwatch-need' then
    demo:unwatchNeed('sleep')
elseif command=='nearby' or command=='range' then
    local target=not id and demo:selected() or tonumber(id)
    if not target or not demo:unitState(target) then qerror('Select a citizen or provide a citizen ID.') end
    if command=='range' then
        demo:watchRange('nearby',target,3,function(e)
            demo:log(('%s  #%d  center #%d  tick %d'):format(e.event,e.unit_id,e.center_id,e.tick))
        end)
        demo:log('Watching within 3 tiles on this floor. Run anvilweave-demo unrange to stop.')
    else
        demo:log(('Citizens within 5 tiles: %d'):format(#demo:nearbyUnits(target,5)))
        for _,z in ipairs(demo:zonesAt(target)) do demo:log(z.type..'  '..(z.location or '-')) end
        local nearest=demo:nearbyBuildings(target,5,{limit=1})[1]
        if nearest then demo:log(('Nearest: %s (%d tiles)'):format(nearest.name,nearest.distance)) end
    end
elseif command=='unrange' then
    demo:unwatchRange('nearby')
elseif command=='memories' then
    local target=not id and demo:selected() or tonumber(id)
    if not target then qerror('Select a citizen or provide a citizen ID.') end
    local recent=demo:memories(target,{max_age=1200})
    demo:log(('Events in the past day: %d'):format(#recent))
    for _,kind in ipairs{'chat','support','complaint'} do
        local last=demo:lastMemory(target,kind,{source='dwarf_talk'})
        if last and last.other_id then demo:log(('Last %s with #%d  %d ticks ago'):format(kind,last.other_id,last.age)) end
    end
elseif command=='friends' then
    local target=not id and demo:selected() or tonumber(id)
    if not target or not demo:unitState(target) then qerror('Select a citizen or provide a citizen ID.') end
    local friends=demo:relationships(target,'friend')
    demo:log(('%d friends, %d contacts in the last day'):format(#friends,#demo:recentContacts(target)))
    for _,friend in ipairs(friends) do
        local other=demo:unit(friend.unit_id)
        demo:log(('Friend #%d  %s'):format(friend.unit_id,other and dfhack.units.getReadableName(other) or ''))
    end
elseif command=='watch' or command=='unwatch' then
    if aw.BEHAVIOR_API~=1 then qerror('Install AnvilWeave with BEHAVIOR_API 1.') end
    if command=='watch' then watch(demo,id)
    else
        for _,event in ipairs(observed) do demo:off(event,'watch') end
        demo:log('Citizen watch stopped.')
    end
elseif command == 'settings' then
    demo:openSettings()
elseif command == 'talk' then
    talkSettings(demo)
elseif command == 'link' then
    demo:log(link(demo))
elseif command == 'unlink' then
    demo:log(unlink(demo))
elseif command == 'industry' then
    demo:showTab('industry')
elseif command == 'stock' then
    demo:log(inventory(demo))
elseif command == 'stock-async' or command == 'cancel-stock' then
    if aw.WORK_API~=1 then qerror('Install AnvilWeave with WORK_API 1.') end
    if command=='stock-async' then
        stockAsync(demo,'manual_stock')
        demo:log('Stock report queued. See anvilweave work.')
    else
        demo:log(demo:cancelTask('manual_stock') and 'Stock report cancelled.' or 'No manual stock report pending.')
    end
elseif command == 'monitor' then
    demo:log(monitor(demo))
elseif command == 'unmonitor' then
    demo:log(stopMonitor(demo))
elseif command == 'production' then
    demo:log(reportIndustry(demo))
elseif command == 'start' then
    local count = demo:get('jobs', 0)
    demo:on('job.completed', 'count', function()
        count = count + 1
        demo:set('jobs', count)
    end)
    demo:every('report', 1, 'days', function()
        if demo:config('dailyReport') then report(true) end
    end)
    demo:log('Counting jobs until stopped or the map unloads.')
elseif command == 'stop' then
    demo:off('job.completed', 'count')
    demo:cancel('report')
    if aw.WORK_API==1 then demo:cancelTask('daily_stock') end
    demo:log('Stopped. Count retained.')
elseif command == 'reset' then
    stop_interactions()
    demo:clear()
    demo:delete('jobs')
    demo:delete('industry')
    demo:delete('products')
    if aw.BUFF_API == 1 then demo:clearBuffs() end
    demo:log('Stopped and reset. Check anvilweave buffs for pending restorations.')
elseif command == 'preview' or command == 'boost' or command == 'undo' then
    if aw.BUFF_API ~= 1 then qerror('Install AnvilWeave 0.2.0 or later for buffs.') end
    local u
    if id then
        if not id:match('^%d+$') then qerror('Expected a numeric unit ID.') end
        u = demo:unit(tonumber(id))
    else
        u = demo:selected()
    end
    if not u then qerror('Select a unit or provide its ID.') end
    local before = demo:stat(u, 'strength')
    local result
    if command == 'undo' then
        demo:unbuff(u, 'strength', 'festival')
        result = demo:stat(u, 'strength')
    else
        local config = demo:config()
        local opts = {add=config.bonus, duration=('%dd'):format(config.days)}
        if command == 'preview' then
            result = demo:preview(u, 'strength', 'festival', opts)
        else
            result = demo:buff(u, 'strength', 'festival', opts)
        end
    end
    demo:log(('%s unit %d STRENGTH %d -> %d (base %d, cap %d)'):format(
        command, u.id, before.value, result.value, result.base, result.max))
elseif command == 'status' or not command then
    report()
else
    print('Usage: anvilweave-demo [ui | start | status | stop | reset | preview [id] | boost [id] | undo [id]]')
    print('       anvilweave-demo [industry | stock | monitor | production | unmonitor | link | unlink]')
    print('       anvilweave-demo [settings | talk | stock-async | cancel-stock]')
    print('       anvilweave-demo watch [unit_id] | unwatch')
    print('       anvilweave-demo friends [unit_id]')
    print('       anvilweave-demo memories [unit_id]')
    print('       anvilweave-demo nearby [unit_id] | range [unit_id] | unrange')
    print('       anvilweave-demo needs [unit_id] | watch-need [unit_id] | unwatch-need')
    print('       anvilweave-demo personality [unit_id]')
    print('       anvilweave-demo skills [unit_id]')
    print('       anvilweave-demo events')
    print('       anvilweave-demo notify')
    print('       anvilweave-demo pack [off]')
    print('       anvilweave-demo sound [pause|off]')
    print('       anvilweave-demo animation [pause|resume|seek <ms>|off]')
    print('       anvilweave-demo image [off]')
    print('       anvilweave-demo panel [off]')
    print('       anvilweave-demo debug [off]')
    print('       anvilweave-demo world [start|stop]')
    print('       anvilweave-demo inventory [start|stop]')
    print('       anvilweave-demo buildings [start|stop]')
    print('       anvilweave-demo jobs [start|stop]')
    print('       anvilweave-demo terrain [start [x y z]|stop]')
    print('       anvilweave-demo farms [start|stop]')
    print('       anvilweave-demo compat')
    print('       anvilweave-demo lifecycle')
    print('       anvilweave-demo translate [window]')
    print('       anvilweave-demo hotkey [off]')
    print('       anvilweave-demo triggers [unit_id] | untrigger')
    print('       anvilweave-demo interactions | uninteract')
end
