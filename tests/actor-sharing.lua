-- Several mods reading and watching the same social activity.
local modules,clock,reads,figures,sorts={},nil,0,0,0
local function citizen(id)
    return {id=id,hist_figure_id=id+100,pos={x=4,y=2,z=1},job={},actions={}}
end
local u,v=citizen(1),citizen(2)
local citizens={v,u}
local turn={activity_id=19,activity_event_idx=7,target_unit=-1,target_hf=102,choice=4}
u.actions={{type=7,id=20,data={talk=turn}}}
local people={units={1},free_units={1},histfigs={102,102},free_histfigs={102,999,999}}
local activity={id=19,events={
    {event_id=7,flags={},getType=function() return 1 end,spec_flag={},
        participants={{unit_id=1},{unit_id=2}}},
    {event_id=11,flags={},getType=function() return 2 end,participants=people}}}
local world={frame_counter=0,activities={all={activity}}}
df={global={world=world},unit={find=function(id) if id==2 then return v end end},
    historical_figure={find=function(id)
        figures=figures+1
        if id==102 then return {unit_id=2} end
    end},
    activity_event_type={Conversation=1,Socialize=2},activity_entry={find=function() return activity end},
    talk_choice_type={[4]='Greet'},unit_action_type={Talk=7,Move=0,Job=6,JobRecover=15}}
dfhack={units={getCitizens=function() reads=reads+1;return citizens end},
    timeout=function(_,_,fn) clock=fn;return fn end,timeout_active=function() clock=nil end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local behavior=reqscript('internal/anvilweave/behavior')
behavior.table=setmetatable({sort=function(...) sorts=sorts+1;return table.sort(...) end},{__index=table})
local batches,got={},{}
for name in pairs(behavior.events) do batches[name]={} end
batches['unit.social.change']={true}
local sampler=behavior.new(function() return true end,function(event) return batches[event] end,
    function(event,old,_,s,detail) got[#got+1]=behavior.payload(event,old,s,detail) end,
    function(poll) poll.fn();return true end)
sampler:sync(batches)
local function step()
    world.frame_counter=world.frame_counter+6
    clock()
end
local first=sampler:list('all')
assert(first[1].id==1 and first[2].id==2 and first[1].talks[1].target_id==2)
first[1].talks[1].target_id=88
first[1].social_groups[1].participant_ids[1]=99
assert(sampler:list('all')[1].talks[1].target_id==2)
assert(sampler:list('socializing')[1].social_groups[1].participant_ids[1]==1)
assert(reads==1 and figures==2 and sorts==1)
people.free_units={3}
step()
assert(#got==2 and got[1].unit_id~=got[2].unit_id)
got[1].participant_ids[3]=98
assert(got[2].participant_ids[3]==3)
people.free_units={4}
step()
step()
assert(#got==4 and got[4].previous_participant_ids[3]==3 and got[4].participant_ids[3]==4)
v.hist_figure_id=108
step()
assert(sampler:list('all')[1].talks[1].mode=='conversation' and #sampler:list('socializing')==1)
citizens={v}
world.frame_counter=0
assert(sampler:list('all')[1].id==2 and sorts==3 and reads==6 and figures==12)
sampler:shutdown()
print('actor sharing ok')
