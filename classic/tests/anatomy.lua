-- Lua 5.3, zero-based synthetic vectors. No live units or game files.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function vec(...)
    local v,n={},select('#',...)
    for i=0,n-1 do v[i]=select(i+1,...) end
    return setmetatable(v,{__len=function()return n end,__ipairs=function()
        return function(t,i)
            if i+1<n then return i+1,t[i+1] end
        end,v,-1
    end})
end
local function part(token,parent) return {token=token,con_part_id=parent} end
local function status(...)
    local v=vec(...)
    for i=0,#v-1 do v[i]={missing=v[i]} end
    return v
end
local huge=setmetatable({},{__len=function()return 4096 end})
local unavailable=setmetatable({},{__index=function()error('field absent') end})
local plan={body_parts=vec(part('UB',-1),part('ARM',0),part('HAND',1),
    part('DIGIT',2),part('DIGIT',2),part('TAIL',0))}
local raw={creature_id='EMERALD_DRAKE',caste=vec({body_info=plan})}
local df={global={world={raws={creatures={all=vec(raw)}}}},
    item_type={CORPSE=23},caste_raw_flags={FLIER=19},
    tiletype={attrs={[0]={shape=0},{shape=1},{shape=2}}},
    tiletype_shape={[0]='EMPTY','FLOOR','ENDLESS_PIT'},
    job_type={'Sleep','Drink'},unit_action_type={'Move','Attack','Recover',
        'ShootRangedWeapon','PostShootRecovery','Jump','Climb','HoldTerrain','ReleaseTerrain','JobRecover','Shoot'}}
local floored=true
local dry={hidden=false,flow_size=0}
local cells,types={[11]=dry,[12]=dry},{[11]=1,[12]=0}
local host={
    units={getPosition=function(u)return u.x,u.y,u.z end,
        casteFlagSet=function(r,c,f)return r==0 and c==0 and f==19 and floored end},
    maps={getTileFlags=function(x)return cells[x] end,getTileType=function(x)return types[x] end}}
local a=setmetatable({df=df,dfhack=host},{__index=_G})
assert(loadfile(dir..'anatomy.lua','t',a))()
local n=0
local function eq(x,y)
    assert(x==y,('assertion %d expected %s got %s'):format(n+1,tostring(y),tostring(x)))
    n=n+1
end
local function animal()
    return {race=0,caste=0,x=11,y=23,z=4,
        body={body_plan=plan,components={body_part_status=status(false,false,false,false,false,false)}},
        flags1={projectile=false,rider=false,drowning=false,on_ground=false},
        flags2={swimming=false},flags3={floundering=false,diving=false,ghostly=false},
        status2={limbs_fly_max=2,limbs_fly_count=2,liquid_depth=0},
        counters={unconscious=0},job={},actions=vec()}
end
local function effect(t,k,value,check)
    local saved=t[k]
    t[k]=value
    check()
    t[k]=saved
end
local u=animal()
local budget={}
local function observe()return a.observe(u,budget) end
local function blank()eq(observe().pose,nil)end
eq(observe().pose,'stand')
u.flags1.on_ground=true
eq(observe().pose,'prone')
u.counters.unconscious=20
eq(observe().pose,'unconscious')
u.job.current_job={job_type=1}
eq(observe().pose,'sleep')
u.job.current_job={job_type=2}
eq(observe().pose,'unconscious')
u.job.current_job={job_type=255}
blank()
u.counters.unconscious=-1;blank()
u.counters.unconscious=0
u.job.current_job={job_type=1}
u.flags1.on_ground=false
eq(observe().pose,'stand') -- not asleep just because going to bed
u.job={}
u.status2.liquid_depth=7
eq(observe().pose,'stand') -- no swimming bit
u.flags2.swimming=true
for i=1,7 do u.status2.liquid_depth=i;eq(observe().pose,'swim') end
for _,x in ipairs({0,8,-1,0.5,'1'}) do effect(u.status2,'liquid_depth',x,blank) end
for _,k in ipairs{'projectile','drowning','rider','on_ground'} do effect(u.flags1,k,true,blank) end
effect(u.flags3,'floundering',true,blank)
effect(u.flags3,'ghostly',true,blank)

-- Same species, grounded, flying, and moving through a non-visible target.
u=animal()
local move={timer=5,x=12,y=23,z=4}
local action={type=1,id=7,data={move=move}}
u.actions=vec(action)
eq(observe().pose,'stand')
types[11]=0
eq(observe().pose,'fly')
for _,k in ipairs{6,7,8,9} do effect(u,'actions',vec(action,{type=k}),blank) end
effect(u,'actions',vec(),blank)
effect(u,'actions',vec(action,action),blank)
effect(u,'actions',huge,blank)
effect(u,'caste',42,blank)
effect(u.status2,'limbs_fly_count',1,blank)
effect(u.status2,'liquid_depth',2,blank)
effect(u.flags3,'diving',true,blank)
effect(move,'timer',0,blank)
effect(move,'x',11,blank)
effect(move,'x',13,blank)
effect(move,'z',5,blank)
floored=false;blank();floored=true
for x=11,12 do
    effect(types,x,2,blank)
    effect(cells,x,{hidden=true,flow_size=0},blank)
    effect(cells,x,{hidden=false,flow_size=1},blank)
    effect(cells,x,nil,blank)
end
effect(types,12,1,blank)
eq(observe().pose,'fly')
types[11]=1

-- Recover is preferred over the older attack; job recovery is not a cue.
local function attack(t,id,kind,origin)
    u.actions=vec({type=t,id=id})
    local s=observe()
    eq(s.attack,kind)
    eq(s.attack_kind,origin)
    eq(s.action_id,kind and id or nil)
end
attack(2,0,'attack','attack')
attack(3,15,'recover')
attack(4,81,'shoot','shoot')
attack(5,79,'recover','shoot')
attack(10,8)
attack(11,17,'shoot','shoot')
attack(2,-1);attack(2,1.5);attack(4,nil)
u.actions=vec({type=2,id=5},{type=3,id=8})
eq(observe().attack,'recover')
eq(observe().action_id,8)
u.actions=huge
eq(observe().attack,nil)
u=animal()

-- Do not share presence or absence across individuals of the same caste.
local other=animal()
local bones=observe().bones
eq(bones.UB,true);eq(bones.HAND,true);eq(bones.TAIL,true)
eq(bones.DIGIT,nil);eq(bones.HORN,nil)
local st=u.body.components.body_part_status
st[1].missing=true
bones=observe().bones
eq(bones.ARM,false);eq(bones.HAND,false);eq(bones.TAIL,true)
eq(a.observe(other,budget).bones.HAND,true)
st[1].missing=nil
eq(observe().bones.HAND,nil)
st[1].missing=false
local minimal=a.observe(u,budget,{bones={HAND=true}})
eq(minimal.bones.HAND,true);eq(minimal.bones.ARM,nil)
eq(minimal.pose,nil);eq(minimal.attack,nil)
u.body.body_plan={body_parts=vec(part('TORSO',-1),part('TAIL',2),part('HEAD',1),
    part('DIGIT',0),part('EYE',19),part('THROAT',0))}
bones=observe().bones
eq(bones.TORSO,true);eq(bones.UB,nil)
eq(bones.HEAD,nil);eq(bones.TAIL,nil);eq(bones.EYE,nil);eq(bones.THROAT,true)
u.body.components.body_part_status=vec()
eq(next(observe().bones),nil)
u.body.body_plan={body_parts=huge}
eq(next(observe().bones),nil)
eq(observe().pose,'stand')
eq(next(a.observe(unavailable).bones),nil)
eq(a.observe(unavailable).pose,nil)

-- Whole ground corpse, incomplete remains, invalid references and bad flags.
local o={getType=function()return 23 end,unit_id=71,undead_unit_id=-1,
    race=0,caste=0,corpse_flags={unbutchered=true},
    flags={on_ground=true,hidden=false,removed=false,in_inventory=false,
        encased=false,construction=false,in_building=false,garbage_collect=false},
    body={components={body_part_status=status(false,false,false,false,false,false)}}}
local function none()eq(a.corpse(o),nil)end
eq(a.corpse(o).pose,'dead')
eq(a.corpse(o).race,'EMERALD_DRAKE')
for k,v in pairs(o.flags)do effect(o.flags,k,not v,none) end
effect(o,'getType',function()return 24 end,none)
effect(o,'race',-1,none);effect(o,'caste',9,none)
effect(o,'unit_id',-1,none);effect(o,'undead_unit_id',7,none)
effect(o.corpse_flags,'unbutchered',false,none)
effect(o.body.components,'body_part_status',huge,none)
effect(o.body.components,'body_part_status',status(false),none)
for i=0,5 do
    effect(o.body.components.body_part_status[i],'missing',true,none)
end
eq(a.corpse(unavailable),nil)
print(('PASS %d simulated anatomy, pose, movement, attack action and corpse checks'):format(n))
