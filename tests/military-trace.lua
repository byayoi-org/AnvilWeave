-- Standalone Lua fixtures only. Never load these rows into a game process.
-- From the AW source root: lua tests/military-trace.lua [report]
local show=...=='report'
local boot=assert(loadfile('tests/upgrade/run.lua'))('get_test_host')
local sid,hid,uid,iid,tid,aid=721045,520197,341001,491091,983165,643191
local row={id=sid,name='private',members={},skipped=0,reasons={},_evidence={controller=-1}}
local data={group_id=211,skipped=0,squads={row}}
local h=boot('mod/anvilweave',{
    military={supported=function() return true end,read=function() return data end},
    delivery={supported=function() return false end,identity=function() return {world='QA',site=0} end},
})
h.enter({})
local active,pause='fake/save/QA_example',true
local event,messages={},{}
local world={frame_counter=50,army_controllers={all={}}}
local df={global={world=world,pause_state=pause,plotinfo={group_id=data.group_id}},
    army_controller_goal_type={SITE_INVASION=17,MAKE_REQUEST=9}}
local squad={entity_id=data.group_id,id=sid,positions={},assigned_army_controller_id=-1,orders={}}
local flags={RETURNING_HOME=false}
local main={id=tid,master_id=tid,assigned_squads={sid},goal=9,data={goal_make_request={flag=flags}}}
local camp={id=tid+1,master_id=tid,assigned_squads={}}
local army={id=aid,members={},controller_id=camp.id,controller=camp}
local figures,units,items,nemesis,floor={},{},{},{},{}
local function lookup(map) return {find=function(id) return map[id] end} end
df.squad=lookup{[sid]=squad}
df.army=lookup{[aid]=army}
df.army_controller=lookup{[tid]=main,[tid+1]=camp}
df.nemesis_record=lookup(nemesis)
df.historical_figure=lookup(figures)
df.unit=lookup(units)
df.item=lookup(items)
for i=1,2 do
    local hf,unit,it=hid+i,uid+i,iid+i
    local item={id=it,flags={in_inventory=true},wear=0}
    local u={id=unit,hist_figure_id=hf,military={squad_id=sid,squad_position=i-1},
        inventory={{item=item,mode=2}}}
    items[it]=item
    item.holder=u
    units[unit]=u
    figures[hf]={id=hf,unit_id=unit,info={whereabouts={army_id=-1}},died_year=-1}
    squad.positions[i-1]={occupant=hf,orders={}}
    nemesis[i]={id=i,figure=figures[hf]}
    army.members[i]={nemesis_id=i}
    row.members[i]={hf_id=hf,slot=i-1,reasons={}}
end
local function set(i,status)
    local m=row.members[i]
    local n=iid+i
    local present=status=='present'
    local linked=status=='expedition'
    m.status=status
    m.unit_id=present and (uid+i) or nil
    m.army_id=linked and aid or nil
    figures[hid+i].info.whereabouts.army_id=linked and aid or -1
    figures[hid+i].unit_id=present and (uid+i) or -1
    m.equipment=present and {unknown=false,worn={n},assigned={n},missing={},unfilled=0,carried={},
        requirements={{assigned={n}}}} or nil
end
local function mission(id,order)
    local n=id or -1
    squad.assigned_army_controller_id=n
    world.army_controllers.all=id and {main,camp} or {}
    squad.orders=order and {{origin_army_controller=n}} or {}
    row._evidence.controller=n
    row._evidence.orders={#squad.orders}
end
set(1,'present');set(2,'present')
local sandbox=setmetatable({
    df=df,dfhack={
        isSiteLoaded=function() return true end,world={isFortressMode=function() return true end},
        getSavePath=function() return active end,onStateChange=event,
        maps={isValidTilePos=function() return true end,isTileVisible=function() return true end,
            getTileBlock=function() return {items=floor} end},
        items={getHolderUnit=function(it) return it.holder end,getContainer=function() end,
            getPosition=function() return 1,2,3 end}},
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
local key='qa_aw_military_trace'
local function run(...)
    return assert(loadfile('tests/fortress-military-trace.lua','t',sandbox))('test-copy',...)
end
local function denied(reason,ok,code) assert(not ok and reason==code,tostring(code)) end
local function idle()
    assert(not h.aw.check(key) and not event[key] and not rawget(sandbox,key))
    assert(h.writes==0 and #h.aw.claims()==0)
    while #h.errors>0 do assert(table.remove(h.errors)=='[AnvilWeave] stopped '..key..': registration removed') end
end
local function trace(stage,scene,repair)
    world.frame_counter=world.frame_counter+1
    local ok,r=run(scene and 'start' or 'sample',scene and 1 or nil,stage,repair or 'none',scene)
    assert(ok,tostring(r))
    assert(r.return_verified=='no' and r.departed_verified=='no' and r.exclusive_verified=='no')
    assert(r.reload=='no' and r.squad=='S1' and r.fix_scheduled=='yes' and r.captive=='unsupported')
    assert(r.present+r.absent+r.dead+r.unknown+r.linked==r.assigned)
    for _,v in pairs(r) do assert(type(v)=='number' or type(v)=='string') end
    if show and (r.scene=='C1' or r.scene=='C2') then print('SIMULATION '..messages[#messages]) end
    return r
end
denied('invalid_argument',run('start',1,'private','none',1))
denied('invalid_argument',run('start',1,'before','private',1))
denied('invalid_argument',run('start',1,'before','none',sid))
active='fake/save/region1'
denied('paused_test_copy_required',run('start',1,'unknown','none',1))
active='fake/save/QA_example'
denied('no_squad',run('start',3,'unknown','none',1))
idle()
-- Main path. Labels annotate independent samples and cannot grant permissions.
local r=trace('before',1)
assert(r.sample==1 and r.task=='-' and r.relation=='none' and r.held==2 and r.same==nil)
local stale=sandbox[key]
denied('already_active',run('start',1,'unknown','none',1))
df.global.pause_state=false
denied('paused_test_copy_required',run('sample'))
df.global.pause_state=true
mission(tid)
r=trace('assigned')
assert(r.task=='T1' and r.relation=='reciprocal' and r.orders==0 and r.same==2 and r.checked==2)
mission(tid,true)
r=trace('gathering')
assert(r.task_orders==1 and r.orders==1 and r.held==2)
set(1,'expedition')
r=trace('partial')
assert(r.state=='partial' and r.task_linked==1 and r.readable==1 and r.returning==0)
set(2,'expedition')
r=trace('away')
assert(r.state=='army_linked' and r.linked==2 and r.unresolved==2 and r.unseen==2)
flags.RETURNING_HOME=true
r=trace('returning')
assert(r.returning==2 and r.readable==2 and r.present==0)
set(1,'present')
r=trace('partial_back')
assert(r.present==1 and r.same_held==1 and r.unseen==1 and r.returning==1)
set(2,'present')
mission()
items[iid+2].wear=1
row.members[2].reasons={'injured'}
r=trace('back')
assert(r.task=='T1' and r.relation=='none' and r.state=='local_present' and r.injured==1 and r.wear_changed==1)
units[uid+2].inventory={}
items[iid+2].holder=nil
items[iid+2].flags={on_ground=true}
floor[1]=iid+2
row.members[2].equipment.worn={}
row.members[2].equipment.missing={iid+2}
r=trace('review')
assert(r.sample==9 and r.ground==1 and r.unseen==0 and r.same_held==1 and r.equipment_changed=='yes')
assert(run('stop'));idle()
-- Cancellation branch has its own scene. A disappearing controller alone cannot confirm cancellation.
units[uid+2].inventory={{item=items[iid+2],mode=2}}
items[iid+2].holder=units[uid+2]
items[iid+2].flags={in_inventory=true}
floor[1]=nil
row.members[2].reasons={}
set(2,'present')
trace('before',2)
mission(tid,true)
trace('gathering')
mission()
r=trace('cancel')
assert(r.task=='T1' and r.orders==0 and r.ui_note=='cancel' and r.same==2)
denied('stale_session',stale('stop'))
assert(run('stop'));idle()
-- Incomplete or contradictory evidence. Never infer a death from a lost link.
mission(tid,true)
set(1,'expedition')
trace('unknown',3)
main.assigned_squads={}
r=trace('returning')
assert(r.linked==1 and r.task_linked==0 and r.readable==0 and r.relation=='conflict')
main.assigned_squads={sid}
main.master_id=tid+7
assert(trace('returning').readable==0)
main.master_id=tid
army.members[2].nemesis_id=1
assert(trace('returning').readable==0)
army.members[2].nemesis_id=2
main.goal=17
main.data.goal_site_invasion={flag=flags}
assert(trace('returning').returning==1)
set(1,'absent')
r=trace('unknown',nil,'manual')
assert(r.absent==1 and r.dead==0 and r.repair_note=='manual')
mission(tid+1)
denied('task_changed',run('sample'));idle()
mission()
set(1,'present')
trace('unknown',4)
row.members[1].reasons={'restrained','health_unknown'}
items[iid+1].holder=nil
r=trace('review',nil,'automatic')
assert(r.inventory_gaps==1 and r.unseen==1 and r.restrained==1 and r.health_unknown==1)
row.members[1].reasons={}
items[iid+1].holder=units[uid+1]
row.members[2]=nil
row.skipped=1
r=trace('review')
assert(r.unresolved==1 and r.changed==0 and r.old_dead==0)
row.skipped=0
figures[hid+2].died_year=102
r=trace('review')
assert(r.changed==1 and r.old_dead==1 and r.dead==0)
event[key](sandbox.SC_MAP_UNLOADED)
denied('stale_session',run('sample'));idle()
trace('before',5)
world.frame_counter=0
denied('stale_session',run('sample'));idle()
trace('before',6)
active='fake/save/QA_fork'
denied('stale_session',run('sample'));idle()
trace('before',7)
h.leave();h.enter({})
denied('stale_session',run('sample'));idle()
for _,line in ipairs(messages) do
    for _,secret in ipairs{'private','QA_example','QA_fork',sid,hid+1,hid+2,uid+1,uid+2,iid+1,iid+2,tid,aid} do
        assert(not line:find(tostring(secret),1,true))
    end
    assert(not line:find('%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x'))
end
h.leave()
print('PASS offline military trace, mission continuity, item evidence, uncertainty, redaction and session rejection')
