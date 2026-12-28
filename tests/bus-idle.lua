-- Unhandled messages still enforce the API contract. Empty and singleton
-- routes never sort, and an active delivery holds its original batch.
local loaded,modules,errors,sorts=false,{},{},0
SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4
dfhack={onStateChange={},isMapLoaded=function()return loaded end,
    world={isFortressMode=function()return true end},
    printerr=function(message)errors[#errors+1]=message end}
local measured=setmetatable({sort=function(list,less)
    sorts=sorts+1
    return table.sort(list,less)
end},{__index=table})
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        if key=='internal/anvilweave/bus' or key=='internal/anvilweave/runtime' then
            env.table=measured
        end
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
loaded=true
local a,b=aw.mod('a'),aw.mod('b')
local function pause() dfhack.onStateChange.anvilweave(SC_PAUSED) end
local cycle,expanded={},{}
cycle[1]=cycle
for _=1,12 do expanded={expanded,expanded} end
for _,bad in ipairs{cycle,expanded,{1,tag=true},{[2]=true},{1,{math.huge}},setmetatable({},{})} do
    assert(not pcall(a.emit,a,'missing',bad))
    assert(not pcall(a.call,a,'b','missing',bad))
end
local data={pos={x=1},flags={true,false}}
sorts=0
pause()
assert(a:emit('sample',data)==0)
assert(not a:call('b','missing',data))
local seen={}
local function record(s)seen[#seen+1]=s end
a:on('map.paused','first',function()record('P') end)
b:listen('a','sample','one',function(copy)
    assert(copy.pos.x==1 and copy.flags[2]==false)
    copy.pos.x=2
    record('B')
end)
pause()
assert(a:emit('sample',data)==1 and data.pos.x==1)
assert(sorts==0)
local swap=true
a:on('map.paused','first',function()
    record('A')
    if swap then
        swap=false
        b:on('map.paused','tail',function()record('T') end)
        pause()
    end
end)
b:on('map.paused','tail',function()error('stale')end)
a:listen('a','sample','two',function(copy)copy.pos.x=3;record('M') end)
for _=1,3 do
    pause()
    assert(a:emit('sample',data)==2)
end
assert(table.concat(seen)=='PBAATMBATMBATMB' and sorts==3)
assert(a:off('map.paused','first') and b:off('map.paused','tail'))
pause()
assert(sorts==3 and #errors==0)

-- Cross-coroutine nested deliveries debit the parent's remaining budget.
a:provide('count',function()return true,'ignored' end)
b:listen('a','burst','start',function()
    local child=coroutine.create(function()
        for _=1,4095 do assert(b:call('a','count')) end
    end)
    assert(coroutine.resume(child))
    local ok,why=b:call('a','count')
    assert(not ok and why:find('limit'))
end)
assert(a:emit('burst')==1 and b:call('a','count') and #errors==0)
print('Idle route validation, stable batches, reentrant replacement and shared callback budget passed')
