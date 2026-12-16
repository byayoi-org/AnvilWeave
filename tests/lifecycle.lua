-- Simulated fortress transitions and timers, including late callbacks from
-- an unloaded map. All startup hooks use the public API.
local loaded,serial=false,0
local modules,output,timers={},{},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s) output[#output+1]=s end,persistent={getSiteData=function(_,d) return d end},
    getDFVersion=function() return 'v0.53.17 win64' end,getDFHackVersion=function() return '53.17-r2' end,
    timeout=function(n,unit,fn)
        serial=serial+1
        timers[serial]={amount=n,unit=unit,fn=fn}
        return serial
    end,
    timeout_active=function(id,cb) assert(cb==nil);timers[id]=nil end}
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
local function fire(n,unit,peek)
    for id,t in pairs(timers) do
        if t.amount==n and t.unit==unit then
            if peek then return t.fn end
            timers[id]=nil;t.fn();return
        end
    end
    error('missing timer '..n..' '..unit)
end
local aw=reqscript('anvilweave')
local function status(id) return assert(aw.lifecycle(id).mods[1]) end
local function change(event) dfhack.onStateChange.anvilweave(event) end
local noop=function() end
for _,bad in ipairs{true,{}, {start='x'}, {start=noop,stop=true}, {start=noop,retries=6},
        {start=noop,retries=-1}, {start=noop,retries=1.5}, {start=noop,delay_ticks=0},
        {start=noop,delay_ticks=403201},{start=noop,recover=1},{start=noop,delay=2}} do
    assert(not pcall(aw.register,'bad',{version='1.0.0',lifecycle=bad}))
    assert(aw.unregister('bad'))
end
assert(not pcall(aw.lifecycle,'bad/id') and not pcall(aw.restart,'missing'))
local log,handles,pauses={},{},0
local function record(s) log[#log+1]=s end
local function pop(s)
    local got=table.concat(log,',')
    assert(got==s,'wanted '..s..' got '..got)
    log={}
end
local function stop(ctx) record('-'..ctx.id) end
local function start(m,ctx)
    assert(m.id==ctx.id and ctx.attempt>0 and ctx.session>0)
    assert(not pcall(aw.unregister,m.id) and not pcall(m.clear,m) and not pcall(aw.restart,m.id))
    handles[m.id]=m
    record('+'..m.id)
    m:on('map.paused','pauses',function() pauses=pauses+1 end)
    m:every('task',81,'ticks',noop)
end
local function declare(id,deps,v)
    aw.register(id,{version=v or '1.0.0',requires=deps,lifecycle={start=start,stop=stop}})
end
declare('a',{bridge='*'})
aw.register('bridge',{version='1.0.0',requires={z='*'}})
declare('z')
assert(aw.lifecycle().waiting==2 and not next(timers))
local catalog=reqscript('internal/anvilweave/catalog')
local page=catalog.pages()[27]
assert(page.id=='lifecycle' and #catalog.content(page,'z')==2)
loaded=true
change(SC_MAP_LOADED)
pop('+z,+a')
assert(aw.lifecycle().running==2 and status('a').attempts==1)
change(SC_MAP_LOADED)
declare('z')
pop('')
change(SC_PAUSED)
assert(pauses==2)
local old=handles.a
assert(aw.stop('z').status=='stopped')
pop('-a,-z')
assert(not next(timers) and not aw.tryMod('a') and not aw.tryMod('z') and not pcall(old.clear,old))
assert(status('a').status=='blocked' and aw.check('a') and aw.diagnostics('a').warnings==1)
assert(status('a').dependency=='z')
declare('z')
pop('')
script('anvilweave','lifecycle','z','restart')
pop('+z,+a')
assert(old~=handles.a and not pcall(old.clear,old))
declare('z',nil,'2.0.0')
pop('-a,-z,+z,+a')
aw.register('z',{version='2.0.0'})
pop('-a,-z,+a')
local unmanaged=aw.mod('z')
unmanaged:every('old',11,'ticks',noop)
declare('z',nil,'2.0.0')
pop('-a,+z,+a')
assert(not pcall(unmanaged.clear,unmanaged) and not pcall(fire,11,'ticks',true))
assert(aw.unregister('z'))
pop('-a,-z')
assert(not aw.check('a') and not next(timers))
declare('z')
pop('+z,+a')
handles.a:clear()
pop('-a')
assert(status('a').status=='stopped')
assert(not pcall(aw.restart,'bridge') and not pcall(script,'anvilweave','lifecycle','z','typo'))
assert(aw.restart('a').status=='running')
pop('+a')

-- Failed start must revoke all partial resources before another attempt.
local attempts,stops,partial=0,0
local spec={version='1.0.0',lifecycle={retries=2,delay_ticks=9,recover=true,
    start=function(m,ctx)
        attempts=attempts+1
        m:claimMany({'x','y'},1)
        m:provide('answer',function() return 42 end)
        m:every('partial',15,'frames',noop)
        m:on('map.unpaused','bad',function() error('bad listener') end)
        m:on('map.unpaused','also_bad',function() error('second failure') end)
        if attempts==1 then partial=m;return false,'not ready' end
        if ctx.attempt==2 then assert(ctx.reason=='retry') end
    end,
    stop=function(ctx) stops=stops+1;assert(ctx.id=='worker') end}}
aw.register('worker',spec)
assert(status('worker').status=='retrying' and stops==1 and #aw.claims()==0)
assert(not pcall(partial.clear,partial) and not aw.mod('a'):call('worker','answer'))
assert(not pcall(fire,15,'frames',true))
aw.register('worker',spec)
assert(attempts==1)
local stale=fire(9,'ticks',true)
fire(9,'ticks')
stale()
assert(status('worker').status=='running' and attempts==2 and aw.mod('worker'):ownsMany{'x','y'})
assert(aw.mod('a'):call('worker','answer'))
change(SC_UNPAUSED)
assert(status('worker').pending and stops==1)
fire(1,'frames')
assert(stops==2 and not pcall(fire,1,'frames',true) and #aw.claims()==0)
fire(9,'ticks')
assert(attempts==3)
change(SC_UNPAUSED)
fire(1,'frames')
local failed=status('worker')
assert(failed.status=='failed' and failed.retries_used==2)
assert(failed.last_error:find('failure') or failed.last_error:find('listener'))
assert(not pcall(fire,9,'ticks',true) and not aw.tryMod('worker'))
assert(aw.diagnostics('worker').issues[1].code=='lifecycle_failed')
assert(aw.audit('worker').lifecycle.failed==1)
script('anvilweave','doctor','worker')
assert(table.concat(output,'\n'):find('WARN worker lifecycle failed',1,true))
assert(aw.restart('worker').retries_used==0 and attempts==4)
change(SC_UNPAUSED)
local late=fire(1,'frames',true)
assert(aw.stop('worker').status=='stopped')
late()
assert(attempts==4 and stops==4)
assert(aw.unregister('worker'))

-- A failing service holds managed consumers. Independent services keep running.
local broken=true
aw.register('bad_start',{version='1.0.0',lifecycle={start=function()
    if broken then error('broken') end
end,stop=function() error('stop error') end}})
declare('waiter',{bad_start='*'})
assert(aw.lifecycle().failed==1 and status('waiter').status=='blocked' and status('bad_start').stop_error)
assert(aw.lifecycle().running==2)
broken=false
assert(aw.restart('bad_start').status=='running')
pop('+waiter')
assert(aw.unregister('bad_start') and aw.unregister('waiter'))
pop('-waiter')
local retry={version='1.0.0',lifecycle={start=function() error('fail') end,retries=1}}
aw.register('late',retry)
local old_retry=fire(120,'ticks',true)
assert(aw.stop('late').status=='stopped')
old_retry()
assert(status('late').attempts==1)
aw.restart('late')
old_retry=fire(120,'ticks',true)
local from_world=assert(load('aw.register(...)','@mods/save/scripts_modactive/example.lua','t',{aw=aw}))
from_world('world_only',{version='1.0.0',lifecycle={start=noop}})
assert(aw.check('world_only'))
local session=aw.lifecycle().session
local first=handles.z
loaded=false
change(SC_MAP_UNLOADED)
change(SC_WORLD_UNLOADED)
pop('-a,-z')
assert(not next(timers) and not aw.check('world_only') and aw.lifecycle().waiting==3)
loaded=true
change(SC_MAP_LOADED)
pop('+z,+a')
old_retry()
assert(status('late').attempts==1 and status('late').retries_used==1)
assert(not pcall(first.clear,first) and aw.lifecycle().session==session+1)
fire(120,'ticks')
assert(status('late').status=='failed' and status('late').attempts==2)
loaded=false
change(SC_WORLD_UNLOADED)
pop('-a,-z')
assert(not next(timers))
-- A mod can explain an early startup exit without creating a client.
assert(aw.AVAILABILITY_API==1 and aw.HANDOFF_API==1)
local offline={version='1.1.0',unavailable='Unsupported host build'}
aw.register('provider',offline)
declare('dependent',{provider='*'})
aw.register('extra',{version='1.0.0',optional={provider='*'}})
aw.register('alternative',{version='1.0.0',conflicts={provider='*'}})
assert(not aw.check('provider') and not aw.check('dependent'))
assert(aw.check('extra') and aw.check('alternative'))
assert(aw.diagnostics('provider').issues[1].code=='unavailable')
local issue=aw.diagnostics('dependent').issues[1]
assert(issue.cause_code=='unavailable' and issue.cause:find('Unsupported host'))
script('anvilweave','doctor','provider')
assert(table.concat(output,' '):find('Unsupported host'))
local ok,reason=pcall(script,'anvilweave','doctor','unknown')
assert(not ok and reason:find('startup logs'))
for _,bad in ipairs{'',false,{},'  ','bad\nline',string.rep('x',513)} do
    assert(not pcall(aw.register,'invalid',{version='1.0.0',unavailable=bad}))
end
assert(not pcall(aw.register,'invalid',{version='1.0.0',unavailable='off',exclusive={'pose'}}))
assert(aw.unregister('invalid') and aw.unregister('alternative'))
loaded=true
change(SC_MAP_LOADED)
pop('+z,+a')
assert(not pcall(aw.mod,'provider') and not handles.dependent)
declare('provider')
pop('+provider,+dependent')
assert(handles.provider:claim('pose',1))
aw.register('provider',offline)
pop('-dependent,-provider')
assert(#aw.claims()==0 and not aw.check('dependent'))
loaded=false
change(SC_WORLD_UNLOADED)
pop('-a,-z')
assert(not next(timers))
print('PASS lifecycle dependency order, partial cleanup, retry limits, command controls and map isolation')
