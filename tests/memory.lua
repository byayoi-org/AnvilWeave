-- Site persistence, bounded histories and cross-mod access without DFHack.
local modules,stores,output={},{{},{}},{}
local loaded,writes,fail=false,0,false
SC_WORLD_UNLOADED,SC_MAP_LOADED,SC_MAP_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local units={}
for i=0,3 do units[i]={id=i,hist_figure_id=i+100} end
local g={world={frame_counter=0},cur_year=20,cur_year_tick=5,plotinfo={site_id=1}}
df={global=g,unit={find=function(id)return units[id]end}}
local function storage() return stores[g.plotinfo.site_id] end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    units={getReadableName=function(u)return 'Test '..u.id end},
    persistent={getSiteData=function(k,d)return storage()[k] or d end,
        saveSiteData=function(k,v)
            if fail and k:find('/mod/',1,true) then error('save failed') end
            writes=writes+1;storage()[k]=v
        end},
    timeout=function()error('no memory timers')end,printerr=error}
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s)output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local aw=reqscript('anvilweave')
assert(aw.MEMORY_API==1 and writes==0)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
assert(#a:memories(0)==0 and not b:lastMemory(0,'chat') and writes==0)
local opts={other=units[1],year=19,year_tick=403199,tag='friends',value=0}
local x,added=a:remember(units[0],'chat',opts)
assert(added and x.role=='actor' and x.age==6 and x.year==19 and x.other_id==1)
local written=writes
x.kind='changed'
local y,again=a:remember(0,'chat',opts)
assert(y.kind=='chat' and again==false and writes==written)
local last=b:lastMemory(1,'chat',{source='alpha',other=0,role='target',tag='friends',min_age=6,max_age=6})
assert(last and last.other_id==0 and last.other_hf==100 and last.actor_id==0 and last.value==0)
last.actor_id=7
assert(a:lastMemory(1,'chat').actor_id==0 and not a:lastMemory(1,'chat',{role='actor'}))
assert(not a:lastMemory(1,'chat',{max_age=5}) and not a:lastMemory(1,'chat',{min_age=7}))
assert(not a:lastMemory(1,'chat',{other=3}) and #a:memories(99)==0)
assert(not a:remember(99,'chat') and not a:remember(1,'chat',{other=99}))
local solo=b:remember(0,'promotion')
assert(solo.age==0 and not solo.other_id)
a:remember(1,'support',{other=0})
a:remember(0,'meal')
local list=b:memories(0)
assert(#list==4 and list[1].kind=='meal' and list[2].role=='target' and list[3].source=='beta')
assert(#b:memories(0,{limit=2})==2 and #b:memories(0,{kind='support',other=1})==1)
assert(b:forgetMemories(0,'chat')==0 and #b:memories(1)==2)
load_script('anvilweave','memories','0','chat')
assert(output[#output]:find('alpha  chat  to #1',1,true))
assert(not pcall(load_script,'anvilweave','memories','bad'))
assert(not pcall(load_script,'anvilweave','memories','0','chat','extra'))
local catalog=reqscript('internal/anvilweave/catalog')
local items=catalog.content({id='behavior'},{memory=1})
assert(#items==2 and items[2].sub:find('From #0',1,true))
for _,bad in ipairs{{other=0},{kind='bad'},{tag={}},{year=21,year_tick=1},{year=19},
    {year_tick=5},{year=1,year_tick=403200},{value=-1},{value=0/0},{value=math.huge},
    {tag=string.rep('t',65)},{tag='bad name'},{text='private'},false} do
    assert(not pcall(a.remember,a,0,'chat',bad))
end
for _,bad in ipairs{{source='/'},{kind=true},{other=-1},{role='wrong'},{min_age=4,max_age=2},
    {max_age=-1},{limit=0},{limit=129},{limit=1.5},{anything=1}} do
    assert(not pcall(a.memories,a,0,bad))
end
assert(not pcall(a.lastMemory,a,0,nil) and not pcall(a.forgetMemories,a,0,nil))
units[1].hist_figure_id=88
assert(#a:memories(1)==0 and #a:memories(0,{other=1})==0)
assert(a:forgetMemories(1,'chat')==0)
units[1].hist_figure_id=101
fail=true
assert(not pcall(a.remember,a,0,'new') and not pcall(a.forgetMemories,a,0,'chat'))
assert(not pcall(aw.mod('another').remember,aw.mod('another'),1,'chat'))
assert(#b:memories(0)==4 and not b:lastMemory(0,'new'))
fail=false
g.plotinfo.site_id=2
assert(#b:memories(0)==0)
a:remember(0,'other_site')
g.plotinfo.site_id=1
assert(#b:memories(0)==4 and not b:lastMemory(0,'other_site'))
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(a.memories,a,0) and not pcall(b.remember,b,0,'test'))
a,b=aw.mod('alpha'),aw.mod('beta')
assert(#b:memories(0)==4 and a:forgetMemories(1,'chat')==1 and not b:lastMemory(0,'chat'))
for i=1,140 do
    g.cur_year_tick=5+i
    assert(a:remember(0,'task',{value=i}))
end
local recent=b:memories(0,{source='alpha'})
assert(#recent==128 and recent[1].value==140 and recent[128].value==13)
assert(not a:remember(0,'late',{year=20,year_tick=1}))
assert(a:lastMemory(0,'promotion').source=='beta')
g.cur_year_tick=20
assert(a:lastMemory(0,'task').value==15)
a:remember(0,'after_rewind')
g.cur_year_tick=300
assert(#b:memories(0,{kind='task'})==3)
assert(a:forgetMemories(0,'task')==3 and not a:lastMemory(0,'task'))
aw.invalidateCache()
local key='anvilweave.memory/v1/mod/alpha'
storage()[key].value[1].kind='bad/record'
assert(not pcall(a.remember,a,0,'new') and storage()[key].value[1].kind=='bad/record')
assert(b:lastMemory(0,'promotion',{source='beta'}))
print('AnvilWeave memory: site isolation, rollback, duplicate suppression, capacity, filters, roles and failures passed')
