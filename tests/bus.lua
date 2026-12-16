-- Run from the project root with Lua 5.3.
local module = setmetatable({dfhack_flags={module=true}}, {__index=_G})
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/bus.lua','t',module))()
local errors = {}
local function invoke(entry, ...)
    local ok, result = xpcall(entry.fn, debug.traceback, ...)
    if not ok then errors[#errors+1] = entry.owner.id..'/'..entry.label end
    return ok, result
end
local function name(s)
    assert(type(s)=='string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'))
    return s
end
local bus = module.new(name, invoke)
local src, a, b = {id='source'}, {id='a'}, {id='b'}
local function rejects(fn, ...)
    assert(not pcall(fn,...), 'expected invalid input to be rejected')
end
local function emit(client, topic, data, success, failures)
    local ok, bad = bus:emit(client,topic,data)
    assert(ok==success and bad==failures, ('unexpected delivery counts %d/%d'):format(ok,bad))
end
local function request(client, owner, service, data)
    local ok, value = bus:call(client,owner,service,data)
    assert(ok,value)
    return value
end
local function fail() error('deliberate callback error') end

-- Listener IDs are local to the subscriber, publisher and topic.
local original = {worker={id=42}, list={false,1,2}}
local seen = {}
bus:listen(b,'source','done','same',function(data, from)
    assert(from=='source' and data.worker.id==42 and not data.list[1])
    seen[#seen+1] = 'b'
end)
bus:listen(a,'source','done','same',fail)
bus:listen(a,'source','done','same',function(data, from)
    assert(from=='source' and data~=original and data.worker~=original.worker)
    data.worker.id, data.list[1] = 20, true
    seen[#seen+1] = 'a'
end)
bus:listen(a,'source','done','z',function()
    -- The emitter may share its own input variable with a listener.
    original.worker.id = 99
    seen[#seen+1] = 'z'
end)
bus:listen(b,'a','done','same',function(data, from)
    assert(from=='a' and data==false)
    seen[#seen+1] = 'other'
end)
emit(src,'done',original,3,0)
assert(original.worker.id==99 and not original.list[1])
emit(a,'done',false,1,0)
emit(b,'done',nil,0,0)
assert(table.concat(seen,',')=='a,z,b,other' and #errors==0)
assert(bus:unlisten(a,'source','done','same') and not bus:unlisten(a,'source','done','same'))
assert(table.concat(bus:labels(b),',')=='listen/a/done/same,listen/source/done/same')
bus:clear(a)
bus:clear(b)

-- Removed and replaced listeners are skipped. New registrations wait for the
-- next delivery. A failing listener cannot remove its own replacement.
local n = 0
bus:listen(a,'source','swap','first',function(data)
    assert(data==nil)
    bus:listen(a,'source','swap','first',function() n=n+1 end)
    bus:listen(b,'source','swap','other',function() n=n+10 end)
    bus:unlisten(a,'source','swap','last')
    fail()
end)
bus:listen(a,'source','swap','last',fail)
bus:listen(b,'source','swap','other',fail)
bus:listen(b,'source','swap','tail',function() n=n+100 end)
emit(src,'swap',nil,1,1)
assert(n==100 and errors[1]=='a/listen/source/swap/first')
emit(src,'swap',nil,3,0)
assert(n==211 and #errors==1)
bus:clear(a)
bus:clear(b)
bus:listen(a,'source','only','bad',fail)
emit(src,'only',nil,0,1)
emit(src,'only',nil,0,0)
assert(#bus:labels(a)==0 and #errors==2)

-- Requests, replies and exposed labels do not alias provider-owned tables.
local reply = {values={10,20}}
bus:provide(a,'query',function(data, from)
    assert(from=='b' and data.list[1]==false)
    data.list[1] = true
    return reply, 'ignored'
end)
bus:provide(b,'query',function() return false end)
local result = request(b,'a','query',original)
result.values[1] = -1
assert(not original.list[1] and reply.values[1]==10)
assert(request(a,'b','query')==false)
bus:provide(b,'query',function() end)
assert(request(a,'b','query')==nil)
local labels = bus:labels(a)
assert(labels[1]=='service/query')
labels[1]='changed'
assert(bus:labels(a)[1]=='service/query')
assert(bus:withdraw(b,'query') and not bus:withdraw(b,'query'))
local ok, reason = bus:call(a,'b','query')
assert(not ok and reason:find('unavailable'))

-- Invalid input fails before invoking any callback or overwriting a binding.
rejects(bus.listen,bus,b,'a/b','done','key',fail)
rejects(bus.unlisten,bus,b,'a','done','?')
rejects(bus.emit,bus,a,'bad/topic')
rejects(bus.call,bus,b,'','query')
rejects(bus.provide,bus,a,'query',true)
rejects(bus.withdraw,bus,b,'/')
bus:listen(b,'a','valid','key',function() n=n+1 end)
rejects(bus.listen,bus,b,'a','valid','key',false)
local cycle = {}
cycle.self = cycle
local deep, expanded = {}, {}
for _=1,33 do deep={deep} end
for _=1,14 do expanded={expanded,expanded} end
for _, invalid in ipairs({fail, 0/0, math.huge, -math.huge, cycle, deep, expanded,
        setmetatable({}, {__metatable=false}), {x=1,2}, {[0]=1}, {[2]=2}, {[false]=1}}) do
    rejects(bus.emit,bus,a,'valid',invalid)
    rejects(bus.call,bus,b,'a','query',invalid)
end
emit(a,'valid',{},1,0)
assert(n==212 and #errors==2 and request(b,'a','query',original).values[1]==10)

-- A bad response is a provider error. An exception after replacing a service
-- must not remove the replacement.
bus:provide(a,'query',function() return cycle end)
ok, reason = bus:call(b,'a','query')
assert(not ok and reason:find('failed') and errors[3]=='a/service/query')
assert(not bus:withdraw(a,'query'))
bus:provide(a,'query',function()
    bus:provide(a,'query',function() return 'ok' end)
    fail()
end)
assert(not bus:call(b,'a','query'))
assert(request(b,'a','query')=='ok' and #errors==4)

-- Events and services may have identical names. Reject a return to an active
-- address without disabling the listener or provider.
bus:listen(b,'a','loop','key',function()
    assert(request(b,'a','loop')=='rejected')
end)
bus:provide(a,'loop',function()
    local success, failures, why = bus:emit(a,'loop')
    assert(success==0 and failures==1 and why:find('recursive'))
    local good, err = bus:call(b,'a','loop')
    assert(not good and err:find('recursive'))
    return 'rejected'
end)
emit(a,'loop',nil,1,0)
emit(a,'loop',nil,1,0)
assert(#errors==4)

-- Finite depth alone would still allow a wide relay tree. Check both limits
-- and verify that a later independent request gets a fresh budget.
for i=1,17 do
    bus:provide(b,'depth'..i,function()
        local good, value = bus:call(a,'b','depth'..(i+1))
        if not good then assert(i==16 and value:find('nesting')) end
        return value
    end)
end
assert(request(a,'b','depth1'):find('nesting'))
local calls = 0
bus:provide(a,'count',function() calls = calls+1 end)
bus:listen(a,'b','burst','key',function()
    for i=1,4096 do
        local good, err = bus:call(b,'a','count')
        if not good then assert(i==4096 and err:find('limit')) end
    end
end)
emit(b,'burst',nil,1,0)
assert(calls==4095 and #errors==4)
request(b,'a','count')
assert(calls==4096)

-- Clearing an owner retires its services and listeners only. Another
-- client may subscribe before the publisher starts, or survive its restart.
bus:clear(a)
assert(not bus:call(b,'a','count') and #bus:labels(a)==0)
emit(a,'valid',nil,1,0)
assert(n==213)
bus:clear(b)
assert(#bus:labels(b)==0 and #errors==4)
emit(a,'valid',nil,0,0)

-- The public runtime must preserve return values with profiling on and off,
-- release only the blocked client, and retire all bindings across saves.
local loaded, modules, messages = false, {}, {}
SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4
dfhack = {
    onStateChange={}, isMapLoaded=function() return loaded end,
    world={isFortressMode=function() return true end},
    printerr=function(msg) messages[#messages+1]=msg end,
}
function reqscript(key)
    if not modules[key] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key] = env
    end
    return modules[key]
end
local aw = reqscript('anvilweave')
local runtime = reqscript('internal/anvilweave/runtime')
aw.register('provider',{version='1.0.0'})
loaded = true
local p, q = aw.mod('provider'), aw.mod('consumer')
p:provide('toggle',function(x) return x end)
q:listen('provider','done','notify',function(data, from)
    assert(data==false and from=='provider')
end)
for _, action in ipairs({'stop','start'}) do
    runtime.profile(action)
    local good, value = q:call('provider','toggle',false)
    assert(good and value==false)
    good, value = q:call('provider','toggle')
    assert(good and value==nil)
    local delivered, failed = p:emit('done',false)
    assert(delivered==1 and failed==0)
end
local _, profiled = runtime.profile('stop')
assert(#profiled==2 and #messages==0)
-- Identical listener keys and service names in separate clients are
-- independent. Removing one binding twice cannot remove the other.
local local_hits=0
p:listen('provider','done','notify',function() local_hits=local_hits+1 end)
q:provide('toggle',function() return 'consumer' end)
assert(p:emit('done',false)==2 and local_hits==1)
assert(p:unlisten('provider','done','notify'))
assert(not p:unlisten('provider','done','notify'))
assert(p:emit('done',false)==1 and local_hits==1)
assert(q:withdraw('toggle') and not q:withdraw('toggle'))
assert(not p:call('consumer','toggle'))
local answered,reply=q:call('provider','toggle',true)
assert(answered and reply==true)
aw.register('rival',{version='1.0.0',conflicts={provider='*'}})
assert(not q:call('provider','toggle'))
rejects(p.emit,p,'done',false)
assert(aw.unregister('rival'))
p = aw.mod('provider')
assert(p:emit('done',false)==1)
p:provide('toggle',fail)
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
rejects(q.listen,q,'provider','done','notify',fail)
assert(aw.mod('provider'):emit('done',false)==0)
assert(not aw.mod('consumer'):call('provider','toggle'))

-- A suspended sender may never resume. Independent callers can use the
-- same addresses immediately. A synchronous child still belongs to the
-- current call tree and cannot bypass the recursion guard.
local function suspend_routes()
    local producer,consumer=aw.mod('provider'),aw.mod('consumer')
    local function suspend()
        coroutine.yield('pending')
    end
    producer:provide('query',suspend)
    consumer:listen('provider','news','listener',suspend)
    local send=coroutine.create(function() producer:emit('news') end)
    local ask=coroutine.create(function() consumer:call('provider','query') end)
    for _,co in ipairs{send,ask} do
        local started,marker=coroutine.resume(co)
        assert(started and marker=='pending')
    end
    return send,ask
end
local old_send,old_ask=suspend_routes()
p,q=aw.mod('provider'),aw.mod('consumer')
local function bind_current()
    q:listen('provider','news','listener',function() end)
    p:provide('query',function()
        local child=coroutine.create(function() return q:call('provider','query') end)
        local ran,success,why=coroutine.resume(child)
        assert(ran and not success and why:find('recursive'))
        return 42
    end)
    assert(p:emit('news')==1)
    local answered,answer=q:call('provider','query')
    assert(answered and answer==42)
end
bind_current()
local prior_p,prior_q=p,q
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
p,q=aw.mod('provider'),aw.mod('consumer')
bind_current()
rejects(prior_p.withdraw,prior_p,'query')
rejects(prior_q.unlisten,prior_q,'provider','news','listener')
assert(p:emit('news')==1 and q:call('provider','query'))
local new_send,new_ask=suspend_routes()
for _,co in ipairs{old_ask,new_send,old_send,new_ask} do
    assert(coroutine.resume(co) and coroutine.status(co)=='dead')
    bind_current()
end
print('AnvilWeave bus tests passed')
