-- Stock Lua 5.3. Production selectors, fake observations and a scalar clock.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function enum(names)
    local e={}
    for i,name in ipairs(names) do e[i-1],e[name]=name,i-1 end
    return e
end
local block={designation={},items={}}
for x=0,15 do
    block.designation[x]={}
    for y=0,15 do block.designation[x][y]={hidden=false} end
end
local world={units={active={}},raws={creatures={all=setmetatable({
    [0]={creature_id='DWARF'},[1]={creature_id='CAT'},[2]={creature_id='CUSTOM_FOX'}
},{__len=function() return 3 end})}}}
local df={global={world=world},profession=enum{'MINER','COOK','STANDARD'},
    item_type=enum{'WEAPON','ARMOR','GLOVES','SHIELD','PANTS','SHOES','HELM','TOOL','BOOK','BAR'},
    inv_item_role_type=enum{'Hauled','Weapon','Worn','Strapped','Flask'},
    unit_action_type=enum{'None','Move','Talk','Attack','Block','Dodge','Parry','Shoot','Job'},
    job_type=enum{'Sleep','Eat','Drink','DrinkItem','PlantSeeds','PrepareMeal','Dig','Socialize'},
    job_type_class=enum{'Digging','Other'}}
df.job_type.attrs={[df.job_type.Dig]={type=0},[df.job_type.Socialize]={type=1}}
local now,ground,reads=0,nil,0
local function unit(id,is_citizen)
    return {id=id,citizen=is_citizen,race=is_citizen and 0 or 1,profession=df.profession.MINER,
        x=8,y=7,z=3,flags1={caged=false},actions={},inventory={},counters={unconscious=0}}
end
local host={
    unit_position=function(u)return u.x,u.y,u.z end,
    tile_block=function()return block end,
    is_active=function(u)return not u.inactive end,
    is_alive=function(u)return not u.dead end,
    is_citizen=function(u)return u.citizen end,
    citizens=function()return world.units.active end,
}
local role=df.inv_item_role_type
local defs={[0]='ITEM_WEAPON_PICK','ITEM_WEAPON_AXE_BATTLE','ITEM_ARMOR_TUNIC','ITEM_TOOL_SCROLL'}
local mats={
    {'INORGANIC:IRON',{IS_METAL=true}},{'INORGANIC:BASALT',{IS_METAL=0,IS_STONE=1}},
    {'PLANT_MAT:OAK:WOOD',{WOOD=true}},{'CREATURE_MAT:COW:LEATHER',{LEATHER=true}},
    {'CREATURE_MAT:YAK:BONE',{BONE=true}},{'PLANT_MAT:PIG_TAIL:THREAD',{THREAD_PLANT=true}},
    {'CREATURE_MAT:CAVE_SPIDER:SILK',{SILK=true}},{'CREATURE_MAT:SHEEP:YARN',{YARN=true}},
}
local items={
    live=function(o)if o~=ground then reads=reads+1 end;if o and not o.removed then return o end end,
    find=function(i)if ground and ground.id==i then return ground end end,
    position=host.unit_position,kind=function(o)return o.kind end,
    subtype=function(o)return o.subtype end,subtype_count=function()return 4 end,
    subtype_def=function(_,idx)return {id=defs[idx]} end,
    material_type=function(o)return o.mat end,material_index=function() return 0 end,
    material_token=function(i)return mats[i][1] end,
    decode=function(i)return {material={flags=mats[i][2]}} end,
}
local modules={
    hosts=host,['host-items']=items,['host-time']={tick=function()return now end},
    ['host-units']={current_job=function(u)return u.current end},
    ['host-jobs']={kind=function(j)return j.kind end,worker=function(j)return j.worker end},
}
local function script(name)
    local env=setmetatable({df=df,dfhack={units={isVisible=function(u)return not u.hidden end}},
        reqscript=function(p)return assert(modules[p:match('([^/]+)$')],p) end},{__index=_G})
    assert(loadfile(dir..name..'.lua','t',env))()
    return env
end
local markers,patterns=script('markers'),script('patterns')
local manifest=script('manifest')
local view={x1=0,x2=15,y1=0,y2=15,z=3}
local function compile(rules,lines,layer)
    return markers.compile{format=6,rules=rules,lines=lines,layer=layer}
end
local parsed=assert(manifest.parse([[
citizen=5
citizen[part:body,action:work,race:DWARF,profession:MINER]=0,1@6
citizen[part:weapon,gear:ITEM_WEAPON_PICK,item:WEAPON,material:INORGANIC.IRON]=2,3@6
creature[race:CAT]=4
format=6
]],'miner'))
assert(parsed.actor_rules==4 and parsed.animations==2 and parsed.actions==1 and parsed.outfits==1)
assert(markers.compile(parsed))
assert(not manifest.parse('format=5\ncreature=1','old'))
assert(not manifest.parse('format=5\ncitizen[part:weapon]=1','old'))
local function bad(key)
    local fn,why,token=compile({[key]=0})
    assert(not fn and why=='unknown_rule' and token==key,key)
end
for _,args in ipairs{'','part:coat','part:weapon,item:HELM','part:legs,item:ARMOR','item:ARMOR',
    'material:WOOD','gear:ITEM_WEAPON_PICK','action:rest','action:eat,action:sleep','race:cat',
    'race:DWARF,','move:ne','part:torso,material:WOOD.BAD.CODE.X','profession:UNKNOWN','count:1'} do
    bad('citizen['..args..']')
end
for _,k in ipairs{'creature','creature[race:CAT]','citizen[part:body]','citizen[action:idle]'} do
    assert(not markers.compile{format=5,rules={[k]=0}})
end
local function dup(a,b)
    local fn,why,key=compile({[a]=1,[b]=2},{[a]=4,[b]=9})
    assert(not fn and why=='duplicate_condition' and key==b)
end
dup('citizen','citizen[part:body]')
dup('creature[race:CAT,part:head]','creature[part:head,race:CAT]')
dup('citizen[part:head,material:PLANT.OAK.WOOD]','citizen[part:head,material:PLANT_MAT.OAK.WOOD]')
local _,why=compile({['citizen[part:weapon]']=0},{},32761)
assert(why=='range')
assert(compile({['citizen[part:weapon]']=0},{},32760))

local function equip(kind,mode,mat,sub)
    return {mode=role[mode],item={flags={in_inventory=true,hidden=false},
        kind=df.item_type[kind],mat=mat,subtype=sub or -1}}
end
local body=unit(17,true)
local cat=unit(1,false)
world.units.active={cat,body}
local function full_kit()
    return {equip('PANTS','Worn',6),equip('SHOES','Worn',4),equip('ARMOR','Worn',6,2),
        equip('GLOVES','Worn',1),equip('HELM','Worn',5),equip('SHIELD','Weapon',3),
        equip('WEAPON','Weapon',1,0)}
end
body.inventory=full_kit()
local layer_names={'body','legs','feet','torso','hands','head','shield','weapon'}
local function key(n) return n==0 and 'u17' or 'u17.'..layer_names[n+1] end
local gear={creature=20,citizen=0,['creature[race:DWARF]']=21,['creature[race:CAT]']=22,
    ['citizen[part:legs,material:CLOTH]']=1,
    ['citizen[part:feet,material:CREATURE.COW.LEATHER]']=2,
    ['citizen[part:torso,item:ARMOR,gear:ITEM_ARMOR_TUNIC]']=3,
    ['creature[part:hands]']=4,['citizen[part:head,material:BONE]']=5,
    ['citizen[part:shield,material:PLANT.OAK.WOOD]']=6,
    ['citizen[part:weapon,profession:MINER,gear:ITEM_WEAPON_PICK,material:METAL]']=7,
    ['citizen[part:weapon]']=8,item=30}
local floor_flags={on_ground=true,hidden=false,in_inventory=false,in_building=false,construction=false,encased=false}
ground={id=1,x=8,y=7,z=3,flags=floor_flags,kind=df.item_type.BAR}
block.items={1}
local draw=assert(compile(gear,{},-3))
local function changed(n,removed)
    local a,b=draw(view)
    assert(#(a or {})==n and #(b or {})==removed)
    local rows={}
    for _,r in ipairs(a or {}) do rows[r.id]=r end
    return rows,b
end
local rows=changed(8,0)
for i=0,7 do
    local r=rows[key(i)]
    assert(r.layer==i-3 and r.index==i)
    r.x=99
end
changed(0,0)
local weapon=body.inventory[7]
weapon.item.mat=2
body.inventory[8]=equip('WEAPON','Weapon',1,1)
-- The stone pick and metal axe cannot together satisfy the metal pick rule.
assert(changed(1,0)['u17.weapon'].index==8)
weapon.item.mat=1
assert(changed(1,0)['u17.weapon'].index==7)
body.inventory[8]=nil
body.profession=df.profession.COOK
assert(changed(1,0)['u17.weapon'].index==8)
body.profession=df.profession.MINER
assert(changed(1,0)['u17.weapon'].index==7)
body.inventory[6].mode=role.Strapped
changed(0,0)
weapon.mode=role.Hauled
local _,removed=changed(0,1)
assert(removed[1]=='u17.weapon')
weapon.mode=role.Weapon
weapon.item.removed=true
changed(0,0)
weapon.item.removed=false
weapon.item.flags.hidden=true
changed(0,0)
weapon.item.flags.hidden=false
weapon.item.flags.in_inventory=false
changed(0,0)
body.inventory[7]=equip('TOOL','Weapon',1,3)
changed(0,0)
local explicit=assert(compile({['citizen[part:weapon,item:TOOL]']=12}))
assert(explicit(view)[1].index==12)
body.inventory[7]=equip('BOOK','Weapon',1)
changed(0,0)
body.inventory[7]=weapon
weapon.item.flags.in_inventory=true
changed(1,0)
body.inventory[4].mode=role.Weapon
changed(0,1)
body.inventory[4].mode=role.Worn
changed(1,0)
-- A lower-ID resident with no gear displaces the entire paper doll.
local other=unit(13,true)
world.units.active={cat,other,body}
assert(changed(1,8).u13.index==0)
-- Separate groups: the smaller-ID resident wins even for a clothing-only
-- pack, and a cat sharing the tile cannot replace the body in another pack.
other.profession=df.profession.STANDARD
local coat=assert(compile({['citizen[part:torso]']=12}))
local miner=assert(compile({['citizen[profession:MINER]']=4}))
local pet=assert(compile({['creature[race:CAT]']=3}))
assert(not coat(view) and not miner(view) and not pet(view))
other.inactive=true
assert(coat(view)[1].id=='u17.torso' and miner(view)[1].id=='u17' and not pet(view))
assert(changed(8,1).u17.index==0)
body.flags1.caged=true
assert(changed(1,8).u1.index==22)
cat.dead=true
assert(changed(1,1).i1.index==30)
cat.dead=false
cat.race=2
assert(changed(1,1).u1.index==20)
body.flags1.caged=false
block.designation[8][7].hidden=true
local n=reads
changed(0,1)
assert(n==reads)
block.designation[8][7].hidden=false
body.hidden=true
cat.hidden=true
assert(changed(1,0).i1.index==30 and n==reads)
body.hidden=false
ground,block.items=nil,{}
world.units.active={body}
for i,code in ipairs{'METAL','STONE','WOOD','LEATHER','BONE','CLOTH','CLOTH','CLOTH'} do
    body.inventory[7].item.mat=i
    local f=assert(compile({['citizen[part:weapon,material:'..code..']']=i}))
    assert(f(view)[1].index==i)
end
body.inventory=full_kit()
local tie1,tie2='citizen[race:DWARF]','citizen[profession:MINER]'
local tie=assert(compile({[tie1]=17,[tie2]=33},{[tie1]=11,[tie2]=4}))
assert(tie(view)[1].index==33)
local filter=assert(compile({['creature[race:CUSTOM_FOX,part:hands]']=2}))
n=reads
assert(not filter(view) and reads==n)
local unlimited=body.inventory
body.inventory=setmetatable({},{__len=function()return 257 end})
assert(changed(1,1).u17.index==0)
body.inventory=unlimited
changed(7,0)
local fw=items.material_token
items.material_token=function() error('material API unavailable') end
-- Exact material codes disappear, but family matches still use the flags.
changed(0,2)
items.material_token=fw
changed(2,0)
local decode=items.decode
items.material_token=function() error('material API unavailable') end
items.decode=function() error('material flags unavailable') end
assert(changed(1,4)['u17.weapon'].index==8)
items.decode=decode
items.material_token=fw
changed(5,0)

local verbs={citizen=0}
for i,label in ipairs{'idle','walk','work','sleep','eat','drink','fight'} do
    verbs['citizen[action:'..label..']']=i
end
local observe=assert(compile(verbs))
local last,px,py
local function step(index,tick)
    now=tick or now+1
    local a,b=observe(view)
    if last~=index or body.x~=px or body.y~=py then assert(a and #a==1 and #b==0 and a[1].index==index,now)
    else assert(a==nil and b==nil,now) end
    last,px,py=index,body.x,body.y
end
local function action(kind)
    body.actions={{type=df.unit_action_type[kind]}}
end
local function job(kind)
    body.current={kind=df.job_type[kind],worker=body,flags={suspend=false},completion_timer=10}
    return body.current
end
action('None')
step(0)
step(1)
body.x,body.y=9,8
step(2)
step(2,now)
step(1)
body.x=11
step(0)
body.x=12
step(0,now+2)
action('Move')
step(2)
job('Sleep')
body.counters.unconscious=2
step(2)
action('None')
step(4)
body.counters.unconscious=0
step(0)
local j=job('Eat')
step(5)
j.flags.suspend=true
step(0)
j.flags.suspend=false
j.completion_timer=-1
step(0)
j.completion_timer=1
j.worker=other
step(0)
job('Drink')
step(6)
job('DrinkItem')
step(6)
job('PrepareMeal')
step(3)
job('PlantSeeds')
step(3)
job('Dig')
step(3)
job('Socialize')
step(0)
for _,kind in ipairs{'Attack','Dodge','Parry','Block','Shoot'} do
    action(kind)
    step(7)
end
body.current=nil
action('Talk')
step(0)
action('None')
step(1)
-- Animated layers use the existing clock and a single physical-index lookup.
-- Test a paused clock and rewind without resampling inventory per layer.
local animated={format=6,id='dwarf_test',rules={},effects={}}
for i,name in ipairs(layer_names) do
    local k='citizen[part:'..name..']'
    animated.rules[k]=4*i
    animated.effects[k]={frames={4*i,4*i+1,4*i+2,4*i+3},ticks=6}
end
local keys,wrap,track=patterns.prepare(animated,animated.rules)
local provide=assert(compile(keys))
if wrap then provide=wrap(provide) end
local scene={layers={}}
n=reads
for _,r in ipairs(provide(view)) do
    scene.layers[r.layer]=string.pack('<I8I2BB',0,r.index,4,255)
end
assert(reads-n==7)
local checks=0
for _,tick in ipairs{0,1,5,6,7,12,17,18,18,24,6,0} do
    now=tick
    local result=assert(track.apply(scene))
    for layer=0,7 do
        assert(string.unpack('<I2',result[layer],9)==4*(layer+1)+tick//6%4)
        checks=checks+1
    end
end
assert(checks==96 and reads-n==7)
-- Do not retain loaded game objects after delivering a delta, even when an
-- actor moves while the next observation fails.
body.x=13
local position=host.unit_position
host.unit_position=function() error('observation unavailable') end
assert(not pcall(provide,view))
host.unit_position=position
local weak=setmetatable({body,body.inventory,body.inventory[1].item},{__mode='v'})
world.units.active={}
body,weapon,unlimited,other,j=nil,nil,nil,nil,nil
collectgarbage('collect')
assert(not next(weak))
local _,gone=provide(view)
assert(#gone==8)
print('PASS simulated actor filters, equipment predicates, stack isolation, seven actions, visibility, teardown, budgets and 96 layered animation cells')
assert(loadfile(dir..'tests/portrait-cases.lua'))(markers,manifest,modules,world,view,unit,equip,function()now=now+1 end)
