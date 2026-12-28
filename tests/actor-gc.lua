-- Poll recycling is private. Retained results and old baselines must not change.
local modules,timer={},nil
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local u={id=1,hist_figure_id=101,pos={x=4,y=2,z=1},counters2={hunger_timer=23},
    job={current_job={id=9,job_type=3,completion_timer=4}},actions={{type=7,id=22,
    data={talk={activity_id=-1,activity_event_idx=-1,choice=4}}}}}
local feeling={year=40,year_tick=9,flags={},type=1,thought=1,subthought=0}
local soul={personality={stress=45,emotions={feeling}}}
u.status={current_soul=soul}
local group={event_id=11,flags={},getType=function() return 2 end,
    participants={units={1,2},free_units={},histfigs={},free_histfigs={}}}
local other=setmetatable({getType=function() return 1 end},{
    __index=function() error('read unrelated event fields') end})
local world={frame_counter=0,activities={all={{id=4,events={other,group}}}}}
df={global={world=world,cur_year=40,cur_year_tick=10},unit={find=function() return u end},
    activity_event_type={Conversation=1,Socialize=2},emotion_type={'JOY'},unit_thought_type={'Talk'},
    job_type={[3]='Eat',[4]='Mine',attrs={[4]={type=7}}},job_type_class={[7]='Digging'},
    talk_choice_type={[4]='Greet'},unit_action_type={Talk=7,Move=0,Job=6,JobRecover=15}}
dfhack={units={getCitizens=function() return {u} end,getStressCategory=function() return 3 end},
    timeout=function(delay,unit,fn)
        assert(delay==3 and unit=='ticks')
        timer=fn
        return fn
    end,timeout_active=function() timer=nil end}
local behavior=reqscript('internal/anvilweave/behavior')
local social=reqscript('internal/anvilweave/social')
local stress,records=social.stress,{}
social.stress=function(s,...)
    records[s]=true
    stress(s,...)
end
local batches,events={},{}
for name in pairs(behavior.events) do batches[name]={} end
for _,name in ipairs{'unit.move.step','unit.eat.stop','unit.emotion.new'} do batches[name]={true} end
local sampler
sampler=behavior.new(function() return true end,function(name) return batches[name] end,
    function(name,old,_,s,detail)
        assert(sampler:state(1).tick==s.tick)
        events[#events+1]=behavior.payload(name,old,s,detail)
    end,function(poll) poll.fn();return true end)
local function step()
    world.frame_counter=world.frame_counter+3
    df.global.cur_year_tick=df.global.cur_year_tick+3
    timer()
end
sampler:sync(batches)
local saved=sampler:state(1)
assert(saved.life=='eating' and saved.talking and saved.socializing and sampler:need(1,'hunger')==23)
assert(sampler:emotion(1).year_tick==9)
u.pos.x=5
u.job.current_job=nil
group.flags.dismissed=true
u.actions={}
step()
assert(events[1].event=='unit.eat.stop' and events[2].event=='unit.move.step')
assert(sampler:state(1).direction=='E')
u.hist_figure_id=202
u.status.current_soul=nil
u.counters2.hunger_timer=71
step()
local empty=sampler:state(1)
assert(not empty.job_id and not empty.life and not empty.moving and not empty.direction)
assert(not empty.talking and not empty.socializing and not empty.stress and not empty.stress_category)
assert(sampler:need(1,'hunger')==71 and not sampler:emotion(1))
u.status.current_soul=soul
u.job.current_job={id=10,job_type=4}
u.actions={{type=6}}
step()
assert(sampler:state(1).working)
u.job.current_job=nil
u.actions={}
feeling.year_tick=df.global.cur_year_tick+1
local ancient=setmetatable({year=39},{__index=function() error('journal read obsolete emotion fields') end})
soul.personality.emotions={ancient,feeling}
step()
-- An explicit latestEmotion query may still need historical entries.
ancient.year_tick=-1
assert(events[3].event=='unit.emotion.new' and sampler:emotion(1).year_tick==feeling.year_tick)
u.job.current_job={id=99,job_type=4}
for i=1,8 do step() end
assert(not sampler:state(1).working and #events==3)
local count=0
for _ in pairs(records) do count=count+1 end
assert(count==2 and sampler:status().samples==12)
assert(saved.tick==0 and saved.job_id==9 and saved.position.x==4 and saved.social_groups[1].participant_ids[2]==2)
assert(events[2].from.x==4 and events[2].to.x==5)
world.frame_counter=0
u.pos.x=21
assert(sampler:state(1).position.x==21 and not sampler:state(1).moving)
local stale=timer
sampler:shutdown()
stale()
assert(not timer and sampler:status().samples==0)
print('Citizen record reuse, lazy fields, callbacks and reset passed')
