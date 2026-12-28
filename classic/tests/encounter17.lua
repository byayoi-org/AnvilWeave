-- Synthetic host only. The production selectors, observer and animation
-- provider run twice per tick to check the paused incremental path too.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local run,a,df,modules,block,actor,view=assert(loadfile(dir..'/actors10.lua'))('combat-fixture')
local b,c,d,e=actor(13,7,5),actor(70,8,5),actor(11,6,8),actor(77,7,9)
local roster=df.global.world.units
df.unit_action_type[6],df.unit_action_type[7],df.unit_action_type[8]='Block','Parry','Dodge'
local function attack(unit,target,id,timer)
    local data={target_unit_id=target.id,timer1=timer,attack_item_id=-1}
    unit.actions={{id=id,type=2,data={attack=data}}}
    return data
end
local function groundtext(n,cell)
    assert(n and n.index==cell,'expected '..cell..', saw '..tostring(n and n.index))
end

for _,key in ipairs{'duel:attack','duel:target','duel:mutual','duel:crowded',
                    'impact:wound','impact:parry','impact:block','impact:dodge'} do
    local body='creature['..key..']=7\n'
    assert(not modules.manifest.parse(body..'format=9','birds'))
    assert(not modules.markers.compile{rules={['creature['..key..']']=0},format=9})
    assert(not modules.manifest.parse('format=10\ncreature[pose:dead,'..key..']=8','birds'))
end
for _,bad in ipairs{'impact:hit','impact:attack','duel:wound','duel:friend'} do
    assert(not modules.manifest.parse('format=10\ncreature['..bad..']=8','birds'))
end

roster.active={d,b,c,a,e}
local aa=attack(a,b,20,4)
attack(d,e,20,3)
local pair=run([[creature[duel:attack,facing:e]=1:1:0:0,2:1:0:0
creature[duel:target,facing:w]=3:1:0:0,4:1:0:0
creature[duel:attack,facing:se]=5
creature[duel:target,facing:nw]=6
creature[duel:attack,part:face,phase:windup]=7:1:0:0,8:1:0:0
creature[duel:target,part:face,phase:windup]=9:1:0:0,10:1:0:0
creature[duel:attack,part:face,phase:strike]=11
creature[duel:target,part:face,phase:strike,combat:attack]=12
creature[duel:attack,part:face,phase:recover]=13
creature[duel:target,part:face,phase:recover]=14
creature=0]])
for i,timer in ipairs{4,3,2,1,0} do
    aa.timer1=timer
    local state=pair(i)
    groundtext(state.u42,1+(i-1)%2)
    groundtext(state.u13,3+(i-1)%2)
    groundtext(state['u42.face'],({7,8,7,11,13})[i])
    groundtext(state['u13.face'],({9,10,9,12,14})[i])
    groundtext(state.u11,5)
    groundtext(state.u77,6)
    groundtext(state.u70,0)
end
aa.timer1=nil
local state=pair(6)
assert(not state['u42.face'] and not state['u13.face'])
-- Gaps and a backwards clock restart the pair, as does a camera boundary.
groundtext(pair(8).u42,1)
groundtext(pair(7).u13,3)
view.x2=6
state=pair(8)
assert(not state.u13)
groundtext(state.u42,0)
view.x2=15
groundtext(pair(9).u13,3)
b.hidden=true
groundtext(pair(10).u42,0)
b.hidden=false
block.designation[7][5].hidden=true
groundtext(pair(11).u42,0)
block.designation[7][5].hidden=false
b.z=5
groundtext(pair(12).u42,0)
b.z=4
b.dead=true
groundtext(pair(13).u42,0)
b.dead=false
-- A visible target sharing a cell with a higher-priority owner cannot
-- borrow that owner's coordinates. A collapsed pair does not self-target.
c.x,c.id=7,2
groundtext(pair(14).u42,0)
c.x,c.id=8,70
aa.target_unit_id=a.id
groundtext(pair(15).u42,0)
aa.target_unit_id=b.id
a.actions[2]={id=31,type=2,data={attack={target_unit_id=c.id}}}
groundtext(pair(16).u42,0)
a.actions[2]=nil
a.actions[1].data=setmetatable({},{__index=function()error('unsupported field') end})
groundtext(pair(17).u42,0)

-- Simultaneous counterattacks retain each initiator's independent phase.
-- A crowd is not a licence to use the last movement direction as a guess.
attack(a,b,22,1)
attack(c,b,22,2)
attack(b,a,22,3)
local many=run([[creature[duel:mutual,facing:e,phase:strike]=1
creature[duel:mutual,facing:w,phase:windup]=2
creature[duel:attack,facing:w]=3
creature[duel:crowded,part:face,facing:e]=4
creature[duel:target,part:face,phase:strike]=5
creature[duel:crowded,part:face]=6
creature[duel:target,part:markings,facing:w]=7
creature[duel:target,part:markings,facing:e]=8
creature[duel:crowded,part:markings]=9
creature=0]])
b.x=6
many(20)
b.x=7
for i=21,22 do
    state=many(i)
    groundtext(state.u42,1)
    groundtext(state.u13,2)
    groundtext(state.u70,3)
    groundtext(state['u13.face'],6)
    groundtext(state['u13.markings'],9)
    groundtext(state['u42.markings'],8)
    roster.active={a,b,c}
end
c.x=4
state=many(23)
groundtext(state['u13.markings'],7)
c.hidden=true
state=many(24)
groundtext(state['u13.face'],5)
c.hidden=false
c.x=8

local ranged=run([[creature[duel:attack,facing:e,phase:strike,combat:shoot]=1
creature[duel:target,facing:w,phase:strike,combat:shoot]=2
creature=0]])
a.actions={{id=2,type=4,data={shootrangedweapon={target_unid=c.id,movewait=1}}}}
b.actions={}
c.actions={}
state=ranged(30)
groundtext(state.u42,1)
groundtext(state.u70,2)
groundtext(state.u13,0)
a.actions[1].data.shootrangedweapon.target_unid=-1
groundtext(ranged(31).u42,0)

-- Simultaneous guard signals neither confirm a hit nor restart other
-- tracks. Attack timing alone and a baseline injury never create flashes.
local guard=run([[creature[impact:block,part:face]=1:1:0:0,2:1:0:0
creature[impact:parry,part:markings]=3:1:0:0,4:1:0:0
creature[impact:dodge,part:mane]=5
creature[impact:wound,part:tail]=6:1:0:0,7:1:0:0,8:1:0:0,9:1:0:0
creature[duel:target,phase:strike,impact:block]=10
creature=0]])
local body=b.body
body.wound_next_id,body.wounds=5,{{id=1}}
attack(a,b,12,1)
b.actions={{id=12,type=6},{id=20,type=7},{id=9,type=8}}
state=guard(40)
groundtext(state.u13,10)
groundtext(state['u13.face'],1)
groundtext(state['u13.markings'],3)
groundtext(state['u13.mane'],5)
assert(not state['u13.tail'])
body.wound_next_id=6 -- no live record
state=guard(41)
assert(not state['u13.tail'])
groundtext(state['u13.face'],2)
groundtext(state['u13.markings'],4)
body.wounds[2]={id=5} -- delayed old injury
assert(not guard(42)['u13.tail'])
body.wounds[3],body.wound_next_id={id=6},7
b.actions[1].id=15
state=guard(43)
groundtext(state['u13.tail'],6)
groundtext(state['u13.face'],1)
groundtext(state['u13.markings'],4)
b.actions[4]={id=28,type=6}
state=guard(44)
assert(not state['u13.face'])
groundtext(state['u13.tail'],7)
b.actions={}
a.actions={}
groundtext(guard(45)['u13.tail'],8)
groundtext(guard(46)['u13.tail'],9)
assert(not guard(47)['u13.tail'])
body.wounds[4],body.wound_next_id={id=7},8
groundtext(guard(48)['u13.tail'],6)
body.wounds[5],body.wound_next_id={id=8},9
groundtext(guard(49)['u13.tail'],6)
body.wounds[5]=nil
assert(not guard(50)['u13.tail'])
body.wounds[5],body.wound_next_id={id=9},10
assert(not guard(52)['u13.tail'])
b.hidden=true
guard(53)
b.hidden=false
body.wounds[5],body.wound_next_id={id=10},11
assert(not guard(54)['u13.tail'])
body.wound_next_id=1
assert(not guard(55)['u13.tail'])
body.wounds=setmetatable({},{__len=function()return 257 end})
body.wound_next_id=2
assert(not guard(56)['u13.tail'])

-- Duel-specific weapons must be verified against the action, even
-- without an explicit combat or phase filter. Dropping the cue must
-- never blend its old marker into the idle appearance.
local function held(id)
    return {mode=df.inv_item_role_type.Weapon,item={id=id,flags={in_inventory=true,hidden=false},
        getType=function()return df.item_type.WEAPON end}}
end
a.inventory={held(101)}
local hand=attack(a,b,30,4)
hand.attack_item_id=102
local gear=run([[blend=4
creature[duel:attack,part:weapon]=1
creature[part:weapon]=2
creature[duel:attack,part:face]=3
creature[part:face]=4]])
groundtext(gear(60)['u42.weapon'],2)
a.inventory[2]=held(102)
state=gear(61)
groundtext(state['u42.weapon'],1)
groundtext(state['u42.face'],3)
a.actions={}
state=gear(62)
groundtext(state['u42.weapon'],2)
groundtext(state['u42.face'],4)
assert(not state['u42.face.blend'] and not state['u42.weapon.blend'])
print('PASS simulated format 10 visible attack pairs, synchronized target clips, crowd ambiguity, guard tracks and verified new-wound flashes')
