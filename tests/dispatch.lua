-- Deterministic tick and wall clocks. Exercise the public interface and the
-- actual message bus, including listeners that modify the queue mid-pump.
local world={frame_counter=0}
local clock,timer,loaded,errors=0,nil,true,{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready()return loaded end
df={global={world=world}}
dfhack={isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},onStateChange={},
    persistent={getSiteData=function(_,d)return d end},printerr=function(msg)errors[#errors+1]=msg end,
    timeout=function(n,unit,fn)
        assert(n==1 and unit=='ticks' and not timer)
        timer=fn
        return fn
    end,timeout_active=function(old)assert(old==timer);timer=nil end}
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({os={clock=function()return clock/1000 end},dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local function step(n)
    local run=assert(timer)
    timer=nil
    world.frame_counter=world.frame_counter+(n or 1)
    run()
end
local aw=reqscript('anvilweave')
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b,c=aw.mod('alpha'),aw.mod('beta'),aw.mod('charlie')
local function last(owner)
    local rows=aw.dispatchStats(owner).recent
    return rows[#rows]
end
local seen={}
local function collect(data,sender)
    seen[#seen+1]=sender..'/'..data.n
end
b:listen('alpha','msg','one',function(v)v.n=100 end)
c:listen('alpha','msg','two',collect)
c:listen('beta','msg','one',collect)
local x={n=1}
assert(a:post('msg',x,{key='k',priority=0})=='queued')
x.n=100
assert(b:post('msg',{n=2},{key='k',priority=2})=='queued')
a:post('msg',{n=3},{priority=3})
a:post('msg',{n=4},{priority=1,ttl=1})
assert(#seen==0 and #aw.dispatchStats('alpha').pending==3)
step()
assert(table.concat(seen,',')=='alpha/4,alpha/3,beta/2,alpha/1')
assert(not timer and last().outcome=='delivered' and last().reason=='oldest')
assert(a:emit('msg',{n=5})==2 and seen[5]=='alpha/5')
a:post('msg',{n=6},{key='r',ttl=3})
assert(a:post('msg',{n=7},{key='r',priority=2})=='merged')
a:post('msg',{n=8},{key='q',mode='first'})
assert(a:post('msg',{n=9},{key='q',mode='first'})=='duplicate')
local total
b:listen('alpha','sum','add',function(n)total=n end)
for i=1,3 do a:post('sum',i,{key='value',mode='sum'}) end
assert(#aw.dispatchStats().pending==3)
step()
assert(total==6 and seen[6]=='alpha/7' and seen[7]=='alpha/8')
local cyclic={};cyclic.bad=cyclic
assert(not pcall(a.post,a,'msg',cyclic))
for _,o in ipairs{{key='x',mode='sum'},{priority=4},{priority=-1},{ttl=0},{ttl=0.5},
    {key='bad/name'},{key='x',mode='other'},{mode='first'},{noise=true}} do
    assert(not pcall(a.post,a,'msg',{},o))
end
assert(not timer)
a:post('sum',math.maxinteger,{mode='sum',key='overflow'})
assert(not pcall(a.post,a,'sum',1,{mode='sum',key='overflow'}))
assert(not b:cancelPost('sum','overflow') and a:cancelPost('sum','overflow') and not timer)
a:post('msg',{n=10},{ttl=2,key='age'})
world.frame_counter=world.frame_counter+1
a:post('msg',{n=11},{ttl=99,key='age'})
step(2)
assert(last().outcome=='expired' and last().age==3 and #seen==7)
a:post('nobody',{})
step()
assert(last().outcome=='unhandled')
b:listen('alpha','broken','bad',function()error('expected')end)
c:listen('alpha','broken','ok',function()a:post('msg',{n=12})end)
a:post('broken',{})
step()
assert(last().outcome=='partial' and #errors==1 and #seen==7)
step()
assert(seen[8]=='alpha/12')
b:listen('alpha','slow','cost',function()clock=clock+3 end)
for i=1,4 do a:post('slow',i) end
step()
assert(#aw.dispatchStats().pending==3)
for i=1,3 do step() end
-- Constant high-priority traffic cannot starve the oldest low-priority event.
local low=false
b:listen('alpha','fair','mark',function(n) if n=='low' then low=true end end)
a:post('fair','low',{priority=0})
for i=1,30 do a:post('fair','high',{priority=3}) end
step()
assert(low and #aw.dispatchStats().pending==23)
a:clear()
assert(not timer and last().reason=='clear')
local owners={a,b,c,aw.mod('delta')}
for _,client in ipairs(owners) do
    for i=1,64 do assert(client:post('full',i)) end
end
local ok,why=a:post('full',1)
assert(not ok and why=='owner_full')
ok,why=aw.mod('more'):post('full',1)
assert(not ok and why=='queue_full')
local stale=timer
for _,client in ipairs(owners) do client:clear() end
assert(not timer)
a:post('rewind',1)
step(-1)
assert(last().reason=='clock_rewind')
local rows={{age=90,ttl=100,priority=1},{age=80,ttl=85,priority=3}}
assert(a:pickEvent(rows,1,10)==2 and a:pickEvent(rows,4,10)==1)
assert(a:pickEvent({{age=10,ttl=10},{age=3,ttl=2}},1,1)==1)
assert(not a:pickEvent({{age=11,ttl=10}},1,1))
assert(not pcall(a.pickEvent,a,{{age=-1,ttl=10}},1,0))
a:recordEvent('practice','expired',{age_ms=60001,key='p12',reason='deadline',blocked='cooldown_pair'})
a:recordEvent('practice','delivered',{age_ms=8000,pending=3})
for i=1,200 do b:recordEvent('other','delivered',{age_ms=i}) end
local s=aw.dispatchStats('alpha')
local t=s.topics[#s.topics]
assert(#s.recent==0 and #aw.dispatchStats().recent==128)
assert(t.counts.expired==1 and t.last_drop.blocked=='cooldown_pair' and t.last.outcome=='delivered')
t.counts.expired=99;t.last_drop.reason='forged'
local items,heading=reqscript('internal/anvilweave/catalog').event_items('alpha')
assert(heading:find('AW 0  Reported 3') and items[1].detail:find('pending  3'))
assert(items[1].title=='practice' and items[1].detail:find('deadline') and items[1].detail:find('expired 1'))
a:post('gone',1)
local old=timer
loaded=false;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true;dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale();old()
assert(not timer and not pcall(a.post,a,'lost',{}) and #aw.dispatchStats().topics==0)
print('Event scheduling, merge, deadline, fairness, diagnostics, isolation and map teardown passed')
