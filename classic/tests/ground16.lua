-- Stock Lua 5.3. Read-only contact tests with an independent elevation table.
-- The counts below are synthetic. No host or save is loaded.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local names={'FLOOR','PEBBLES','BOULDER','RAMP','STAIR_UP','STAIR_DOWN',
             'STAIR_UPDOWN','EMPTY','RAMP_TOP','WALL'}
local attrs={}
for i in ipairs(names) do attrs[i]={shape=i} end
local tiles,reads={},0
local function put(x,y,id,depth)
    local c={hidden=false,liquid_type=false,flow_size=depth,id=id}
    tiles[x*16+y]=c
    return c
end
local maps={}
function maps.getTileFlags(x,y,z)
    assert(z==4 and x>=0 and x<16 and y>=0 and y<16)
    return tiles[x*16+y]
end
function maps.getTileType(x,y,z)
    local c=assert(maps.getTileFlags(x,y,z))
    assert(c.hidden==false or c.hidden==0,'sampled a hidden shape')
    reads=reads+1
    return c.id
end
local motion=setmetatable({df={tiletype={attrs=attrs},tiletype_shape=names},
    dfhack={maps=maps}},{__index=_G})
local rig=setmetatable({},{__index=_G})
assert(loadfile(dir..'/../motion.lua','t',motion))()
assert(loadfile(dir..'/../rig.lua','t',rig))()
local function state(t,move)
    return {tick=t,x=8,y=8,z=4,move=move}
end
local function observe(s,old,pose,role)
    local g=motion.footfall(s,old,pose or 'stand',role)
    s.role=role -- the provider writes this when advancing the animation clock
    return g
end
local s=state(40)
assert(not observe(s))
local c=put(8,8,1,0)
for _,pose in ipairs{'swim','fly','dead','prone','sleep','unknown'} do
    assert(not observe(s,nil,pose))
end
for _,role in ipairs{'rider','passenger'} do assert(not observe(s,nil,'stand',role)) end
for _,value in ipairs{true,1,'0'} do c.hidden=value;assert(not observe(s)) end
c.hidden=nil;assert(not observe(s))
c.hidden=0
for _,depth in ipairs{-1,0.5,4,5,6,7,0/0,'1',true} do
    c.flow_size=depth;assert(not observe(s))
end
c.flow_size=nil;assert(not observe(s))
c.flow_size=1
for _,kind in ipairs{true,1,'water'} do c.liquid_type=kind;assert(not observe(s)) end
c.liquid_type=nil;assert(not observe(s))
assert(reads==0)
c.liquid_type=0
for _,id in ipairs{8,9,10,11,-1,1.5,'1'} do c.id=id;assert(not observe(s)) end
c.id=nil;assert(not observe(s))
c.id=1
assert(observe(s).shallow)
local rise={0,0,0,4,2,-2,2}
local lift={0,2,4,2,0,0,0,0}
local function planted(fn,slot)
    local q={dy=3}
    fn(slot,{contact='ground'},q)
    assert(q.dy==3)
    return q.planted
end
local function rounded(v)return math.floor(v+0.5) end
local cases=0
-- Compare dry and all three shallow-water depths on every supported shape.
-- X and Y use signed sixteenths so diagonal steps keep the cardinal timing.
for a=0,27 do
    local from,da=a//4+1,a%4
    for b=0,27 do
        local to,db=b//4+1,b%4
        local source,target=rise[from]-da,rise[to]-db
        put(8,8,to,db)
        for i,d in ipairs{{1,0},{1,-1},{0,-1},{-1,-1},{-1,0},{-1,1},{0,1},{1,1}} do
            local ox,oy=8-d[1],8-d[2]
            local origin=put(ox,oy,from,da)
            for k=0,16 do
                local v=state(120,'walking')
                v.step,v.ox,v.oy,v.dx,v.dy=120,ox,oy,-d[1]*k,-d[2]*k
                local old=state(119,'walking')
                old.last_stride,old.gait=119,112-(i-1)
                local g=assert(observe(v,old))
                assert(g.ground and g.dry==(db==0) and g.shallow==(db>0))
                assert(g[to<4 and 'floor' or to==4 and 'ramp' or 'stairs'])
                local f=k/16
                local front=rounded(f*source+(1-f)*target)
                local back=f>=0.5 and source or rounded(2*f*source+(1-2*f)*target)
                local fn=motion.adjust(rig,{state=v,old=old,ground=g},0)
                assert(planted(fn,'feet')==3-front-lift[i])
                assert(planted(fn,'forelegs')==3-front-lift[i])
                assert(planted(fn,'hindlegs')==3-back-lift[(i+3)%8+1])
                cases=cases+1
            end
            origin.hidden=true
            local v=state(120,'walking')
            v.step,v.ox,v.oy,v.dx,v.dy=120,ox,oy,-d[1]*8,-d[2]*8
            assert(not observe(v) and not v.gait)
        end
    end
end
assert(cases==106624)
-- Contact overrides only vertical inheritance. Unbound parts continue to
-- follow the body, and a paused sample must not advance or swap legs.
local rules={body={index=1,track={frames={1},duration=1,
    keys={{index=1,ticks=1,dx=3,dy=-8}}}},
    forelegs={index=2,parent='body',contact='ground'},
    hindlegs={index=3,parent='body',contact='ground'},
    face={index=4,parent='body'}}
put(8,8,6,2)
local function run(t,move,old,phase,role)
    local v=state(t,move)
    local g=assert(observe(v,old,'stand',role))
    assert(g.step==phase)
    local q=rig.sample(rules,t,motion.adjust(rig,{state=v,old=old,ground=g},0))
    assert(q.face.dx==3 and q.face.dy==-8 and q.hindlegs.dx==3)
    assert(q.forelegs.dy==4-(phase and lift[phase+1] or 0))
    assert(q.hindlegs.dy==4-(phase and lift[(phase+4)%8+1] or 0))
    return v
end
for wait=1,12 do
    local old=run(0,'e',nil,0)
    old=run(1,'e',old,1)
    for t=2,1+wait do old=run(t,'idle',old,nil) end
    local t=2+wait
    local phase=wait<=8 and 4 or 0
    old=run(t,'s',old,phase)
    for _=1,10 do old=run(t,'s',old,phase) end
    old=run(t+1,'s',old,phase+1)
    old=run(t+2,'idle',old,nil)
    old=run(t+3,'n',old,4-phase)
    run(t+4,'w',old,0,'carrier')
end
print(('PASS %d simulated contacts, dry and shallow, 8 directions, hidden origins, stride rests and pause'):format(cases))
