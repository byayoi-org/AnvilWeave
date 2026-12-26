-- Invoked by regions.lua with its two-owner host.
local map,driver,client,frame,move,home,tile,bytes,reject,check=...
local a,b=client('a'),client('b')
local function item(x,i)
    local t=tile(x,36,2,i)
    t.id=9
    return t
end
local x,mode=35,'move'
assert(a:onDelta(function(v)
    assert(v.z==2)
    v.z=-1
    reject('drawing',b:composition{})
    if mode=='bad' then return {item(42,1),item(43,2)},{} end
    if mode=='pause' then return end
    if mode=='fail' then error('provider') end
    if mode=='delete' then return {},{9} end
    return {item(x,3)},{}
end))
assert(b:setTiles{item(35,4)})
check(bytes(35,36,3)..bytes(35,36,4,1))
assert(a:composition{group='units'})
assert(b:composition{group='units',priority=5})
check(bytes(35,36,4,1))
assert(a:status().suppressed==1 and a:status().visible==0)
local report=map.conflicts()
assert(#report==1 and report[1].winner=='b' and report[1].loser=='a' and report[1].count==1)
report[1].count=100
assert(map.conflicts()[1].count==1)
check('',function(f) f.rects={{11,11,1,1}} end)
assert(#map.conflicts()==0 and a:status().suppressed==0)
assert(a:composition{group='units',priority=5})
check(bytes(35,36,3))
x=44
check(bytes(44,36,3)..bytes(35,36,4,1))
assert(a:status().retained==1 and #map.conflicts()==0)
mode='bad'
check(bytes(35,36,4,1))
assert(a:status().error=='duplicate_id')
mode='fail'
check(bytes(35,36,4,1))
assert(a:status().error=='callback_failed')
mode='pause'
check(bytes(44,36,3)..bytes(35,36,4,1))
assert(not a:status().error)
mode='delete'
check(bytes(35,36,4,1))
assert(a:onDelta(nil))
assert(not a:status().dynamic)
assert(b:stop() and a:composition{})
local epoch,calls,boom={},0,false
local function stamp(r)
    if boom and r.x1==32 then error('private') end
    return epoch[r.x1] or 0
end
local function marks(r)
    calls=calls+1
    return {tile(r.x1,r.y1,r.z,epoch[r.x1] or 0)}
end
local function pair(i,j) return bytes(32,32,i)..bytes(48,32,j) end
for _,opts in ipairs{{watch=0},{watch='unknown'},{watch={}},{watch=stamp,checks_per_frame=0},
        {checks_per_frame=1},{budget_us=49},{budget_us=20001},{budget_us=0/0}} do
    reject('argument',a:onRegion(marks,opts))
end
reject('unsupported_clock',a:onRegion(marks,{budget_us=900}))
assert(a:onRegion(marks,{watch=stamp,prefetch=0,checks_per_frame=2}))
check(pair(0,0))
epoch[32]=2
check(pair(2,0))
assert(calls==3 and a:status().updates==1)
boom=true
check(bytes(48,32,0))
assert(a:status().error=='watch_failed')
boom=false
check(pair(2,0))
assert(not a:status().error)
reject('argument',a:invalidateArea(8,0,7,0,2))
assert(a:invalidateArea(0,0,2147483647,2147483647,1)==0)
assert(a:invalidateArea(47,32,48,32,2)==2)
assert(a:invalidateArea(47,32,48,32,2)==0)
check(pair(2,0))
-- A prefetched bucket may change offscreen. Incoming cached buckets must
-- stay blank until the revision check, even on later queue slices.
assert(a:onRegion(marks,{watch=stamp,loads_per_frame=1,prefetch=1,max_regions=32}))
for i=1,15 do frame() end
epoch[64]=3
move(56,25,2)
check(bytes(64,32,3))
check(bytes(64,32,3)..bytes(80,32,0))
epoch[48]=4
home()
check(bytes(32,32,2))
check(pair(2,4))
assert(a:status().updates==2)
-- Simulated monotonic clock. First a slow callback, then cheap requests.
local now,cost=0,780
driver.clock_us=function()return tostring(now) end
local function timed(r) now=now+cost;return marks(r) end
local opts={budget_us=500,prefetch=1,loads_per_frame=4,max_regions=32}
assert(a:onRegion(timed,opts))
frame()
local st=a:status()
assert(st.region_loads==1 and st.deferred==1 and st.overruns==1 and st.spent_us==780)
cost=10
frame()
assert(a:status().quota==1)
for i=1,15 do frame() end
assert(a:status().pending==0 and a:status().quota>=2)
assert(a:invalidateRegions())
frame()
assert(a:status().region_loads>13)
-- A single non-preemptible callback may consume the shared slot. The
-- deferred peer must not project the previous layer and must take next turn.
b=client('b')
cost=2600
assert(a:onRegion(timed,opts) and b:onRegion(timed,opts))
for i=1,8 do
    assert(a:invalidateRegions() and b:invalidateRegions())
    frame()
    local x,y=a:status(),b:status()
    assert(x.region_loads+y.region_loads==i)
    assert(math.abs(x.region_loads-y.region_loads)<=1)
    assert((x.granted_us==0)~=(y.granted_us==0))
    assert(x.visible+y.visible==1)
end
assert(a:stop() and b:stop())
print('PASS dynamic deltas, conflict restoration, watched cache, budget recovery and rotating grants')