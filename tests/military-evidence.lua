-- Isolated Lua tables exercise the screening probe. No save or DF process.
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local rows={group_id=97,skipped=0,squads={}}
local h=boot('mod/anvilweave',{
    military={supported=function() return true end,read=function() return rows end},
    delivery={supported=function() return false end,identity=function() return {world='QA',site=0} end},
})
h.enter({})
local sid,hf,unit,it,armyid,tid,child,nid=924152,821456,732151,639118,932478,728803,634261,561024
local sq={id=sid,skipped=0,name='Do not print',members={},reasons={},_evidence={controller=-1}}
local member={hf_id=hf,unit_id=unit,slot=1,status='present',reasons={}}
sq.members[1]=member
member.equipment={worn={it},assigned={it},carried={},missing={},unfilled=0,unknown=false,
    requirements={{assigned={it}}}}
local squad={id=sid,entity_id=97,assigned_army_controller_id=-1,positions={{occupant=hf,orders={}}},orders={}}
local figure={id=hf,unit_id=unit,info={whereabouts={army_id=-1}}}
local dwarf={id=unit,hist_figure_id=hf,military={squad_id=sid,squad_position=1},flags1={},
    inventory={{item={id=it},mode=2}}}
local controller={id=tid,master_id=tid,goal=9,assigned_squads={},
    data={goal_make_request={flag={RETURNING_HOME=true}},goal_site_invasion={flag={RETURNING_HOME=true}}}}
local army={id=armyid,controller={id=child,master_id=tid},controller_id=child,members={{nemesis_id=nid}}}
local function lookup(n,row) return {find=function(k) if k==n then return row end end} end
local df={
    global={pause_state=true,plotinfo={group_id=97},world={army_controllers={all={controller}}}},
    army_controller_goal_type={MAKE_REQUEST=9,SITE_INVASION=10},
    squad=lookup(sid,squad),historical_figure=lookup(hf,figure),unit=lookup(unit,dwarf),
    army_controller=lookup(tid,controller),item=lookup(it,dwarf.inventory[1].item),
    army=lookup(armyid,army),nemesis_record=lookup(nid,{id=nid,figure=figure}),
}
local out,holder,root='',dwarf,'test/save/QA_sandbox'
local sandbox=setmetatable({
    df=df,dfhack={
        isSiteLoaded=function() return true end,world={isFortressMode=function() return true end},
        getSavePath=function() return root end,items={getHolderUnit=function() return holder end}},
    reqscript=function(k) assert(k=='anvilweave');return h.aw end,
    print=function(line) out=out..line..'\n' end,
},{__index=_G})
local function run(wanted,expected_error)
    out=''
    local ok,err=pcall(assert(loadfile('tests/fortress-military-evidence.lua','t',sandbox)),'test-copy')
    if expected_error then
        assert(not ok and tostring(err):find(expected_error,1,true) and out=='',tostring(err))
    else
        assert(ok and err==true,tostring(err))
        assert(out:find(wanted,1,true),out)
    end
    assert(not h.aw.check('qa_aw_military_evidence') and h.writes==0 and #h.aw.claims()==0)
    while #h.errors>0 do
        assert(table.remove(h.errors)=='[AnvilWeave] stopped qa_aw_military_evidence: registration removed')
    end
    for _,s in ipairs{'Do not print',root,sid,hf,unit,it,armyid,tid,child,nid} do
        assert(not out:find(tostring(s),1,true))
    end
    assert(not out:find('%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x'))
end
run('reverse_scan=empty')
root='test/save/region1'
run(nil,'paused_test_copy_required')
root='test/save/QA_sandbox'
df.global.pause_state=false
run(nil,'paused_test_copy_required')
df.global.pause_state=true
rows.squads[1]=sq
run('holder=1/1 assigned_worn=1/1')
run('mission_native=none reverse=0')
holder=nil
run('holder=0/1 assigned_worn=0/1')
holder=dwarf
controller.assigned_squads[1]=sid
run('mission_native=reverse_only')
squad.assigned_army_controller_id=tid
sq._evidence.controller=tid
run('mission_native=reciprocal reverse=1')
run('army_reverse=0 same_task=0 returning=0/0')

-- Only the reciprocal task's readable flag contributes to the denominator.
member.status,member.unit_id,member.equipment,member.army_id='expedition',nil,nil,armyid
figure.info.whereabouts.army_id=armyid
figure.unit_id=-1
squad.orders[1]={origin_army_controller=tid}
run('from_task=1 identity=0 army_reverse=1 same_task=1 returning=1/1')
controller.data.goal_make_request.flag.RETURNING_HOME=false
run('same_task=1 returning=0/1')
controller.goal=10
run('same_task=1 returning=1/1')
controller.goal=11
run('same_task=1 returning=0/0')
controller.goal=9
army.controller_id=tid
run('army_reverse=1 same_task=0 returning=0/0')
army.controller_id=child
army.members[2]={nemesis_id=nid}
run('army_reverse=0 same_task=0 returning=0/0')
army.members[2]=nil
controller.assigned_squads[2]=sid
run('mission_native=conflict')
run('same_task=0 returning=0/0')
controller.assigned_squads=nil
run('mission_native=reverse_unknown')
run('reverse_scan=no')
squad.entity_id=-1
run(nil,'evidence_unavailable')
h.leave()
print('PASS offline military evidence: reverse links, controller chains, intent, inventory, QA guards and redaction')
