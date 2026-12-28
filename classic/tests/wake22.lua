-- Offline fixtures. Every assertion below uses Lua tables, not a DF process.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local blocks,active,tick,site,unknown={}, {},0,11,0
local df={global={world={units={active=active}}},
    tiletype={attrs={[1]={shape=1},[2]={shape=2},[3]={shape=3}}},
    tiletype_shape={'FLOOR','EMPTY','RAMP'},
    unit_action_type={'Move','Jump','HoldTerrain','Climb','ReleaseTerrain'}}
local hidden=setmetatable({hidden=true},{__index=function()
    unknown=unknown+1
    error('unrevealed data')
end})
local function water(n) return {hidden=0,liquid_type=false,flow_size=n} end
local function block(x,y,z)
    assert(x>=0 and y>=0 and x<256 and y<256 and z>=0 and z<2)
    local k=z*256+(x//16)*16+y//16
    if blocks[k] then return blocks[k] end
    local b={tiletype={},designation={}}
    blocks[k]=b
    for i=0,15 do
        b.tiletype[i],b.designation[i]={},{}
        for j=0,15 do
            b.tiletype[i][j]=1
            b.designation[i][j]=water(1)
        end
    end
    return b
end
local function set(x,y,flags,shape)
    local b=block(x,y,0)
    b.designation[x%16][y%16],b.tiletype[x%16][y%16]=flags,shape or 1
end
local function unit(id,x,y)
    local u={id=id,x=x,y=y,z=0,active=true,alive=true,visible=true,actions={{type=1}},
        flags1={caged=false,projectile=false,rider=false},flags2={swimming=false},flags3={ghostly=false}}
    active[#active+1]=u
    return u
end
local mods={
    hosts={dimensions=function()return 256,256,2 end,tile_block=block,
        unit_position=function(u)return u.x,u.y,u.z end,
        is_active=function(u)return u.active end,is_alive=function(u)return u.alive end},
    ['host-time']={tick=function()return tick end},
    ['host-site']={id=function()return site end},
}
local env=setmetatable({df=df,dfhack={units={isVisible=function(u)return u.visible end}},
    reqscript=function(key)return assert(mods[key:match('([^/]+)$')])end},{__index=_G})
assert(loadfile(dir..'/../wake.lua','t',env))()
local wade,ripple,splash='wake[kind:wade]','wake[kind:ripple]','wake[kind:splash,alpha:255]'
local rules={[wade]=7,[ripple]=0,[splash]=9}
assert(env.parse(wade).alpha==176 and env.parse(ripple).alpha==160)
assert(env.parse('wake[kind:splash]').alpha==220 and env.parse(splash).alpha==255)
assert(env.parse('wake[alpha:1,kind:splash]').kind=='splash')
for _,key in ipairs{false,37,'water[kind:wade]','wake','wake[]','wake[kind:splash,alpha:0]',
        'wake[kind:swim]','wake[kind:ripple,radius:1]','wake[kind:splash,kind:wade]',
        'wake[kind:splash,]','wake[alpha:1]','wake[kind:wade,alpha:01]','wake[kind:wade,alpha:256]'} do
    assert(not env.parse(key))
end
local dup='wake[kind:wade,alpha:55]'
local fn,err,key=env.compile{format=10,rules={[dup]=0,[wade]=7},lines={[dup]=5,[wade]=3}}
assert(not fn and err=='duplicate_condition' and key==dup)
assert(not env.compile{format=9,rules=rules})
local viewport={x1=0,y1=0,x2=31,y2=31,z=0}
local function harness(subset)
    local callback=assert(env.compile{format=10,rules=subset or rules,layer=40,opacity=128})
    local live={}
    return function(t,w,s,r,view)
        tick=t
        view=view or viewport
        local edits,removed=callback(view)
        for _,id in ipairs(removed or {}) do
            assert(live[id])
            live[id]=nil
        end
        for _,row in ipairs(edits or {}) do
            assert(not live[row.id] and row.layer==40 and row.id:match('^w%d+$') and row.atlas=='art')
            assert(row.opacity==({[0]=80,88,128})[row.wake_pass])
            assert(row.index==({[0]=0,7,9})[row.wake_pass])
            live[row.id]=row
        end
        local counts={[0]=0,0,0}
        local cells={[0]={},{},{}}
        for _,row in pairs(live) do
            local k=row.wake_pass
            local id=row.x*65536+row.y
            assert(row.z==view.z and row.x>=view.x1 and row.y>=view.y1 and row.x<=view.x2 and row.y<=view.y2)
            assert(not cells[k][id])
            cells[k][id]=true
            counts[k]=counts[k]+1
        end
        assert(counts[1]==w and counts[2]==s and counts[0]==r,
            ('tick %d got wade %d splash %d ripple %d'):format(t,counts[1],counts[2],counts[0]))
        local more,stale=callback(view)
        assert(not more and not stale and unknown==0)
        return cells
    end
end
local step=harness()
local u=unit(15,14,15)
set(14,15,water(0))
step(0,0,0,0)
u.x=15
local cells=step(1,1,1,1)
for pass=0,2 do assert(cells[pass][15*65536+15]) end
step(2,1,1,1)
set(14,15,water(7))
step(3,1,1,4)
step(4,1,0,4)
step(5,1,0,8)
step(7,1,0,12)
step(8,1,0,12)
step(9,1,0,0)
-- Only shallow, grounded creatures contribute a standing layer. Changing the
-- water beneath a stationary unit, including while paused, isn't a footstep.
for n=0,7 do
    set(15,15,water(n),3)
    step(10,n>=1 and n<=3 and 1 or 0,0,0)
end
set(15,15,water(1),2)
step(10,0,0,0)
set(15,15,hidden)
step(10,0,0,0)
set(15,15,{hidden=false,liquid_type=1,flow_size=1})
step(10,0,0,0)
set(15,15,water(3))
step(10,1,0,0)
for _,flag in ipairs{{u,'visible',true},{u,'alive',true},{u,'active',true},
        {u.flags1,'caged',false},{u.flags1,'rider',false},{u.flags1,'projectile',false},
        {u.flags2,'swimming',false},{u.flags3,'ghostly',false}} do
    flag[1][flag[2]]=not flag[3]
    step(11,0,0,0)
    flag[1][flag[2]]=flag[3]
    step(11,1,0,0)
end
for i=2,6 do
    u.actions[1].type=i
    step(12,0,0,0)
end
u.actions[1].type=1
u.x=16
step(13,1,0,0)
u.x=17
step(13,1,0,0)
u.x=19
step(14,1,0,0)
u.x=18
step(19,1,0,0)
u.x=17
step(23,1,1,1)
u.z=1
step(24,1,0,0,{x1=0,x2=31,y1=0,y2=31,z=1})
u.z=0
step(25,1,0,0)
u.x=18
step(26,1,1,1)
site=12
u.x=19
step(27,1,0,0)
u.x=18
step(28,1,1,1)
step(20,1,0,0)
site=nil
step(21,0,0,0)
site=12
u.x=17
step(22,1,0,0)
-- New landing at a block corner. Neither closed sides nor diagonal-only
-- water carry a wave. Recheck water at the same tick and stop on drying.
u.x,u.y=16,16
step(23,1,1,1)
set(15,16,hidden)
set(17,16,{hidden=false,liquid_type=true,flow_size=5})
set(16,15,water(0))
set(16,17,water(0))
step(25,1,1,0)
step(27,1,0,0)
set(16,17,water(6))
cells=step(27,1,0,3)
assert(cells[0][16*65536+18] and not cells[0][16*65536+14])
step(27,1,0,1,{x1=16,x2=16,y1=16,y2=18,z=0})
set(16,16,water(0))
step(28,0,0,0)
set(16,16,water(1))
step(28,1,0,0)
-- Stacked units and ambiguous IDs cannot duplicate a wave. Distinct
-- landings propagate independently across the same connected patch.
blocks={}
local other=unit(2,16,16)
step(29,1,0,0)
u.x,other.x=17,17
step(30,1,1,1)
other.x=18
step(31,2,2,2)
step(32,2,2,4)
step(33,2,1,8)
step(40,2,0,0)
other.id=u.id
step(41,2,0,0)
u.x=16
step(42,2,0,0)
other.id=4
step(43,2,0,0)
-- A splash-only pack doesn't need any neighbouring water.
step=harness({[splash]=9})
step(45,0,0,0)
u.x=15
step(46,0,1,0)
step(48,0,1,0)
step(49,0,0,0)
-- Independent budgets for standing and recent impacts, stable over order.
active={}
df.global.world.units.active=active
local big={x1=0,x2=255,y1=0,y2=255,z=0}
for i=0,2099 do unit(i,2+i%84*3,2+i//84*3) end
step=harness()
step(50,2048,0,0,big)
for _,a in ipairs(active) do a.x=a.x+1 end
step(51,2048,128,128,big)
for i=1,1050 do active[i],active[2101-i]=active[2101-i],active[i] end
step(51,2048,128,128,big)
step(53,2048,128,512,big)
step(59,2048,0,0,big)
step(59,0,0,0,{x1=0,x2=256,y1=0,y2=255,z=0})
print('PASS simulated 3 wake phases, depth and actor gates, adjacent steps, water paths, pause, rollback, site, 2048 waders and 128 wakes')
