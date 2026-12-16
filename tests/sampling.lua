-- Shared rule work, phased polling and opt-in timing with a simulated fortress.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,units,errors,output={},{},{},{}
local world={frame_counter=0}
local timer,loaded,reads=nil,true,0
local function add(id)
    units[id]={id=id,hist_figure_id=id+10,job={},actions={},status={},pos={x=id,y=0,z=0}}
end
for i=1,143 do add(i) end
df={global={world=world},unit_action_type={Move=0,Job=6,JobRecover=15}}
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d)return d end},printerr=function(s)errors[#errors+1]=s end,
    units={getCitizens=function()
        reads=reads+1
        return units
    end},
    timeout=function(n,kind,f)
        assert(kind=='ticks')
        timer={n=n,fn=f}
        return timer
    end,
    timeout_active=function(id) if timer==id then timer=nil end end}
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(x)output[#output+1]=x end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local function advance(n,tick)
    local next=assert(timer)
    assert(next.n==n,'expected '..n..', got '..next.n)
    timer=nil
    world.frame_counter=tick or world.frame_counter+n
    next.fn()
    assert(#errors==0,errors[1])
end
local aw=reqscript('anvilweave')
local a,b=aw.mod('alpha'),aw.mod('beta')
local function stats(owner)
    return assert(aw.triggerStats(owner or 'alpha')[1])
end
assert(aw.SAMPLING_API==1)
for _,bad in ipairs{{spread=1,moving=false},{unit=1,spread=true,working=false},{spread=true}} do
    assert(not pcall(a.trigger,a,'bad',bad,print))
end
assert(not timer)
local one,two={},{}
local function save(out)
    return function(e)
        assert(e.tick==world.frame_counter and not out[e.unit_id])
        out[e.unit_id]=e.tick
        e.unit_id=-1
    end
end
a:trigger('ready',{moving=false,working=false,spread=true},save(one))
b:trigger('later',{working=false,moving=false,spread=true,hold=30},save(two))
assert(aw.behavior().interval==6 and stats().parts==5 and stats().population==143)
local before=reads
for i=1,5 do
    advance(6)
    local r=stats()
    assert(r.cost.checked==143*i//5 and r.cost.checked==r.cost.evaluated and r.cost.timed==0)
    assert(r.matched==143 and r.waiting+r.latched==143)
    assert(r.cost.checked==stats('beta').cost.reused and stats('beta').cost.evaluated==0)
end
assert(reads==before+5 and stats().fired==143 and stats('beta').fired==29)
for i=1,5 do advance(6) end
for i=1,143 do assert(one[i] and two[i]==(one[i]==30 and 30 or one[i]+30)) end
assert(stats('beta').fired==143 and stats('beta').cost.reused==286)
-- Rebalance only at a cycle boundary. No ghost matches for departed units.
for i=33,143 do units[i]=nil end
advance(6)
assert(stats().matched==32 and stats().parts==5)
for i=1,4 do advance(6) end
assert(stats().parts==1 and aw.behavior().interval==30)
for i=33,66 do add(i);one[i],two[i]=nil,nil end
-- Newly arrived IDs enter the next roster.
advance(30)
assert(stats().parts==3 and aw.behavior().interval==6)
for i=1,5 do advance(6) end
assert(stats().matched==66 and stats().fired==177 and one[66])
a:clear();b:clear();assert(not timer)
-- Verify timing and advice without depending on the host clock resolution.
local original,t=os.clock,0
os.clock=function()t=t+0.004;return t end
a:trigger('plain',{moving=false},function()end)
b:trigger('later',{moving=false,hold=300},function()end)
assert(aw.behavior().interval==30)
aw.profile('start')
advance(30)
local r=stats()
assert(r.advice:find('spread=true',1,true) and r.cost.timed==1 and r.cost.slow==1)
assert(r.cost.peak_ms>=3 and stats('beta').cost.reused==66)
local report=aw.performance('alpha')
assert(#report.triggers==1 and report.triggers[1].cost.timed==1 and report.calls==66)
report.triggers[1].cost.checked=-1
assert(stats().cost.checked==66)
local catalog=reqscript('internal/anvilweave/catalog')
local page=catalog.content({id='triggers'},'alpha')
assert(page[1].state=='WARNING' and page[1].detail:find('spread=true',1,true))
load_script('anvilweave','performance','alpha')
assert(table.concat(output,' '):find('[Rule] alpha/plain',1,true))
aw.profile('stop')
advance(30)
assert(stats().cost.timed==1 and stats().cost.batches==2)
aw.profile('reset')
assert(stats().cost.checked==0 and not stats().advice and stats().latched==66)
advance(30)
assert(stats().cost.timed==0 and stats().fired==66 and stats('beta').cost.reused==66)
os.clock=original
a:clear();b:clear()
-- Two registrations with different retained partners cannot borrow one
-- another's answers, even when the actor + rule description is identical.
local seen={}
units[2].pos.x=4
world.frame_counter=world.frame_counter+1
local rule={unit=1,near={radius=4},hold=60}
a:trigger('first',rule,function(e)seen.a=e.partner_id end) -- nearest is 3
units[2].pos.x=1
advance(30)
b:trigger('second',rule,function(e)seen.b=e.partner_id end)
advance(30);advance(30)
assert(seen.a==3 and seen.b==2 and stats('beta').cost.reused==0)
a:clear();b:clear()
-- Reusing the boolean condition does not share cooldown or callback data.
local short,long=0,0
a:trigger('still',{unit=1,moving=false,cooldown=60},function(e)
    short=short+1
    e.key='mutated'
end)
b:trigger('still',{unit=1,moving=false,cooldown=120},function(e)
    assert(e.key=='still')
    long=long+1
end)
advance(30)
units[1].actions={{type=0}}
advance(30)
units[1].actions={}
advance(30)
assert(short==2 and long==1 and stats('beta').cooling==1)
advance(30);advance(30)
assert(short==2 and long==2 and stats('beta').cost.reused==5)
a:clear();b:clear()
-- A late sampler covers overdue parts once. Rewind discards old plans.
local fired=0
local function inc() fired=fired+1 end
a:trigger('spread',{spread=true,moving=false},inc)
advance(6,world.frame_counter+31)
assert(fired==66 and stats().cost.checked==66)
advance(6,1)
assert(stats().cost.checked==0 and stats().fired==0 and stats().waiting==66)
for i=1,5 do advance(6) end
assert(fired==132 and stats().fired==66)
a:trigger('spread',{working=true},inc)
assert(aw.behavior().interval==30)
a:trigger('other',{spread=true,alone=1},inc)
assert(aw.behavior().interval==6 and a:untrigger('other') and aw.behavior().interval==30)
a:clear()
assert(not timer)
-- Adding and removing an opt-in rule between normal polls must not
-- postpone the previously armed deadline.
local due=world.frame_counter+30
local delivered
a:trigger('plain',{unit=1,moving=false},function(e)delivered=e.tick end)
world.frame_counter=world.frame_counter+7
b:trigger('extra',{spread=true,working=true},inc)
advance(5)
b:untrigger('extra')
advance(6);advance(12)
assert(delivered==due and timer.n==30)
a:clear()
a:trigger('spread',{spread=true,moving=false},inc)
local stale=timer.fn
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not timer)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(#aw.triggerStats()==0 and not timer and fired==132)
print('AnvilWeave shared checks, spread scheduling, population changes, timing and diagnostics passed')
