-- Isolate life-state inference and transition order from the DF runtime.
local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
env.reqscript=function(name)
    local module=setmetatable({},{__index=env})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',module))()
    return module
end
local frame={frame_counter=0}
local u={id=72,job={},pos={x=1,y=2,z=3},actions={},counters={unconscious=0}}
local citizens={u}
local timer
local types={'Eat','Drink','DrinkItem','Sleep','Rest','GetProvisions','GiveWater','Dig'}
types.attrs={}
for i=1,#types do types.attrs[i]={type=i==8 and 2 or 1} end
env.df={global={world=frame},job_type=types,job_type_class={'LifeSupport','Digging'},
    unit_action_type={Move=0,Job=6,JobRecover=15}}
env.dfhack={units={getCitizens=function() return citizens end},
    timeout=function(delay,unit,fn)
        assert(delay==6 and unit=='ticks' and not timer)
        timer=fn
        return 1
    end,timeout_active=function(id,fn) assert(id==1 and not fn);timer=nil end,printerr=error}
assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/behavior.lua','t',env))()
local records,listeners={},{}
local observer=env.new(function() return true end,function(event) return listeners[event] end,
    function(event,old,_,s) records[#records+1]=env.payload(event,old,s) end,
    function(entry) entry.fn(); return true end)
for event,group in pairs(env.events) do
    listeners[event]=group=='life' and {true} or {}
end

local function job(kind,ticks,action,asleep)
    u.job.current_job=kind and {id=200+kind,job_type=kind,completion_timer=ticks}
    u.counters.unconscious=asleep or 0
    u.actions=action and {{type=action}} or {}
end
local function check(state,expected)
    frame.frame_counter=frame.frame_counter+6
    local f=timer
    timer=nil
    f()
    local s=observer:state(72)
    assert(s and s.life==state)
    for _,label in ipairs{'drinking','eating','sleeping','resting'} do
        assert(observer:matches(72,label)==(state==label))
        assert(#observer:list(label)==(state==label and 1 or 0))
    end
    if state then assert(s.activity==state and s.assigned and not s.working and not s.moving) end
    local actual={}
    for i,r in ipairs(records) do
        assert(r.unit_id==72 and r.source=='sample' and r.tick==frame.frame_counter)
        actual[i]=r.event:sub(6)
    end
    assert(table.concat(actual,',')==expected,table.concat(actual,','))
    local got=records
    records={}
    return got
end
job(1,50,6)
observer:sync(listeners)
check('eating','')
job(1,20)
check('eating','')
job(3,-1,0)
local stop=check(nil,'eat.stop')[1]
assert(stop.job=='Eat' and stop.job_id==201 and stop.life=='eating')
job(3,120,0)
check(nil,'')
job(3,115,6)
check('drinking','drink.start')
job(3,110)
check('drinking','')
job(2,350,6)
local change=check('drinking','drink.stop,drink.start')
assert(change[1].job=='DrinkItem' and change[2].job=='Drink')
job(2,0)
check(nil,'drink.stop')
job(4,-1,nil,2)
check(nil,'')
job(4,1,nil,0)
check(nil,'')
job(4,1,nil,2)
check('sleeping','sleep.start')
job(5,25,nil,0)
local rest=check('resting','sleep.stop,rest.start')
assert(rest[1].life=='sleeping' and rest[2].previous_life=='sleeping')
job(5,0)
check(nil,'rest.stop')
job(6,30,6)
check(nil,'')
job(7,30,6)
check(nil,'')
job(8,30,6)
check(nil,'')
assert(observer:state(72).working)
job(1,25,6)
check('eating','eat.start')
citizens={}
frame.frame_counter=frame.frame_counter+6
local f=timer
timer=nil
f()
assert(#records==0 and not observer:state(72))
citizens={u}
check('eating','')
job(nil)
check(nil,'eat.stop')
assert(not pcall(observer.list,observer,'idle'))
observer:shutdown()
assert(not timer and not observer:status().tick)
print('AnvilWeave eating, drinking, sleeping and resting transitions passed')
