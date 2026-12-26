-- Stock Lua 5.3. Host fields are simulated, the observer, selectors,
-- rig, manifest and animation remapper are the real display modules.
local dir=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function vector(...)
    local n=select('#',...)
    local out={}
    for i=1,n do out[i-1]=select(i,...) end
    return setmetatable(out,{__len=function()return n end})
end
local tick=0
local parts=vector({token='UB',con_part_id=-1},{token='ARM',con_part_id=0},{token='WING',con_part_id=1})
local plan={body_parts=parts}
local species=vector({creature_id='OWL',caste=vector({body_info=plan})})
local world={units={active={}},raws={creatures={all=species}}}
local block={designation={},items={}}
for i=0,15 do
    block.designation[i]={}
    for j=0,15 do block.designation[i][j]={hidden=false,flow_size=0} end
end
local function actor(id,x,y)
    return {id=id,x=x,y=y,z=4,race=0,caste=0,actions={},job={},counters={unconscious=0},
        flags1={caged=false,rider=false,projectile=false,drowning=false,on_ground=false},
        flags2={swimming=false},flags3={ghostly=false,floundering=false,diving=false},
        body={body_plan=plan,components={body_part_status=vector({missing=false},{missing=false},{missing=false})}},
        status2={liquid_depth=0,limbs_fly_count=2,limbs_fly_max=2}}
end
local function position(u)return u.x,u.y,u.z end
local host={unit_position=position,is_active=function()return true end,
    tile_block=function(x,y,z)assert(x>=0 and y>=0 and x<16 and y<16 and z==4);return block end,
    is_alive=function(u)return not u.dead end,is_citizen=function()return false end}
local ground={}
local items={live=function(i)return i end,find=function(id)return ground[id] end,
    kind=function(i)return i:getType() end,position=position}
local modules={hosts=host,['host-items']=items,['host-time']={tick=function()return tick end}}
local terrain=1
local df={global={world=world},item_type={CORPSE=1,[1]='CORPSE'},caste_raw_flags={FLIER=4},
    tiletype={attrs={{shape=1},{shape=2}}},tiletype_shape={'FLOOR','EMPTY'},
    unit_action_type={'Move','Attack','Recover','ShootRangedWeapon','PostShootRecovery'},job_type={'Sleep'}}
local dfhack={units={isVisible=function(u)return not u.hidden end,getPosition=position,
    casteFlagSet=function(_,_,k)return k==4 end},
    maps={getTileType=function()return terrain end,getTileFlags=function(x,y)return block.designation[x][y] end}}
for _,m in ipairs{'manifest','looks','anatomy','rig','patterns','markers'} do
    local env=setmetatable({df=df,dfhack=dfhack,
        reqscript=function(p)return assert(modules[p:match('([^/]+)$')],p) end},{__index=_G})
    assert(loadfile(dir..m..'.lua','t',env))()
    modules[m]=env
end
local format=modules.manifest
local header='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',16,16)..string.rep('\0',9)
local function spec(data)
    local result,err,detail=format.parse(data..'\nformat=9\ntile=1','birds')
    assert(result,detail or err)
    assert(format.check_image(result,header))
    return result
end
local view={x1=0,x2=15,y1=0,y2=15,z=4}
local function run(text)
    local provider=assert(modules.markers.compile(spec(text)))
    local state={}
    return function(n)
        tick=n
        local up,rm=provider(view)
        for _,id in ipairs(rm or {}) do assert(state[id]);state[id]=nil end
        for _,t in ipairs(up or {}) do
            assert(math.abs(t.dx or 0)<16 and math.abs(t.dy or 0)<16)
            assert(t.x>=0 and t.y>=0 and t.x<=15 and t.y<=15)
            state[t.id]=t
        end
        local again,gone=provider(view)
        assert(not again and not gone,'repeated render changed pose')
        return state
    end
end
for _,condition in ipairs{'citizen[pose:dead]','creature[pose:dead,part:torso]','creature[pose:dead,phase:recover]',
    'creature[pose:unknown]','creature[bone:ARM,missing:ARM]','creature[phase:strike,combat:parry]',
    'creature[phase:recover,action:sleep]','creature[part:tail,parent:tail]','creature[parent:face]',
    'creature[part:face,parent:tail]','creature[play:once]'} do
    assert(not format.parse('format=9\n'..condition..'=1','birds'),condition)
    assert(not modules.markers.compile{format=9,rules={[condition]=1}},condition)
end
for _,entry in ipairs{'creature[bone:UB]=1','creature[missing:ARM]=2','creature[pose:fly]=3',
    'creature[part:tail,parent:body]=4','creature[phase:strike]=6','creature=1:1:0:0'} do
    assert(not format.parse(entry..'\nformat=8','birds'))
end
local a,b=actor(42,6,5),actor(13,12,5)
world.units.active={a}
local live=run([[creature=0
creature[pose:stand]=1
creature[pose:prone]=2
creature[pose:sleep]=3
creature[pose:unconscious]=4
creature[pose:swim]=5
creature[pose:fly]=6
creature[bone:WING,part:wings]=7
creature[missing:WING,part:wings]=8
creature[missing:FAKE,part:face]=9]])
local t=live(0)
assert(t.u42.index==1 and t['u42.wings'].index==7 and not t['u42.face'])
a.flags1.on_ground=true
a.body.components.body_part_status[1].missing=true
t=live(1);assert(t.u42.index==2 and t['u42.wings'].index==8)
a.counters.unconscious=40;a.job.current_job={job_type=1}
assert(live(2).u42.index==3)
a.job.current_job=nil
assert(live(3).u42.index==4)
a.flags1.on_ground=false;a.counters.unconscious=0
a.flags2.swimming=true;a.status2.liquid_depth=5
assert(live(4).u42.index==5)
a.flags2.swimming=false;a.status2.liquid_depth=0;a.body.components.body_part_status[1].missing=false
terrain=2;assert(live(5).u42.index==0)
a.actions={{type=1,data={move={timer=1,x=7,y=5,z=4}}}}
assert(live(6).u42.index==6)
terrain=1;a.actions={}
local combat=run([[creature=0
creature[phase:windup,combat:attack]=1
creature[phase:strike,action:fight]=2
creature[phase:recover,play:once]=3:1:0:0,4:1:0:0
creature[combat:shoot,phase:windup]=5
creature[combat:shoot,phase:recover]=6]])
a.actions={{id=111,type=2}}
assert(combat(10).u42.index==1)
assert(combat(11).u42.index==2)
assert(combat(12).u42.index==3)
assert(combat(13).u42.index==4)
assert(combat(14).u42.index==4)
a.actions[1].id=112
assert(combat(15).u42.index==1 and combat(16).u42.index==2)
assert(combat(20).u42.index==1)
a.actions={{id=113,type=3}}
assert(combat(21).u42.index==3)
a.actions={{id=114,type=4}}
assert(combat(22).u42.index==5)
a.actions={{id=115,type=5}}
assert(combat(23).u42.index==6)
a.actions={}
assert(combat(24).u42.index==0)
a.actions={{type=2}}
assert(combat(25).u42.index==0)
a.actions={}

-- Two units in the same pose enter their timelines independently. Local
-- joint positions compound with parent offsets and whole-cell shifts.
local flight=run([[creature[pose:stand]=1:2:0:0,2:2:16:-8
creature[part:wings,parent:body]=3:1:8:-4
creature[part:tail,parent:wings]=4
creature[pose:prone]=5:1:0:0,6:1:0:0]])
t=flight(10)
assert(t.u42.index==1 and t['u42.tail'].dx==8)
world.units.active={a,b};a.x=7
t=flight(11)
assert(t.u42.dx==8 and t.u13.dx==0 and t['u42.wings'].x==8 and t['u42.wings'].dx==0)
assert(t['u42.tail'].x==8 and t['u42.tail'].dy==-8)
t=flight(12)
assert(t.u42.index==2 and t.u42.x==8 and t.u42.dx==0 and t.u42.dy==-8)
assert(t['u42.wings'].dx==8 and t['u42.tail'].dy==-12)
a.flags1.on_ground=true
assert(flight(13).u42.index==5 and flight(14).u42.index==6)
a.hidden=true;assert(not flight(15).u42)
a.hidden=false;assert(flight(16).u42.index==5)
a.x=5;assert(flight(17).u42.index==5)
a.flags1.on_ground=false
assert(flight(18).u42.dx==0 and flight(19).u42.dx==8 and flight(16).u42.dx==0)
a.x=6;b.x=7
t=flight(17)
assert(t.u42.cut==1 and not t['u42.wings'])
world.units.active={a}
t=flight(18)
assert(t.u42.x==7 and not t.u42.cut)
block.designation[7][5].hidden=true
t=flight(18)
assert(not t.u42 and not t['u42.tail'])
block.designation[7][5].hidden=false
local step=run([[smooth=3
creature=12:2:-10:9
creature[part:tail,parent:body]=13:1:-16:16]])
step(30);a.x=7;a.y=4
t=step(31)
assert(t.u42.x==6 and t.u42.y==5 and t.u42.dx==-6 and t.u42.dy==5)
assert(t['u42.tail'].x==5 and t['u42.tail'].y==6 and t['u42.tail'].dx==-6 and t['u42.tail'].dy==5)

-- A stale invisible corpse or dead actor never matches. A real eligible
-- item wins over ordinary floor items, but never over a living unit.
local remains=run([[creature=15
creature[pose:dead]=16
creature[pose:dead,race:OWL,play:once]=17:1:0:0,18:1:0:0
creature[pose:dead,part:tail,parent:body]=19
item=20]])
a.dead=true
assert(not next(remains(40)))
local corpse=actor(42,a.x,a.y)
corpse.unit_id=42;corpse.undead_unit_id=-1
corpse.corpse_flags={unbutchered=true}
corpse.flags={on_ground=true,hidden=false,garbage_collect=false,removed=false,
    in_inventory=false,in_building=false,construction=false,encased=false}
function corpse:getType()return 1 end
ground[42]=corpse;block.items={42}
t=remains(41)
assert(t.d42.index==17 and t['d42.tail'].index==19 and not t.u42 and not t.i42)
assert(remains(42).d42.index==18)
corpse.flags.hidden=true;assert(not next(remains(43)))
corpse.flags.hidden=false;corpse.body.components.body_part_status[1].missing=true
assert(remains(44).i42.index==20 and not t.d42)
corpse.body.components.body_part_status[1].missing=false
assert(remains(45).d42.index==17)
a.dead=false
assert(remains(46).u42.index==15 and not t.d42)
a.dead=true;corpse.flags.in_inventory=true
assert(not next(remains(47)))
a.dead=false;block.items={}

-- Mixed legacy/global and per-actor tracks use a shared physical image
-- but independent clocks, even if a keyframe starts on an earlier row.
local mixed=spec([[creature[span:2x2]=48:1:0:0,0:2:0:0
creature[part:face,parent:body]=11,12@1]])
local ids,wrap,track=modules.patterns.prepare(mixed,mixed.rules)
mixed.rules=ids
local paint=wrap(assert(modules.markers.compile(mixed)))
local data={}
for i=0,6 do
    tick=10+i
    local rows=paint(view)
    for _,r in ipairs(rows or {}) do data[r.id]=string.pack('<I8I2I2',0,r.index,0) end
    local pixels=track.apply{layers=data}
    local base=i%3==0 and 48 or 0
    assert(string.unpack('<I2',pixels.u42,9)==base+17 and string.unpack('<I2',pixels['u42.0.0'],9)==base)
    assert(string.unpack('<I2',pixels['u42.face'],9)==11+i%2)
end
print('PASS simulated format 9 real selector chain: poses, missing limbs, attack/shot/recovery, independent clocks, limb offsets, masking, corpse eligibility, mixed atlas')
