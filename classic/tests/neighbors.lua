-- Lua 5.3, synthetic map only. Exercise the format 3 provider without a renderer.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local function enum(list)
    local t={}
    for n,k in ipairs(list) do t[k],t[n-1]=n-1,k end
    return t
end
local shape,material=enum{'FLOOR','WALL','RAMP'},enum{'STONE','SOIL','GRASS_LIGHT'}
local tile=enum{'StoneFloor','SoilFloor','Grass','RockWall','SoilWall','Ramp'}
local attrs={
    [0]={shape=0,material=0},{shape=0,material=1},{shape=0,material=2},
    {shape=1,material=0},{shape=1,material=1},{shape=2,material=0},
}
local lookups=0
tile.attrs=setmetatable({},{__index=function(_,k)
    lookups=lookups+1
    return assert(attrs[k])
end})
local width,height=35,34
local world,regions={},{}
local blocks,season_reads,season=0,0,'spring'
local function block_id(x,y) return (x//16)*3+y//16 end
for x=0,width-1,16 do for y=0,height-1,16 do
    local b={designation={},tiletype={},occupancy={}}
    for i=0,15 do
        b.designation[i],b.tiletype[i],b.occupancy[i]={},{},{}
    end
    world[block_id(x,y)]=b
    regions[#regions+1]={x1=x,y1=y,z=1,size=16,
        x2=math.min(x+15,width-1),y2=math.min(y+15,height-1)}
end end
local function in_bounds(x,y) return x>=0 and x<width and y>=0 and y<height end
local host={dimensions=function() return width,height,2 end}
function host.tile_block(x,y,z)
    assert(in_bounds(x,y) and z==1,'invalid map access')
    blocks=blocks+1
    return world[block_id(x,y)]
end
local terrain={season=function() season_reads=season_reads+1;return season end}
local env=setmetatable({df={tiletype_shape=shape,tiletype_material=material,tiletype=tile},
    reqscript=function(path)
        if path=='internal/anvilweave/hosts' then return host end
        assert(path=='internal/anvilweave/ascii-v1/terrain')
        return terrain
    end},{__index=_G})
assert(loadfile(dir..'/../mapping.lua','t',env))()
local trap={__index=function() error('read concealed terrain') end}
local function put(x,y,t,flow,magma,built)
    local b,i,j=world[block_id(x,y)],x%16,y%16
    if t==nil then
        b.designation[i][j]=setmetatable({hidden=(x+y)%2==0 and 1 or true},trap)
        b.tiletype[i][j]=999
        b.occupancy[i][j]=setmetatable({},trap)
    else
        b.designation[i][j]={hidden=false,outside=false,flow_size=flow or 0,liquid_type=magma or false}
        b.tiletype[i][j]=t
        b.occupancy[i][j]={building=built or 0}
    end
end
for x=0,width-1 do for y=0,height-1 do put(x,y) end end
local function compile(keys,format)
    local r,l={},{}
    for i,k in ipairs(keys) do r[k],l[k]=i-1,i end
    return env.compile{rules=r,lines=l,format=format or 3}
end
local function at(fn,x,y)
    local r=regions[block_id(x,y)+1]
    for _,t in ipairs(fn(r)) do
        if t.x==x and t.y==y then return t.index end
    end
end
local function value(fn) return at(fn,16,16) end
local function map16(subject)
    local keys={}
    for n=0,15 do keys[n+1]=subject..'mask:'..n..']' end
    return assert(compile(keys))
end
local joins=map16('wall[')
local water=map16('wall[near:water,')
local building=map16('wall[near:building,')
local side,edge={},{}
local dirs={{0,-1,'n'},{1,0,'e'},{0,1,'s'},{-1,0,'w'}}
for i,v in ipairs(dirs) do
    side[i]=assert(compile{'wall[side:'..v[3]..']','wall'})
    edge[i]=assert(compile{'wall[edge:'..v[3]..']','wall'})
end
local border=assert(compile{'wall[edge:any]','wall'})
local any=assert(compile{'wall[near:water]','wall'})
put(16,16,3)
for mask=0,15 do
    for i,v in ipairs(dirs) do
        local on=mask & (1<<(i-1))~=0
        put(16+v[1],16+v[2],on and 4 or 1,2,not on,on and 0 or 2)
        assert(value(side[i])==(on and 0 or 1))
        assert(value(edge[i])==(on and 1 or 0))
    end
    assert(value(joins)==mask)
    assert(value(water)==mask and value(building)==15-mask)
    assert(value(any)==(mask==0 and 1 or 0))
    assert(value(border)==(mask==15 and 1 or 0))
end
-- A default mask tests only the subject, even when center conditions differ.
assert(value(map16('wall[material:STONE,'))==15)
assert(value(map16('shape.WALL['))==15)
assert(value(map16('tile.RockWall['))==0)
assert(value(map16('material.STONE['))==0)
assert(value(map16('water['))==nil)
assert(season_reads==0)
local before=lookups
assert(value(joins)==15 and lookups==before)
-- Do not re-use a retained neighbor block after the map changes.
local id=block_id(15,16)
local old=setmetatable({world[id]},{__mode='v'})
world[id]=nil
assert(value(joins)==7)
collectgarbage('collect')
assert(old[1]==nil)
world[id]={designation={},tiletype={},occupancy={}}
for i=0,15 do
    local b=world[id]
    b.designation[i],b.tiletype[i],b.occupancy[i]={},{},{}
    for j=0,15 do put(i,j+16) end
end
put(16,15)
assert(value(joins)==6)
put(16,15,3)
put(15,16,4)
assert(value(joins)==15)

-- Same center, different adjacent targets. Preserve line order across
-- target groups and prefer the more constrained rule over earlier lines.
local mix=assert(compile{
    'wall[near:water,side:w]','wall[near:building,side:e]',
    'wall[mask:15,outside:no]','wall[mask:15,outside:no,season:autumn]','wall',
})
assert(value(mix)==2)
put(17,16,4,2,false,1)
assert(value(mix)==1)
put(15,16,4,1,false)
assert(value(mix)==0)
season='autumn'
assert(value(mix)==3)
season=nil
assert(value(mix)==0)
local cycle=assert(compile{
    'wall[season:spring]','wall[season:summer]','wall[season:autumn]','wall[season:winter]','wall',
})
local start=season_reads
for i,v in ipairs{'spring','summer','autumn','winter','spring'} do
    season,blocks=v,0
    assert(value(cycle)==(i-1)%4 and blocks==1)
end
season=nil
assert(value(cycle)==4 and season_reads==start+6)

-- Exercise the actual pack parser, palette and block observer. A change
-- west of the block must invalidate the join even with no local changes.
local tick=0
local function load_part(name)
    local part=setmetatable({reqscript=function(path)
        if path=='internal/anvilweave/host-time' then return {tick=function()return tick end} end
        return env.reqscript(path)
    end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',part))()
    return part
end
local manifest,patterns,observer=load_part('manifest'),load_part('patterns'),load_part('terrain')
local spec=assert(manifest.parse([[
format=3
wall[near:water,side:w,season:spring]=0,1@3
wall[near:water,side:w]=2|3
wall=4
]],'joined'))
assert(spec.joins==2 and spec.seasons==1 and spec.animations==1 and spec.variants==1)
local rules,wrap,timeline=patterns.prepare(spec,spec.rules)
local fn=wrap(assert(env.compile{format=spec.format,rules=rules,lines=spec.lines}))
local function physical()
    local cmd=string.pack('<I2I2I2I2I2BB',0,0,1,1,value(fn),0,255)
    local out=assert(timeline.apply{layers={[1]=cmd}})
    return string.unpack('<I2',out[1],9)
end
local r=regions[5]
local base,joint=assert(observer.snapshot(r)),assert(observer.snapshot4(r))
season='spring'
assert(physical()==0)
tick=3
assert(physical()==1)
season='winter'
local variant=physical()
assert(variant==2 or variant==3)
put(15,16,4,1,true)
assert(observer.snapshot(r)==base and observer.snapshot4(r)~=joint)
assert(physical()==4)
put(15,16,4,1,false)
assert(observer.snapshot4(r)==joint and physical()==variant)

-- Check every cell against a separate world-coordinate implementation.
-- Regions are read in both orders, with a changed border between passes.
local grid={}
local function ground(x,y)
    if in_bounds(x,y) then return grid[x*height+y] end
end
math.randomseed(40991)
local checked=0
for trial=1,24 do
    for x=0,width-1 do for y=0,height-1 do
        local t=math.random(0,6)
        if t==6 then t=nil end
        put(x,y,t)
        grid[x*height+y]=t
    end end
    for i=1,#regions do
        local r=regions[trial%2==0 and i or #regions+1-i]
        blocks=0
        local observed={}
        for _,t in ipairs(joins(r)) do
            assert(t.x>=r.x1 and t.x<=r.x2 and t.y>=r.y1 and t.y<=r.y2)
            local k=t.x*height+t.y
            assert(observed[k]==nil)
            observed[k]=t.index
        end
        assert(blocks<=5)
        for x=r.x1,r.x2 do for y=r.y1,r.y2 do
            local expected
            if ground(x,y)==3 or ground(x,y)==4 then
                expected=0
                for j,d in ipairs(dirs) do
                    local n=ground(x+d[1],y+d[2])
                    if n==3 or n==4 then expected=expected+2^(j-1) end
                end
            end
            assert(observed[x*height+y]==expected)
            checked=checked+1
        end end
    end
end
local function invalid(list,code,format)
    local fn,why,bad=compile(list,format)
    assert(not fn and why==code and bad==list[#list],list[#list])
end
for _,body in ipairs{'mask:-1','mask:16','mask:01','side:any','side:ne','side:N','edge:all',
    'edge:n,mask:0','mask:1,side:s','side:w,edge:n','near:citizen','near:shape.WALL',
    'near:lava','season:fall','season:Winter','season:spring,season:summer'} do
    invalid({'wall['..body..']'},'invalid_condition')
end
for _,body in ipairs{'mask:1','side:n','near:wall','season:spring','edge:any'} do
    for format=1,2 do invalid({'floor['..body..']'},'invalid_condition',format) end
end
invalid({'wall[side:w,season:winter]','shape.WALL[season:winter,side:w]'},'duplicate_condition')
invalid({'floor[mask:2]','floor[near:floor,mask:2]'},'duplicate_condition')
assert(compile{'floor[material:STONE,mask:2]','stone[mask:2]'})
local many={}
for _,base in ipairs{'wall','floor','ramp','water'} do
    for _,s in ipairs{'winter','spring','summer','autumn'} do
        for n=0,15 do many[#many+1]=base..'[season:'..s..',mask:'..n..']' end
    end
end
assert(#many==256 and compile(many))
many[#many+1]='magma[mask:1]'
invalid(many,'conditional_limit')
print('PASS 16 masks, four directions, mixed targets, seasons and fallback, '..checked..
    ' differential cells with partial blocks, hidden data and stale references')

-- Exercise the bytes exported by the offline editor, including animated
-- physical indices, at a two-axis block boundary.
local function fixture(name)
    local f=assert(io.open(dir..'/fixtures/aw_reedbank/'..name,'rb'))
    local data=f:read('*a')
    f:close()
    return data
end
local demo=assert(manifest.parse(fixture('aw-ascii.txt'),'aw_reedbank'))
assert(manifest.check_image(demo,fixture('tiles.png'))==24)
assert(demo.joins==16 and demo.seasons==4 and demo.animations==1)
local logical,wrap_demo,track=patterns.prepare(demo,demo.rules)
local paint=assert(env.compile{format=demo.format,rules=logical,lines=demo.lines})
if wrap_demo then paint=wrap_demo(paint) end
local function center()
    local n=value(paint)
    assert(n,'missing center')
    local scene={layers={[0]=string.pack('<I4I4I2BB',0,0,n,0,255)}}
    return string.unpack('<I2',assert(track.apply(scene))[0],9)
end
for i,s in ipairs{'spring','summer','autumn','winter'} do
    season=s
    put(16,16,2)
    assert(center()==3+i)
    put(16,16,1)
    for mask=0,15 do
        for j,direction in ipairs(dirs) do
            local present=(mask & (1<<(j-1)))~=0
            put(16+direction[1],16+direction[2],1,present and 2 or 0)
        end
        assert(center()==mask+8)
    end
    put(16,16,1,4)
    for t=0,24 do tick=t;assert(center()==2+t//12%2) end
end
print('PASS exported Reedbank PNG and rules: 64 shores, 4 grass seasons, 100 water samples')
