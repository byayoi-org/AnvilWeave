-- Stock Lua, synthetic map. Check the real light provider and the 16x16
-- streaming scheduler. No native map, window or save is used.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local W,H=35,34
local blocks,reads,year,clock_reads={},0,842,0
local host={}
function host.dimensions() return W,H,2 end
function host.tile_block(x,y,z)
    assert(x>=0 and y>=0 and x<W and y<H and z==1)
    reads=reads+1
    return blocks[x//16*16+y//16]
end
local function region(x,y)
    return {size=16,x1=x,y1=y,x2=math.min(W-1,x+15),y2=math.min(H-1,y+15),z=1}
end
local function reset()
    for x=0,W-1,16 do
        for y=0,H-1,16 do
            local b={designation={}}
            blocks[x//16*16+y//16]=b
            for i=0,math.min(15,W-x-1) do
                b.designation[i]={}
                for j=0,math.min(15,H-y-1) do
                    b.designation[i][j]={hidden=false,light=true,outside=true,subterranean=false,flow_size=0}
                end
            end
        end
    end
end
local function cell(x,y)
    if x<0 or y<0 or x>=W or y>=H then return end
    local b=blocks[x//16*16+y//16]
    return b and b.designation[x%16][y%16]
end
local modules={hosts=host,['host-time']={
    year_tick=function() clock_reads=clock_reads+1;return year end,
    tick=function()return year end}}
for _,name in ipairs{'light','spatial','patterns'} do
    local m=setmetatable({reqscript=function(key)
        return assert(modules[key:match('([^/]+)$')],key)
    end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',m))()
    modules[name]=m
end
local light,spatial=modules.light,modules.spatial
assert(light.parse('light[zone:outside]').alpha==64)
for _,zone in ipairs{'lit','dark','inside','outside','underground','magma','glow'} do
    for _,time in ipairs{'dawn','day','dusk','night'} do
        local r=assert(light.parse('light[alpha:255,time:'..time..',zone:'..zone..']'))
        assert(r.zone==zone and r.time==time and r.alpha==255)
    end
end
for _,bad in ipairs{'light','light[]','light[time:day]','light[zone:surface]','light[zone:lit,zone:lit]',
    'light[zone:dark,time:dawn,time:day]','light[zone:inside,time:midday]','light[zone:outside,]',
    'light[zone:inside,alpha:0]','light[zone:glow,alpha:256]','light[zone:lit,alpha:1.5]','light[zone:lit,red:1]'} do
    assert(not light.parse(bad),bad)
end
local key='light[zone:lit]'
local bad,code,pos=light.compile{format=9,rules={[key]=0}}
assert(not bad and code=='unknown_rule' and pos==key)
local dup='light[alpha:67,zone:lit]'
bad,code,pos=light.compile{format=10,rules={[key]=0,[dup]=1},lines={[key]=3,[dup]=4}}
assert(not bad and code=='duplicate_condition' and pos==dup)
for i=0,2399 do
    year=i
    local h=i//50%24
    assert(light.phase()==((h<5 or h>=19) and 'night' or h<7 and 'dawn' or h<17 and 'day' or 'dusk'))
end
for _,t in ipairs{-1,1.1,false,'500',math.huge} do year=t;assert(not light.phase()) end
reset()
local function compile(rules,opacity)
    local f,e,k,watch=light.compile{format=10,rules=rules,opacity=opacity,layer=-7}
    assert(f and watch and not e and not k)
    return f,watch
end
local center=region(16,16)
local f,watch=compile({[key]=0},128)
local clock0=clock_reads
local rows=f(center)
assert(#rows==256 and rows[1].index==0 and rows[1].opacity==32 and reads==1)
assert(#watch(center)==256 and reads==2 and clock_reads==clock0)
assert(#compile({[key]=0},0)(center)==0)
assert(not watch({x1=1,y1=0,x2=5,y2=1,size=16,z=1}))
assert(not watch({x1=0,y1=0,x2=16,y2=15,size=16,z=1}))
local outside='light[zone:outside]'
local dusk='light[zone:outside,time:dusk,alpha:171]'
f,watch=compile({[outside]=0,[dusk]=0},200)
year=842
local day=watch(center)
assert(#day==256 and f(center)[1].opacity==50)
year=850
assert(watch(center)~=day and f(center)[1].opacity==134)
year=nil
assert(watch(center)==day)
assert(#compile({[dusk]=2})(center)==0)
local blind=setmetatable({hidden=true},{__index=function()error('hidden field read')end})
local function replace(x,y,d)blocks[x//16*16+y//16].designation[x%16][y%16]=d end
local function lava(x,y)
    local d=cell(x,y)
    d.flow_size,d.liquid_type=1,true
end
local glow='light[zone:glow]'
local magma='light[zone:magma]'
f,watch=compile({[magma]=1,[glow]=2})
local first=watch(center)
for _,p in ipairs{{15,18},{32,22},{18,15},{22,32}} do lava(p[1],p[2]) end
lava(15,15)
reads=0
local changed=watch(center)
assert(reads==5 and changed~=first and #changed==256)
assert(#f(center)==4)
for _,p in ipairs{{15,18},{32,22},{18,15},{22,32}} do replace(p[1],p[2],blind) end
assert(watch(center)==first and #f(center)==0)
lava(20,20)
assert(#f(center)==5)
cell(20,20).flow_size=0
assert(#f(center)==0)
for x=16,31 do for y=16,31 do replace(x,y,blind) end end
reads=0
assert(#f(center)==0 and reads==1)

-- Cross-check every cell against a map-wide oracle, including partial
-- blocks, changing hidden borders and mixed booleans from old adapters.
local function yes(v)return v==true or v==1 end
local function hot(x,y)
    local d=cell(x,y)
    return d and not yes(d.hidden) and d.flow_size>0 and yes(d.liquid_type)
end
local rules={[magma]=1,[glow]=2,['light[zone:underground]']=3,
             ['light[zone:dark]']=4,[outside]=5,['light[zone:inside]']=6,[dusk]=7}
f,watch=compile(rules)
local function oracle(x,y)
    local d=cell(x,y)
    if yes(d.hidden) then return end
    if hot(x,y) then return 1 end
    if hot(x-1,y) or hot(x+1,y) or hot(x,y-1) or hot(x,y+1) then return 2 end
    if yes(d.subterranean) then return 3 end
    if not yes(d.light) then return 4 end
    if not yes(d.outside) then return 6 end
    return year==850 and 7 or 5
end
local seed=613
local function roll(n)
    seed=(seed*48271)%2147483647
    return seed%n
end
local checked=0
for trial=1,16 do
    reset()
    year=trial%2==0 and 850 or 250
    for x=0,W-1 do for y=0,H-1 do
        local d=cell(x,y)
        if roll(6)==0 then replace(x,y,blind)
        else
            d.outside,d.light,d.subterranean=roll(2),roll(2)==1,roll(3)==0
            d.hidden=0
            if roll(8)==0 then d.flow_size=roll(8);d.liquid_type=roll(2) end
        end
    end end
    local seen={}
    for x=0,W-1,16 do for y=0,H-1,16 do
        local r=region(x,y)
        local token=watch(r)
        assert(#token==(r.x2-x+1)*(r.y2-y+1) and #token<=256)
        for _,tile in ipairs(f(r)) do
            local k=tile.x*H+tile.y
            assert(tile.layer==-7 and tile.z==1 and tile.atlas=='art' and not seen[k])
            assert(tile.opacity==(tile.index==7 and 171 or 64))
            seen[k]=tile.index
        end
    end end
    for x=0,W-1 do for y=0,H-1 do
        assert(oracle(x,y)==seen[x*H+y])
        checked=checked+1
    end end
end

-- Use the same region limits as the runtime. A full-time jump drops all
-- old regions. At a fixed time, only changed cells trigger a rebuild.
reset()
year=842
local scene=assert(spatial.stream(f,{watch=watch,checks_per_frame=2,prefetch=0,loads_per_frame=4,max_regions=128,budget_us=900}))
scene.reader,scene.season_reader=watch,light.phase
local v={x1=0,y1=0,x2=W-1,y2=H-1,z=1,map_w=W,map_h=H,depth=2}
local owner={scene=scene,atlases={art={slot=1}}}
local function advance()
    assert(spatial.prepare(scene,v,owner,function(t)return #t end,function(_,t)return t end))
    assert(not scene.problem and scene.watch_errors==0)
end
for i=1,9 do advance() end
assert(scene.loads==9 and scene.count==W*H and scene.pending==0)
year=850
advance()
assert(scene.loads==13 and scene.pending==5 and scene.season_changes==1)
advance();advance()
assert(scene.loads==18 and scene.count==W*H)
replace(2,2,blind)
for i=1,9 do advance() end
assert(scene.count==W*H-1 and scene.loads==19)
lava(15,8)
for i=1,9 do advance() end
assert(scene.loads==21 and scene.updates==3)
local invalid=blocks[0]
blocks[0]=nil
for i=1,9 do advance() end
assert(scene.count==W*H-256)
blocks[0]=invalid
for i=1,9 do advance() end
assert(scene.count==W*H-1)
print(('PASS %d simulated ambient/edge cells, time phases, hidden data, local magma, partial regions and cache invalidation'):format(checked))
