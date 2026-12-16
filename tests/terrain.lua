-- Read-only map snapshots, shared slices, per-subscriber thresholds and cleanup.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function enum(...)
    local values={_last_item=select('#',...)-1}
    for i,name in ipairs({...}) do values[i-1],values[name]=name,i-1 end
    return values
end
local modules,errors,output,timers,blocks={},{},{},{},{}
local loaded,fail,serial,reads,cost=false,false,0,0,0
local world={frame_counter=0}
local function ready() return loaded end
local function noop() end
local function pos(x,y,z) return {x=x,y=y or 0,z=z or 0} end
local function valid(x,y,z) return x>=0 and x<256 and y>=0 and y<192 and z>=0 and z<4 end
local function block(x,y,z)
    local key=(z*12+y//16)*16+x//16
    if not blocks[key] then
        local b={tiletype={},designation={},temperature_1={}}
        for i=0,15 do
            b.tiletype[i],b.designation[i],b.temperature_1[i]={},{},{}
            for j=0,15 do
                b.tiletype[i][j]=0
                b.designation[i][j]={flow_size=0,dig=0,subterranean=true,liquid_type=false}
                b.temperature_1[i][j]=10015
            end
        end
        blocks[key]=b
    end
    return blocks[key]
end
local cursor=nil
package.loaded['gui.dwarfmode']={getCursorPos=function() return cursor end,
    Viewport={get=function() return {x1=251,x2=280,y1=0,y2=12,z=3} end}}
os.clock=function() return 0 end
df={global={world=world},tile_liquid=enum('Water','Magma'),
    tiletype=enum('StoneWall','StoneWallWorn1','StoneFloor1','OpenSpace'),
    tiletype_shape=enum('WALL','FLOOR','EMPTY'),tiletype_material=enum('STONE','AIR'),
    tiletype_special=enum('NORMAL','WORN_1'),tile_dig_designation=enum('No','Default','Channel')}
df.tiletype.attrs={[0]={shape=0,material=0,special=0},{shape=0,material=0,special=1},
    {shape=1,material=0,special=0},{shape=2,material=1,special=0}}
local absent=false
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},getTickCount=function() return reads*cost end,
    maps={isValidTilePos=valid,getTileSize=function() return 256,192,4 end,
        getTileBlock=function(x,y,z)
            reads=reads+1
            assert(valid(x,y,z))
            if not absent then return block(x,y,z) end
        end},
    timeout=function(n,unit,fn)
        if fail then return end
        assert(n==5 and unit=='ticks')
        serial=serial+1
        timers[serial]=fn
        return serial
    end,
    timeout_active=function(id) assert(timers[id]);timers[id]=nil end,
    printerr=function(s) errors[#errors+1]=s end}
local function script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or script(name)
    return modules[name]
end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function step()
    local id,fn=next(timers)
    assert(fn and not next(timers,id),'expected one shared timer')
    timers[id]=nil
    world.frame_counter=world.frame_counter+5
    local old=reads
    fn()
    assert(reads-old<=64)
    return reads-old
end
local function reject(fn,...) assert(not pcall(fn,...),'expected rejection') end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.TERRAIN_API==1 and catalog.pages()[24].id=='terrain' and #catalog.content({id='terrain'})==0)
reject(aw.terrainStatus)
reject(script,'anvilweave','terrain')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
assert(a:mapFocus().x==255 and a:mapFocus().y==6)
local p=pos(17,35,1)
cursor=p
local focus=b:mapFocus()
focus.x=-1
assert(p.x==17 and b:mapFocus().z==1)
local stone=block(17,35,1)
local d=stone.designation[1][3]
d.flow_size=2
local t=a:tile(p)
assert(t.shape=='WALL' and t.material=='STONE' and t.special=='NORMAL')
assert(t.liquid=='water' and t.depth==2 and t.temperature==10015 and t.subterranean)
t.pos.y=-1
d.flow_size=6
assert(b:tile(p).pos.y==35 and b:tile(p).depth==2 and reads==1)
aw.invalidateCache()
assert(b:tile(p).depth==6 and reads==2)
local area=a:areaAround(pos(0),1,1)
assert(area.x1==0 and area.y1==0 and area.z1==0 and area.x2==1 and area.z2==1)
assert(#a:tiles(area)==8)
assert(#b:tiles(area,{shape='WALL',subterranean=true,light=false})==8)
assert(#a:tiles(p,{liquid='water',dig='No'})==1)
script('anvilweave','terrain','17','35','1')
assert(output[#output]:find('water 6/7'))
assert(not next(timers) and aw.terrainStatus().areas==0)
reject(a.tile,a,pos(-1))
reject(a.tile,a,pos(1.5))
reject(a.tile,a,pos(0,0,4))
reject(script,'anvilweave','terrain','1','2')
reject(script,'anvilweave','terrain','1','2','3','4')
reject(a.areaAround,a,p,-1)
reject(a.tiles,a,{x1=1,x2=0,y1=0,y2=0,z1=0,z2=0})
reject(a.tiles,a,area,{shape='NOT_A_SHAPE'})
reject(a.tiles,a,area,{liquid='rain'})
reject(a.tiles,a,area,{hidden=true})
reject(a.tiles,a,a:areaAround(p,8))
reject(a.on,a,'tile.change','bad',noop)
reject(a.watchArea,a,'bad',a:areaAround(p,512,3),noop)
for _,opts in ipairs{{water_at=0},{water_at=8},{heat_at=0.5},{changes={'heat'}},
        {changes={}},{changes={'bad'}},{changes={true}},{radius=2}} do
    reject(a.watchArea,a,'bad',area,noop,opts)
end
fail=true
reject(a.watchArea,a,'bad',p,noop)
assert(not next(timers) and not a:areaStatus('bad'))
fail=false
local all,alerts,late={},{},{}
local opts={changes={'flood','magma','heat'},water_at=4,heat_at=10025}
local function watch(e)
    assert(e.event=='tile.change')
    all[#all+1]=e
    e.current.depth=-1
    e.pos.x=-1
    e.changes.flood=nil
end
a:watchArea('mine',p,watch)
b:watchArea('pool',p,function(e)
    assert(e.current.depth>=0 and e.pos.x==17)
    alerts[#alerts+1]=e
end,opts)
opts.changes[1]='outside'
opts.water_at=7
assert(aw.terrainStatus().areas==1 and #aw.terrainStatus().watches==2)
assert(step()==1 and #all==0 and a:areaStatus('mine').ready)
assert(b:areaStatus('pool').counts.water==1 and not b:areaStatus('pool').last)
d.flow_size=3
a:watchArea('late',p,function(e) late[#late+1]=e end)
assert(not a:areaStatus('late').ready)
step()
assert(#all==1 and #alerts==1 and #late==0 and alerts[1].crossings.flood=='fall')
d.flow_size=4
stone.temperature_1[1][3]=10025
step()
assert(#late==1 and #alerts==2 and alerts[2].changes.flood and alerts[2].crossings.heat=='rise')
d.flow_size=5
step()
assert(#alerts==2 and #all==3 and all[3].changes.liquid)
d.liquid_type=true
step()
assert(alerts[3].crossings.flood=='fall' and alerts[3].crossings.magma=='rise')
assert(a:areaStatus('mine').counts.magma==1)
d.liquid_type=df.tile_liquid.Magma
step()
assert(#alerts==3)
d.flow_size=0
stone.temperature_1[1][3]=9999
step()
assert(alerts[4].current.liquid=='dry' and alerts[4].crossings.magma=='fall')
assert(alerts[4].crossings.heat=='fall' and b:areaStatus('pool').events==4)
local status=aw.terrainStatus(p)
status.watches[1].area.x1=1
status.watches[1].last.pos.x=-2
assert(a:areaStatus('mine').area.x1==17 and a:areaStatus('mine').last.pos.x==17)
assert(status.tile.depth==0 and status.tile.temperature==9999)
d.hidden=true
step()
assert(all[#all].changes.visibility and not all[#all].changes.liquid)
local fog=a:tile(p)
assert(not fog.visible and not fog.material and not fog.depth and not fog.dig)
assert(#b:tiles(p,{visible=false})==1 and #b:tiles(p,{light=false})==0)
script('anvilweave','terrain')
assert(output[#output-3]:find('Unexplored') and not output[#output-3]:find('STONE'))
d.flow_size=7
local before=#all
step()
assert(#all==before and #alerts==4)
d.hidden=false
step()
assert(#all==before+1 and #alerts==4 and all[#all].changes.visibility)
absent=true
step()
assert(not a:tile(p) and #a:tiles(p)==0 and b:areaStatus('pool').counts.unavailable==1)
absent=false
d.flow_size=0
step()
assert(#all==before+1 and #alerts==4)
d.light,d.outside,d.subterranean=true,true,false
step()
assert(all[#all].changes.light and all[#all].changes.outside and all[#all].changes.subterranean)
d.dig=df.tile_dig_designation.Default
step()
assert(all[#all].changes.dig and not all[#all].changes.excavated)
d.dig=0
step()
assert(not all[#all].changes.excavated)
stone.tiletype[1][3]=1
step()
assert(all[#all].changes.terrain and not all[#all].changes.excavated)
stone.tiletype[1][3]=2
step()
assert(all[#all].changes.excavated and all[#all].previous.special=='WORN_1')
d.dig=df.tile_dig_designation.Channel
step()
stone.tiletype[1][3],d.dig=3,0
step()
assert(all[#all].changes.excavated and all[#all].changes.dig)
assert(a:unwatchArea('late') and not a:unwatchArea('late'))
a:clear()
b:clear()
assert(not next(timers) and #errors==0)
-- More than one slice, identical and overlapping areas, plus late subscribers.
local long={x1=0,x2=129,y1=0,y2=0,z1=0,z2=0}
local changes=0
a:watchArea('long',long,function() changes=changes+1 end)
b:watchArea('same',long,noop)
long.x2=17
assert(step()==64 and not a:areaStatus('long').counts)
assert(step()==64 and not a:areaStatus('long').ready)
assert(step()==64 and a:areaStatus('long').ready and b:areaStatus('same').counts.visible==130)
assert(a:areaStatus('long').index==62)
block(90,0,0).designation[10][0].light=true
local late_count=0
b:watchArea('new',a:areaStatus('long').area,function() late_count=late_count+1 end)
step()
assert(changes==1 and late_count==0)
step()
step()
assert(b:areaStatus('new').ready and late_count==0)
cost=1
assert(step()==8)
cost=0
a:clear()
b:clear()
-- The same tile belongs to two areas and is only fetched once this tick.
local delivered=0
a:watchArea('pool',pos(0),function()
    b:unwatchArea('pool')
    a:unwatchArea('pool')
end)
b:watchArea('pool',area,function() delivered=delivered+1 end)
assert(step()==8)
block(0,0,0).designation[0][0].light=true
step()
assert(delivered==0 and not next(timers))
a:watchArea('fail',p,function() error('subscriber error') end)
b:watchArea('healthy',p,function() delivered=delivered+1 end)
step()
d.light=false
step()
assert(not a:areaStatus('fail') and delivered==1 and #errors==1 and errors[1]:find('subscriber error'))
b:watchArea('healthy',pos(0),noop)
assert(not b:areaStatus('healthy').ready and aw.terrainStatus().areas==1)
local _,stale=next(timers)
map(false)
stale()
assert(not next(timers))
map(true)
assert(#aw.terrainStatus().watches==0 and not next(timers))
reject(b.tile,b,p)
print('PASS terrain reads, visibility, thresholds, mining, fair slices, shared scans and cleanup')
