-- Stock Lua only. All the world data below are fixtures, not real captures.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local clock,blocks,signals=0,{},{}
local world={units={active={}},event={fires={}}}
local types={[0]='Fire','Dragonfire','Mist',Fire=0,Dragonfire=1,Mist=2}
local df={flow_type=types,global={world=world},unit_action_type={[0]='Attack'}}
local v={x1=0,x2=63,y1=0,y2=63,z=1}
local function tile_block(x,y,z)
    assert(x>=0 and x<=63 and y>=0 and y<=63 and z==1)
    local i=(x//16)*4+y//16
    if not blocks[i] then
        local b={designation={},flows={}}
        for m=0,15 do
            b.designation[m]={}
            for n=0,15 do b.designation[m][n]={hidden=false} end
        end
        blocks[i]=b
    end
    return blocks[i]
end
local function flag(x,y)
    return tile_block(x,y,1).designation[x%16][y%16]
end
local function flow(x,y,kind,density)
    local list=tile_block(x,y,1).flows
    local f={type=kind or types.Fire,flags={DEAD=false},density=density or 50,pos={x=x,y=y,z=1}}
    list[#list+1]=f
    return f
end
local mods={hosts={tile_block=tile_block,is_active=function()return true end,
    unit_position=function(u)return u.x,u.y,1 end,
    is_alive=function()return true end,is_citizen=function()return true end},
    ['host-time']={tick=function()return clock end}}
for _,name in ipairs{'effects','encounter'} do
    local e=setmetatable({df=df,dfhack={units={isVisible=function(u)return not u.hidden end}},
        reqscript=function(key)return assert(mods[key:match('([^/]+)$')]) end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',e))()
    mods[name]=e
end
local parse,compile=mods.effects.parse,mods.effects.compile
for _,r in ipairs{'track:0','track:5','track:02','alpha:0','alpha:256','alpha:-1','delay:16','delay:15,life:2',
        'radius:2','reach:1','style:glow,count:2','style:glow,reach:1','style:glow,radius:0',
        'style:glow,radius:5','style:glow,delay:9','style:ring,reach:4','style:burst,radius:3','front:inner'} do
    assert(not parse('effect[flow:Fire,'..r..']'),r)
end
for _,r in ipairs{'flow:Mist','event:strike','spell:GLOW'} do
    assert(not parse('effect['..r..',front:new]'))
end
assert(parse('effect[flow:Fire,life:16]').life==16)
assert(parse('effect[flow:Fire,delay:15,life:1]').delay==15)
local glow=parse('effect[flow:Dragonfire,style:glow]')
assert(glow.radius==2 and glow.life==8 and glow.alpha==96 and glow.track==1 and glow.delay==0)
local _,code=compile{format=10,rules={['effect[spell:B]']=1,['effect[spell:B,track:1,delay:1]']=2}}
assert(code=='duplicate_condition')
local function model(rules,opacity)
    local fn=assert(compile{format=10,layer=42,rules=rules,opacity=opacity or 255,signals=function()return signals end})
    local state={}
    return function(t,view)
        clock=t
        view=view or v
        local changed,removed=fn(view)
        local touched={}
        for _,id in ipairs(removed or {}) do
            assert(state[id])
            state[id]=nil
            touched[id]=true
        end
        for _,row in ipairs(changed or {}) do
            assert(#row.id<=64 and row.id:match('^[%w_.%-]+$') and not touched[row.id])
            touched[row.id]=true
            state[row.id]=row
        end
        local rows,fragments={},0
        for _,q in pairs(state) do
            assert(q.z==1 and q.layer==42 and q.atlas=='art' and q.opacity>=1 and q.opacity<=255)
            assert(q.fx_track>=1 and q.fx_track<=4 and math.abs(q.dx)<16 and math.abs(q.dy)<16)
            local function check(x,y)
                assert(x>=view.x1 and x<=view.x2 and y>=view.y1 and y<=view.y2 and not flag(x,y).hidden)
                fragments=fragments+1
            end
            local sx,sy=q.dx<0 and -1 or 1,q.dy<0 and -1 or 1
            check(q.x,q.y)
            if q.cut&1==0 then check(q.x+sx,q.y) end
            if q.cut&2==0 then check(q.x,q.y+sy) end
            if q.cut&4==0 then check(q.x+sx,q.y+sy) end
            rows[#rows+1]=q
        end
        assert(fragments<=32768)
        table.sort(rows,function(a,b)return a.id<b.id end)
        local a,b=fn(view)
        assert(not a and not b,'paused frame dirtied a retained row')
        return rows,fragments
    end
end
local function at(rows,x,y,track)
    for _,r in ipairs(rows) do
        if r.x==x and r.y==y and (not track or r.fx_track==track) then return r end
    end
end
local function of(rows,track)
    local out={}
    for _,q in ipairs(rows) do if q.fx_track==track then out[#out+1]=q end end
    return out
end

-- Four independent layers from a single spell, with delays and a moving
-- anchor that crosses a map-block boundary. Opacity is modulated once.
local run=model({
    ['effect[spell:STORM,style:glow,radius:2,life:8]']=1,
    ['effect[spell:STORM,track:2,style:burst,reach:2,count:4,life:4]']=2,
    ['effect[spell:STORM,track:3,style:rise,reach:3,count:1,life:4,delay:2]']=3,
    ['effect[spell:STORM,track:4,life:1,delay:7,alpha:127]']=4})
local pulse={id=1,x=15,y=16,z=1,age=0,token='STORM'}
signals={pulse}
local function sample(t)
    pulse.age=t
    return run(10+t)
end
local a,n=sample(0)
assert(#a==17 and n==21)
assert(at(a,15,16,1).opacity==96 and at(a,15,16,1).glow)
assert(at(a,16,16,1).opacity==64 and at(a,17,16,1).opacity==32 and not at(a,17,17,1))
assert(at(a,16,17,1).opacity==51)
local p=of(a,2)
assert(p[1].dx==8 and p[1].cut==6 and p[2].dy==8 and p[2].cut==5)
assert(p[3].dx==-8 and p[4].dy==-8 and not p[4].glow)
a,n=sample(1)
assert(n==17 and at(a,16,16,2).dx==0 and at(a,16,16,2).opacity==191)
a=sample(2)
assert(#of(a,3)==1 and at(a,15,16,1).opacity==72)
a=sample(3)
assert(at(a,17,16,2).opacity==64 and at(a,13,16,2) and at(a,15,14,2) and at(a,15,18,2))
assert(at(sample(4),15,16,1).opacity==48)
assert(at(sample(5),15,13,3).dy==0)
assert(#sample(6)==13)
assert(at(sample(7),15,16,4).opacity==127)
assert(#sample(8)==0)
-- A hidden intermediate cell blocks both the distant emitter projection
-- and the radial halo. Do not leak a corner across missing neighbours.
flag(16,16).hidden=true
a=sample(0)
assert(of(a,2)[1].cut==7 and not at(a,16,16,1) and not at(a,16,17,1))
a=sample(3)
assert(not at(a,17,16))
flag(16,16).hidden=false
pulse.age=3
a=run(13,{x1=15,y1=16,x2=17,y2=18,z=1})
assert(at(a,17,16,2) and not at(a,13,16,2))
signals={}
-- Co-located discs on the same track merge by strength. Other tracks
-- remain independent even if the art index is the same.
local merge=model({
    ['effect[flow:Fire,style:glow,radius:2,alpha:180]']=0,
    ['effect[flow:Mist,style:glow,radius:1,alpha:240]']=1,
    ['effect[flow:Fire,style:glow,radius:2,alpha:180,track:2]']=2},128)
flow(15,15)
flow(17,15,types.Mist)
a=merge(0)
assert(at(a,15,15,1).opacity==90 and at(a,17,15,1).opacity==120)
assert(at(a,16,15,1).opacity==60 and at(a,16,15,1).index==0)
assert(at(a,16,15,2).opacity==60 and #of(a,2)==13)
assert(#of(a,1)==16)
blocks={}

-- Airborne and map fires share one frontier, even at a block seam. A
-- classified spread has to be continuous, revealed and adjacent.
local front=model({
    ['effect[flow:Fire]']=0,
    ['effect[flow:Fire,track:2,front:edge]']=1,
    ['effect[flow:Fire,track:3,front:new,life:2,delay:1]']=2,
    ['effect[flow:Fire,track:4,front:new]']=3,
    ['effect[flow:Dragonfire,track:4,front:new]']=4})
world.event.fires={{pos={x=15,y=15,z=1},timer=10},{pos={x=14,y=15,z=1},timer=0}}
assert(#front(0)==2)
flow(15,15)
flow(16,15)
flow(15,14)
flow(15,16)
flow(14,15)
flow(15,13,types.Dragonfire)
a=front(1)
assert(not at(a,15,15,2) and #of(a,1)==5 and #of(a,2)==4 and #of(a,4)==4)
assert(at(a,16,15,4) and not at(a,15,13,4))
a=front(2)
assert(#of(a,3)==4 and #of(a,4)==0)
assert(#of(front(3),3)==4 and #of(front(4),3)==0)
flag(17,15).hidden=true
flow(17,15)
assert(not at(front(5),17,15))
flag(17,15).hidden=false
assert(not at(front(6),17,15,4))
flow(18,15)
assert(not at(front(8),18,15,4))
flow(19,15)
assert(not at(front(7),19,15,4))
flow(16,13,types.Dragonfire)
assert(at(front(8),16,13,4).index==4)
front(9,{x1=14,y1=14,x2=15,y2=16,z=1})
assert(#of(front(10),4)==0)
world.event=nil
blocks={}
assert(#front(11)==0)
flow(15,15)
assert(#front(12)==2)
blocks={}

-- A live actor carries a pulse. After a short attack, its explicitly
-- delayed tracks can finish in place but must stop on target loss.
local actor={x=14,y=15,id=23,flags1={caged=false},actions={{type=0,id=61,data={attack={target_unit_id=24,timer1=2}}}}}
local other={x=16,y=15,id=24,flags1={caged=false},actions={}}
world.units.active={actor,other}
local cue=model({
    ['effect[event:attack,style:glow,life:8]']=0,
    ['effect[event:attack,track:2]']=1,
    ['effect[event:strike,style:ring,reach:1,delay:1,count:2,life:3,track:3]']=2})
assert(at(cue(4),14,15,1).opacity==96)
actor.x=15
a=cue(5)
assert(at(a,15,15,1).opacity==89 and at(a,15,15,2) and not at(a,12,15))
actor.actions[1].data.attack.timer1=1
assert(#cue(6)==0)
actor.actions={}
assert(#cue(7)==2)
other.hidden=true
assert(#cue(8)==0)

-- A single crossing sprite can consume four fragments. Exact budget is
-- enforced even when a queue of competing area lights is also present.
local crowded=model({
    ['effect[flow:Mist,style:ring,reach:3,count:8,life:13]']=0,
    ['effect[flow:Mist,style:glow,radius:4,track:2]']=1,
    ['effect[flow:Mist,style:burst,reach:2,count:8,track:3]']=2})
for x=0,63 do for y=0,63 do flow(x,y,types.Mist) end end
a,n=crowded(13)
assert(#a>4000 and n>8192 and n<=32768 and #of(a,2)==0)
blocks={}
assert(#crowded(14)==0)
print('PASS simulated multi-track timelines, 4-way split clipping, light merge, ground/flow fronts, moving attacks, budget')

-- Wall-aware glow is opt-in. Re-evaluate terrain even when time is paused.
assert(not parse('effect[spell:BLAZE,style:ring,occlude:walls]'))
assert(not parse('effect[spell:BLAZE,style:glow,occlude:doors]'))
df.tiletype={attrs={[1]={shape=1},[2]={shape=4}}}
df.tiletype_shape={[1]='FLOOR',[4]='WALL'}
blocks={}
local tile=tile_block(8,8,1)
tile.tiletype={}
for x=0,15 do
    tile.tiletype[x]={}
    for y=0,15 do tile.tiletype[x][y]=1 end
end
signals={{id=1,x=8,y=8,z=1,age=1,token='BLAZE'}}
local glowrun=model({['effect[spell:BLAZE,style:glow,occlude:walls,radius:4,life:16]']=1,
    ['effect[spell:BLAZE,style:glow,track:2,radius:4,life:16]']=2})
local pixels=glowrun(50)
assert(at(pixels,10,8,1) and at(pixels,9,9,1))
tile.tiletype[9][8]=2
pixels=glowrun(50)
assert(not at(pixels,10,8,1) and not at(pixels,9,9,1))
assert(at(pixels,10,8,2) and at(pixels,9,9,2) and at(pixels,6,8,1))
tile.tiletype[9][8]=1
flag(9,8).hidden=true
pixels=glowrun(50)
assert(not at(pixels,10,8,1) and not at(pixels,10,8,2))
flag(9,8).hidden=false
assert(at(glowrun(50),10,8,1))
print('PASS opt-in wall, corner, hidden cell, legacy track and paused glow')
