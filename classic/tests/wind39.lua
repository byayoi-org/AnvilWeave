-- Simulated host only. No live weather or game process is required.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local site={pos={x=11,y=20}}
local wind={east_1=true,east_2=false,west_1=false,west_2=0}
local biome={air_x=-39,air_y=0,wind=wind}
local clock,queries,t=0,0,750
local services={
    ['host-site']={current=function()return site end},
    ['host-time']={year_tick=function()clock=clock+1;return t end},
    hosts={region_biome=function(x,y)
        queries=queries+1
        assert(x==11 and y==20)
        return biome
    end}
}
local api=setmetatable({reqscript=function(path)
    return assert(services[path:match('[^/]+$')])
end},{__index=_G})
assert(loadfile(dir..'/../wind.lua','t',api))()
local checks=0
local function expect(sign,source)
    local before=clock
    local n,tag,detail=api.observed()
    assert(n==sign and tag==source,tostring(n)..'/'..tag)
    assert(clock==before)
    if source=='unavailable' then assert(detail==nil)
    else assert(detail.live==(source=='provider')) end
    checks=checks+1
    return detail
end
local function legacy(n,src,basis)
    local speed,tag,r=api.sample()
    assert(n==speed and src==tag and basis==r)
end
local d=expect(-1,'region_airmass')
assert(d.air_x==-39 and d.air_y==0)
d.air_x=99
assert(expect(-1,'region_airmass').air_x==-39 and biome.air_x==-39)
for _,pair in ipairs{{-32768,-1},{32767,1},{0,0}} do
    biome.air_x,biome.air_y=pair[1],20
    assert(expect(pair[2],'region_airmass').air_y==20)
end
for _,bad in ipairs{1.25,-32769,32768,math.huge,0/0,true,'1',{}} do
    biome.air_y=bad
    expect(1,'region_morning')
    biome.air_y,biome.air_x=0,bad
    expect(1,'region_morning')
    biome.air_x=1
end
biome=setmetatable({wind=wind},{__index=function()error('field absent')end})
expect(1,'region_morning')
wind.west_1=true
expect(nil,'unavailable')
wind.east_1=false
expect(-1,'region_morning')
wind.west_1=false
wind.south_1,wind.south_2,wind.north_1,wind.north_2=true,false,false,false
expect(0,'region_morning')
wind.south_1=false
expect(nil,'unavailable')
biome=nil
expect(nil,'unavailable')
biome={air_x=7,air_y=-8}
local original=site
local calls=queries
for _,bad in ipairs{false,{}, {pos={x=-1,y=20}}, {pos={x=11.5,y=20}}} do
    site=bad;expect(nil,'unavailable')
end
assert(queries==calls)
site=original
expect(1,'region_airmass')
legacy(-1,'visual_cycle',1)
local provider=api.set_provider
local function rejected(owner,fn,msg)
    local ok,why=provider(owner,fn)
    assert(ok==nil and why==msg)
end
rejected('',function()return 0 end,'argument')
rejected(false,nil,'argument')
rejected('first',false,'argument')
assert(provider('first',nil))
local v,count=-0.4,0
assert(provider('first',function()count=count+1;return v end))
calls=queries
assert(expect(-1,'provider').value==-0.4)
v=0
expect(0,'provider')
v=0.2
expect(1,'provider')
assert(queries==calls and count==3)
rejected('other',function()return 0 end,'provider_busy')
rejected('other',nil,'provider_busy')
rejected('first',true,'argument')
expect(1,'provider')
legacy(-1,'visual_cycle',1)
assert(count==4)
for _,bad in ipairs{false,0/0,math.huge,-math.huge,1.01,-1.01,'0',{},function()end} do
    v=bad
    expect(1,'region_airmass')
end
v=nil;expect(1,'region_airmass')
assert(provider('first',function()error('no reading') end))
expect(1,'region_airmass')
assert(provider('first',function()
    local sign,source=api.observed()
    assert(source=='region_airmass')
    return -sign
end))
expect(-1,'provider')
assert(provider('first',function()
    assert(provider('first',function()return 0 end))
    return -1
end))
expect(1,'region_airmass')
expect(0,'provider')
assert(provider('first',nil))
assert(provider('second',function()api.clear_provider();return -1 end))
expect(1,'region_airmass')
assert(provider('third',function()return 1 end))
expect(1,'provider')
assert(api.clear_provider())
services.hosts.region_biome=function()error('unloaded')end
expect(nil,'unavailable')
assert(provider('new_world',function()return -1 end))
expect(-1,'provider')
assert(api.clear_provider())
expect(nil,'unavailable')
print(('PASS wind39 simulated host, %d source, ownership, unload and isolation checks'):format(checks))
