-- A deterministic fortress clock, cancellable timeout and simulated native GUI.
local loaded,modules,output=false,{},{}
local announcements,errors,locations={},{},{}
local timer,fail_timer,fail_gui
local units={[0]={active=true,x=3,y=4,z=5}}
local buildings={[11]={centerx=2,centery=3,z=4}}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
COLOR_GREY,COLOR_WHITE,COLOR_YELLOW,COLOR_LIGHTRED=7,15,14,12
df={global={world={frame_counter=0}},announcement_type={REACHED_PEAK=0},
    unit={find=function(i) return units[i] end},building={find=function(i) return buildings[i] end}}
function xyz2pos(x,y,z) return {x=x,y=y,z=z} end
local function ready() return loaded end
local function announce(text,color,bright,pos)
    if fail_gui then error('native failure') end
    announcements[#announcements+1]={text=text,color=color,bright=bright,pos=pos}
end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s) errors[#errors+1]=s end,persistent={getSiteData=function(_,d) return d end},
    timeout=function(n,unit,fn)
        assert(not timer and unit=='ticks' and n>0)
        if fail_timer then return end
        timer={delay=n,fn=fn}
        return 10 -- deliberately reuse a cancelled timer ID
    end,
    timeout_active=function(id,fn) assert(id==10 and not fn and timer);timer=nil end,
    units={isActive=function(u) return u.active end,getPosition=function(u) return u.x,u.y,u.z end},
    maps={isValidTilePos=function(x,y,z) return x>=0 and y>=0 and z>=0 end},
    gui={showAnnouncement=announce,showZoomAnnouncement=function(_,pos,text,color,bright)
        announce(text,color,bright,pos)
    end,revealInDwarfmodeMap=function(x,y,z,center,highlight)
        assert(center and highlight)
        if fail_gui then return false end
        locations[#locations+1]=xyz2pos(x,y,z)
        return true
    end}}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local runtime=reqscript('internal/anvilweave/runtime')
local function page(scope,unread)
    return catalog.content({id='notifications'},scope,unread)
end
local function cmd(...) script('anvilweave',...) end
local function reject(fn,...) assert(not pcall(fn,...),'expected rejection') end
local function map(flag)
    loaded=flag
    dfhack.onStateChange.anvilweave(flag and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function fire(n)
    assert(timer and timer.delay==n,'wrong notification delay')
    local cb=timer.fn
    timer=nil
    df.global.world.frame_counter=df.global.world.frame_counter+n
    cb()
end
assert(aw.NOTIFICATION_API==1 and aw.check('anvilweave','^1.16.0'))
assert(catalog.pages()[15].id=='notifications' and #page()==0 and not pcall(aw.notifications))
reject(cmd,'notifications','alpha','extra')
reject(cmd,'locate','-1')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
for _,s in ipairs({'',' ','a\nb','a\0b',string.rep('x',241),false,42,{}}) do reject(a.notify,a,s) end
for _,o in ipairs({false,{priority=-1},{priority=4},{priority=1.1},{priority=false},
    {key='bad/name'},{category=''},{silent=1},{x=1},{unit_id=0,building_id=11},
    {building_id=-1},{unit_id='0'},{unit_id=math.huge},setmetatable({},{})}) do reject(a.notify,a,'x',o) end
reject(aw.notifications,'bad/id')
reject(a.notifications,a,{min_priority=4})
reject(a.notifications,a,{unread=1})
assert(not timer and #page()==0)
local id,state=a:notify('Welcome')
assert(state=='pending' and timer.delay==1)
local opts={category='work',unit_id=0,priority=2,key='low'}
local first=a:notify('Nearly empty',opts)
opts.priority=3
local same,merged=a:notify('Empty',opts)
assert(same==first and merged=='merged')
opts.unit_id=4
local other=b:notify('Empty',{category='work',priority=3,key='low',unit_id=0})
local building=a:notify('Empty',{category='work',priority=2,key='low',building_id=11})
assert(first~=other and first~=building)
local report=aw.notifications()
assert(#report.entries==4 and report.unread==4 and report.pending==4)
local urgent=a:notifications{category='work',min_priority=3}.entries[1]
assert(urgent.id==first and urgent.count==2 and urgent.text=='Empty' and urgent.unit_id==0)
local filtered,title=catalog.content({id='notifications'},'alpha',true,'work')
assert(#filtered==2 and title:find('work') and filtered[1].notification.id==building)
urgent.text='mutated'
assert(not b:readNotification(first) and #a:notifications{unread=false}.entries==0)
units[0].x=6
fire(1)
assert(not timer and #announcements==1 and announcements[1].pos.x==6 and announcements[1].bright)
assert(announcements[1].text:find('Empty (x2)',1,true) and announcements[1].text:find('+3',1,true))
assert(page('alpha')[1].action=='Locate' and page('beta')[1].notification.state=='grouped')
assert(a:notify('Welcome')==id and not timer)
assert(a:notify('Welcome',{priority=3})==id)
local second=b:notify('Second',{priority=3})
fire(100)
assert(#announcements==2 and announcements[2].text:find('beta /') and not announcements[2].pos)
assert(b:readNotification(second) and #page('beta',true)==1)
assert(b:notifications{unread=false}.entries[1].id==second)
cmd('notifications','beta')
assert(output[1]:find('2 messages') and output[2]:find('Second'))
cmd('locate',tostring(first))
assert(locations[1].x==6 and not a:notifications{min_priority=3,category='work'}.entries[1].unread)
units[0].active=false
assert(not runtime.locate_notification(first))
units[0].active=true
buildings[11].centerx=-1
assert(not runtime.locate_notification(building))
buildings[11].centerx=55
fail_gui=true
assert(not runtime.locate_notification(building))
fail_gui=false
assert(runtime.locate_notification(building) and locations[2].x==55)
buildings[11]=nil
assert(not runtime.locate_notification(building) and not runtime.locate_notification(id))
assert(#locations==2)
local quiet=a:notify('Quiet',{silent=true})
assert(not timer and quiet and a:notifications().entries[1].state=='silent')
local queued=a:notify('Pending')
local stale=timer.fn
runtime.mute_notifications('alpha',true)
assert(not timer and a:notifications().entries[1].state=='muted')
assert(a:notify('Pending')==queued and not timer)
b:notify('Visible')
stale()
assert(timer and #announcements==2)
fire(100)
runtime.mute_notifications('alpha',false)
assert(a:notify('Pending')==queued and timer)
assert(a:readNotification(queued) and not timer)
local gone=a:notify('Building gone',{building_id=11})
fire(100)
assert(not announcements[#announcements].pos and not runtime.locate_notification(gone))
assert(a:clearNotifications()>0 and not runtime.locate_notification(first) and #page('beta')>0)
b:clear()
assert(#aw.notifications().entries==0)
fail_timer=true
local _,failed=a:notify('Cannot schedule')
assert(failed=='failed' and not timer and #errors==1)
fail_timer=false
fail_gui=true
a:notify('Cannot announce')
fire(100)
assert(a:notifications().entries[1].state=='failed' and #errors==2 and not timer)
fail_gui=false
local born=df.global.world.frame_counter
local old=a:notify('Repeated')
fire(100)
df.global.world.frame_counter=born+1199
assert(a:notify('Repeated')==old and not timer)
df.global.world.frame_counter=born+1200
assert(a:notify('Repeated')~=old and timer)
local abandoned=timer.fn
map(false)
assert(not timer)
reject(a.notify,a,'old handle')
map(true)
a=aw.mod('alpha')
assert(#page()==0)
local fresh=a:notify('Fresh',{unit_id=0})
assert(fresh~=old and timer)
abandoned()
assert(timer and a:notifications().pending==1)
fire(1)
a:clearNotifications()
for i=1,50 do assert(a:notify('Urgent '..i,{priority=3})) end
local excess,why=a:notify('Background')
assert(not excess and why=='full' and #a:notifications().entries==50)
fire(100)
for i=1,4 do
    local sender=aw.mod('other'..i)
    for j=1,50 do assert(sender:notify('Item '..j,{silent=true})) end
end
assert(#aw.notifications().entries==200 and not timer)
df.global.world.frame_counter=0
assert(#page()==0)
aw.register('alpha',{version='1.0.0'})
a:notify('Bye')
assert(aw.unregister('alpha') and #page()==0 and not timer)
print('AnvilWeave notifications, grouping, priority, target lookup, limits and session cleanup passed')
