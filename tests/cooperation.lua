-- Public API tests for frame lifetime, switches, handoff and profiling.
local loaded, serial, clock = false, 0, 0
local modules, timers, errors = {}, {}, {}
SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
local function ready() return loaded end
dfhack = {
    onStateChange={}, isMapLoaded=ready, isSiteLoaded=ready, world={isFortressMode=ready},
    printerr=function(msg) errors[#errors+1]=msg end,
    persistent={getSiteData=function(_,default) return default end},
    timeout=function(delay, unit, fn)
        assert(delay>0 and (unit=='frames' or unit=='ticks'))
        serial = serial+1
        timers[serial] = {fn=fn, unit=unit, delay=delay}
        return serial
    end,
    timeout_active=function(id, target) assert(target==nil); timers[id]=nil end,
}
local function fire(id)
    local timer = assert(timers[id])
    timers[id] = nil
    timer.fn()
end
local function load_script(key, ...)
    local env = setmetatable({dfhack_flags={module=select('#',...)==0}, qerror=error,
        os={clock=function() return clock end}, print=function() end}, {__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or load_script(key)
    return modules[key]
end
local function rejects(fn,...) assert(not pcall(fn,...)) end
local aw=reqscript('anvilweave')
local rt=reqscript('internal/anvilweave/runtime')
local catalog=reqscript('internal/anvilweave/catalog')
local absent, why=aw.tryMod('alpha')
assert(not absent and why:find('fortress'))
rejects(aw.profile,'start')
rejects(aw.claims)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.tryMod('alpha'),aw.mod('beta')
assert(a==aw.mod('alpha') and not aw.tryMod('alpha',2))
local value, writes=false,0
local function define()
    a:feature('talk','Talk',function() return value end,function(client,target)
        assert(client==a)
        value,writes=target,writes+1
    end)
end
define()
b:feature('talk','Talk',function() error('reader unavailable') end,function() end)
local switches=catalog.content{id='features'}
assert(#switches==2 and switches[1].action=='Enable' and switches[2].state=='BLOCKED')
b:feature('talk','Talk',function()
    error(setmetatable({},{__tostring=function() error('bad formatter') end}))
end,function() end)
assert(rt.feature_list()[2].error=='unprintable feature error')
rt.set_feature(switches[1].feature,true)
assert(a:enabled('talk') and a:setEnabled('talk',true) and writes==1)
value=false
assert(not a:enabled('talk'))
load_script('anvilweave','feature','alpha','talk','on')
assert(value and writes==2)
rejects(load_script,'anvilweave','feature','alpha','talk','ON')
define()
rejects(rt.set_feature,switches[1].feature,false)
assert(value and writes==2)
rejects(a.setEnabled,a,'talk',1)
rejects(a.feature,a,'talk','',print,print)
b:feature('talk','Talk',function() return false end,function(c) c:setEnabled('talk',true) end)
rejects(b.setEnabled,b,'talk',true)
assert(not b:enabled('talk') and b:removeFeature('talk') and not b:removeFeature('talk'))
assert(not aw.profile())
rejects(aw.profile,'enable')
load_script('anvilweave','profile','start')
assert(aw.profile())
local count=0
a:after('same',1,'ticks',function() count=-100 end)
local old=serial
a:every('same',30,'frames',function()
    local _, partial=aw.profile()
    assert(#partial==count and (count==0 or partial[1].calls==count))
    clock=clock+0.125
    count=count+1
    if count==2 then a:cancel('same') end
end)
assert(not timers[old] and timers[serial].unit=='frames' and timers[serial].delay==30)
rejects(a.after,a,'same',0,'frames',print)
rejects(a.after,a,'same',2147483648,'frames',print)
fire(serial)
fire(serial)
assert(count==2 and not next(timers))
a:every('swap',1,'frames',function()
    a:after('swap',1,'ticks',function() count=count+10 end)
end)
fire(serial)
assert(timers[serial].unit=='ticks')
fire(serial)
assert(count==12 and not next(timers))
b:on('map.paused','oops',function() error(setmetatable({},{__tostring=function() error() end})) end)
assert(b:isListening('map.paused','oops'))
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(#errors==1 and not b:isListening('map.paused','oops'))
local active, rows=aw.profile('stop')
assert(not active and #rows==3 and rows[1].calls==2 and rows[1].total_ms==250 and rows[1].max_ms==125)
assert(rows[3].owner=='beta' and rows[3].errors==1)
rows[1].calls=0
assert(select(2,aw.profile())[1].calls==2)
assert(#catalog.content{id='runtime'}==5)
assert(#select(2,aw.profile('reset'))==0)
aw.profile('start')
for i=1,520 do
    b:after('k'..i,1,'frames',function() end)
    fire(serial)
end
rows=select(2,aw.profile())
assert(#rows==513 and rows[1].owner=='*' and rows[1].calls==8)
local losses, waiter_losses = {}, 0
local function on_lost(resource, next_id, reason)
    losses[#losses+1]=resource..'/'..(next_id or '-')..'/'..reason
end
local function waiter_lost() waiter_losses=waiter_losses+1 end
assert(a:claim('pose',10,on_lost) and not b:claim('pose',1,on_lost))
assert(b:holder('pose')=='alpha' and aw.claims()[1].waiting==1)
aw.register('alpha',{version='1.0.0'})
aw.register('rival',{version='1.0.0',conflicts={alpha='*'}})
assert(not aw.tryMod('alpha') and b:owns('pose') and #rt.feature_list()==0)
assert(#losses==1 and losses[1]=='pose/beta/cleared')
rejects(a.claim,a,'pose',20)
assert(aw.unregister('rival'))
a=aw.mod('alpha')
assert(a:claim('pose',20,on_lost))
assert(#losses==2 and losses[2]=='pose/alpha/preempted')
define()
a:clear()
assert(b:owns('pose') and #rt.feature_list()==0)
assert(#losses==3 and losses[3]=='pose/beta/cleared')

-- A nested clear or registration is rejected before detaching the existing
-- controls, timers or registrations. Failed preemption leaves no waiter.
define()
assert(a:claim('aux',1,function()
    rejects(a.clear,a)
    rejects(aw.register,'intruder',{version='1.0.0',conflicts={alpha='*'}})
    rejects(aw.unregister,'alpha')
    a:claim('pose',2)
end))
local held, owner, reason=b:claim('aux',2)
assert(not held and owner=='alpha' and reason:find('onLost'))
assert(aw.check('alpha') and not aw.check('intruder') and a:enabled('talk'))
assert(not b:release('aux') and b:owns('pose'))
local before=#errors
assert(a:release('aux') and #errors==before+1 and not a:holder('aux'))

-- Invalidate two clients together. Do not notify the blocked waiter or
-- advertise it as the successor while processing the first revocation.
aw.register('dependent',{version='1.0.0',requires={alpha='*'}})
local dependent=aw.mod('dependent')
assert(a:claim('batch',30,on_lost))
assert(not dependent:claim('batch',20,waiter_lost))
assert(not b:claim('batch',10))
aw.register('rival',{version='1.0.0',conflicts={alpha='*'}})
assert(#losses==4 and losses[4]=='batch/beta/cleared' and waiter_losses==0)
assert(b:owns('batch') and b:release('batch'))
assert(aw.unregister('rival'))
a=aw.mod('alpha')
assert(not a:claim('pose',0,waiter_lost))
b:every('linger',1,'frames',function() count=-500 end)
local stale=timers[serial].fn
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
assert(#losses==5 and losses[5]=='pose/-/cleared' and waiter_losses==0)
assert(not next(timers))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(count==12 and not aw.profile() and #select(2,aw.profile())==0 and #aw.claims()==0)
rejects(b.owns,b,'pose')
assert(not aw.mod('beta'):owns('pose'))
print('AnvilWeave frame, feature, session and profiling tests passed')
