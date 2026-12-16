-- Exercise the public calendar and weather API through real runtime dispatch.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,fail=false,false
local timers,serial,errors,output,modules={},0,{},{},{}
local kind,reads=0,0
local site={name='Floorburns',id=0,pos={x=3,y=1}}
local wd={name='World',world_width=5,world_height=6,regions={[0]={name='Steppe'},[1]={name='Lake'}}}
local tile={region_id=0,evilness=0,savagery=23,rainfall=45,temperature=50}
local function ready() return loaded end
df={global={cur_year=105,cur_year_tick=299,world={frame_counter=0,world_data=wd}},
    weather_type={[0]='None','Rain','Snow'},biome_type={[2]='GRASSLAND'}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,
    world={isFortressMode=ready,getCurrentSite=function() return site end},
    persistent={getSiteData=function(_,d) return d end},
    translation={translateName=function(n) return n end},
    maps={getBiomeType=function(x,y) assert(x==3 and y==1);return 2 end,
        getRegionBiome=function() return tile end,
        getCurrentWeather=function()
            reads=reads+1
            if kind==-1 then error('unavailable') end
            return kind
        end},
    timeout=function(delay,unit,fn)
        if fail then return end
        assert(delay>0 and unit=='ticks')
        serial=serial+1
        timers[serial]={delay=delay,fn=fn}
        return serial
    end,
    timeout_active=function(id) assert(timers[id]);timers[id]=nil end,
    printerr=function(s) errors[#errors+1]=s end}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local function reject(...) assert(not pcall(...),'expected rejection') end
local function only(delay)
    local id,t=next(timers)
    assert(id and not next(timers,id),'expected one timer')
    if delay then assert(t.delay==delay,('expected delay %s, got %s'):format(delay,t.delay)) end
    return id,t
end
local function step(tick,year)
    local id,t=only()
    timers[id]=nil
    df.global.cur_year_tick=tick or df.global.cur_year_tick+t.delay
    df.global.cur_year=year or df.global.cur_year
    df.global.world.frame_counter=df.global.world.frame_counter+t.delay
    t.fn()
end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.WORLD_API==1 and catalog.pages()[20].id=='world')
assert(#catalog.content({id='world'})==0)
reject(aw.world)
reject(script,'anvilweave','world')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local s=aw.world()
assert(s.clock.minute==58 and s.clock.month_name=='Granite' and s.clock.phase=='night')
assert(s.weather.available and s.weather.kind=='clear' and s.world_name=='World')
assert(s.site_id==0 and s.site_name==site.name and s.width==5 and s.height==6)
assert(s.region.id==0 and s.region.biome=='GRASSLAND' and s.region.name=='Steppe')
s.region.rainfall=0
assert(a:world().region.rainfall==45)
assert(#catalog.content({id='world'})==3)
script('anvilweave','world')
assert(output[#output]:find('Steppe') and not next(timers))
reject(script,'anvilweave','world','bad')
site.pos.x=5
assert(not a:world().region)
site.pos.x=3
dfhack.world.getCurrentSite=nil
assert(not a:world().site_id)
local function nop() end
for _,bad in ipairs{false,'1',{month=0},{day=29},{month=13},{hour=24},{minute=12},
        {day=1.5},{hour=-1},{day='4'},{hour=0/0},{year=1},setmetatable({},{})} do
    reject(a.onDate,a,'bad',bad,nop)
end
reject(a.on,a,'time.date','bad',nop)
fail=true
reject(a.on,a,'time.hour','bad',nop)
assert(not a:isListening('time.hour','bad') and not next(timers))
fail=false
local recorded={}
local function record(e) recorded[#recorded+1]=e.event end
local function expect(names)
    local got=table.concat(recorded,' ')
    assert(names==got,'expected '..names..', got '..got)
    recorded={}
end
local rule={hour=6}
local before=reads
for _,name in ipairs{'time.hour','time.day','time.month','time.season','time.year','time.dawn','time.dusk'} do
    a:on(name,'all',record)
end
a:onDate('morning',rule,function(e)
    assert(e.phase=='day' and e.hour==6 and e.previous.hour==5)
    record(e)
end)
rule.hour=7
only(1)
step()
expect('time.hour time.dawn time.date')
only(50)
step()
expect('time.hour')
assert(a:offDate('morning') and not a:offDate('morning'))
step(900)
expect('time.hour time.dusk')
step(900)
expect('')
step(403199)
expect('time.season time.month time.day time.hour')
local last=a:clock()
assert(last.day==28 and last.month==12 and last.hour==23 and last.season=='winter')
local function add(k,spec)
    a:onDate(k,spec,function(e) assert(e.year==106);recorded[#recorded+1]=k end)
end
add('annual',{month=1})
add('monthly',{day=1})
add('daily',{})
add('summer',{month=4,day=2})
only(1)
step(0,106)
expect('time.year time.season time.month time.day time.hour annual daily monthly')
assert(reads==before and a:clock().season=='spring')
step(100799)
expect('time.month time.day time.hour')
step()
expect('time.season time.month time.day time.hour daily monthly')
assert(a:clock().season=='summer')
step(102000)
expect('time.day time.hour daily summer')
step(0,105)
expect('')
a:clear()
assert(not next(timers))

-- A late joiner needs a baseline even if the first observer did not poll yet.
a:on('time.hour','old',record)
local _,stale=only(50)
fail=true
reject(a.on,a,'weather.change','fail',record)
assert(not a:isListening('weather.change','fail'))
only(50)
fail=false
a:on('weather.change','change',function(e)
    record(e)
    assert(e.clock and e.previous~=e.kind)
    e.clock.hour=88
    e.kind='bad'
end)
stale.fn()
only(10)
kind=1
b:on('weather.change','late',function(e)
    assert(e.kind~='bad' and e.clock.hour<24)
    record(e)
end)
before=reads
step()
assert(reads==before+1)
expect('weather.change')
for _,name in ipairs{'weather.rain.start','weather.rain.stop','weather.snow.start','weather.snow.stop'} do
    a:on(name,'edge',record)
end
kind=2
step()
expect('weather.change weather.change weather.rain.stop weather.snow.start')
step()
expect('')
kind=-1
step()
assert(not b:weather().available)
kind=9
step()
assert(b:weather().kind=='unknown')
expect('time.hour')
kind=0
step()
expect('')
kind=1
step()
expect('weather.change weather.change weather.rain.start')
kind=0
step()
expect('weather.change weather.change weather.rain.stop')
a:clear()
b:clear()
assert(not next(timers))
-- Unavailable clock and rewind invalidate the poll, without a fake transition.
df.global.cur_year_tick=-1
reject(a.clock,a)
a:on('weather.change','x',record)
step(1)
df.global.cur_year_tick=403200
kind=2
step(403200)
step(10)
kind=1
step(5)
expect('')
a:clear()
-- Freeze the whole tick, respect removal before delivery, and isolate failures.
df.global.cur_year_tick=1199
a:on('time.day','a',function(e)
    assert(e.day==2 and e.previous.day==1)
    e.previous.day=999
    a:off('time.day','a')
    b:off('time.day','skipped')
    b:on('time.hour','later',record)
    b:onDate('late',{},record)
    record(e)
end)
a:on('time.day','b',function(e)
    assert(e.previous.day==1)
    error('intentional')
end)
b:on('time.day','skipped',record)
b:on('time.day','z',record)
step()
expect('time.day time.day')
assert(#errors==1 and errors[1]:find('intentional') and not a:isListening('time.day','b'))
step()
expect('time.hour')
b:clear()
assert(not next(timers))
a:on('time.hour','last',function() a:off('time.hour','last') end)
step()
assert(not next(timers))
a:on('time.hour','last',record)
local _,old=only()
map(false)
assert(not next(timers))
map(true)
reject(a.clock,a)
local fresh=aw.mod('alpha')
fresh:on('time.hour','last',record)
old.fn()
expect('')
step()
expect('time.hour')
map(false)
assert(not next(timers))
print('AnvilWeave world, calendar, weather and shared scheduling tests passed')
