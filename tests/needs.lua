-- Zero-based DF vectors, two mods, clock rollback, mixed polling intervals.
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
local n=a:needs(u)
assert(n.unit_id==0 and n.histfig_id==10 and n.tick==0 and n.stress==-50 and n.stress_category==3)
assert(n.hunger==9 and n.thirst==11 and n.fatigue==21 and n.exhaustion==5)
assert(n.social==40 and n.entertainment==0 and #n.entries==2 and n.entries[1].index==0)
n.entries[1].focus_level=0;n.hunger=100
assert(b:need(0,'social')==40 and b:needs(u).entries[1].focus_level==-40 and b:need(u,'hunger')==9)
assert(not b:need(v,'stress') and not b:needs(v).entries and not b:need(99,'fatigue'))
assert(not a:needs(99) and reads==1 and not next(timers))
load_script('anvilweave','needs','0')
assert(table.concat(output,' '):find('Socialize') and not next(timers))
assert(not pcall(a.on,a,'unit.need','test',print) and not pcall(a.need,a,u,'unknown'))
for _,opts in ipairs{{unit=55},{reset=10},{reset=11},{other=true},{reset=0.2}} do
    assert(not pcall(a.watchNeed,a,'x','hunger',10,print,opts))
end
assert(not pcall(a.watchNeed,a,'x','bad',2,print) and not pcall(a.watchNeed,a,'x','stress',0/0,print))
local seen={}
a:watchNeed('test','hunger',10,function(e)e.value=-1 end)
b:watchNeed('test','hunger',10,function(e)
    assert(e.tick>e.previous_tick and e.key=='test' and e.value>=0)
    seen[#seen+1]=e.event..e.unit_id
end,{reset=6})
local social={}
a:watchNeed('talk','social',50,function(e)social[#social+1]=e end,{unit=u})
local count=0
a:watchNeed('stress','stress',-10,function(e)count=count+1 end)
assert(aw.behavior().interval==30 and b:isListening('unit.need','test'))
advance(30)
assert(#seen==0 and reads==2)
u.counters2.hunger_timer=10;v.counters2.hunger_timer=11
list[0].focus_level=-50;u.status.current_soul.personality.stress=-10
advance(30)
assert(table.concat(seen,',')=='need.high0,need.high1' and count==1 and #social==1)
assert(social[1].previous_value==40 and social[1].value==50 and social[1].histfig_id==10)
u.counters2.hunger_timer=9
list[0].focus_level=-49
advance(30)
assert(#seen==2 and social[2].event=='need.recovered')
u.counters2.hunger_timer=6
v.hist_figure_id=88;v.counters2.hunger_timer=1
advance(30)
assert(#seen==3 and seen[3]=='need.recovered0')
list[2]=list[0];list[1].need_level=0
advance(30)
assert(not a:need(0,'social') and not a:need(0,'entertainment'))
list[2]=nil;list[0].focus_level=-60
advance(30)
assert(#social==2)
assert(a:need(0,'social')==60 and b:needs(0).entries[1].focus_level==-60)
units[0]=nil;advance(30)
units[0]=u;u.counters2.hunger_timer=12;advance(30)
assert(#seen==3)
u.counters2.hunger_timer=0;advance(30,0)
assert(#seen==3)
a:on('unit.move.step','move',function()end)
u.counters2.hunger_timer=10
for i=1,9 do advance(3) end
assert(#seen==3 and b:need(0,'hunger')==10)
advance(3)
assert(#seen==4)
local bad=0
a:watchNeed('test','thirst',12,function()bad=bad+1;error('isolated failure')end)
u.counters2.thirst_timer=13;v.counters2.thirst_timer=13
for i=1,10 do advance(3) end
assert(bad==1 and #errors==1 and not a:isListening('unit.need','test') and b:isListening('unit.need','test'))
assert(b:unwatchNeed('test'))
a:clear()
assert(not next(timers))
-- A second subscriber gets its own registration-time baseline. Removing
-- the first watcher inside its callback must stop the rest of that batch.
local calls,late=0,0
u.counters2.hunger_timer=0;v.counters2.hunger_timer=0
world.frame_counter=world.frame_counter+1
a:watchNeed('once','hunger',5,function(e)
    calls=calls+1
    assert(e.unit_id==0 and a:unwatchNeed('once'))
end)
world.frame_counter=world.frame_counter+5
u.counters2.hunger_timer=6
b:watchNeed('once','hunger',5,function(e)
    assert(e.event=='need.recovered' and e.unit_id==0)
    late=late+1
end,{unit=0})
v.counters2.hunger_timer=7
advance(30,world.frame_counter+25)
assert(calls==1 and late==0)
u.counters2.hunger_timer=4
advance(30)
assert(late==1)
u.hist_figure_id=300;u.counters2.hunger_timer=20
advance(30)
assert(late==1 and #errors==1 and b:unwatchNeed('once'))
-- The raw vector is bounded. Keep physical readings even without a bundle.
setmetatable(list,{__len=function()return 129 end})
world.frame_counter=world.frame_counter+1
local large=a:needs(0)
assert(large.hunger==20 and not large.entries and not large.social)
assert(not next(timers))
b:watchNeed('stale','stress',0,function()error('stale')end)
local expired=timers[clock][2]
loaded=false;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true;dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
expired()
assert(not next(timers) and not pcall(a.needs,a,0) and #errors==1)
print('Needs snapshots, thresholds, observer sharing and teardown passed')
