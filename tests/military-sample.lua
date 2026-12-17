-- Offline table fixtures only, with the public AW runtime and QA script.
-- No game process, save, plugin or repair script is involved.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local rows={group_id=97,skipped=0,squads={}}
local h=boot('mod/anvilweave',{
    military={supported=function() return true end,read=function() return rows end},
    delivery={supported=function() return false end,identity=function() return {world='QA',site=0} end},
})
h.enter({})
local messages,focus={},'test/save/QA_sandbox'
local df={global={pause_state=true,plotinfo={group_id=97}},army_controller_goal_type={MAKE_REQUEST=9}}
local event={}
local sandbox=setmetatable({
    df=df,dfhack={
        isSiteLoaded=function() return true end,world={isFortressMode=function() return true end},
        getSavePath=function() return focus end,onStateChange=event,maps={isValidTilePos=function() return true end}},
    SC_MAP_UNLOADED=1,SC_WORLD_UNLOADED=2,
    reqscript=function(k) assert(k=='anvilweave');return h.aw end,
    require=function(k)
        assert(k=='repeat-util')
        return {isScheduled=function(label)
            assert(label=='control-panel/fix/stuck-squad')
            return true
        end}
    end,
    print=function(s) messages[#messages+1]=s end,
},{__index=_G})
sandbox._G=sandbox
local function run(...)
    return assert(loadfile('tests/fortress-military-sample.lua','t',sandbox))(...)
end
local function denied(expected,result,code) assert(not result and code==expected,tostring(code)) end
local function has(fragment,prior)
    assert(messages[#messages-(prior or 0)]:find(fragment,1,true),messages[#messages])
end
local id='qa_aw_military_sampler'
local function released()
    assert(not h.aw.check(id) and not event[id] and rawget(sandbox,id)==nil)
    while #h.errors>0 do assert(table.remove(h.errors)=='[AnvilWeave] stopped '..id..': registration removed') end
end
local guard='test-copy'
run()
has('QA_* only')
denied('invalid_argument',run(guard,'start',0))
denied('invalid_argument',run(guard,'start',1,'private label'))
denied('invalid_argument',run(guard,'start',1,'local','private label'))
focus='test/save/region1'
denied('paused_test_copy_required',run(guard,'start',1))
focus='test/save/QA_sandbox'
df.global.pause_state=false
denied('paused_test_copy_required',run(guard,'start',1))
df.global.pause_state=true
denied('no_squad',run(guard,'start',1))
released()
local sid,hf,unit,it=924152,821456,732151,639118
local sq={id=sid,skipped=0,name='Do not print',members={},reasons={},_evidence={controller=-1}}
rows.squads[1]=sq
local member={hf_id=hf,unit_id=unit,slot=0,status='present',reasons={}}
sq.members[1]=member
local function equip(n)
    member.equipment={worn={n},assigned={n},carried={},missing={},unfilled=0,unknown=false,
        requirements={{assigned={n}}}}
end
equip(it)
local squad={id=sid,entity_id=97,assigned_army_controller_id=-1,positions={[0]={occupant=hf}}}
local figure={id=hf,unit_id=unit,info={whereabouts={army_id=-1}}}
local dwarf={id=unit,hist_figure_id=hf,military={squad_id=sid,squad_position=0},
    inventory={{item={id=it},mode=2}}}
df.squad={find=function(x) if x==sid then return squad end end}
df.historical_figure={find=function(x) if x==hf then return figure end end}
df.unit={find=function(x) if x==unit then return dwarf end end}
local dropped=false
df.item={find=function(x) if x==it and dropped then return {id=x,flags={on_ground=true}} end end}
df.army={find=function(x)
    if x==3 then return {controller={id=4,master_id=4,goal=9,
        data={goal_make_request={flag={RETURNING_HOME=true}}}}} end
end}
assert(run(guard,'start',1,'local'))
has('AW sample=1 ui_note=local state=local_present')
has('mission_aw=no mission_native=no')
has('fix_scheduled=yes repair_note=unknown checked=1 compared=no')
denied('already_active',run(guard,'start',1))
denied('invalid_argument',run(guard,'sample',2))
assert(run(guard,'sample',nil,'local'))
has('sample=2',1)
has('identity_same=1 changed=0 unresolved=0 held_same=1')
member.status,member.unit_id,member.equipment='absent',nil,nil
assert(run(guard,'sample',nil,'gathering'))
has('linked=0 absent=1 dead=0',1)
has('unresolved=1 held_same=0 holder_or_mode_changed=0 ground=0 unseen=1')
member.status,member.army_id='expedition',3
figure.info.whereabouts.army_id=3
squad.assigned_army_controller_id=4
sq._evidence.controller=4
assert(run(guard,'sample',nil,'returning','manual'))
has('state=army_linked',1)
has('mission_aw=yes mission_native=yes returning_flags=1/1 fix_scheduled=yes repair_note=manual',1)
member.status,member.army_id,member.unit_id='present',nil,unit
figure.info.whereabouts.army_id=-1
equip(it+1)
dwarf.inventory[1].item.id=it+1
dropped=true
assert(run(guard,'sample',nil,'back','automatic'))
has('state=local_present',1)
has('ground=1 unseen=0 reassigned=0 new_items=1')
local prior=sandbox[id]
sq.members,sq.skipped={},1
assert(run(guard,'sample'))
has('identity_same=0 changed=0 unresolved=1')
sq.members,sq.skipped={member},0
assert(run(guard,'stop'))
released()
denied('stale_session',run(guard,'sample'))
assert(run(guard,'start',1))
denied('stale_session',prior('stop'))
denied('invalid_argument',sandbox[id]('sample','private label','unknown'))
event[id](sandbox.SC_MAP_UNLOADED)
released()
assert(run(guard,'start',1))
h.leave()
h.enter({})
denied('stale_session',run(guard,'sample'))
released()
for _,line in ipairs(messages) do
    for _,hidden in ipairs{'Do not print','private label','QA_sandbox',sid,hf,unit,it,it+1} do
        assert(not line:find(tostring(hidden),1,true))
    end
    assert(not line:find('%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x'))
end
assert(h.writes==0 and #h.aw.claims()==0)
h.leave()
print('PASS offline military sampler guards, baseline comparisons, redaction and session cleanup')
