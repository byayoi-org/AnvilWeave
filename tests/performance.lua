-- Deterministic clocks for nested dispatch, failure retention and map lifetime.
local loaded,ms,reads = false,0,0
local modules,output,errors = {},{},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s) errors[#errors+1]=s end,persistent={getSiteData=function(_,d) return d end}}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        os={clock=function() reads=reads+1;return ms/1000 end},
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local function page(id) return catalog.content({id='performance'},id) end
assert(#page()==0 and not pcall(aw.performance))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(aw.performance,'bad/id'))
assert(not pcall(script,'anvilweave','performance','mod','extra'))
local a,b,c=aw.mod('alpha'),aw.mod('beta'),aw.mod('gamma')
local function fail(key,reason)
    c:provide(key,function() error(reason,0) end)
    assert(not a:call('gamma',key))
    assert(not a:call('gamma',key)) -- removed on failure, no second error
end
fail('broken','previous')
fail('broken','new\nnot included')
local r=aw.performance()
assert(reads==0 and not r.active and r.calls==0 and r.errors==0 and #errors==2)
assert(#r.failures==1 and r.failures[1].count==2 and r.failures[1].message=='new')
assert(page('gamma')[2].state=='BLOCKED' and #aw.performance('alpha').failures==0)
r.failures[1].count=-1
assert(aw.performance().failures[1].count==2)
fail('unprintable',setmetatable({},{__tostring=function() error('format') end}))
assert(aw.performance().failures[1].message=='unprintable callback error')
fail('long',string.rep('a',1000))
assert(#aw.performance().failures[1].message==320)
for i=1,35 do fail('e'..i,'error') end
fail('e7','again')
r=aw.performance()
assert(#r.failures==32 and r.failures[1].count==2 and r.failures[32].label=='service/e4')
assert(not aw.profile('reset') and #aw.performance().failures==0)

-- Inclusive costs: 21, 17, 10. Exclusive costs: 4, 7, 10.
aw.profile('start')
c:provide('inner',function()
    assert(aw.performance().calls==0)
    ms=ms+10
    return false
end)
b:listen('alpha','event','work',function()
    ms=ms+2
    local ok,v=b:call('gamma','inner')
    assert(ok and v==false)
    ms=ms+5
end)
a:on('map.paused','start',function()
    ms=ms+1
    assert(a:emit('event')==1)
    ms=ms+3
end)
dfhack.onStateChange.anvilweave(SC_PAUSED)
local active,legacy=aw.profile()
r=aw.performance()
assert(active and legacy[1].owner=='alpha' and legacy[1].total_ms==21 and legacy[1].self_ms==4)
assert(legacy[2].total_ms==17 and r.self_ms==21 and r.calls==3 and r.errors==0)
assert(r.slow_ms==10 and r.slow==1 and r.self_max_ms==10)
assert(r.owners[1].owner=='gamma' and r.owners[2].self_ms==7 and r.owners[3].self_ms==4)
assert(r.callbacks[1].label=='service/inner' and r.callbacks[2].slow==0)
assert(page()[2].owner=='gamma' and page()[2].action=='Inspect')
assert(page('beta')[2].title=='listen/alpha/event/work')
r.owners[1].self_ms=-1
r.callbacks[1].owner='edited'
assert(aw.performance().callbacks[1].owner=='gamma' and aw.performance('gamma').self_ms==10)
assert(aw.performance('unknown').calls==0)
script('anvilweave','performance','beta')
assert(output[#output]:find('beta/listen/alpha/event/work',1,true))
fail('broken','failure')
r=aw.performance('gamma')
assert(r.calls==2 and r.errors==1 and #r.failures==1)
aw.profile('stop')
local n=reads
fail('broken','also while off')
r=aw.performance('gamma')
assert(reads==n and r.calls==2 and r.errors==1 and r.failures[1].count==2)
script('anvilweave','performance')
assert(output[#output]:find('[ERROR x2] gamma/service/broken',1,true))

-- Reset inside a timed call. Its return and error belong to the old sample.
aw.profile('start')
c:provide('reset',function()
    aw.profile('reset')
    ms=ms+30
    error('old sample')
end)
assert(not a:call('gamma','reset'))
r=aw.performance()
assert(r.active and r.calls==0 and #r.failures==0)
for i=1,515 do
    c:provide('f'..i,function() ms=ms+1 end)
    assert(a:call('gamma','f'..i))
end
r=aw.performance()
assert(r.overflow and #r.callbacks==513 and r.calls==515 and #r.owners==2)
assert(aw.performance('gamma').calls==512 and aw.performance('*').calls==3)
fail('last','gone')
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not pcall(aw.performance))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
r=aw.performance()
assert(not r.active and not r.overflow and r.calls==0 and #r.failures==0)

-- One shared poll. A five ms scan calls two listeners that take four
-- and six ms. Only its own time should count towards the slow threshold.
local timer,broken
local unit={id=1,job={},actions={},pos={x=1,y=1,z=0}}
df={global={world={frame_counter=0}},unit_action_type={}}
dfhack.units={getCitizens=function()
    if broken then error('simulated census failure') end
    ms=ms+5
    return {unit}
end}
dfhack.timeout=function(delay,kind,fn)
    assert(not timer and delay==3 and kind=='ticks')
    timer=fn
    return 1
end
dfhack.timeout_active=function(id,fn) assert(id==1 and not fn);timer=nil end
local function poll()
    local fn=timer
    timer=nil
    unit.pos.x=unit.pos.x+1
    df.global.world.frame_counter=df.global.world.frame_counter+3
    fn()
end
local first,second=aw.mod('first'),aw.mod('second')
first:on('unit.move.step','one',function() ms=ms+4 end)
second:on('unit.move.step','two',function() ms=ms+6 end)
ms=0
local initial=reads
poll()
assert(reads==initial and aw.performance().calls==0)
aw.profile('start')
poll()
local core=aw.performance('anvilweave')
local row=core.callbacks[1]
assert(core.calls==1 and core.self_ms==5 and core.slow==0)
assert(row.label=='behavior.sample' and row.total_ms==15 and aw.performance().self_ms==15)
assert(page('anvilweave')[2].detail:find('Shared citizen poll',1,true))
broken=true
poll()
core=aw.performance('anvilweave')
assert(core.errors==1 and core.failures[1].label=='behavior.sample' and timer)
assert(page('anvilweave')[2].detail:find('retries automatically',1,true))
broken=false
poll() -- Re-establish the baseline without replaying moves across a failed poll.
assert(aw.performance('first').calls==1)
poll()
assert(aw.performance('first').calls==2 and aw.performance('anvilweave').calls==4)
first:clear()
second:clear()
assert(not timer)
print('AnvilWeave nested self time, slow calls, recent errors and map isolation passed')
