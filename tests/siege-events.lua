-- Isolated Lua fixtures for the QA reader. Never create a game unit or run a DF command.
local fn='tests/fortress-siege-events.lua'
local key='qa_aw_siege_events'
local path='sandbox/QA_A'
local messages,events={},{}
local registered,retired=false,false
local active={}
local roster={squads={}}
local site,role,slot=987654,8,643210
local count_reads=0
local m={}
function m:tile(p)
    assert(p.x==site,'read behind hidden tile')
    count_reads=count_reads+1
    return {visible=true,shape='WALL',material='STONE'}
end
function m:squadRoster()
    if retired then return nil,'stale_session' end
    return roster
end
local obs={linked=0,mission_assigned=false,revision='private-revision',members={}}
function m:observeExpedition(id) assert(id==slot);return obs end
local aw={MILITARY_API=1,check=function()return true end,diagnose=function()return {} end,
    register=function(k) assert(k==key and not registered);registered=true end,
    mod=function(k,n) assert(k==key and n==1 and registered);return m end,
    unregister=function(k) assert(k==key and registered);registered=false end}
local gov={id=slot,entity_id=731202,assigned_army_controller_id=-1}
local inv={id=576321,flags={active=true,siege=true,parley=false},plan={{local_id=983245}},
    dig_progress={[0]=1,0},dig_progress_x={[0]=site},dig_progress_y={[0]=site},dig_progress_z={[0]=site}}
local df={global={plotinfo={group_id=gov.entity_id},world={units={active=active}},pause_state=true},
    job_type={[92]='Dig'},item_type={WEAPON=1},job_skill={MINING=0},inv_item_role_type={Weapon=3},
    invasion_info={find=function(id)if id==inv.id then return inv end end},
    army_controller_section_role_type={[role]='ENGINEER'},
    army_controller={find=function(id)return {id=id,site_id=site} end},
    squad={find=function(id)if id==slot then return gov end end}}
local env=setmetatable({
    df=df,dfhack={isSiteLoaded=function()return true end,world={isFortressMode=function()return true end},
        getSavePath=function()return path end,onStateChange=events,
        maps={isValidTilePos=function()return true end,isTileVisible=function(x)return x==site end},
        units={isVisible=function(u)return not u.fog end,isHidden=function(u)return u.hidden or false end,
            isCitizen=function(u)return u.citizen end,isActive=function()return true end,isAlive=function()return true end},
        items={getHolderUnit=function(w)return w.owner end},job={getWorker=function(j)return j.worker end}},
    SC_MAP_UNLOADED=1,SC_WORLD_UNLOADED=2,
    reqscript=function(k) assert(k=='anvilweave');return aw end,
    print=function(s)messages[#messages+1]=s end,
},{__index=_G})
env._G=env
local function run(...) return assert(loadfile(fn,'t',env))('test-copy',...) end
local function output(text) assert(messages[#messages]:find(text,1,true),messages[#messages]) end
local function fail(why,ok,reason) assert(ok==nil and why==reason,tostring(reason)) end
local function clean() assert(not registered and not events[key] and not env[key]) end
local function pick(id,u,raw)
    local weapon={id=id,owner=u,flags={},subtype={skill_melee=0,id=raw},getType=function()return 1 end}
    return {item=weapon,mode=3}
end
path='sandbox/region1'
fail('paused_test_copy_required',run('start'))
path='sandbox/QA_A'
df.global.pause_state=false
fail('paused_test_copy_required',run('start'))
df.global.pause_state=true
fail('stale_session',run('sample'))
assert(run('start'))
output('local_mining seen=0')
output('siege_units seen=0')
output('player_squads seen=0')
fail('already_active',run('start'))
local a={id=643212,citizen=true,flags1={hidden_in_ambush=false},job={}}
a.inventory={pick(846321,a,'ITEM_WEAPON_PICK')}
a.inventory[2]=a.inventory[1]
a.job.current_job={id=923451,job_type=92,worker=a,pos={x=site,y=site,z=site},flags={working=true}}
local b={id=643213,flags1={active_invader=true,hidden_in_ambush=false},job={},invasion_id=inv.id,invasion_role=role,
    invasion_plan_id=inv.plan[1].local_id,invasion_dig_progress_index=0}
b.inventory={pick(846322,b,'ITEM_WEAPON_PICK_GREAT')}
local hidden={fog=true,flags1={active_invader=true}}
local ambush={hidden=true,flags1={active_invader=true}}
active[1],active[2],active[3],active[4]=a,b,hidden,ambush
roster.squads[1]={id=slot}
gov.assigned_army_controller_id=576412
obs.mission_assigned=true
obs.linked=1
obs.members[1]={status='expedition'}
assert(run('sample'))
output('local_mining seen=1 working=1 suspended=0 assigned=0 targets=1 walls=1 unresolved=0 picks=1')
output('siege_units seen=1 engineers=1 plans=1 targets=1 walls=1 jobs=0 mining_jobs=0 parley=0 working=0 suspended=0 assigned=0 picks=0 great_picks=1')
output('player_squads seen=1 controllers=1 site_refs=1 linked_members=1 unseen_members=1')
output('newly_seen=1 changed=0 no_longer_seen=0')
assert(count_reads==2)
inv.flags.parley=true
inv.dig_progress_x[0]=site-1
a.job.current_job.pos.x=site-1
a.job.current_job.flags.suspend=true
b.job.current_job={id=875632,job_type=92,flags={working=true},worker=b}
local local_member={id=762145,hist_figure_id=612743,military={squad_id=slot,squad_position=0},
    flags1={hidden_in_ambush=false},inventory={},job={}}
local_member.job.current_job={id=651783,job_type=44,flags={suspend=true},worker=local_member}
df.unit={find=function(id) if id==local_member.id then return local_member end end}
obs.members[2]={status='present',unit_id=local_member.id,hf_id=local_member.hist_figure_id,slot=0}
obs.revision='other-private-revision'
assert(run('sample'))
output('local_mining seen=1 working=0 suspended=1 assigned=0 targets=0')
output('siege_units seen=1 engineers=1 plans=1 targets=0 walls=0 jobs=1 mining_jobs=1 parley=1 working=1')
output('unseen_members=1 unresolved=0 jobs=1 mining_jobs=0 working=0 suspended=1 assigned=0')
output('newly_seen=0 changed=1 no_longer_seen=0')
assert(count_reads==2)
a.job.current_job=nil
b.hidden=true
gov.assigned_army_controller_id=-1
obs.mission_assigned=false
assert(run('sample'))
output('newly_seen=0 changed=0 no_longer_seen=1')
output('cancellation_failure=unverified')
local stale=env[key]
events[key](env.SC_MAP_UNLOADED)
clean()
assert(run('start'))
fail('stale_session',stale('stop'))
retired=true
fail('stale_session',run('sample'))
clean()
retired=false
assert(run('start'))
path='sandbox/QA_B'
fail('stale_session',run('sample'))
clean()
assert(run('start'))
assert(run('stop'))
clean()
for _,msg in ipairs(messages) do
    assert(not msg:find('%d%d%d%d%d') and not msg:find('private') and not msg:find('QA_A'))
end
print('PASS offline siege samples, visibility guard, changed and missing evidence, redaction and cleanup')
