-- Synthetic input only. The shared format 10 harness runs the real selector,
-- rig and a second paint every tick to check incremental output and pause.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local run,u,df=assert(loadfile(dir..'/actors10.lua'))('combat-fixture')
local Weapon=df.inv_item_role_type.Weapon
local function held(id,bp)
    local item={id=id,flags={in_inventory=true,hidden=false}}
    function item:getType()return df.item_type.WEAPON end
    return {item=item,mode=Weapon,body_part_id=bp}
end
local h=u.body.body_plan.body_parts
h[1].flags={LEFT=true,RIGHT=false,GRASP=true}
h[2].flags={LEFT=false,RIGHT=true,GRASP=true}
local left,right=held(70,1),held(75,2)
u.inventory={left,right}
df.unit_action_type[6],df.unit_action_type[7]='Block','Parry'
local function attack(id,item,t)
    return {type=2,id=id,data={attack={attack_item_id=item,timer1=t,timer2=3}}}
end
local function clear(t)
    for _,v in pairs(t) do assert(not v.trail_age,'unexpected trail '..v.id) end
end
local a=attack(40,75,4)
u.actions={{type=6,id=2},{type=7,id=9},a}
local phases=run([[creature[phase:windup,combat:attack]=1
creature[phase:strike,combat:attack]=2
creature[phase:recover,combat:attack]=3:1:0:0,4:1:0:0
creature[part:weapon,hand:right,combat:attack,trail:4,play:once]=5:6:0:0:10:100,5:1:0:0:130:100
creature[part:weapon,hand:left,combat:attack,trail:4]=6:3:0:0:-35:100
creature[part:weapon,hand:left]=7
creature[part:weapon,hand:right]=8
creature=0]])
local main='u42.weapon.right'
local off='u42.weapon.left'
-- Model a countdown observed in the disposable clone.
for i,remaining in ipairs{4,3,2,1,0,0,0} do
    a.data.attack.timer1=remaining
    local t=phases(i)
    assert(t.u42.index==({1,1,1,2,3,4,3})[i])
    assert(t[main].index==5 and t[off].index==7)
    assert(t[main].warp.angle==10+(i-1)*20)
    for _,v in pairs(t) do if v.trail_age then
        assert(v.id:find(main,1,true)==1)
        assert(v.trail_age>=math.max(1,i-4) and v.trail_age<=4)
        assert(v.opacity==math.floor(255*(5-v.trail_age)/10+0.5))
    end end
    if i==1 then clear(t) else assert(t[main..'.trail.'..math.max(1,i-4)]) end
end
a.data.attack.attack_item_id=70
a.data.attack.timer1=4
local t=phases(8)
assert(t[main].index==8 and t[off].index==6)
clear(t)
for _,item in ipairs{-1,97,1.5,false} do
    a.data.attack.attack_item_id=item
    t=phases(9)
    assert(t[main].index==8 and t[off].index==7)
    clear(t)
end
a.data=setmetatable({},{__index=function()error('unknown host')end})
t=phases(10);clear(t)
assert(t[main].index==8 and t[off].index==7)
u.actions={attack(1,70,1),attack(2,75,1)}
t=phases(11);clear(t)
assert(t[main].index==8 and t[off].index==7)
u.actions={attack(5,75,1)}
phases(12)
u.actions={{type=3,id=6,data={recover={item_id=70}}}}
clear(phases(13))

-- Generic weapon art must select the attacking item despite inventory
-- order. Intermediate samples are drawn but never enter the history.
local spin=run([[creature[part:weapon,combat:attack,trail:4]=9:1:0:0:150:100,9:1:0:0:-75:130,9:1:0:0:15:160
creature[part:weapon]=8]])
local key='u42.weapon.trail.'
u.actions={attack(7,75,4)}
clear(spin(20))
t=spin(21)
assert(t[key..'1'].warp.angle==150)
local near,far=t[key..'1.1'],t[key..'1.2']
assert(near.warp.angle==-120 and near.warp.scale==120 and near.trail_age==1/3 and near.opacity==119)
assert(far.warp.angle==-165 and far.warp.scale==110 and far.trail_age==2/3 and far.opacity==111)
t=spin(22)
assert(t[key..'1.1'].warp.angle==-30 and not t[key..'1.2'])
assert(t[key..'2.1'].warp.angle==-120 and t[key..'2.2'].warp.angle==-165)
u.actions[1].id=8
clear(spin(23))
u.actions[1].data.attack.attack_item_id=-1
t=spin(24);clear(t)
assert(t['u42.weapon'].index==8)
u.actions[1].data.attack.attack_item_id=75
clear(spin(25))
right.mode=0
clear(spin(26))
right.mode=Weapon
clear(spin(27))
assert(spin(28)[key..'1'])
u.hidden=true
assert(not next(spin(29)))
u.hidden=false
clear(spin(30))
clear(spin(32))
u.actions={}
clear(spin(33))

local shoot=run([[creature[part:weapon,combat:shoot,trail:2]=9:2:0:0:30:100,9:2:0:0:60:100
creature[part:weapon]=8]])
u.actions={{type=4,id=98,data={shootrangedweapon={shooter_itid=70,movewait=3}}}}
clear(shoot(40))
assert(shoot(41)[key..'1'])
u.actions={{type=5,id=100}}
assert(shoot(42)[key..'1'])
t=shoot(43)
assert(not t[key..'1'] and t[key..'2'])
clear(shoot(44))
u.actions={{type=4,id=101,data={shootrangedweapon={shooter_itid=99,movewait=1}}}}
clear(shoot(45))
clear(shoot(46))
print('PASS simulated format 10 attack timing, independent tracks, exact equipment, guard precedence, short arcs, recovery fade and interrupted traces')
