-- Simulated tile-biome lookups and weather providers. No game data needed.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local queries,selectors,providers=0,0,0
local site={air_x=50,air_y=-7}
local west={air_x=-37,air_y=21}
local vertical={air_x=0,air_y=2}
local east={air_x=11,air_y=-57}
local hidden=false
local hosts={
    dimensions=function()return 512,256,4 end,
    tile_block=function(x,y,z)
        return {designation={[x%16]={[y%16]={hidden=hidden}}}}
    end,
    region_biome=function(a,b)
        queries=queries+1
        if a==99 and b==88 then return site end
        if a==0 and b==1 then return west end
        if a==1 and b==0 then return vertical end
        if a==2 and b==1 then return east end
        error('not mapped')
    end,
}
local services={
    ['host-site']={current=function()return{pos={x=99,y=88}}end},
    hosts=hosts,
}
local function resolve(x,y,z)
    selectors=selectors+1
    assert(z==3 and y==2)
    -- Three distinct regions, including two within the same map block.
    if x<7 then return 0,1 end
    if x<16 then return 1,0 end
    return 2,1
end
local maps={getTileBiomeRgn=resolve}
local api=setmetatable({
    reqscript=function(name)return assert(services[name:match('[^/]+$')])end,
    dfhack={maps=maps}
},{__index=_G})
assert(loadfile(dir..'/../wind.lua','t',api))()
local checks=0
local function check(x,sign,tag,scope,heading)
    local v,what,info
    if x then v,what,info=api.observed(x,2,3) else v,what,info=api.observed() end
    assert(v==sign and what==tag and info.scope==scope and info.heading==heading)
    checks=checks+1
    return info
end
check(nil,1,'region_airmass','site_region','E')
check(6,-1,'region_airmass','tile_region','SW')
check(7,0,'region_airmass','tile_region','S')
check(16,1,'region_airmass','tile_region','N')
local before,probes=queries,selectors
local read=api.flag_reader()
for x=0,511 do
    local expected=x<7 and 'west' or x<16 and 'still' or 'east'
    assert(read(x,2,3)==expected)
end
assert(queries-before==3 and selectors-probes==512)
-- Per-pass cache, including neutral, must not suppress the next projection.
west.air_x,vertical.air_x=1,-1
assert(read(2,2,3)=='west' and read(7,2,3)=='still')
read=api.flag_reader()
assert(read(2,2,3)=='east' and read(7,2,3)=='west')
west.air_x,vertical.air_x=-37,0
for _,entry in ipairs{{1,0,'E'},{0,1,'S'},{-1,0,'W'},{0,-1,'N'},
                  {1,1,'SE'},{-1,1,'SW'},{1,-1,'NE'},{-1,-1,'NW'},
                  {0,0,'none'},{100,41,'E'},{100,42,'SE'},{-41,-100,'N'}}do
    east.air_x,east.air_y=entry[1],entry[2]
    local v=entry[1]
    local d=check(17,v<0 and -1 or v>0 and 1 or 0,'region_airmass','tile_region',entry[3])
    d.air_x=1234
    assert(east.air_x==v)
end
east.air_y=nil
east.wind={east_1=false,east_2=false,west_1=false,west_2=true}
check(16,-1,'region_morning','tile_region')
east.wind=nil
check(16,1,'region_airmass','site_region','E')
for _,missing in ipairs{
    false,
    function()error('absent')end,
    function()return -1,-1 end,
    function()return 0/0,0 end,
    function()return 1.5,0 end,
    function()return 0 end,
    function()return 2,2 end,
} do
    maps.getTileBiomeRgn=missing
    check(6,1,'region_airmass','site_region','E')
    assert(api.flag_reader()(6,2,3)=='east')
end
maps.getTileBiomeRgn=resolve
local response={x=0,y=-1}
assert(api.set_provider('weather',function(...)
    assert(select('#',...)==0)
    providers=providers+1
    return response
end))
before,probes=queries,selectors
local v=check(6,0,'provider','provider','N')
assert(v.live and v.x==0 and v.y==-1 and v.value==0)
response.x=0.75
assert(v.x==0)
check(nil,1,'provider','provider','NE')
response.x=-1
read=api.flag_reader()
for x=0,511 do assert(read(x,2,3)=='west')end
assert(providers==3 and queries==before and selectors==probes)
for _,args in ipairs{{-1,2,3},{0,-1,3},{0,2,-1},{512,2,3},{1,256,3},{1,2,4},
                       {1.5,2,3},{6},{6,2},{'6',2,3},{0/0,2,3},{math.huge,2,3}} do
    assert(select(2,api.observed(table.unpack(args)))=='unavailable')
end
for _,value in ipairs{true,1,'bad'}do
    hidden=value
    assert(select(2,api.observed(6,2,3))=='unavailable')
end
assert(queries==before and selectors==probes and providers==3)
hidden=0
for _,bad in ipairs{{},{x=1},{y=1},{x=math.huge,y=0},{x=0,y=0/0},
    {x=1,y=1.1},{x=-1.1,y=0},{x=1,y='south'},
    setmetatable({},{__index=function()error('untrusted')end})} do
    response=bad
    check(6,-1,'region_airmass','tile_region','SW')
end
assert(api.clear_provider())
assert(api.flag_reader()(6,2,3)=='west')
print(('PASS wind40 simulated, %d readings, 8 headings, 512 flags / 3 regions, 1 provider call per projection, visibility and fallback'):format(checks))
