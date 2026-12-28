-- Offline fixtures only. No DF process, map writes or save files.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local tick,site,blocks,active,leaks=0,17,{},{},0
local df={global={world={units={active=active}}},
    tiletype_shape={'FLOOR','RAMP','EMPTY','BOULDER'},
    tiletype_material={'GRASS_LIGHT','GRASS_DARK','GRASS_DRY','SOIL','GRASS_DEAD'},
    tiletype={attrs={{shape=1,material=1},{shape=2,material=2},{shape=1,material=3},
        {shape=1,material=4},{shape=1,material=5},{shape=3,material=1},{shape=4,material=1}}},
    unit_action_type={'Move','Jump','Climb','HoldTerrain','ReleaseTerrain'},
    builtin_mats={WATER=6},matter_state={Powder=3},block_square_event_type={material_spatter=7}}
local function matrix(n)
    local m={}
    for i=0,15 do
        m[i]={}
        for j=0,15 do m[i][j]=n end
    end
    return m
end
local dry={hidden=0,flow_size=0}
local hidden=setmetatable({hidden=true},{__index=function()leaks=leaks+1;error('hidden data')end})
local function powder(n)
    return {getType=function()return 7 end,mat_type=6,mat_state=3,amount=matrix(n)}
end
local function block(x,y,z)
    assert(x>=0 and y>=0 and x<257 and y<256 and z>=0 and z<2)
    local id=z*512+(x//16)*16+y//16
    if not blocks[id] then
        blocks[id]={tiletype=matrix(1),designation=matrix(dry),block_events={}}
    end
    return blocks[id]
end
local function actor(id,x,y)
    local u={id=id,x=x,y=y,z=0,alive=true,active=true,visible=true,actions={{type=1}},
        flags1={caged=false,rider=0,projectile=false},flags2={swimming=false},flags3={ghostly=false}}
    active[#active+1]=u
    return u
end
local mods={
    hosts={dimensions=function()return 257,256,2 end,tile_block=block,
        unit_position=function(u)return u.x,u.y,u.z end,
        is_alive=function(u)return u.alive end,is_active=function(u)return u.active end},
    ['host-time']={tick=function()return tick end},
    ['host-site']={id=function()return site end}}
local env=setmetatable({df=df,dfhack={units={isVisible=function(u)return u.visible end}},
    reqscript=function(key)return assert(mods[key:match('([^/]+)$')])end},{__index=_G})
assert(loadfile(dir..'/../meadow.lua','t',env))()
assert(loadfile(dir..'/../patterns.lua','t',env))()
local grass,step,snow='meadow[kind:grass]','meadow[kind:step]','meadow[kind:snow]'
local rules={[grass]=0,[step]=1,[snow]=2}
assert(env.parse(grass).alpha==160 and env.parse(step).alpha==200 and env.parse(snow).alpha==220)
assert(env.parse('meadow[alpha:1,kind:grass]').alpha==1 and env.parse('meadow[kind:step,alpha:255]').alpha==255)
for _,bad in ipairs{true,4,'grass','meadow[]','meadow[kind:water]','meadow[kind:grass,]',
    'meadow[alpha:32]','meadow[kind:grass,alpha:256]','meadow[kind:snow,alpha:00]',
    'meadow[kind:grass,alpha:0]','meadow[kind:snow,kind:step]','meadow[kind:step,radius:3]'} do
    assert(not env.parse(bad))
end
local dup='meadow[alpha:55,kind:snow]'
local fn,err,key=env.compile{format=10,rules={[snow]=0,[dup]=1},lines={[snow]=2,[dup]=10}}
assert(not fn and err=='duplicate_condition' and key==dup)
assert(select(2,env.compile{format=9,rules=rules})=='unknown_rule')

-- The canopy helper distinguishes unknown amounts from known absence.
local b=block(0,0,0)
local p,q=powder(0),powder(0)
local grass_event={getType=function()return 4 end,amount=matrix(10)}
local dust,wet=powder(230),powder(255)
dust.mat_type,wet.mat_state=8,2
b.block_events={grass_event,wet,p,dust,q}
for n=0,255 do
    p.amount[0][0]=n
    local a=env.snow(b,0,0)
    assert(a==n and env.snow_alpha(a)==math.min(4,(n+31)//32)*55)
end
q.amount[0][0]=255
assert(env.snow(b,0,0)==510 and env.snow_alpha(510,100)==100)
p.amount[0][0]=256
assert(env.snow(b,0,0)==nil)
p.amount[0][0]=0
b.designation[0][0]=hidden
assert(env.snow(b,0,0)==nil)
b.designation[0][0]={hidden=false,flow_size=1}
assert(env.snow(b,0,0)==nil)
b.designation[0][0]=dry
b.block_events={p,q,p,q,p}
assert(env.snow(b,0,0)==nil)
b.block_events={{getType=function()error('invalid event')end}}
assert(env.snow(b,0,0)==nil)
b.block_events=setmetatable({},{__len=function()return 8193 end})
assert(env.snow(b,0,0)==nil)
b.block_events={p,q}
df.builtin_mats[6]='UNEXPECTED'
assert(env.snow(b,0,0)==nil)
df.builtin_mats[6]='WATER'
local cache={}
assert(env.snow(b,0,0,cache)==255 and env.snow(b,1,1,cache)==0 and cache.remaining==8190)

local view={x1=14,y1=15,x2=17,y2=15,z=0}
local function harness(subset,opacity)
    local live={}
    local run=assert(env.compile{format=10,rules=subset or rules,layer=-2,opacity=opacity})
    return function(t,v)
        tick=t
        v=v or view
        local put,drop=run(v)
        for _,id in ipairs(drop or {}) do assert(live[id]);live[id]=nil end
        for _,row in ipairs(put or {}) do
            assert(row.index==row.meadow_pass and row.atlas=='art' and row.layer==-2)
            assert(row.opacity>=1 and row.opacity<=255 and row.variant_id==tostring((row.x<<16)|row.y))
            assert(row.id=='m'..((row.meadow_pass<<48)|(v.z<<32)|(row.x<<16)|row.y))
            assert(not live[row.id] or live[row.id].opacity~=row.opacity)
            live[row.id]=row
        end
        local out={[0]={},{},{}}
        for _,row in pairs(live) do
            assert(row.z==v.z and row.x>=v.x1 and row.x<=v.x2 and row.y==v.y1)
            out[row.meadow_pass][row.x]=row.opacity
        end
        assert(not run(v) and leaks==0)
        return out
    end
end
local run=harness()
for i=1,7 do b.tiletype[i][0]=i;p.amount[i][0]=33 end
local rows=run(0,{x1=1,x2=7,y1=0,y2=0,z=0})
for i=1,7 do
    assert(rows[0][i]==(i<=3 and 160 or nil))
    assert(rows[2][i]==(i~=6 and 110 or nil))
end

local u=actor(3,15,15)
local other=block(16,15,0)
local snowpack=powder(0)
other.block_events={snowpack}
assert(not next(run(0)[1]))
u.x=16
for age=0,12 do
    rows=run(1+age)
    assert(rows[0][16]==(age>0 and (160*age+6)//12 or nil))
    assert(rows[1][16]==(age<12 and (200*(12-age)+6)//12 or nil))
    assert(rows[0][15]==160)
end
u.x=17
assert(run(14)[1][17]==200)
snowpack.amount[1][15]=1
rows=run(14)
assert(rows[2][17]==55 and rows[0][17]==160 and not rows[1][17])
snowpack.amount[1][15]=0
assert(not next(run(15)[1]))
u.x=16
assert(not next(run(15)[1])) -- paused movement
u.x=14
assert(not next(run(16)[1])) -- skipped cell
u.x=15
assert(not next(run(21)[1])) -- observation gap
u.x=16
assert(run(25)[1][16]==200)
site=18
u.x=17
assert(not next(run(26)[1]))
u.x=16
assert(run(27)[1][16]==200)
assert(not next(run(26)[1])) -- frame rollback
u.z=1
assert(not next(run(27,{x1=14,x2=17,y1=15,y2=15,z=1})[1]))
u.z=0
assert(not next(run(28)[1]))
u.x=15
assert(run(29)[1][15]==200)
assert(not next(run(29,{x1=16,x2=17,y1=15,y2=15,z=0})[1]))
assert(not next(run(30)[1]))
site=nil
u.x=16
rows=run(31)
assert(rows[0][16]==160 and not next(rows[1]))
site=17

-- No tracks through new occlusion, wet tiles, airborne actions, ambiguous
-- identities, out-of-sight units or missing powder evidence.
local function rejected(obj,field,value)
    local old=obj[field]
    local check=harness({[step]=1})
    u.x=15
    check(40)
    obj[field]=value
    u.x=16
    assert(not next(check(41)[1]))
    obj[field]=old
    assert(not next(check(42)[1]))
end
for _,f in ipairs{{u,'visible',false},{u,'alive',false},{u,'active',false},
    {u.flags1,'projectile',true},{u.flags1,'rider',true},{u.flags1,'caged',true},
    {u.flags2,'swimming',true},{u.flags3,'ghostly',true},
    {b.designation[15],15,hidden},{other.designation[0],15,hidden},
    {other.designation[0],15,{hidden=false,flow_size=1}},
    {other.tiletype[0],15,4},{other.tiletype[0],15,6},{other,'block_events',false},
    {snowpack.amount[0],15,32},{snowpack.amount[0],15,999}} do rejected(table.unpack(f)) end
for i=2,6 do rejected(u.actions[1],'type',i) end
local rival=actor(9,14,15)
rejected(rival,'id',u.id)
active[2]=nil
run=harness({[grass]=0,[snow]=2},128)
snowpack.amount[0][15]=66
rows=run(55)
assert(rows[0][16]==80 and rows[2][16]==83 and not next(rows[1]))
snowpack.amount[0][15]=0

-- The real pack adapter resolves coordinate variants and animation clocks.
local selectors,wrap,track=env.prepare({id='meadow23',format=10,effects={
    [grass]={frames={5,6,7}},[step]={frames={1,2},ticks=2}}},rules)
local dynamic=wrap(assert(env.compile{format=10,rules=selectors}))
u.x,tick=15,59
assert(dynamic(view))
u.x,tick=16,60
local changed=assert(dynamic(view))
assert(#changed==1 and changed[1].meadow_pass==1)
local scene={layers={string.pack('<I8I2I2',0,changed[1].index,0)}}
assert(string.unpack('<I2',track.apply(scene)[1],9)==1)
tick=62
assert(string.unpack('<I2',track.apply(scene)[1],9)==2)

-- Oversized grass is suppressed as a complete plane. A bounded, stable
-- step layer survives. A malformed view or over-budget roster clears it.
local big={x1=0,x2=255,y1=0,y2=255,z=0}
blocks={}
active={}
df.global.world.units.active=active
for i=0,2099 do actor(i,(i%100)*2,i//100) end
local large=assert(env.compile{format=10,rules=rules})
tick=100
assert(not large(big))
for _,a in ipairs(active) do a.x=a.x+1 end
tick=101
assert(#large(big)==2048)
for i=1,1050 do active[i],active[2101-i]=active[2101-i],active[i] end
assert(not large(big))
df.global.world.units.active=setmetatable({},{__len=function()return 33000 end})
local edits,removed=large(big)
assert(#edits==0 and #removed==2048)
assert(not large({x1=0,x2=256,y1=0,y2=255,z=0}))
assert(not large({x1=0,x2=256,y1=0,y2=254,z=0}))
assert(leaks==0)
print('PASS simulated meadow grass, 4 powder bands, 12-tick recovery, movement, visibility, rollback, animation and budgets')
