-- A controlled map with overlapping zones, irregular buildings and two mods.
local modules,units,buildings,output,timers,errors={},{},{},{},{},{}
local loaded,clock,reads,scans=false,0,0,0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local function enum(...)
    local e={_last_item=select('#',...)-1}
    for i,v in ipairs({...}) do e[i-1]=v;e[v]=i-1 end
    return e
end
local function point(x,y,z) return {x=x,y=y,z=z} end
local function citizen(id,x,y,z)
    local u={id=id,hist_figure_id=id+100,pos=point(x,y,z),actions={},job={}}
    units[id]=u
    return u
end
local u=citizen(0,7,7,1)
local v=citizen(3,9,9,1)
local w=citizen(1,7,7,2)
local t=citizen(2,5,7,1)
local function add(id,kind,sub,x1,y1,x2,y2,z)
    local b={id=id,x1=x1,y1=y1,x2=x2,y2=y2,z=z,type=sub,centerx=(x1+x2)//2,centery=(y1+y2)//2,
        jobs={},spec_sub_flag={active=true},site_id=1,location_id=-1,
        getType=function()return kind end,getSubtype=function()return sub end,getCustomType=function()return -1 end,
        getBuildStage=function()return 2 end,getMaxBuildStage=function()return 2 end}
    buildings[id]=b
    return b
end
local shop=add(20,0,0,9,7,11,9,1)
local other=add(21,0,0,7,7,9,9,2)
local stock=add(22,1,-1,1,3,19,13,1)
local hall=add(24,2,0,4,4,11,11,1)
local pen=add(23,2,1,3,4,9,9,1)
local office=add(25,2,2,6,6,10,10,1)
hall.location_id=0
pen.spec_sub_flag.active=false
stock.hole=function(x,y)return x<10 and y<11 end
office.hole=function(x,y)return x==7 and y==7 end
local all=setmetatable({shop,other,stock,hall,pen,office},{__ipairs=function(list)
    scans=scans+1
    return function(l,i)if l[i+1] then return i+1,l[i+1] end end,list,0
end})
local world={frame_counter=0,buildings={all=all}}
df={global={world=world,plotinfo={site_id=1}},unit_action_type={Move=0,Job=6,JobRecover=15},
    building_type=enum('Workshop','Stockpile','Civzone'),workshop_type=enum('Still'),
    civzone_type=enum('MeetingHall','Pen','Office'),furnace_type=enum(),construction_type=enum(),
    abstract_building_type=enum('INN_TAVERN'),unit={find=function(i)return units[i]end},
    building={find=function(i)return buildings[i]end},
    world_site={find=function()return {buildings={{id=0,getType=function()return 0 end}}} end}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s)errors[#errors+1]=s end,persistent={getSiteData=function(_,d)return d end},
    maps={isValidTilePos=function(x,y,z)return x<48 and y<48 and z<5 end},
    buildings={getName=function(b)return 'B'..b.id end,
        findCivzonesAt=function()return {hall,pen,office}end,
        containsTile=function(b,x,y)
            return x>=b.x1 and x<=b.x2 and y>=b.y1 and y<=b.y2 and not (b.hole and b.hole(x,y))
        end},
    units={getCitizens=function()
        reads=reads+1
        local l={}
        for _,p in pairs(units)do l[#l+1]=p end
        return l
    end,getReadableName=function(p)return 'U'..p.id end},
    timeout=function(delay,unit,fn)
        assert(unit=='ticks' and delay==3)
        clock=clock+1;timers[clock]=fn;return clock
    end,timeout_active=function(id)timers[id]=nil end}
local function load_script(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s)output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))(...)
    return env
end
function reqscript(name)
    modules[name]=modules[name] or load_script(name)
    return modules[name]
end
local aw=reqscript('anvilweave')
assert(aw.SPATIAL_API==1 and reads==0 and scans==0)
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local function ids(rows)
    local list={}
    for _,r in ipairs(rows)do list[#list+1]=r.id end
    return table.concat(list,',')
end
assert(a:distance(point(0,0,0),point(3,4,2))==4 and reads==0)
assert(a:distance(u,3)==2 and b:distance(1,u)==1 and not a:distance(1,99))
assert(ids(a:nearbyUnits(u,2))=='2,3')
assert(ids(b:nearbyUnits(0,2,{z_range=1}))=='1,2,3')
assert(ids(a:nearbyUnits(point(7,7,1),0))=='0')
assert(ids(b:nearbyUnits(0,32767,{z_range=32767,limit=1}))=='1')
assert(#a:nearbyUnits(100,5)==0 and #b:zonesAt(100)==0)
a:nearbyUnits(0,2)[1].position.x=1000
assert(b:unitState(t).position.x==5 and not next(timers) and reads==1)
assert(ids(a:zonesAt(0))=='23,24' and ids(a:roomsAt(0))=='24')
local zs=b:zonesAt(0)
assert(not zs[1].active and not zs[1].room and zs[2].location=='INN_TAVERN' and zs[2].location_id==0)
assert(#b:roomsAt(1)==0)
local place=a:sharedRoom(0,3,2)
assert(place.id==24 and place.location=='INN_TAVERN' and place.distance==2 and place.first_hf==100)
assert(not b:sharedRoom(0,3,1) and not b:sharedRoom(0,1) and not b:sharedRoom(0,0))
office.hole=nil
local ambiguous,reason=b:sharedRoom(0,3)
assert(not ambiguous and reason=='ambiguous')
office.spec_sub_flag.active=false
assert(b:sharedRoom(0,3).id==24)
office.hole=function(x,y)return x==7 and y==7 end
assert(ids(a:nearbyBuildings(u,2))=='20')
local found=b:nearbyBuildings(u,3,{z_range=1})
assert(ids(found)=='21,20,22' and found[3].distance==3 and found[2].distance==2)
found[1].pos.x=-1
assert(ids(a:nearbyBuildings(0,0,{type='Civzone'}))=='23,24')
assert(ids(b:nearbyBuildings(0,5,{type='Workshop',subtype='Still',complete=true}))=='20')
assert(#b:nearbyBuildings(0,5,{complete=false})==0 and scans==1)
aw.invalidateCache()
assert(#a:nearbyBuildings(u,2)==1 and scans==2)
assert(not pcall(b.nearbyUnits,b,0,-1) and not pcall(a.nearbyUnits,a,0,1,{z_range=2}))
assert(not pcall(a.nearbyUnits,a,0,1,{bad=1}) and not pcall(a.nearbyBuildings,a,0,1,{type='bad'}))
assert(not pcall(a.distance,a,point(42,65,0),0) and not pcall(a.distance,a,point(1.2,2,1),0))
assert(not pcall(a.watchRange,a,'other',99,2,print) and not pcall(a.on,a,'unit.range','test',print))
load_script('anvilweave','nearby','0','3')
assert(table.concat(output,' '):find('INN_TAVERN') and not next(timers))
assert(not pcall(load_script,'anvilweave','nearby','0','x'))
local items=reqscript('internal/anvilweave/catalog').content({id='behavior'},{nearby=0})
assert(#items==6 and items[2].title=='INN_TAVERN')
local function advance()
    local id,fn=next(timers)
    assert(fn and not next(timers,id),'single sampler required')
    timers[id]=nil;world.frame_counter=world.frame_counter+3;fn()
end
local anchor=point(7,7,1)
local seen={}
a:watchRange('test',anchor,1,function(e)e.to.x=-1;e.center.x=-1 end)
b:watchRange('test',anchor,1,function(e)
    assert(e.to.x>=0 and e.center.x==7 and not e.center_id and e.previous_tick<e.tick)
    seen[#seen+1]=e.event..e.unit_id
end)
anchor.x=0
advance()
assert(#seen==0 and reads==2 and aw.behavior().active)
v.pos.x=8;v.pos.y=8;t.pos.x=6
world.frame_counter=world.frame_counter+1
assert(#a:nearbyUnits(u,1)==2)
advance()
assert(table.concat(seen,',')=='range.enter2,range.enter3')
t.pos.z=2;units[3]=nil
advance()
assert(#seen==3 and seen[3]=='range.leave2')
units[3]=v;advance()
v.hist_figure_id=999;v.pos.x=20;advance()
assert(#seen==3)
assert(a:unwatchRange('test') and b:unwatchRange('test') and not next(timers))
local count=0
a:watchRange('moving',u,1,function(e)
    assert(e.center_id==0 and e.unit_id==1 and e.event=='range.leave' and e.previous_center.x==7)
    count=count+1;a:unwatchRange('moving')
end,{z_range=1})
u.pos.x=15;advance()
assert(count==1 and not next(timers))
u.pos.x=7;v.pos=point(7,7,1);world.frame_counter=world.frame_counter+1
a:watchRange('bad',0,0,function()error('isolated failure')end)
b:watchRange('good',0,0,function(e)assert(e.unit_id==3);count=count+1 end)
v.pos.x=8;advance()
assert(count==2 and #errors==1 and not a:isListening('unit.range','bad') and b:isListening('unit.range','good'))
world.frame_counter=0;v.pos.x=7;advance()
assert(count==2)
b:clear();assert(not next(timers))
a:watchRange('last',0,3,function()error('stale')end)
local stale=timers[clock]
loaded=false;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
loaded=true;dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
stale()
assert(not next(timers) and not aw.behavior().active and not pcall(a.distance,a,0,1))
print('AnvilWeave spatial queries, zone geometry, range crossings and sampler lifecycle passed')
