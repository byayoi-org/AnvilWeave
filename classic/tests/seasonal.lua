-- Stock Lua 5.3. Simulation of cross-block observations and seasonal streams.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local width,height=48,48
local blocks,queries={},{}
local hidden_reads=0
local trap={__index=function() hidden_reads=hidden_reads+1;error('concealed detail read') end}
for bx=0,2 do
    blocks[bx]={}
    for by=0,2 do
        local b={designation={},occupancy={},tiletype={}}
        blocks[bx][by]=b
        for x=0,15 do
            local d,o,t={},setmetatable({},trap),setmetatable({},trap)
            b.designation[x],b.occupancy[x],b.tiletype[x]=d,o,t
            for y=0,15 do
                d[y]={hidden=false,flow_size=0,liquid_type=false,outside=false}
                o[y]={building=0}
                t[y]=(by*16+y)*48+bx*16+x
            end
        end
    end
end
local host={}
function host.dimensions() return width,height,2 end
function host.tile_block(x,y,z)
    assert(x>=0 and x<width and y>=0 and y<height and z>=0 and z<2)
    assert(x%16==0 and y%16==0)
    local b=blocks[x//16][y//16]
    if b then queries[b]=(queries[b] or 0)+1 end
    return b
end
local df={global={cur_season=0}}
local function module(name)
    local env=setmetatable({df=df,reqscript=function(path)
        assert(path=='internal/anvilweave/hosts')
        return host
    end},{__index=_G})
    assert(loadfile(dir..'/../'..name..'.lua','t',env))()
    return env
end
local terrain,space=module('terrain'),module('spatial')
local region={size=16,x1=16,y1=16,x2=31,y2=31,z=0}
local base=assert(terrain.snapshot4(region))
assert(#base==1282)
for x=0,2 do for y=0,2 do
    assert(queries[blocks[x][y]]==((x==1 or y==1) and 1 or nil))
end end
local center=assert(terrain.snapshot(region))
assert(base:sub(1,1026)==center)

-- Every one of the 64 shared edge cells influences its neighbor. The next
-- row or column and the four diagonal corners must not leak into the token.
local signatures={[base]=true}
local function change(x,y,affects)
    local t=blocks[x//16][y//16].tiletype[x%16]
    local prev=t[y%16]
    t[y%16]=prev+3000
    local current=assert(terrain.snapshot4(region))
    if affects then
        assert(not signatures[current] and terrain.snapshot(region)==center)
        signatures[current]=true
    else assert(current==base) end
    t[y%16]=prev
end
for n=16,31 do
    change(n,15,true);change(n,32,true);change(15,n,true);change(32,n,true)
    change(n,14,false);change(n,33,false);change(14,n,false);change(33,n,false)
end
for _,x in ipairs{15,32} do for _,y in ipairs{15,32} do change(x,y,false) end end

local north=blocks[1][0]
local flags=north.designation[5][15]
flags.flow_size=3
local water=assert(terrain.snapshot4(region))
flags.liquid_type=true
local lava=assert(terrain.snapshot4(region))
assert(water~=base and lava~=water)
flags.liquid_type,flags.flow_size,flags.outside=false,0,true
assert(terrain.snapshot4(region)~=base)
flags.outside=false
north.occupancy[5][15].building=1
assert(terrain.snapshot4(region)~=base)
north.occupancy[5][15].building=0
assert(terrain.snapshot4(region)==base)
local saved={}
for i=0,15 do
    saved[i]={north.designation[i][15],north.tiletype[i][15],north.occupancy[i][15]}
    north.designation[i][15]=setmetatable({hidden=(i%2==0 and true or 1)},trap)
    north.tiletype[i][15],north.occupancy[i][15]=nil,nil
end
local fog=assert(terrain.snapshot4(region))
assert(#fog==1282-16*3 and hidden_reads==0)
blocks[1][0]=nil
assert(terrain.snapshot4(region)==fog)
blocks[1][0]=north
for i=0,15 do
    north.designation[i][15],north.tiletype[i][15],north.occupancy[i][15]=table.unpack(saved[i])
end
assert(terrain.snapshot4(region)==base and hidden_reads==0)
flags.flow_size=8
local missing,why=terrain.snapshot4(region)
assert(not missing and why=='terrain_unavailable')
flags.flow_size=0
-- Clipped world edges and a non-square partial block.
width,height=19,21
assert(#assert(terrain.snapshot4{size=16,x1=16,y1=16,x2=18,y2=20,z=0})==2+4*(15+3+5))
assert(#assert(terrain.snapshot4{size=16,x1=0,y1=0,x2=15,y2=15,z=0})==2+4*(256+32))
width,height=48,48

local seasons={'spring','summer','autumn','winter'}
for i,name in ipairs(seasons) do
    df.global.cur_season=i-1
    assert(terrain.season()==name)
end
for _,invalid in ipairs{-1,4,0.5,'1',false} do
    df.global.cur_season=invalid
    assert(terrain.season()==nil)
end
df.global=setmetatable({}, {__index=function() error('season unavailable') end})
assert(terrain.season()==nil)
df.global={cur_season=0}
assert(not space.stream(function() end,{seasonal=1}))
assert(not space.stream(function() end,{watch='terrain9'}))
local function viewport(x1,y1,x2,y2,z)
    return {x1=x1,y1=y1,x2=x2,y2=y2,z=z or 0,map_w=width,map_h=height,depth=2}
end
local all=viewport(0,0,47,47)
local middle=viewport(16,16,31,31)
local function dense(rows) return #rows end
local function valid(_,t) return t end
local function stream(options)
    local now=0
    local function clock() return now end
    local function provider(r)
        now=now+40
        local index=0
        for i,name in ipairs(seasons) do if name==terrain.season() then index=i end end
        return {{x=r.x1,y=r.y1,z=r.z,atlas='test',layer=0,opacity=255,index=index}}
    end
    local s=assert(space.stream(provider,options))
    if s.cfg.seasonal then s.season_reader=terrain.season end
    if s.cfg.watch=='terrain4' then s.reader=terrain.snapshot4
    elseif s.cfg.watch=='terrain8' then s.reader=terrain.snapshot8
    elseif s.cfg.watch=='terrain' then s.reader=terrain.snapshot end
    local owner={scene=s,atlases={test={slot=0}}}
    local function frame(v,grant)
        local before=s.loads
        assert(space.prepare(s,v,owner,dense,valid,grant and clock,grant))
        assert(s.loads-before<=s.cfg.loads_per_frame)
        return s.loads-before
    end
    return s,frame
end
local function indices(s,n,index)
    local bytes=s.world[0] or ''
    assert(#bytes==n*12 and s.candidates==n)
    for off=9,#bytes,12 do assert(string.unpack('<I2',bytes,off)==index) end
end

-- Eight-way observers include precisely one diagonal cell from each corner.
local halo=assert(terrain.snapshot8(region))
assert(#halo==1298 and halo:sub(1,1282)==base)
local eight,refresh=stream{watch='terrain8',checks_per_frame=16,loads_per_frame=16,prefetch=0}
assert(refresh(all)==9)
for _,x in ipairs{15,32} do for _,y in ipairs{15,32} do
    local other=blocks[x//16][y//16]
    local i,j=x%16,y%16
    local original=other.designation[i][j]
    local value=other.tiletype[i][j]
    other.designation[i][j]=setmetatable({hidden=true},trap)
    other.tiletype[i][j]=nil
    assert(#assert(terrain.snapshot8(region))==1295 and terrain.snapshot4(region)==base)
    assert(refresh(all)==4 and hidden_reads==0)
    other.designation[i][j],other.tiletype[i][j]=original,value
    assert(refresh(all)==4 and refresh(all)==0)
end end
assert(space.drop_area(eight,16,16,16,16,0)==4 and refresh(all)==4)
assert(space.drop(eight,17,22,0) and refresh(all)==9)
assert(space.drop_area(eight,48,48,49,49,0)==0 and refresh(all)==0)
assert(#assert(terrain.snapshot8{size=16,x1=0,y1=0,x2=15,y2=15,z=0})==2+4*289)
print('PASS diagonal snapshots, corner updates, border and manual invalidation')

-- An edit at a shared corner touches three regions, never the diagonal.
local s,frame=stream{watch='terrain4',checks_per_frame=16,loads_per_frame=16,prefetch=0}
assert(frame(all)==9 and s.regions==9 and s.watch_errors==0)
indices(s,9,1)
flags.flow_size=1
assert(frame(all)==2 and s.updates==2)
flags.flow_size=0
assert(frame(all)==2 and s.updates==4)
local corner=blocks[1][1].designation[0][0]
corner.outside=true
assert(frame(all)==3 and s.updates==7)
corner.outside=false
assert(frame(all)==3 and s.updates==10)
assert(frame(all)==0)
local function discard(x,y,right,bottom,z,expected)
    assert(space.drop_area(s,x,y,right,bottom,z)==expected)
    assert(s.regions==9-expected and frame(all)==expected)
end
discard(17,17,30,30,0,1)
discard(16,20,16,20,0,2)
discard(16,16,16,16,0,3)
discard(16,16,31,31,0,5)
discard(0,0,0,0,0,1)
discard(0,0,15,15,0,3)
discard(0,0,47,47,1,0)
-- Coordinates beyond the last map cell cannot be neighbors.
discard(48,22,48,22,0,0)
discard(21,48,22,49,0,0)
discard(47,17,55,30,0,1)
assert(space.drop(s,48,22,0) and frame(all)==0)
assert(space.drop(s,22,48,0) and frame(all)==0)
discard(0,0,2147483647,2147483647,0,9)
assert(not space.drop(s,-1,0,0))
assert(not space.drop_area(s,0,1,0,0,0))
assert(space.drop(s,17,21,0) and frame(all)==5)
assert(space.drop(s,47,47,0) and frame(all)==3)
assert(space.drop(s,47,47,1) and frame(all)==0)
local old,reload=stream{watch='terrain',prefetch=0,loads_per_frame=16}
assert(reload(all)==9 and space.drop(old,16,16,0) and reload(all)==1)

-- The whole snapshot is invalidated on season change. Pending work may
-- span multiple frames. Never mix stale and fresh seasons, even offscreen.
local a,draw=stream{watch='terrain4',seasonal=true,prefetch=0,checks_per_frame=16,
    loads_per_frame=3,budget_us=120}
assert(draw(all,120)==3 and a.pending==6)
assert(draw(all,120)==3 and draw(all,120)==3)
indices(a,9,1)
assert(draw(middle,120)==0 and a.regions==9)
df.global.cur_season=1
assert(draw(middle,0)==0 and a.regions==0 and a.pending==1 and a.season_changes==1)
indices(a,0,2)
assert(draw(middle,120)==1 and a.regions==1)
indices(a,1,2)
assert(draw(all,80)==2 and a.pending==6 and a.spent==80)
indices(a,3,2)
df.global.cur_season=2
assert(draw(all,40)==1 and a.season_changes==2 and a.pending==8)
indices(a,1,3)
df.global.cur_season=3
assert(draw(all,120)==3 and a.season_changes==3)
indices(a,3,4)
df.global.cur_year,df.global.cur_season=2,0
assert(draw(all,120)==3 and a.season_changes==4)
indices(a,3,1)
df.global.cur_season=nil
assert(draw(all,120)==3 and a.season_changes==5 and a.season==false)
indices(a,3,0)
assert(draw(all,120)==3 and draw(all,120)==3 and draw(all,120)==0)
assert(a.season_changes==5 and a.watch_errors==0 and a.deferred>0)
indices(a,9,0)
df.global.cur_season=1
assert(draw(all,120)==3 and a.season_changes==6)
indices(a,3,2)
assert(frame(all)==0 and s.season_changes==nil) -- static clients stay cached
indices(s,9,1)
print('PASS 64 adjacent cells, hidden strips, 4 corners, cross-region refresh, eviction boundaries, 6 budgeted season transitions')
