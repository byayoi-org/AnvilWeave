-- Real runtime, deterministic citizens and conversation records.
local modules,timers,errors={}, {},{}
local serial,lookups,loaded=0,0,false
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local function feeling(t,kind)
    return {year=40,year_tick=t,type=kind or 1,thought=1,subthought=9,
        flags={},strength=41,severity=4}
end
local function citizen(id)
    return {id=id,hist_figure_id=id+100,pos={x=4,y=2,z=1},job={},actions={},
        status={current_soul={personality={stress=200,emotions={feeling(96),feeling(8)}}}}}
end
local u,v=citizen(1),citizen(2)
local citizens={u,v}
local function event(kind,id)
    return {event_id=id,flags={},getType=function() return kind end}
end
local chat,group=event(1,7),event(2,11)
chat.participants={{unit_id=1},{unit_id=2}}
chat.spec_flag={monologue=false}
group.participants={units={1},free_units={1},histfigs={101},free_histfigs={}}
local activity={id=19,events={chat,group}}
local world={frame_counter=0,activities={all={activity}}}
local function find(id)
    lookups=lookups+1
    for _,c in ipairs(citizens) do if c.id==id then return c end end
end
df={global={world=world,cur_year=40,cur_year_tick=100},unit={find=find},
    historical_figure={find=function(h) if h>=101 then return {unit_id=h-100} end end},
    activity_event_type={Conversation=1,Socialize=2},activity_entry={find=function(id)
        if id==19 then return activity end end},
    talk_choice_type={[4]='Greet'},unit_action_type={Talk=7,Move=0,Job=6,JobRecover=15},
    emotion_type={'JOY','SADNESS'},unit_thought_type={'Talk'}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    units={getCitizens=function() return citizens end,
        getStressCategory=function(c) return c.status.current_soul.personality.stress>=500 and 2 or 3 end},
    timeout=function(delay,unit,fn)
        assert(unit=='ticks' and (delay==3 or delay==6))
        serial=serial+1
        timers[serial]={delay=delay,fn=fn}
        return serial
    end,timeout_active=function(id,fn) assert(not fn);timers[id]=nil end,
    printerr=function(msg) errors[#errors+1]=msg end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('first'),aw.mod('second')
local p=u.status.current_soul.personality
local got={}
local function tick()
    local id,t=next(timers)
    assert(t and not next(timers,id))
    timers[id]=nil
    world.frame_counter=world.frame_counter+t.delay
    df.global.cur_year_tick=df.global.cur_year_tick+t.delay
    t.fn()
    assert(#errors==0,errors[1])
end
local function expect(want)
    local names={}
    for _,e in ipairs(got) do
        assert(e.tick==world.frame_counter and e.previous_tick<e.tick and e.source=='sample')
        names[#names+1]=e.event:sub(6)
    end
    local actual=table.concat(names,',')
    assert(want==actual,'expected '..want..' got '..actual)
    local result=got
    got={}
    return result
end
local function record(e) if e.unit_id==1 then got[#got+1]=e end end
local function speak(id,target,hf)
    local t={activity_id=19,activity_event_idx=7,target_unit=target,target_hf=hf,choice=4}
    u.actions={{type=0},{type=7,id=id,data={talk=t}}}
end
local stress,level=a:stress(u)
assert(stress==200 and level==3 and not a:isSocializing(u))
assert(not a:isTalking(99) and not a:latestEmotion(99))
local last=a:latestEmotion(1)
assert(last.year_tick==96 and last.emotion=='JOY')
last.thought='bad'
assert(b:latestEmotion(1).thought=='Talk' and not next(timers))
for name in pairs(reqscript('internal/anvilweave/social').events) do b:on(name,'watch',record) end
a:on('unit.social.start','bad',function(e) e.participant_ids[1]=99 end)
a:on('unit.emotion.new','bad',function(e) e.emotion='bad' end)
assert(aw.behavior().interval==3 and aw.behavior().emotions)
tick()
expect('') -- old history and a one-person roster
group.participants.free_histfigs={102,101}
speak(20,-1,102)
tick()
local first=expect('talk.start,social.start')
assert(first[1].mode=='direct' and first[1].target_id==2 and first[1].choice=='Greet')
assert(table.concat(first[2].participant_ids)== '12')
local s=a:unitState(u)
assert(s.moving and s.talking and s.socializing and #a:unitsWithState('socializing')==2)
-- Scalar queries never clone talk/group arrays, even in a crowded tavern.
local social=reqscript('internal/anvilweave/social')
local snapshot=social.snapshot
social.snapshot=function() error('unexpected deep copy') end
assert(b:isMoving(u) and not a:isWorking(u))
assert(not a:isSleeping(u) and not a:isDrinking(u) and not a:isResting(u) and not a:isEating(u))
assert(b:isTalking(u) and b:isSocializing(2))
assert(not b:isSocializing(77) and not a:isMoving(77) and not b:stress(77))
local value,rank=a:stress(1)
assert(value==s.stress and rank==s.stress_category and not pcall(b.stress,b,-1))
social.snapshot=snapshot
assert(#a:unitsWithState('talking')==1 and b:isTalking(u) and b:isSocializing(2))
s.talks[1].target_id=88
s.social_groups[1].participant_ids[1]=99
assert(b:unitState(1).talks[1].target_id==2 and b:unitState(1).social_groups[1].participant_ids[1]==1)
group.participants.free_units={2,1}
tick()
expect('')
group.participants.free_units={1,2,900}
chat.spec_flag.monologue=true
speak(21,2,102)
tick()
local more=expect('talk.stop,talk.start,social.change')
assert(more[1].action_id==20 and more[2].mode=='monologue' and not more[2].target_id)
assert(#more[3].participant_ids==3 and #more[3].previous_participant_ids==2)
chat.spec_flag.monologue=false
group.flags.dismissed=true
speak(22,2,101)
tick()
local mismatch=expect('talk.stop,talk.start,social.stop')
assert(not mismatch[2].target_id and mismatch[2].mode=='conversation')
chat.flags.dismissed=true
speak(23,2,102)
tick()
assert(expect('talk.stop,talk.start')[2].mode=='unknown')
u.actions={}
tick()
expect('talk.stop')
p.stress=600
tick()
local change=expect('stress.change,stress.category')
assert(change[1].delta==400 and change[2].stress_category==2 and change[1].previous_stress_category==3)
p.stress=590
tick()
assert(expect('stress.change')[1].delta==-10)

local now=df.global.cur_year_tick
local memory=feeling(now+2)
memory.flags.remembered_longterm=true
p.emotions={feeling(now+3,2),feeling(now+1),memory,feeling(-1),feeling(9)}
tick()
local fresh=expect('emotion.new,emotion.new')
assert(fresh[1].emotion=='JOY' and fresh[2].emotion=='SADNESS' and fresh[2].year_tick==now+3)
p.emotions[1].strength=0
tick()
expect('')
table.insert(p.emotions,1,feeling(now+3,2))
tick()
expect('emotion.new')
table.insert(p.emotions,1,feeling(now+10))
tick()
expect('emotion.new')
assert(a:latestEmotion(u).year_tick==now+10)
local saved=u.status.current_soul
u.status.current_soul=nil
tick()
expect('')
assert(a:stress(1)==nil and not a:latestEmotion(1))
u.status.current_soul=saved
tick()
expect('')
citizens={v}
tick()
expect('')
speak(25,-1,-1)
citizens={v,u}
tick()
expect('')
a:clear()
b:clear()
assert(not next(timers) and not aw.behavior().emotions)
-- History is bounded to eight citizens per pass and fanout uses one scan.
citizens={}
world.frame_counter=world.frame_counter+1
for i=1,17 do citizens[i]=citizen(i) end
local deliveries=0
local function count() deliveries=deliveries+1 end
a:on('unit.emotion.new','watch',count)
b:on('unit.emotion.new','watch',count)
assert(aw.behavior().interval==6)
for _,c in ipairs(citizens) do
    c.status.current_soul.personality.emotions={feeling(df.global.cur_year_tick+1)}
end
lookups=0
tick();assert(lookups==8 and deliveries==16)
local late=0
b:on('unit.emotion.new','late',function() late=late+1 end)
tick();assert(lookups==16 and deliveries==32)
tick();assert(lookups==17 and deliveries==34)
assert(late==0)
citizens[1].status.current_soul.personality.emotions={feeling(df.global.cur_year_tick+1)}
tick();assert(late==1 and deliveries==36)
-- Continue across a year boundary. The newest record can be at index 1,
-- with an earlier timestamp and recalled emotions later in the vector.
local after=feeling(2)
after.year=41
local recalled=feeling(1)
recalled.year=41
recalled.flags.remembered_reflected_on=true
local lastYear=feeling(403199)
citizens[9].status.current_soul.personality.emotions={after,recalled,lastYear}
df.global.cur_year,df.global.cur_year_tick=41,0
tick()
assert(late==3 and deliveries==40)
assert(b:latestEmotion(9).year==41 and a:latestEmotion(9).year_tick==2)
-- Cancel only history polling. Ordinary stress listeners stay active.
b:on('unit.stress.change','keep',function() end)
a:off('unit.emotion.new','watch')
b:off('unit.emotion.new','watch')
b:off('unit.emotion.new','late')
local before=lookups
tick()
assert(not aw.behavior().emotions and lookups==before and aw.behavior().active)
a:on('unit.emotion.new','watch',count)
tick();tick();tick()
assert(deliveries==40)
local stale=timers[serial].fn
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(not aw.behavior().active and not aw.behavior().emotions and not next(timers))
assert(not pcall(a.latestEmotion,a,1))
assert(not pcall(a.isMoving,a,1) and not pcall(a.stress,a,1))
print('AnvilWeave talk attribution, group membership, stress and bounded emotion scans passed')
