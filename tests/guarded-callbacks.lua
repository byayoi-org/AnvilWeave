-- A coroutine must never park a lifecycle, resource or storage guard.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,errors,site={},{},nil
local function ready() return site~=nil end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(msg) errors[#errors+1]=msg end,persistent={
        getSiteData=function(k) return site[k] end,
        saveSiteData=function(k,v) site[k]=v end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')

local function change(s)
    site=s
    dfhack.onStateChange.anvilweave(s and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function run(fn)
    local thread=coroutine.create(fn)
    local ok,result=coroutine.resume(thread)
    assert(ok,result)
    assert(coroutine.status(thread)=='dead','callback suspended caller')
end
local function row() return aw.lifecycle('slow').mods[1] end
local stale,stop,attempts
local path='anvilweave.settings/warehouse'
local a,b={[path]={version=1,values={target=3}}},{}
change(a)
attempts=0
run(function()
    aw.register('slow',{version='1.0.0',lifecycle={
        start=function(m)
            attempts=attempts+1
            if attempts==1 then
                stale=m
                m:shareData('snapshot','old')
                coroutine.yield('parked')
                m:set('where','escaped')
            elseif attempts==2 then return false,'declined' end
        end,
        stop=function(ctx)
            if stop then coroutine.yield(ctx.id) end
        end}})
end)
assert(row().status=='failed' and row().last_error:find('synchronously'))
assert(not pcall(stale.set,stale,'where','escaped'))
run(function() aw.restart('slow') end)
assert(row().status=='failed' and row().last_error:find('declined'))
run(function() aw.restart('slow') end)
assert(row().status=='running')
stop=true
run(function() aw.stop('slow') end)
assert(row().status=='stopped' and row().stop_error:find('synchronously'))
stop=false

local migrate=true
aw.register('warehouse',{version='1.0.0',configVersion=2,config={goal={default=9}},
    migrations={[2]=function(v)
        if migrate then coroutine.yield('parked') end
        return {goal=v.target}
    end},
    records={ledger={version=1,validate=function() coroutine.yield('parked') end}}})
local function reject(fn,...)
    local ok,reason=pcall(fn,...)
    assert(not ok and tostring(reason):find('synchronously'),tostring(reason))
end
local client=aw.mod('warehouse')
run(function()
    reject(client.previewConfig,client)
    reject(client.set,client,'ledger',1)
    assert(a[path].version==1 and not a['anvilweave/warehouse/ledger'])
    aw.register('other',{version='1.0.0'})
    aw.mod('other'):set('still_writable',1)
    migrate=false
    assert(client:previewConfig().goal==3 and a[path].version==1)
end)
for i=1,100 do
    change(nil)
    change(i%2==1 and b or a)
    assert(not pcall(client.set,client,'forbidden',i))
    client=aw.mod('warehouse')
    assert(row().status=='running' and client:previewConfig().goal==(site==b and 9 or 3))
    local other=aw.mod('other')
    other:set('tick',i)
    assert(other:get('tick')==i and not site['anvilweave/slow/where'])
end
assert(not b[path] and a[path].version==1 and #errors==3)
print('Synchronous lifecycle, migration, validator and 100 alternating loads passed')

-- A parked onLost used to prevent both registration and SC_MAP_UNLOADED.
-- The next map could then receive writes from the previous client's handle.
local function park() coroutine.yield('parked') end
local alpha,beta=aw.mod('alpha'),aw.mod('beta')
assert(alpha:claim('focus',1,park))
run(function()
    local held,owner,why=beta:claim('focus',2)
    assert(not held and owner=='alpha' and why:find('synchronously'))
end)
assert(alpha:owns('focus') and not beta:release('focus'))
aw.register('third',{version='1.0.0'})
run(function() change(nil) end)
change(b)
assert(#aw.claims()==0 and not pcall(alpha.set,alpha,'leak',9876))
assert(not b['anvilweave/alpha/leak'])
assert(aw.mod('third'):claim('focus',1))
print('PASS yielding onLost veto, mandatory cleanup, registration and old handle isolation')
