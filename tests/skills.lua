-- Simulated map and DFHack calls. No executable game required.
local world={frame_counter=0}
local function enum(...)
    local e={attrs={},_last_item=select('#',...)-1}
    for i,v in ipairs{...} do e[i-1]=v;e[v]=i-1;e.attrs[i-1]={caption=v} end
    return e
end
local function skill(id,n,x,r)
    return {id=id,rating=n,experience=x,rusty=r or 0}
end
local units={}
local function unit(id,...)
    local u={id=id,hist_figure_id=id+10,profession=0,profession2=1,custom_profession='Baker',
        pos={x=id,y=10,z=1},status={current_soul={skills={...}}},job={},actions={}}
    units[id]=u
    return u
end
local u=unit(1,skill(0,3,8,2),skill(1,29,1500))
local v=unit(2,skill(0,2,2))
local no=unit(3);no.status={}
unit(4,skill(0,5,0)).child=true
unit(5,skill(0,9,0)).invalid=true
unit(6,skill(0,2,2))
unit(7,skill(0,2,2)).profession=1
df={global={world=world},unit={find=function(id)return units[id]end},unit_action_type={Move=0,Job=6,JobRecover=15},
    profession=enum('COOK','MINER'),job_skill=enum('COOK','MINING','BREWING'),
    job_type=enum('PrepareMeal','Mixed','Unknown'),skill_rating=enum('Dabbling','Novice','Adequate','Competent')}
df.profession.attrs[0].can_assign_labor=true
df.job_skill.attrs[0].labor=0
df.job_type.attrs[0].skill=0
df.job_type.attrs[1]={skill=0,skill_wood=1}
df.job_type.attrs[2].skill=-1
df.skill_rating.attrs[3].xp_threshold=800
local loaded,timer=true,nil
local function yes()return true end
local function ready()return loaded end
local function get(x,id)
    for _,k in ipairs(x.status.current_soul.skills) do if id==k.id then return k end end
    return skill(id,0,0)
end
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d)return d end},printerr=error,
    units={getCitizens=function()return units end,isCitizen=yes,isAlive=yes,isSane=yes,isActive=yes,
        isAdult=function(x)return not x.child end,isValidLabor=function(x)return not x.invalid end,
        getProfessionName=function(x)return x.custom_profession end,
        getEffectiveSkill=function(x,id)local k=get(x,id);return k.rating-k.rusty end,
        getExperience=function(x,id,total)
            assert(total);local k=get(x,id);return k.experience+50*k.rating*(9+k.rating)
        end},
    timeout=function(n,mode,f)timer={f=f,n=n};return timer end,
    timeout_active=function(t)if timer==t then timer=nil end end}
local modules={}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('bravo')
local p=a:profession(1)
assert(p.profession=='COOK' and p.profession2=='MINER' and p.custom=='Baker')
p.profession='fake';assert(b:profession(u).profession=='COOK' and not b:profession(99))
local diff,x,y=a:skillGap(u,2,'COOK')
assert(diff==1 and x.effective==1 and y.effective==2 and x.total_experience==1808 and x.next_xp==800)
assert(a:bestSkill(u).level==29 and not a:bestSkill(u).next_xp)
assert(not a:skill(no,'COOK') and not a:skills(no) and not a:skillGap(u,no,'COOK'))
assert(not a:skill(u,'BREWING').trained and not pcall(a.skill,a,u,'unknown'))
local rows=a:workersFor(a:jobSkill('PrepareMeal'))
assert(#rows==3 and rows[1].unit_id==2 and rows[2].unit_id==6 and rows[3].unit_id==1)
assert(#b:workersFor('COOK',1)==1 and not pcall(a.workersFor,a,'COOK',0))
assert(not a:jobSkill('Mixed') and not a:jobSkill('Unknown') and not pcall(a.jobSkill,a,'bogus'))
rows[3].level=20;x.level=0;assert(b:skills(1)[2].level==3)
local items=reqscript('internal/anvilweave/catalog').skill_items(1)
assert(items[2].id=='skill/MINING' and items[3].detail:find('1808') and not timer)
local seen,prof={},{}
local function advance(t)
    local f=timer.f
    assert(timer.n==120)
    timer=nil;world.frame_counter=t or world.frame_counter+120;f()
end
a:on('unit.skill.levelup','watch',function(e)e.level=-1 end)
b:on('unit.skill.levelup','read',function(e)seen[#seen+1]=e end)
local skills=u.status.current_soul.skills
skills[1].rating=5
world.frame_counter=20
assert(b:skill(u,'COOK').level==5)
a:on('unit.profession.change','work',function(e)prof[#prof+1]=e end)
u.profession=1;advance(120)
assert(#seen==1 and seen[1].level==5 and seen[1].delta==2 and seen[1].previous_tick==0)
assert(#prof==1 and prof[1].previous_profession=='COOK' and prof[1].previous_tick==20)
skills[1].rusty=0;skills[1].experience=25;u.custom_profession='new';advance()
assert(#seen==1 and #prof==1)
skills[3]=skill(2,0,1);advance();assert(#seen==1)
skills[3].rating=1;advance();assert(#seen==2 and seen[2].skill=='BREWING')
u.hist_figure_id=71;skills[1].rating=10;u.profession=0;advance()
skills[1].rating=11;advance(2)
u.status.current_soul=nil;advance()
skills[1].rating=14;u.status.current_soul={skills=skills};advance()
assert(#seen==2 and #prof==1)
a:clear();b:clear();assert(not timer)
-- Higher-frequency clients share a single timer. Each of four phases must
-- advance once in 120 ticks, even if other mods query between polls.
local c=aw.mod('mixed')
local by_id={}
c:on('unit.move.step','pace',function()end)
c:on('unit.skill.levelup','learn',function(e)
    assert(not by_id[e.unit_id])
    by_id[e.unit_id]=e.tick-e.previous_tick
end)
for _,id in ipairs{1,2,4,7} do
    local k=units[id].status.current_soul.skills[1];k.rating=k.rating+1
end
for i=1,40 do
    local f=timer.f
    assert(timer.n==3)
    timer=nil;world.frame_counter=world.frame_counter+3;f()
    if i==10 then assert(by_id[4]==30 and not by_id[1]) end
end
assert(by_id[1]==60 and by_id[2]==90 and by_id[7]==120)
c:clear();assert(not timer)
b=aw.mod('newmod')
b:on('unit.profession.change','new',function()error('stale')end)
local expired=timer.f
loaded=false;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true;dfhack.onStateChange.anvilweave(SC_MAP_LOADED);expired()
assert(not timer and not pcall(b.skills,b,u))
print('Skills, profession, job fit, isolated events and load lifecycle passed')
