-- Standalone fixtures. Keep native tree lookup bounded and never hold a
-- pointer when the map unloads. No game process is required.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick,year,wind=0,600,0
local world,plants,access,amount={},{},0,{}
local function key(x,y) return x*65536+y end
local function block(x,y)
    local id=key(x//16,y//16)
    if not world[id] then
        local b={tiletype={},designation={}}
        for i=0,15 do
            b.tiletype[i]={};b.designation[i]={}
            for j=0,15 do
                b.tiletype[i][j]=1
                b.designation[i][j]={hidden=false,outside=true,flow_size=0}
            end
        end
        world[id]=b
    end
    return world[id]
end
local function tile(x,y,n)
    local b=block(x,y)
    b.tiletype[x%16][y%16]=n
    return b.designation[x%16][y%16]
end
local function tree(x,y,h)
    tile(x,y,2).outside=false
    local p={pos={x=x,y=y,z=0},tree_info={body_height=h}}
    plants[key(x,y)]=p
    return p
end
local df={tiletype={attrs={{shape=1},{shape=2,material=1},{shape=3},{shape=4},{shape=2,material=2}}},
          tiletype_shape={'FLOOR','WALL','SHRUB','EMPTY'},tiletype_material={'TREE','STONE'}}
local modules={hosts={tile_block=block,dimensions=function()return 256,256,1 end,
    plant_at=function(x,y)access=access+1;return plants[key(x,y)] end},
    ['host-time']={tick=function()return tick end,year_tick=function()return year end},
    wind={sample=function()return wind end}}
local function module(name)
    local env=setmetatable({df=df,reqscript=function(k)return assert(modules[k:match('[^/]+$')])end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    modules[name]=env
    return env
end
local meadow=module('meadow')
function meadow.snow(b,i,j)return amount[b] and amount[b][key(i,j)] or 0 end
local grove=module('grove')
local rules={}
for i,n in ipairs{'nw','n','ne','w','center','e','sw','trunk','se','shadow','frost','petal','leaf','shrub'} do
    rules['grove[kind:'..n..']']=i
    assert(grove.parse('grove[kind:'..n..']').alpha>0)
end
for _,s in ipairs{'','kind:n,','kind:k','alpha:32','kind:n,alpha:0','kind:n,alpha:256','kind:n,kind:w','kind:e,alpha:3,alpha:5'} do
    assert(not grove.parse('grove['..s..']'))
end
assert(not grove.compile{format=9,rules=rules})
local api=assert(grove.compile{format=10,rules=rules})
local v={x1=10,y1=10,x2=21,y2=21,z=0}
local function snapshot()
    local fresh=assert(grove.compile{format=10,rules=rules})
    local rows=assert(fresh(v))
    local out={}
    for _,r in ipairs(rows) do
        local k=r.index
        out[k]=out[k] or {}
        out[k][#out[k]+1]=r
    end
    return out
end
local p=tree(16,16,10)
tile(18,15,3)
local r=snapshot()
for i=1,9 do
    local q=r[i][1]
    assert(q.x==15+(i-1)%3 and q.y==14+(i-1)//3 and q.opacity==255 and q.grove_pass==2+(i-1)//3)
end
assert(r[10][1].y==17 and r[10][1].x==16 and r[12] and r[14] and not r[13])
assert(api(v) and not api(v))
tick,wind=2,2
r=snapshot()
assert(r[1][1].dx==6 and r[4][1].dx==2 and r[8][1].dx==0 and r[14][1].dx==2)
assert(r[12][1].dx==8 and r[12][1].dy==8)
tile(17,14,1).hidden=true
r=snapshot()
assert(not r[3] and r[2][1].cut==1 and r[12][1].cut==5)
tile(17,14,1).hidden=false
tile(17,14,1).flow_size=4
assert(not snapshot()[3])
tile(17,14,1).flow_size=0
for _,d in ipairs{{299,0},{300,3,-1},{399,3,-1},{400,2,-1},{519,2,-1},{520,1,0},
                 {679,1,0},{680,2,1},{799,2,1},{800,3,1},{899,3,1},{900,0}} do
    year=d[1];r=snapshot()
    assert(#(r[10] or {})==d[2])
    for _,q in ipairs(r[10] or {}) do
        assert(q.x==16+(q.y-16)*d[3] and q.opacity==104-(q.y-17)*20)
    end
end
year=202450
assert(snapshot()[13] and not snapshot()[12])
tile(18,18,1).outside=false
assert(#snapshot()[10]==1)
tile(18,18,1).outside=true
p.tree_info.body_height=2
assert(#snapshot()[10]==2)
amount[block(16,16)]={[0]=65}
r=snapshot()
assert(r[11][1].opacity==165 and r[11][1].dx==6 and not r[13])
amount={}
tick,wind=9,-1
r=snapshot()
assert(r[13][1].x==14 and r[13][1].dx==14 and r[13][1].y==16)
tick=16
assert(not snapshot()[13])
year=302400
tick=0
assert(not snapshot()[10] and not snapshot()[12] and not snapshot()[13])
p.pos.z=1
assert(not snapshot()[8])
p.pos.z=0
p.tree_info=nil
assert(not snapshot()[8])
access=0
tile(16,16,2).hidden=true
assert(not snapshot()[8] and access==0)
tile(16,16,2).hidden=false
tree(16,16,5)
tree(18,16,5)
r=snapshot()
assert(#r[3]==2 and #r[1]==1 and #r[8]==2)
v.y2=14
r=snapshot()
assert(#r[2]==2 and not r[8])
v.x1=-1
local edits,removed=api(v)
assert(#edits==0 and #removed>0 and not api(v))
v={x1=0,y1=0,x2=255,y2=255,z=0}
for x=0,255 do for y=0,255 do tile(x,y,2) end end
access=0
api(v)
assert(access==2048)
print('PASS grove roots, world edges, halo, overlap, sun, wind, diagonal clipping, cycle, powder, invalidation and lookup ceiling')
