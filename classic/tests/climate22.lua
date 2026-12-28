-- Offline simulation. All map, time, snow and exposure data are fixtures.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local year,frame,reads=0,0,0
local time={year_tick=function()return year end,tick=function()return frame end}
local df={builtin_mats={WATER=6},matter_state={Powder=3},block_square_event_type={material_spatter=7}}
local exposed={outside=true,hidden=false,flow_size=0}
local function matrix(fill)
    local data={}
    for i=0,15 do
        data[i]={}
        for j=0,15 do data[i][j]=fill end
    end
    return data
end
local function powder(amount)
    return {getType=function()return 7 end,mat_type=6,mat_state=3,amount=matrix(amount)}
end
local block={designation=matrix(exposed),block_events={}}
local function load_block(x,y,z)
    reads=reads+1
    assert(x>=0 and y>=0 and x<257 and y<256 and z<3)
    return block
end
local host={dimensions=function()return 257,256,3 end,tile_block=load_block}
local env=setmetatable({df=df,reqscript=function(k)
    if k:match('/hosts$') then return host end
    assert(k:match('/host%-time$'))
    return time
end},{__index=_G})
assert(loadfile(dir..'/../climate.lua','t',env))()
local thaw='climate[kind:thaw]'
assert(env.parse(thaw).alpha==200 and env.parse('climate[kind:summer]').alpha==38)
for _,key in ipairs{'','soil','kind:snow','kind:Winter','kind:thaw,','alpha:10','kind:spring,alpha:0',
    'kind:spring,alpha:01','kind:spring,alpha:256','kind:thaw,alpha:2,alpha:4','kind:thaw,wind:auto'} do
    assert(not env.parse('climate['..key..']'),key)
end
local other='climate[alpha:10,kind:thaw]'
local bad={format=10,rules={[thaw]=0,[other]=1},lines={[thaw]=99,[other]=1}}
local fn,why,line=env.compile(bad)
assert(not fn and why=='duplicate_condition' and line==thaw)
assert(select(2,env.compile{format=9,rules={[thaw]=0}})=='unknown_rule')
local rules={}
for i,n in ipairs{'spring','summer','autumn','winter'} do
    rules['climate[kind:'..n..',alpha:240]']=i
end
local v={x1=15,x2=15,y1=15,y2=15,z=1}
local function simulate(spec,opacity)
    local run=assert(env.compile{format=10,layer=-5,opacity=opacity,rules=spec})
    local live={}
    return function()
        local put,drop=run(v)
        local seen={}
        for _,id in ipairs(drop or {}) do
            assert(live[id] and not seen[id])
            live[id],seen[id]=nil,true
        end
        for _,r in ipairs(put or {}) do
            assert(not seen[r.id] and r.id:match('^g%d+$') and #r.id<64)
            assert(r.layer==-5 and r.atlas=='art' and r.opacity>=1 and r.opacity<=255)
            assert(r.x>=v.x1 and r.x<=v.x2 and r.y>=v.y1 and r.y<=v.y2 and r.z==v.z)
            assert(r.climate_pass>=0 and r.climate_pass<=2)
            live[r.id],seen[r.id]=r,true
        end
        local result={}
        for _,r in pairs(live) do
            assert(not result[r.index])
            result[r.index]=r.opacity
        end
        local a,b=run(v)
        assert(not a and not b,'identical paused observation dirtied retained rows')
        return result,#(put or {}),#(drop or {})
    end
end

-- Calendar weights independently checked around all quantisation boundaries.
local step=simulate(rules)
local samples=0
for q=0,959 do
    for _,offset in ipairs{0,209,210,419} do
        year=q*420+offset
        local out=step()
        local a=q//240
        local weight=q%240+(offset>=210 and 1 or 0)
        assert((out[a+1] or 0)==240-weight and (out[(a+1)%4+1] or 0)==weight)
        samples=samples+1
    end
end
year=403200
assert(step()[1]==240)
year=209
assert(select(2,step())==0)
year=210
assert(select(2,step())==2)
year=nil
assert(not next((step())))
year=50400
local d={hidden=0,outside=1,flow_size=0}
block.designation[15][15]=d
assert(step()[2]==120)
d.outside=false
assert(not next((step())))
d.hidden,d.outside=true,true
assert(not next((step())))
d.hidden,d.outside=false,false

local melt=simulate({[thaw]=0})
local function quiet()assert(not next((melt())))end
local function wet(alpha)
    local out=melt()
    assert(out[0]==alpha,('expected %d, got %s'):format(alpha,tostring(out[0])))
end
local water=powder(60)
local amount=water.amount[15]
block.block_events={water}
quiet()
amount[15]=20
wet(200)
for n=1,11 do frame=n;wet(math.floor(200*(12-n)/12+0.5)) end
frame=12
quiet()
-- A complete disappearance is a valid cue, but never the first observation.
block.block_events={}
wet(200)
frame=13
wet(183)
block.block_events={water}
quiet()
amount[15]=0
wet(200)
frame=12
quiet()
amount[15]=30
quiet()
frame=25
amount[15]=0
quiet()
-- Hidden surfaces, unobserved cells, changes of elevation, flooded tiles,
-- unavailable data and unreadable events break continuity.
for _,change in ipairs{
    function(on)d.hidden=on end,
    function(on)d.flow_size=on and 1 or 0 end,
    function(on)v.z=on and 2 or 1 end,
    function(on)v.x1=on and 16 or 15;v.x2=v.x1 end,
    function(on)df.matter_state.Powder=on and 9 or 3 end,
    function(on)host.tile_block=on and function()error('unavailable')end or load_block end,
    function(on)if on then frame=nil else frame=25 end end,
    function(on)if on then block.block_events=nil else block.block_events={water} end end,
    function(on)block.block_events=on and setmetatable({},{__len=function()return 8193 end}) or {water} end,
    function(on)block.block_events=on and {water,water,water,water,water} or {water} end,
    function(on)block.block_events=on and {{getType=function()error('unknown')end}} or {water} end,
    function(on)if on then amount[15]=256 end end,
} do
    amount[15]=90
    quiet()
    change(true)
    quiet()
    change(false)
    amount[15]=10
    quiet()
    amount[15]=0
    wet(200)
end
-- Reordering events and removing non-snow deposits do not create water.
local dust=powder(123)
dust.mat_type=9
local ice=powder(255)
ice.mat_state=1
local second=powder(1)
amount[15]=41
block.block_events={water,dust,ice,second}
quiet()
block.block_events={second,water}
quiet()
amount[15],second.amount[15][15]=2,40
quiet()
block.block_events={water}
wet(200)
local scaled=simulate({[thaw]=0},128)
assert(not next((scaled())))
amount[15]=1
assert(scaled()[0]==100)
local reset=simulate({[thaw]=0})
assert(not next((reset())))
-- Dense dual tint plus thaw must fit. Above the two limits, collapse to
-- a single tint or none, preserving the independently bounded thaw layer.
v={x1=0,y1=0,x2=255,y2=59,z=1}
block.designation=matrix(exposed)
block.block_events={powder(20)}
rules[thaw]=0
local dense=assert(env.compile{format=10,rules=rules})
assert(#dense(v)==30720)
block.block_events={}
local edits=dense(v)
assert(#edits==2048 and edits[1].climate_pass==0)
assert(not dense(v))
v.y2=119
local add,del=dense(v)
assert(#add==30720 and #del==15360 and add[1].opacity==240)
v.y2=120
add,del=dense(v)
assert(#add==0 and #del==30720)
v.y2=255
assert(not dense(v))
reads=0
v.x2=256
add,del=dense(v)
assert(#add==0 and #del==2048 and reads==0)
print(('PASS %d simulated annual blends, 12-tick melt, unknown cues, pause, history invalidation, 32768 rows'):format(samples))
