local modules,timers,errors,output={},{},{},{}
local loaded,clock,reads=true,0,0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local world={frame_counter=0}
local units={}
local function citizen(id)
    local list=setmetatable({[0]={id=0,need_level=2,focus_level=-40,deity_id=-1},
        {id=1,need_level=1,focus_level=300,deity_id=-1}},{__len=function(t)return rawlen(t)+1 end})
    local u={id=id,hist_figure_id=id+10,pos={x=10,y=10,z=1},job={},actions={},
        counters2={hunger_timer=9,thirst_timer=11,sleepiness_timer=21,exhaustion=5},
        status={current_soul={personality={stress=-50,needs=list}}}}
    units[id]=u
    return u,list
end
local u,list=citizen(0)
local v=citizen(1)
v.status={}
df={global={world=world},unit_action_type={Move=0,Job=6,JobRecover=15},unit={find=function(id)return units[id] end},
    need_type={[0]='Socialize',[1]='MakeMerry',Socialize=0,MakeMerry=1}}
local function ready()return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d)return d end},printerr=function(s)errors[#errors+1]=s end,
    units={getStressCategory=function()return 3 end,getCitizens=function()
        reads=reads+1
        local out={}
        for _,x in pairs(units)do out[#out+1]=x end
        return out
    end},timeout=function(delay,kind,fn)
        clock=clock+1;timers[clock]={delay,fn};return clock
    end,timeout_active=function(i)timers[i]=nil end}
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
local function advance(delay,tick)
    local id,t=next(timers)
    assert(t and t[1]==delay and not next(timers,id))
    timers[id]=nil;world.frame_counter=tick or world.frame_counter+delay;t[2]()
end
local aw=reqscript('anvilweave')
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
-- Exercise public rules against the same sampler as movement and need watches.
df.global.cur_year,df.global.cur_year_tick=10,1200
df.job_type={[0]='PrepareMeal',PrepareMeal=0,attrs={[0]={type=1}}}
df.job_type_class={[1]='Manufacture'}
df.job_skill={[0]='COOK',COOK=0,_last_item=0,attrs={[0]={caption='Cook'}}}
df.skill_rating={_last_item=0,attrs={[0]={caption='Dabbling',xp_threshold=500}}}
dfhack.units.getEffectiveSkill=function()return 0 end
dfhack.units.getExperience=function()return 0 end
local figures={}
df.historical_figure={find=function(id)return figures[id] end}
df.vague_relationship_type={[0]='none'}
local function person(x,level)
    local visual={}
    figures[x.hist_figure_id]={unit_id=x.id,histfig_links={},info={relationships={hf_visual=visual}}}
    x.status.current_soul=x.status.current_soul or {}
    x.status.current_soul.skills={{id=0,rating=level,experience=0,rusty=0}}
    return visual
end
local function likes(x)
    return {histfig_id=x.hist_figure_id,rank=0,core={love=60}}
end
local av,bv=person(u,9),person(v,1)
av[1],bv[1]=likes(v),likes(u)
local function rule(key)
    for _,r in ipairs(aw.triggerStats('alpha')) do if r.key==key then return r end end
end
assert(aw.TRIGGER_API==1 and #aw.triggerStats()==0 and not pcall(a.on,a,'unit.trigger','x',print))
for _,r in ipairs{{},{unit=0},{hold=1},{unit=77,working=true},{sleeping=1},{stress={}},
        {fatigue={min=20,max=5}},{stress={max=1.5}},{stress={min=0,bad=1}},{moving=true,hold=-1},
        {talking=false,cooldown=0/0},{bad=true},{near={}},{near={radius=1,near={}}},
        {near={radius=1,relation='friends'}},{near={radius=1},alone=2},{job='Cook'},
        {skill={name='bad',min=0}},{skill={name='COOK',min=-1}},{alone=32768},
        {near={radius=1,unit=0},unit=0},{stress_gain=2},{alone=0,stress_gain=0},
        setmetatable({moving=true},{})} do
    assert(not pcall(a.trigger,a,'bad',r,print))
end
assert(not next(timers) and #aw.triggerStats()==0 and not pcall(aw.triggerStats,'!'))
local seen,other={},{}
local r={unit=u,working=true,job='PrepareMeal',fatigue={min=20},stress={min=-50,max=0},
    talking=false,sleeping=false,hold=60,cooldown=150}
local function cook(x)
    x.job.current_job={id=x.id,job_type=0}
    x.actions={{type=6}}
end
cook(u)
a:trigger('break',r,function(e)seen[#seen+1]=e;e.unit_id=-1 end)
r.fatigue.min=500;r.working=false
b:trigger('break',{unit=0,working=true,hold=60},function(e)other[#other+1]=e end)
assert(not pcall(a.trigger,a,'break',{typo=true},print) and rule('break'))
assert(aw.behavior().interval==30 and #aw.triggerStats()==2 and #aw.triggerStats('beta')==1)
local initial=reads
advance(30);advance(30)
assert(reads==initial+2 and #seen==0 and rule('break').waiting==1)
advance(30)
assert(#seen==1 and #other==1 and other[1].unit_id==0)
assert(other[1].event=='unit.trigger' and other[1].duration==60 and other[1].since==30)
local snapshot=rule('break')
assert(snapshot.latched==1 and snapshot.last.unit_id==0 and snapshot.last.tick==90)
snapshot.last.tick=-1
assert(rule('break').last.tick==90)
u.counters2.sleepiness_timer=2
advance(30);assert(rule('break').matched==0)
u.counters2.sleepiness_timer=21
advance(30);advance(30);advance(30)
assert(#seen==1 and rule('break').cooling==1)
advance(30);assert(#seen==2 and #other==1 and rule('break').latched==1)
for i=1,6 do advance(30) end
assert(#seen==2 and #other==1)
load_script('anvilweave','triggers','alpha')
local log=table.concat(output,' ')
assert(log:find('alpha / break') and log:find('fatigue>=20') and not log:find('beta'))
assert(a:untrigger('break') and not a:untrigger('break') and b:isListening('unit.trigger','break'))
b:clear();assert(not next(timers))
-- Conditions that are already true at registration fire only on a later sample.
local count=0
a:trigger('stress',{stress={max=0}},function()count=count+1 end)
assert(count==0 and rule('stress').waiting==1)
advance(30);assert(count==1) -- missing stress on v does not count as zero
a:clear()
local z=citizen(2)
person(z,2)
v.pos.x=12;z.pos.x=12
cook(v);cook(z)
local pairs_seen={}
local function record(e)pairs_seen[#pairs_seen+1]=e end
a:trigger('lesson',{unit=0,working=true,skill={name='COOK',min=8},hold=60,
    near={radius=2,working=true,skill={name='COOK',max=2}}},record)
a:trigger('company',{unit=0,near={radius=2,relation='friend'}},record)
advance(30)
assert(#pairs_seen==1 and pairs_seen[1].key=='company' and pairs_seen[1].partner_id==1)
z.pos.x=10
advance(30);advance(30)
assert(#pairs_seen==2 and pairs_seen[2].partner_id==1 and pairs_seen[2].distance==2)
assert(pairs_seen[2].partner_histfig_id==11 and pairs_seen[2].duration==60)
v.pos.z=2;advance(30)
assert(rule('lesson').waiting==1 and rule('company').matched==0)
advance(30)
z.hist_figure_id=123
advance(30);assert(#pairs_seen==2)
advance(30);advance(30);assert(#pairs_seen==3 and pairs_seen[3].partner_histfig_id==123)
z.pos.x=20
a:trigger('alone',{unit=0,alone=2,hold=30},record)
advance(30);advance(30);assert(#pairs_seen==4 and pairs_seen[4].key=='alone')
v.pos.z=1;bv[1].core.love=0;advance(30)
assert(rule('company').matched==0 and rule('alone').matched==0)
bv[1].core.love=60;advance(30)
assert(rule('company').fired==2)
a:clear()
-- Missing citizens, clock rewind and recycled IDs must break continuity.
local gains={}
a:trigger('support',{unit=0,alone=1,stress_gain=10,hold=60},function(e)gains[#gains+1]=e end)
local mood=u.status.current_soul.personality
mood.stress=-30;advance(30)
assert(#gains==0)
v.pos.x=11;advance(30)
v.pos.x=12;advance(30)
mood.stress=-25;advance(30);advance(30)
assert(#gains==0 and rule('support').waiting==1)
mood.stress=-20;advance(30);advance(30)
assert(#gains==1 and gains[1].stress_gain==10 and gains[1].duration==90)
a:clear()
count=0
local function add()count=count+1 end
a:trigger('hold',{unit=0,working=true,hold=60},add)
advance(30);units[0]=nil;advance(30);units[0]=u;advance(30);advance(30)
assert(count==0);advance(30);assert(count==1)
advance(30,1);assert(count==1 and rule('hold').fired==0)
advance(30);advance(30);assert(count==2)
u.hist_figure_id=200;advance(30);advance(30);advance(30)
assert(count==2 and rule('hold').matched==0)
a:clear()
-- A fast subscriber changes sampler frequency but not the rule cadence.
a:on('unit.move.step','fast',function()end)
a:trigger('mixed',{unit=0,working=true},add)
for i=1,9 do advance(3) end
assert(count==2)
advance(3);assert(count==3)
a:clear()
-- Replacement and failure during delivery cannot run stale callbacks.
local calls={}
a:trigger('one',{moving=false},function(e)
    calls[#calls+1]=e.unit_id
    a:trigger('one',{moving=false,unit=1},add)
    b:untrigger('later')
end)
a:trigger('broken',{moving=false},function() error('expected rule failure') end)
b:trigger('later',{moving=false},function()error('should not run')end)
advance(30)
assert(#errors==1 and errors[1]:find('expected rule failure') and not rule('broken'))
assert(#calls==1 and calls[1]==0 and count==3 and #aw.triggerStats()==1)
advance(30);assert(count==4)
a:clear();assert(not next(timers))
a:trigger('end',{moving=false},add)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(timers) and not pcall(aw.triggerStats))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(#aw.triggerStats()==0 and not pcall(a.trigger,a,'old',{moving=false},add))
-- Exercise the shipped example against a controlled stress/skill pairing.
-- Load the real entry point and stop via its CLI, without inventing dialogue.
local function demo(cmd)
    local env=setmetatable({dfhack_flags={module=false},qerror=error},{__index=_G})
    assert(loadfile('examples/anvilweave-demo/scripts_modinstalled/anvilweave-demo.lua','t',env))(cmd)
end
dfhack.units.isActive=ready
dfhack.units.isCitizen=ready
units[2]=nil
u.hist_figure_id=10
v.pos.x=11
local first,second=person(u,8),person(v,1)
first[1],second[1]=likes(v),likes(u)
mood.stress=70000
local function exercise(kind)
    world.frame_counter=world.frame_counter+1
    demo('interactions')
    advance(30)
    local sessions=aw.interactions('anvilweave_demo').active
    assert(#sessions==1 and sessions[1].kind==kind and sessions[1].unit_id==0 and sessions[1].partner_id==1)
    demo('uninteract')
    assert(not next(timers) and #aw.interactions().active==0 and #aw.triggerStats()==0 and #errors==1)
end
exercise('comfort')
mood.stress=0
first[1],second[1]=nil,nil
exercise('lesson')
print('AnvilWeave trigger rules, partners, hold, cooldown, snapshots and cleanup passed')
