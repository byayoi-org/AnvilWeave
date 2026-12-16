-- Fortress calendar and local weather. No writes to game state or save data.
--@ module=true
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local host_site=reqscript('internal/anvilweave/host-site')

local hour_ticks,day_ticks,month_ticks=50,1200,33600
local year_ticks=12*month_ticks
local seasons={'spring','summer','autumn','winter'}
local month_names={'Granite','Slate','Felsite','Hematite','Malachite','Galena',
    'Limestone','Sandstone','Timber','Moonstone','Opal','Obsidian'}

-- This order also defines delivery when several boundaries coincide.
local order={'time.year','time.season','time.month','time.day','time.hour',
    'time.dawn','time.dusk','time.date','weather.change','weather.rain.stop',
    'weather.snow.stop','weather.rain.start','weather.snow.start'}
events={}
for _,event in ipairs(order) do events[event]=event:match('^%w+') end

local function integer(n,low,high)
    return type(n)=='number' and n>=low and n<=high and n%1==0
end

local function read_clock()
    local year,tick=host_time.calendar()
    if not integer(year,0,2147483647) or not integer(tick,0,year_ticks-1) then return end
    local month,hour=tick//month_ticks+1,tick%day_ticks//hour_ticks
    return {year=year,year_tick=tick,month=month,month_name=month_names[month],
        day=tick%month_ticks//day_ticks+1,hour=hour,minute=tick%hour_ticks*60//hour_ticks,
        season=seasons[(month-1)//3+1],phase=hour>=6 and hour<18 and 'day' or 'night'}
end

function clock()
    local c=read_clock()
    assert(c,'AnvilWeave: fortress clock unavailable')
    return c
end

local kinds={None='clear',Rain='rain',Snow='snow'}
function weather()
    if df.weather_type then
        local n=host_api.weather()
        local kind=type(n)=='number' and kinds[df.weather_type[n]]
        if kind then return {available=true,kind=kind} end
    end
    return {available=false,kind='unknown'}
end

local function translated(obj)
    if not obj or not obj.name or not dfhack.translation then return end
    local ok,s=pcall(dfhack.translation.translateName,obj.name,true)
    if ok and type(s)=='string' and s~='' then return s end
end

-- World-map coordinates describe the site anchor. A local tile can belong to
-- a different biome. Retain only values, never DF pointers or vector handles.
function snapshot()
    local result={clock=clock(),weather=weather()}
    local wd=df.global.world.world_data
    if wd then
        result.world_name=translated(wd)
        result.width,result.height=wd.world_width,wd.world_height
    end
    local site=host_site.current()
    if not site then return result end
    result.site_id,result.site_name=site.id,translated(site)
    if not (wd and site.pos and result.width and result.height) then return result end
    local x,y=site.pos.x,site.pos.y
    if not integer(x,0,result.width-1) or not integer(y,0,result.height-1) then return result end
    local region={x=x,y=y}
    result.region=region
    local biome=df.biome_type and host_api.biome_type(x,y)
    if biome then region.biome=df.biome_type[biome] end
    local tile=host_api.region_biome(x,y)
    if tile then
        region.evilness,region.savagery=tile.evilness,tile.savagery
        region.rainfall,region.temperature=tile.rainfall,tile.temperature
        local id=tile.region_id
        if wd.regions and integer(id,0,#wd.regions-1) then
            region.id,region.name=id,translated(wd.regions[id])
        end
    end
    return result
end

-- Capture scalars so a caller cannot modify an installed schedule by alias.
function date_filter(spec)
    local bounds={month={1,12},day={1,28},hour={0,23}}
    assert(type(spec)=='table' and getmetatable(spec)==nil,'expected a calendar rule')
    for key,n in pairs(spec) do
        local range=bounds[key]
        assert(range and integer(n,range[1],range[2]),'invalid calendar field '..tostring(key))
    end
    local month,day,hour=spec.month,spec.day or (spec.month and 1),spec.hour or 0
    return function(c)
        return (not month or c.month==month) and (not day or c.day==day) and c.hour==hour
    end
end

local function sample(with_weather)
    local c=read_clock()
    if c then return {clock=c,kind=with_weather and weather().kind or nil} end
end

local function crossed(event,a,b)
    if not a or not b then return false end
    local p,c=a.clock,b.clock
    if c.year<p.year or (c.year==p.year and c.year_tick<p.year_tick) then return false end
    if events[event]=='weather' then
        if a.kind=='unknown' or b.kind=='unknown' or a.kind==b.kind then return false end
        return event=='weather.change' or event=='weather.'..a.kind..'.stop'
            or event=='weather.'..b.kind..'.start'
    end
    local year=c.year~=p.year
    local month=year or c.month~=p.month
    local day=month or c.day~=p.day
    if event=='time.year' then return year end
    if event=='time.season' then return year or c.season~=p.season end
    if event=='time.month' then return month end
    if event=='time.day' then return day end
    if event=='time.dawn' then return c.phase~=p.phase and c.phase=='day' end
    if event=='time.dusk' then return c.phase~=p.phase and c.phase=='night' end
    return day or c.hour~=p.hour
end

local function payload(event,a,b)
    if events[event]=='weather' then
        return {event=event,kind=b.kind,previous=a.kind,clock=b.clock}
    end
    local e={event=event,previous=a.clock}
    for k,v in pairs(b.clock) do e[k]=v end
    return e
end

-- All clients share one timer and one reading per poll. Each listener has its
-- own initial sample, even if it joins between two weather observations.
function new(ready,batch_for,dispatch,invoke)
    local monitor={}
    local ticket,with_weather
    local function poll()
        local now=sample(with_weather)
        local pending={}
        for _,event in ipairs(order) do
            for _,entry in ipairs(batch_for(event)) do
                local before=entry.observation
                entry.observation=now
                if crossed(event,before,now) then
                    pending[#pending+1]={event=event,value=payload(event,before,now),entry}
                end
            end
        end
        -- Freeze all eligible listeners across event types before calling mods.
        for _,item in ipairs(pending) do dispatch(item.event,item.value,item) end
    end
    local task={owner={id='anvilweave'},label='world.sample',fn=poll,retry=true}

    function monitor:shutdown()
        local old=ticket
        ticket,with_weather=nil,nil
        if old then host_time.cancel(old.id) end
    end

    function monitor:sync(listeners)
        local time,weather_active=false,false
        for event,group in pairs(events) do
            if next(listeners[event]) then
                if group=='time' then time=true else weather_active=true end
            end
        end
        if not (time or weather_active) or not ready() then return self:shutdown() end
        local tick=host_time.year_tick()
        local delay=weather_active and 10 or hour_ticks
        if time and integer(tick,0,year_ticks-1) then delay=math.min(delay,hour_ticks-tick%hour_ticks) end
        local due=host_time.tick()+delay
        local old=ticket
        if old and old.due<=due then with_weather=weather_active;return end
        local token={due=due}
        token.id=assert(host_time.after(delay,'ticks',function()
            if ticket~=token then return end
            ticket=nil
            if not ready() then return self:shutdown() end
            invoke(task)
            if not ticket then self:sync(listeners) end
        end),'AnvilWeave: unable to schedule world events')
        ticket,with_weather=token,weather_active
        if old then host_time.cancel(old.id) end
    end

    function monitor:baseline(event)
        return sample(events[event]=='weather')
    end
    return monitor
end

function content(s)
    local c,w,r=s.clock,s.weather,s.region or {}
    local date=('%04d-%02d-%02d  %02d:%02d'):format(c.year,c.month,c.day,c.hour,c.minute)
    local place=('%s  (%s, %s)'):format(r.name or 'Unknown region',r.x or '?',r.y or '?')
    local function row(id,title,sub,lines)
        return {id=id,title=title,sub=sub,detail=table.concat(lines,'\n')}
    end
    return {
        row('calendar','Calendar',date,{date,'Month  '..c.month_name,'Season  '..c.season,
            'Clock phase  '..c.phase..'  (day 06:00 to 18:00)','Year tick  '..c.year_tick}),
        row('weather','Weather',w.kind,{'Local weather  '..w.kind,
            w.available and 'Current map reading. Conditions can vary across tiles.'
                or 'No supported weather reading is available.'}),
        row('site',s.site_name or 'Fortress',place,{'World  '..(s.world_name or '?'),
            ('Size  %s x %s'):format(s.width or '?',s.height or '?'),
            'Site  '..(s.site_name or '?')..'   ID '..(s.site_id or '?'),'Region  '..place,
            'Site biome  '..(r.biome or '?'),
            ('Rainfall  %s    Temperature  %s'):format(r.rainfall or '?',r.temperature or '?'),
            ('Savagery  %s    Evilness  %s'):format(r.savagery or '?',r.evilness or '?')}),
    },date..'   '..c.season..'   '..c.phase..'   '..w.kind
end
