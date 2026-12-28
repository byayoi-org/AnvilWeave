-- Stock Lua, no game process. Use the real 0.17 encounter observer and the
-- 0.18 effect provider against anonymous unit, signal and map snapshots.
local path=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local function enum(names)
    local t={}
    for i,name in ipairs(names) do t[i-1]=name;t[name]=i-1 end
    return t
end
local types=enum{'Miasma','Steam','Mist','MaterialDust','MagmaMist','Smoke','Dragonfire','Fire',
    'Web','MaterialGas','MaterialVapor','OceanWave','SeaFoam','ItemCloud'}
local actions=enum{'Attack','Parry','Dodge','Block','ShootRangedWeapon'}
local clock=0
local state={units={active={}}}
local df={flow_type=types,unit_action_type=actions,global={world=state}}
local dfhack={units={isVisible=function(u)return not u.invisible end}}
local default={x1=0,x2=15,y1=0,y2=15,z=3}
local function map_block()
    local block={designation={},flows={}}
    for x=0,15 do
        block.designation[x]={}
        for y=0,15 do block.designation[x][y]={hidden=false} end
    end
    return block
end
local block=map_block()
local blocks={[0]=block}
local modules={
    hosts={
        tile_block=function(x,y,z)
            if z==3 then return blocks[(x//16)*4096+y//16] end
        end,
        unit_position=function(u)return u.x,u.y,u.z end,
        is_active=function(u)return not u.inactive end,
        is_alive=function(u)return not u.dead end,
        is_citizen=function(u)return u.citizen==true end,
    },
    ['host-time']={tick=function()return clock end}
}
for _,name in ipairs{'effects','encounter','patterns','manifest'} do
    local m=setmetatable({df=df,dfhack=dfhack,reqscript=function(k)
        return assert(modules[k:match('([^/]+)$')],k)
    end},{__index=_G})
    assert(loadfile(path..name..'.lua','t',m))()
    modules[name]=m
end

local parse,compile=modules.effects.parse,modules.effects.compile
for _,bad in ipairs{'effect','effect[]','fx[event:attack]','effect[flow:]',
        'effect[flow:NONE]','effect[flow:Mist,]','effect[flow:Mist,flow:Fire]',
        'effect[flow:Mist,event:block]','effect[event:block,spell:WIND]',
        'effect[spell:fire]','effect[spell:1CAST]','effect[spell:'..string.rep('A',49)..']',
        'effect[event:hit]','effect[style:rise]','effect[flow:Steam,count:2]',
        'effect[flow:Steam,style:still,life:0]','effect[flow:Mist,style:swirl]',
        'effect[flow:Fire,style:rise,count:0]','effect[flow:Fire,style:rise,count:9]',
        'effect[spell:A,style:ring,life:17]','effect[spell:A,style:ring,life:1]',
        'effect[event:attack,style:burst,life:02]','effect[event:dodge,opacity:120]'} do
    assert(not parse(bad),bad)
end
local row=parse('effect[style:ring,spell:FLAME_3,count:8,life:16]')
assert(row.spell=='FLAME_3' and row.count==8 and row.life==16 and row.style=='ring')
assert(parse('effect[event:wound,style:burst]').life==4)
for _,name in ipairs{'attack','shot','strike','block','parry','dodge','wound'} do
    assert(parse('effect[event:'..name..']').event==name)
end
local ok,why,key=compile{format=10,rules={['effect[flow:Rain]']=2}}
assert(not ok and why=='unknown_rule' and key=='effect[flow:Rain]')
ok,why,key=compile{format=10,rules={['effect[flow:Fire]']=2,['effect[style:ring,flow:Fire]']=3}}
assert(not ok and why=='duplicate_condition')
assert(not compile{format=9,rules={['effect[flow:Fire]']=0}})
local signals={}
local function run(rules,lines,effects)
    local spec={id='sample',format=10,rules=rules,opacity=255,layer=42,lines=lines,
        signals=function(v,t)assert(t==clock and v.z==3);return signals end,effects=effects or {}}
    local selectors,wrap,timeline=modules.patterns.prepare(spec,rules)
    spec.rules=selectors
    local fn=assert(compile(spec))
    if wrap then fn=wrap(fn) end
    local live={}
    return function(t,v)
        clock=t
        v=v or default
        local updates,removals=fn(v)
        local touched={}
        for _,id in ipairs(removals or {})do
            assert(live[id] and not touched[id])
            live[id]=nil;touched[id]=true
        end
        for _,p in ipairs(updates or {})do
            assert(#p.id<=64 and p.id:match('^[%w_.%-]+$') and not touched[p.id])
            touched[p.id]=true
            assert(p.x>=v.x1 and p.x<=v.x2 and p.y>=v.y1 and p.y<=v.y2 and p.z==v.z)
            assert(p.opacity>0 and p.opacity<=255 and p.atlas=='art' and p.layer==42)
            assert(not modules.hosts.tile_block(p.x,p.y,p.z).designation[p.x%16][p.y%16].hidden)
            assert(p.cut==7 and math.abs(p.dx)<=6 and math.abs(p.dy)<=8)
            live[p.id]=p
        end
        local rows={}
        for _,p in pairs(live)do rows[#rows+1]=p end
        table.sort(rows,function(a,b)return a.id<b.id end)
        local a,b=fn(v)
        assert(not a and not b,'paused presentation changed')
        return rows
    end,timeline
end

local function flow(name,depth,x,y,z)
    return {type=types[name],density=depth,flags={DEAD=false},pos={x=x or 3,y=y or 5,z=z or 3}}
end
local rules={['effect[flow:Mist]']=1,['effect[flow:Dragonfire]']=2}
local sky=run(rules,{['effect[flow:Mist]']=30,['effect[flow:Dragonfire]']=10})
local mist,breath=flow('Mist',72),flow('Dragonfire',72)
block.flows={mist,breath}
assert(sky(0)[1].index==2)
block.flows={breath,mist}
assert(sky(0)[1].index==2)
mist.density=73
assert(sky(0)[1].index==1)
mist.flags.DEAD=true
assert(sky(0)[1].index==2)
breath.density=0
assert(#sky(1)==0)
breath.density=15
breath.pos.z=4
assert(#sky(2)==0)
breath.pos.z=3
block.designation[3][5].hidden=true
assert(#sky(3)==0)
block.designation[3][5].hidden=false
assert(#sky(4,{x1=4,x2=16,y1=0,y2=15,z=3})==0)
assert(#sky(4)==1)
block.flows={{type=types.Mist},breath}
assert(#sky(4)==1)
local huge=setmetatable({}, {__len=function()return 8193 end})
block.flows=huge
assert(#sky(5)==0)
block.flows={breath}
local flames=run({['effect[flow:Dragonfire,style:burst]']=2})
for age=0,3 do
    local r=flames(age)
    local delta=({2,3,5,6})[age+1]
    local neg=math.floor(-1.5*(age+1)+.5)
    assert(#r==4 and r[1].dx==delta and r[2].dy==delta and r[3].dx==neg and r[4].dy==neg)
    for i,p in ipairs(r)do
        assert(p.opacity==({255,191,128,64})[age+1] and p.trail_age==(9-i)/8)
    end
end
assert(flames(4)[1].opacity==255)
assert(#flames(nil)==0)
assert(#sky(nil)==1)
block.flows={flow('Fire',85)}
local key='effect[flow:Fire,style:rise,count:8,life:16]'
local steam=run({[key]=3},nil,{[key]={frames={3,7}}})
for t=0,15 do
    local r=steam(t)
    assert(#r==8 and (r[1].index==3 or r[1].index==7))
    for i=2,#r do assert(r[i].index==r[1].index) end
end
local animated,tl=run({[key]=3},nil,{[key]={frames={3,7},ticks=1}})
local packet=string.pack('<I4I4I2I2',0,0,0,0)
for t=0,3 do
    local r=animated(t)
    assert(#r==8 and r[1].index==0)
    local mapped=assert(tl.apply{layers={[42]=packet}})
    assert(string.unpack('<I2',mapped[42],9)==(t%2==0 and 3 or 7))
end

local function unit(id,x)
    return {id=id,x=x,y=5,z=3,flags1={caged=false},body={wound_next_id=2,wounds={{id=1}}},actions={}}
end
local a,b=unit(10,3),unit(11,4)
state.units.active={a,b}
local act={type=actions.Attack,id=3,data={attack={target_unit_id=b.id,timer1=2}}}
a.actions={act}
local fight=run({['effect[flow:Fire]']=1,['effect[event:attack]']=2,['effect[event:strike]']=3,
    ['effect[event:shot]']=4,['effect[event:block]']=5,['effect[event:parry]']=6,
    ['effect[event:dodge]']=7,['effect[event:wound]']=8,['effect[spell:SUN]']=9})
assert(fight(5)[1].index==2)
act.data.attack.timer1=1
assert(fight(6)[1].index==3)
b.invisible=true
assert(fight(7)[1].index==1)
b.invisible=false
a.actions={{type=actions.ShootRangedWeapon,id=5,data={shootrangedweapon={target_unid=b.id,movewait=4}}}}
assert(fight(8)[1].index==4)
a.actions={{type=actions.Block,id=6}}
assert(fight(9)[1].index==5)
a.actions={{type=actions.Parry,id=7}}
assert(fight(10)[1].index==6)
a.actions={{type=actions.Dodge,id=8}}
assert(fight(11)[1].index==7)
a.body.wound_next_id=3
assert(fight(12)[1].index==7)
a.body.wound_next_id=4;a.body.wounds[2]={id=3}
assert(fight(13)[1].index==8)
signals={{token='SUN',x=3,y=5,z=3,id=1,age=0}}
assert(fight(13)[1].index==9)
signals[1].age=1
assert(fight(14)[1].index==8)
assert(fight(17)[1].index==7)
a.invisible=true
assert(fight(18)[1].index==1)
a.invisible=false
local c=unit(5,3)
state.units.active={a,b,c}
assert(fight(19)[1].index==1)
a.citizen=true
assert(fight(19)[1].index==7)

signals={}
a.actions={act}
local hit=run({['effect[event:strike,style:burst]']=10})
assert(#hit(10)==4)
a.actions={}
assert(hit(11)[1].opacity==191)
b.invisible=true
assert(#hit(12)==0)
b.invisible=false;a.actions={act}
assert(#hit(14)==4)
a.actions={};a.x=4
assert(#hit(15)==0)
a.x=3;a.actions={act}
assert(#hit(16)==4)
a.actions={}
assert(#hit(18)==0)
local spells=run({['effect[spell:WIND,style:ring,life:4,count:2]']=11})
local p={x=6,y=7,z=3,id=5,age=0,token='WIND'}
signals={p}
assert(#spells(1)==2)
p.age=3
local ring=spells(4)
assert(#ring==2 and ring[1].opacity==64 and ring[1].dy==6 and ring[2].dy==-6)
p.age=4
assert(#spells(5)==0)
p.age=0;p.z=4
assert(#spells(6)==0)
p.z=3
block.designation[6][7].hidden=true
assert(#spells(7)==0)
block.designation[6][7].hidden=false
signals={p,p}
assert(#spells(7)==0)
signals={p}
assert(#spells(8)==2)
signals={}
assert(#spells(9)==0)
print('PASS simulated effects, native-flow overlap, attack and wound cues, spell lifetime, animated variants, clipping and paused deltas')
