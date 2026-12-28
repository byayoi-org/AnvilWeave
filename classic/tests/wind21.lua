-- Simulated weather, flow, site and calendar. No game or renderer.
local path=(arg[0]:gsub('\\','/'):match('^(.*)/') or '.')..'/../'
local frame,time,queries=0,370442,0
local site={pos={x=13,y=19}}
local flags={}
local function reset()
    for _,name in ipairs{'east','west','north','south'} do
        flags[name..'_1'],flags[name..'_2']=false,0
    end
end
reset()
local df={global={current_weather={}},weather_type={Rain=1,Snow=2},
    flow_type={[5]='Smoke',Smoke=5,[1]='Steam',Steam=1}}
local function forecast(kind)
    local grid=df.global.current_weather
    for x=0,4 do
        grid[x]={}
        for y=0,4 do grid[x][y]=kind end
    end
end
local sky={designation={},flows={{type=5,pos={x=8,y=8,z=0},density=30,flags={DEAD=false}}}}
for i=0,15 do
    local col={}
    sky.designation[i]=col
    for j=0,15 do col[j]={hidden=false,outside=true} end
end
local mods={
    hosts={
        tile_block=function()return sky end,dimensions=function()return 16,16,1 end,
        region_biome=function(x,y)
            queries=queries+1
            assert(x==13 and y==19)
            return {wind=flags}
        end,
    },
    ['host-site']={current=function()return site end},
    ['host-time']={year_tick=function()return time end,tick=function()return frame end},
}
for _,name in ipairs{'wind','weather','smoke','manifest'} do
    local m=setmetatable({df=df,reqscript=function(key)
        return assert(mods[key:match('([^/]+)$')],key)
    end},{__index=_G})
    assert(loadfile(path..name..'.lua','t',m))()
    mods[name]=m
end
local function breeze(speed,source,basis)
    local actual,tag,sign=mods.wind.sample()
    assert(actual==speed and tag==source and sign==basis,table.concat({actual,tag,sign},'/'))
end
breeze(-1,'visual_cycle',1)
time=370500
breeze(-2,'visual_cycle',1)
flags.west_2=true
breeze(2,'region_morning',-1)
flags.east_1=1
breeze(-2,'visual_cycle',1) -- conflicting tendencies
flags.west_2=false
breeze(-2,'region_morning',1)
flags.east_2='bad'
breeze(-2,'visual_cycle',1)
reset()
flags.south_1=1
breeze(0,'region_morning',0)
flags.north_2=true
breeze(-2,'visual_cycle',1)
local valid_site=site
site=nil
breeze(-2,'visual_cycle',1)
site={pos={x=0/0,y=-2}}
local previous=queries
breeze(-2,'visual_cycle',1)
assert(queries==previous)
site=valid_site
local getter=mods.hosts.region_biome
mods.hosts.region_biome=function()error('unsupported')end
breeze(-2,'visual_cycle',1)
mods.hosts.region_biome=getter
for _,invalid in ipairs{-1,0/0,1.5,false,'0',math.huge} do
    time=invalid
    breeze(0,'unavailable',0)
end
time=nil
breeze(0,'unavailable',0)
reset()

for _,kind in ipairs{'weather[kind:rain','smoke[kind:Smoke'} do
    local function manifest(w)
        return mods.manifest.parse('format=10\n'..kind..',wind:'..w..']=0','test')
    end
    assert(manifest('auto'))
    for _,bad in ipairs{'AUTO','Auto','auto2','auto,wind:1','auto,wind:auto','wind','-3','3'} do
        assert(not manifest(bad),bad)
    end
end

local view={x1=0,x2=15,y1=0,y2=15,z=0}
local function make(mod,rules)
    local compiled=assert(mods[mod].compile{format=10,rules=rules})
    local live={}
    return function()
        local add,remove=compiled(view)
        for _,id in ipairs(remove or {}) do assert(live[id]);live[id]=nil end
        for _,row in ipairs(add or {}) do live[row.id]=row end
        local a,b=compiled(view)
        assert(not a and not b,'unchanged frame produced new wind edits')
        return live
    end
end
local function setup(wind)
    local plumes=make('smoke',{['smoke[kind:Smoke,wind:'..wind..',count:5,life:10]']=0})
    local rain=make('weather',{['weather[kind:rain,wind:'..wind..',density:43]']=1,
        ['weather[kind:snow,wind:'..wind..',density:63]']=2})
    return {plumes,rain}
end
local auto=setup('auto')
local fixed={}
local inspected=0
local function compare(a,b)
    for id,row in pairs(a) do
        local other=assert(b[id])
        for k,v in pairs(row) do assert(other[k]==v,id..' '..k) end
        inspected=inspected+1
    end
    for id in pairs(b) do assert(a[id]) end
end
queries=0
for x=-2,2 do fixed[x]=setup(x) end
forecast(1)
for x=-2,2 do fixed[x][1]();fixed[x][2]() end
assert(queries==0,'numeric wind accessed site data')
for t=0,2399,7 do
    frame,time=t,t
    local speed=({0,1,2,1,0,-1,-2,-1})[t%1200//150+1]
    forecast((t%2)+1)
    compare(auto[1](),fixed[speed][1]())
    compare(auto[2](),fixed[speed][2]())
end
-- Change sites or shelter without advancing either clock.
time,frame=300,7
flags.west_2=true
compare(auto[1](),fixed[-2][1]())
compare(auto[2](),fixed[-2][2]())
reset()
compare(auto[1](),fixed[2][1]())
compare(auto[2](),fixed[2][2]())
local source=sky.designation[8][8]
for _,state in ipairs{false,0,'unknown'} do
    source.outside=state
    compare(auto[1](),fixed[0][1]())
    compare(auto[2](),fixed[2][2]())
end
source.outside=1
for y=0,15 do sky.designation[9][y].outside=false end
local missed=0
for t=0,9 do
    frame=t
    local windy=auto[1]()
    for _,p in pairs(windy) do
        assert(p.x<=8 and (p.x<8 or p.dx<=0 or p.cut & 1~=0))
    end
    for id in pairs(fixed[2][1]()) do if not windy[id] then missed=missed+1 end end
    local rows=auto[2]()
    for _,p in pairs(rows) do assert(p.x~=9) end
end
assert(missed>0)
source.hidden=true
assert(not next(auto[1]()))
forecast(0)
assert(not next(auto[2]()))
print(('PASS simulated wind sources and calendar, %d plume and precipitation comparisons, %d shelter clips'):format(inspected,missed))
