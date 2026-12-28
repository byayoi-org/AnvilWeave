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
    return {id=id,x=x,y=y,z=4,race=0,caste=0,actions={},job={},inventory={},counters={unconscious=0},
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
local df={global={world=world},item_type={CORPSE=1,[1]='CORPSE',WEAPON=2,[2]='WEAPON',SHOES=3,[3]='SHOES'},
    inv_item_role_type={Worn=2,Weapon=3,Strapped=4},caste_raw_flags={FLIER=4},
    tiletype={attrs={{shape=1},{shape=2},{shape=3},{shape=4},{shape=5}}},
    tiletype_shape={'FLOOR','EMPTY','RAMP','STAIR_UPDOWN','WALL'},
    unit_action_type={'Move','Attack','Recover','ShootRangedWeapon','PostShootRecovery'},job_type={'Sleep'}}
local dfhack={units={isVisible=function(u)return not u.hidden end,getPosition=position,
    casteFlagSet=function(_,_,k)return k==4 end},
    maps={getTileType=function(x,y)return block.designation[x][y].tile or terrain end,getTileFlags=function(x,y)return block.designation[x][y] end}}
for _,m in ipairs{'manifest','looks','anatomy','rig','motion','patterns','encounter','markers'} do
    local env=setmetatable({df=df,dfhack=dfhack,
        reqscript=function(p)return assert(modules[p:match('([^/]+)$')],p) end},{__index=_G})
    assert(loadfile(dir..m..'.lua','t',env))()
    modules[m]=env
end
local format=modules.manifest
local header='\137PNG\r\n\26\n\0\0\0\13IHDR'..string.pack('>I4I4',16,16)..string.rep('\0',9)
local function spec(data)
    local result,err,detail=format.parse(data..'\nformat=10\ntile=1','birds')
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
            local w=t.warp
            if w then
                assert(not(w.scale==100 and w.angle==0) and w.scale>=25 and w.scale<=200)
                assert(w.px>=0 and w.px<=w.w*16 and w.py>=0 and w.py<=w.h*16)
                assert(t.dx==0 and t.dy==0)
            end
            assert(#t.id<=64 and t.id:match('^[%w_.%-]+$'))
            state[t.id]=t
        end
        local again,gone=provider(view)
        assert(not again and not gone,'repeated render changed pose at tick '..n)
        return state
    end
end
local a,b=actor(42,6,5),actor(13,7,5)
world.units.active={a}
if ...=='combat-fixture' then return run,a,df,modules,block,actor,view end
local function by_cell(t,x,y)
    for _,tile in pairs(t) do if tile.x==x and tile.y==y then return tile end end
end
local function count(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local rig=modules.rig
-- Anchors and pivots: rotating the root clockwise swings a child down.
local function key(x,y,angle,scale)
    return {index=12,dx=x,dy=y,angle=angle,scale=scale,ticks=2}
end
local function rule(parent,px,py,...)
    local ks={...}
    return {parent=parent,index=12,px=px,py=py,track={frames={12},keys=ks,duration=2*#ks}}
end
local chain={
    body=rule(nil,8,8,key(1,-1,90,150)),
    face=rule('body',16,8,key(0,0,60,200)),
    hair=rule('face',16,8,key(0,0,60,25)),
    weapon=rule('hands',0,16,key(0,0,-120,80))}
local m=rig.sample(chain,0)
assert(m.face.dx==-7 and m.face.dy==11 and m.face.angle==150 and m.face.scale==200)
assert(m.hair.dx==-7 and m.hair.dy==11 and m.hair.angle==-150 and m.hair.scale==50)
assert(m.weapon.dx==0 and m.weapon.dy==0 and m.weapon.angle==-120 and m.weapon.scale==80)
chain.body=rule(nil,8,8,key(0,0,170,25),key(0,0,-170,100))
assert(rig.sample(chain,1).body.angle==180 and rig.sample(chain,1).body.scale==63)
assert(rig.sample(chain,3).body.angle==-180 and rig.sample(chain,3).hair.scale==32)
local thumb=run([[creature[span:3x1,pivot:8x8]=4:3:0:0:90:100]])
local t=thumb(1)
assert(count(t)==3 and t.u42.index==4)
for y=4,6 do
    local w=by_cell(t,6,y).warp
    assert(w.angle==90 and w.w==3 and w.h==1 and w.px==24 and w.py==8)
    assert(w.x==8 and w.y==8+(5-y)*16)
end
local rotate=run('creature=12:2:0:0:45:100,13:2:0:0:90:100')
t=rotate(1)
assert(count(t)==5 and not by_cell(t,7,6))
assert(t.u42.warp.angle==45 and t.u42.variant_id=='u42')
t=rotate(2);assert(t.u42.warp.angle==68 and count(t)==5)
t=rotate(3);assert(t.u42.warp.angle==90 and count(t)==1)
local big=run([[creature=0:2:0:0:0:200]])
t=big(20)
assert(count(t)==9 and by_cell(t,7,6).warp.x==-8 and by_cell(t,5,4).warp.y==24)
block.designation[7][6].hidden=true
t=big(20);assert(count(t)==8 and not by_cell(t,7,6))
world.units.active={b,a}
t=big(21);assert(by_cell(t,7,5).id=='u13' and by_cell(t,6,5).id=='u42')
world.units.active={a,b};t=big(21);assert(by_cell(t,7,5).id=='u13')
world.units.active={a}
view.y1=5
t=big(22);assert(count(t)==5 and not by_cell(t,6,4))
view.y1=0
block.designation[7][6].hidden=false
local blend=run([[blend=3
creature[pose:stand,pivot:8x8]=1:1:-4:0:170:100
creature[pose:prone]=2:1:4:0:-170:200
creature[part:face,parent:body,pivot:16x8]=4]])
t=blend(30);assert(t.u42.warp.angle==170)
a.flags1.on_ground=true
t=blend(31)
assert(t.u42.warp.angle==175 and t.u42.warp.scale==125 and t.u42.warp.x==6)
assert(t.u42.opacity==64 and t['u42.blend'].opacity==191 and t['u42.blend'].index==1)
assert(by_cell(t,6,5) and t['u42.face'].warp.angle==175)
t=blend(32);assert(t.u42.warp.angle==180 and t.u42.opacity==128 and t['u42.blend'].opacity==127)
t=blend(33);assert(t.u42.warp.angle==-175 and t.u42.opacity==191)
t=blend(34);assert(t.u42.warp.angle==-170 and t.u42.opacity==255 and not t['u42.blend'])
a.flags1.on_ground=false
assert(blend(35).u42.opacity==64)
a.flags1.on_ground=true
assert(blend(36).u42.opacity==64)
a.hidden=true;assert(not next(blend(37)))
a.hidden=false
assert(blend(38).u42.opacity==255)
a.flags1.on_ground=false
assert(blend(43).u42.opacity==255)

-- A contact selector never treats unseen terrain or a mere capability as
-- a foothold. Slope heights are visual offsets rather than native motion.
local feet=run([[creature=0:1:0:-7
creature[part:forelegs,parent:body,contact:shallow]=1
creature[part:forelegs,parent:body,contact:floor]=2
creature[part:forelegs,parent:body,contact:ramp]=3
creature[part:forelegs,parent:body,contact:stairs]=4
creature[part:hindlegs,parent:body,contact:dry]=5
creature[part:hindlegs,parent:body,contact:ground]=6]])
local fore,hind='u42.forelegs','u42.hindlegs'
t=feet(50);assert(t[fore].index==2 and t[fore].dy==0 and t[hind].index==5 and t.u42.dy==-7)
terrain=3;t=feet(51);assert(t[fore].index==3 and t[fore].dy==-4)
terrain=4;t=feet(52);assert(t[fore].index==4 and t[fore].dy==-2)
terrain=2;t=feet(53);assert(not t[fore] and not t[hind])
terrain=5;t=feet(54);assert(not t[fore])
terrain=1;local floor=block.designation[6][5]
floor.flow_size=2;floor.liquid_type=false
t=feet(55);assert(t[fore].index==1 and t[hind].index==6)
floor.flow_size=4;t=feet(56);assert(not t[fore])
floor.flow_size=1;floor.liquid_type=true;t=feet(57);assert(not t[fore])
floor.flow_size=0;a.flags2.swimming=true;a.status2.liquid_depth=2
assert(not feet(58)[fore])
a.flags2.swimming=false;a.status2.liquid_depth=0;a.flags1.on_ground=true
assert(not feet(59)[fore])
a.flags1.on_ground=false
feet(60)
for i=1,8 do
    a.x=a.x+1
    local expected={0,-2,-4,-2,0,0,0,0}
    t=feet(60+i)
    assert(t[fore].dy==expected[i] and t[hind].dy==expected[(i+3)%8+1])
end
a.x=6
local slope=run([[smooth=3
creature[part:forelegs,contact:ground]=0]])
slope(80);a.x=7;block.designation[7][5].tile=3
assert(slope(81)[fore].dy==-1 and slope(82)[fore].dy==-4 and slope(83)[fore].dy==-7)
assert(slope(84)[fore].dy==-4)
a.x=6;block.designation[7][5].tile=nil

-- Visual trails require this very item to be held during a live attack.
local function equipment(id,kind,role)
    local item={id=id,kind=kind,flags={in_inventory=true,hidden=false}}
    function item:getType()return self.kind end
    return {item=item,mode=role}
end
a.inventory={equipment(55,2,3),equipment(56,3,2)}
local weapon='u42.weapon'
local shoes='u42.feet'
local blade=run([[creature[part:weapon,trail:4]=1:1:0:0:45:100,1:1:0:0:90:100,1:1:0:0:135:100,1:1:0:0:180:100
creature[part:feet,contact:ground]=3]])
local function trace(t,n)
    for _,v in pairs(t) do if v.trail_age==n then return v end end
end
local function no_trail(t)
    for _,v in pairs(t) do assert(not v.trail_age) end
end
t=blade(100);assert(t[weapon] and t[shoes]);no_trail(t)
t=blade(101);assert(t[weapon].warp.angle==90);no_trail(t)
a.actions={{id=120,type=2,data={attack={attack_item_id=55,timer1=7}}}}
t=blade(102);assert(t[weapon].warp.angle==45);no_trail(t)
t=blade(103)
assert(t[weapon].warp.angle==90 and trace(t,1).warp.angle==45 and trace(t,1).opacity==102)
t=blade(104)
assert(trace(t,1).opacity==102 and trace(t,2).opacity==77 and trace(t,2).warp.angle==45)
t=blade(105);assert(trace(t,3).opacity==51)
t=blade(106);assert(trace(t,4).opacity==26 and not trace(t,5))
a.inventory[1].item.id=57
a.actions[1].data.attack.attack_item_id=57
t=blade(107);assert(t[weapon]);no_trail(t)
t=blade(108);assert(trace(t,1))
a.actions[1].id=121
no_trail(blade(109))
a.x=7;t=blade(110)
assert(t[weapon].warp.angle==90 and t[shoes].dy==0)
local after=trace(t,1)
assert(after.warp.x+after.x*16==6*16+8 and after.warp.y+after.y*16==5*16+8)
block.designation[6][5].hidden=true
no_trail(blade(110))
block.designation[6][5].hidden=false
a.actions={{id=122,type=3,data={recover={item_id=57}}}}
assert(trace(blade(111),1))
a.actions={}
no_trail(blade(112))
a.actions={{id=123,type=4,data={shootrangedweapon={shooter_itid=57,movewait=5}}}}
no_trail(blade(113))
assert(trace(blade(114),1))
a.actions={{id=124,type=5}}
assert(trace(blade(115),1))
no_trail(blade(120))
a.inventory[1].mode=0
t=blade(121);assert(not t[weapon]);no_trail(t)
a.inventory[1].mode=3
no_trail(blade(122))
a.inventory[1].item.id=nil
no_trail(blade(123))
a.inventory={}
a.actions={}
a.x=6

-- Repeated frames from the same still pose must not pile up afterimages.
local still=run([[creature[part:weapon,trail:1]=21]])
a.inventory={equipment(310,2,3)}
a.actions={{type=2,id=55,data={attack={attack_item_id=310,timer1=6}}}}
no_trail(still(0));no_trail(still(1))
a.actions={};a.inventory={}
-- A keyframed parent can rotate a traditional animated rectangle. The
-- carrier index must remain the upper left cell after the compact remap.
local mixed=spec([[creature[pivot:0x0]=0:2:0:0:90:100
creature[part:wings,parent:body,span:2x1]=16,18@2]])
local ids,wrap,track=modules.patterns.prepare(mixed,mixed.rules)
mixed.rules=ids
local paint=wrap(assert(modules.markers.compile(mixed)))
local rows={}
for i=0,8 do
    tick=i
    local change=paint(view)
    for _,p in ipairs(change or {}) do
        assert(p.warp.angle==90)
        rows[p.id]=string.pack('<I8I2I2',0,p.index,0)
    end
    local output=track.apply{layers=rows}
    local wings=0
    for id,packed in pairs(output) do
        local tile=string.unpack('<I2',packed,9)
        if id:match('wings') then
            assert(tile==16+((i//2)%2)*2)
            wings=wings+1
        else assert(tile==0) end
    end
    assert(wings==2)
end

-- Compare the projected cell set to an independent corner/edge test for
-- every orientation with asymmetric extents, anchors and overscaling.
local function intersects(r,q,ox,oy,i,j)
    local c,s=math.cos(math.rad(q.angle)),math.sin(math.rad(q.angle))
    local left,top=-16*r.ax-q.px,-16*r.ay-q.py
    local faces={{c,s},{-s,c},{1,0},{0,1}}
    for _,axis in ipairs(faces) do
        local nx,ny=axis[1],axis[2]
        local lo,hi=math.huge,-math.huge
        for xx=0,r.w,r.w do
            for yy=0,r.h,r.h do
                local u=(left+16*xx)*q.scale/100
                local v=(top+16*yy)*q.scale/100
                local x=q.px+q.dx+ox+u*c-v*s
                local y=q.py+q.dy+oy+u*s+v*c
                lo=math.min(lo,x*nx+y*ny)
                hi=math.max(hi,x*nx+y*ny)
            end
        end
        local center=(16*i+8)*nx+(16*j+8)*ny
        local half=8*(math.abs(nx)+math.abs(ny))
        if center+half<=lo+1e-8 or center-half>=hi-1e-8 then return false end
    end
    return true
end
local compared=0
for angle=-180,180 do
    local r={w=3,h=2,ax=1,ay=1}
    local q={angle=angle,scale=25+((angle+180)*17)%176,dx=2,dy=-7,
        px=(angle*3)%17,py=(angle*5)%17}
    local cell,x1,x2,y1,y2=rig.project(r,q,-4,6)
    for i=-10,10 do
        for j=-10,10 do
            local visible=i>=x1 and i<=x2 and j>=y1 and j<=y2 and cell(i,j)~=nil
            assert(visible==intersects(r,q,-4,6,i,j),angle..' '..i..' '..j)
            compared=compared+1
        end
    end
end
print('PASS simulated format 10 joint transforms, transitions, grounded steps, weapon trails, masking, pause, remap and '..compared..' footprint comparisons')
