-- Run by tools/test-sdk.ps1 inside an isolated directory of unpacked mods.
-- Only DFHack and the event provider are simulated. Use the real AW registry,
-- query cache, client cleanup, persistent data and native event dispatcher.
SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
local loaded, site, serial, scans = false, {}, 0, 0
local modules, timers, messages, errors = {}, {}, {}, {}
local function in_game() return loaded end
local function log(s) messages[#messages+1] = s end
local function other() end
local plugin = {
    onJobCompleted={other=other}, eventType={JOB_COMPLETED=3},
    enableEvent=function(kind, interval) assert(kind==3 and interval==0) end,
}
package.loaded['plugins.eventful'] = plugin
local world = {frame_counter=25, items={other={IN_PLAY={}}}}
for _,size in ipairs{2,5} do
    table.insert(world.items.other.IN_PLAY, {
        flags={}, getType=function() scans=scans+1; return 0 end,
        getStackSize=function() return size end,
    })
end
df = {
    global={world=world}, item_type={DRINK=0, [0]='DRINK'},
    job_type_class={Manufacture=8},
    job_type={CustomReaction=1, [0]='ConstructBed', attrs={[0]={type=8}}},
}
dfhack = {
    onStateChange={}, isMapLoaded=in_game, isSiteLoaded=in_game, world={isFortressMode=in_game},
    getOSType=function() return 'windows' end,getDFVersion=function() return '53.17' end,
    getDFHackVersion=function() return '53.17-r1' end,
    printerr=function(s) errors[#errors+1]=s end,
    job={getHolder=function() end, getWorker=function() end},
    units={getCitizens=function() return {{id=1},{id=2},{id=3}} end},
    persistent={
        getSiteData=function(k, fallback) return site[k] or fallback end,
        saveSiteData=function(k,v) site[k]=v end,
        deleteSiteData=function(k) site[k]=nil end,
    },
    timeout=function(n,unit,fn)
        assert(n==1 and unit=='days' or n>=1 and unit=='ticks')
        serial=serial+1
        timers[serial]=fn
        return serial
    end,
    timeout_active=function(id,fn) assert(not fn); timers[id]=nil end,
}

local missing = true
function reqscript(name)
    if missing then error('missing library') end
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true},print=log}, {__index=_G})
        assert(loadfile('mods/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local function run(name, scan, ...)
    local env=setmetatable({dfhack_flags={module=scan},qerror=error,print=log}, {__index=_G})
    local file='mods/'..name..'/scripts_modinstalled/'..name..'.lua'
    assert(loadfile(file,'t',env))(...)
    return messages[#messages] or ''
end
local function reject(reason, ...)
    local ok,err=pcall(run,...)
    assert(not ok and tostring(err):lower():find(reason,1,true),tostring(err))
end
local function map(state)
    loaded=state
    dfhack.onStateChange.anvilweave(state and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function finish()
    plugin.onJobCompleted.anvilweave{id=5,job_type=0,completion_timer=-1,reaction_name=''}
end

run('river-cellar',true)
reject('needs anvilweave','river-cellar',false)
missing=false
local aw=reqscript('anvilweave')
local count,total=5,5
for name,minimum in pairs{['hall-news']='1.18.0',['cellar-panel']='1.19.0',['roster-watch']='1.20.0',
        ['map-reader']='1.28.0',['pause-counter']='1.29.0',['fortress-pulse']='1.30.0'} do
    total=total+1
    run(name,true)
    local supported=aw.check('anvilweave','^'..minimum)
    assert(aw.check((name:gsub('-','_')))==supported)
    if supported then count=count+1 else reject('anvilweave doctor',name,false) end
end
for _,name in ipairs{'river-cellar','lake-cellar','town-roster','hill-forge','sand-forge'} do
    run(name,true)
    assert(aw.check((name:gsub('-','_')), '0.1.0'))
end
assert(not next(timers) and not plugin.onJobCompleted.anvilweave and not next(site))
reject('fortress','river-cellar',false)
map(true)
if aw.LIFECYCLE_API==1 then
    assert(aw.lifecycle('pause_counter').running==1)
    local service=aw.mod('pause_counter')
    assert(service:isListening('map.paused','count'))
    dfhack.onStateChange.anvilweave(SC_PAUSED)
    assert(aw.debugSnapshot('pause_counter',{kind='watch'}).entries[1].value==1)
    assert(run('pause-counter',false,'status'):find('Lifecycle running',1,true))
    assert(aw.lifecycle('pause_counter').mods[1].attempts==1)
    assert(aw.stop('pause_counter').status=='stopped')
    assert(aw.restart('pause_counter').status=='running')
    assert(aw.debugSnapshot('pause_counter',{kind='watch'}).entries[1].value==0)
end
if aw.HOST_API==1 then
    assert(aw.lifecycle('fortress_pulse').mods[1].status=='running')
    assert(run('fortress-pulse',false,'status'):find('Citizens: 3',1,true))
    assert(aw.debugSnapshot('fortress_pulse',{kind='watch'}).entries[1].value==3)
    reject('usage','fortress-pulse',false,'start')
end
reject('usage','town-roster',false,'start','typo')
reject('usage','hill-forge',false,'other')
assert(not next(timers) and not plugin.onJobCompleted.anvilweave)
assert(run('river-cellar',false):find('Drinks: 7 servings in 2 stacks',1,true))
assert(run('lake-cellar',false,'status'):find('7 servings',1,true) and scans==2)
world.frame_counter=26
run('river-cellar',false)
assert(scans==4)

run('town-roster',false,'start')
run('town-roster',false,'start')
local id,fire=next(timers)
assert(id and not next(timers,id))
timers[id]=nil
local initial=#messages
fire()
assert(#messages==initial+1 and messages[#messages]:find('Citizens: 3',1,true))
run('town-roster',false,'stop')
assert(not next(timers))

-- Two authors use the same callback key and storage key on purpose.
run('hill-forge',false,'start')
run('hill-forge',false,'start')
run('sand-forge',false,'start')
finish()
assert(run('hill-forge',false,'stop'):find('1 (off)',1,true))
finish()
assert(run('hill-forge',false):find('1 (off)',1,true))
assert(run('sand-forge',false,'status'):find('2 (on)',1,true))
run('town-roster',false,'start')
map(false)
assert(not next(timers) and not plugin.onJobCompleted.anvilweave and plugin.onJobCompleted.other==other)
local original=site
site={}
map(true)
assert(run('sand-forge',false):find('0 (off)',1,true))
map(false)
site=original
map(true)
assert(run('sand-forge',false):find('2 (off)',1,true))

if aw.COMPAT_API==1 then
    local calls=0
    dfhack.getDFHackVersion=function() return '53.17-r2' end
    dfhack.maps={getTileSize=function() calls=calls+1;return 10,20,3 end}
    assert(run('map-reader',false,'status'):find('Map size 10 x 20 x 3',1,true))
    dfhack.getDFHackVersion=function() return '53.18-r1' end
    -- A mismatched pair must fail before the raw Lua call. Older cores
    -- without host profiles still use the original DFHack range.
    assert(run('map-reader',false):find('Map dimensions unavailable.',1,true) and calls==1)
    dfhack.getDFVersion=function() return '53.18' end
    local supported=aw.HOST_API==1 and aw.probe{profile='fortress-lua'}.ok
    local message=run('map-reader',false)
    assert(message:find(supported and 'Map size 10 x 20 x 3' or 'Map dimensions unavailable.',1,true))
    local expected=supported and 2 or 1
    assert(calls==expected)
    dfhack.getDFVersion=function() return '53.17' end
    dfhack.maps=nil
    dfhack.getDFHackVersion=function() return '53.17-r2' end
    assert(run('map-reader',false):find('Unavailable Lua function',1,true) and calls==expected)
    reject('usage','map-reader',false,'start')
end
if aw.LOCALIZATION_API==1 then
    assert(run('hall-news',false,'status'):find('Citizens in the fortress: 3',1,true))
    aw.setLanguage('zh-cn')
    run('hall-news',false,'send')
    run('hall-news',false,'send')
    local notice=aw.mod('hall_news'):notifications().entries[1]
    assert(notice.count==2 and notice.text=='当前要塞共有 3 名公民。')
    aw.mod('hall_news'):clearNotifications()
end
if aw.PANEL_API==1 then
    assert(run('cellar-panel',false,'status'):find('Drink target: 50',1,true))
    local panel=aw.mod('cellar_panel')
    assert(#aw.panels()==1 and aw.panels()[1].count==4)
    assert(panel:setControl('target',6)==6)
    run('cellar-panel',false,'off')
    assert(#aw.panels()==0)
    assert(run('cellar-panel',false,'status'):find('Drink target: 6',1,true))
end
if aw.DEBUG_API==1 then
    run('roster-watch',false,'start')
    run('roster-watch',false,'start')
    local rows=aw.debugSnapshot('roster_watch',{kind='watch'}).entries
    assert(#rows==1 and rows[1].value==3 and next(timers))
    run('roster-watch',false,'stop')
    assert(not next(timers) and #aw.debugSnapshot('roster_watch',{kind='watch'}).entries==0)
end

if aw.HOST_API==1 then
    -- The same generated project must stop before callbacks run on an
    -- unreviewed host. Reload it on a reviewed host without editing it.
    map(false)
    dfhack.getDFHackVersion=function() return '53.17-r999' end
    run('fortress-pulse',true)
    map(true)
    assert(not aw.check('fortress_pulse') and not aw.tryMod('fortress_pulse'))
    assert(aw.lifecycle('fortress_pulse').running==0)
    reject('anvilweave doctor','fortress-pulse',false)
    map(false)
    dfhack.getDFHackVersion=function() return '53.17-r2' end
    run('fortress-pulse',true)
    map(true)
    assert(aw.lifecycle('fortress_pulse').running==1)
    assert(run('fortress-pulse',false,'status'):find('Citizens: 3',1,true))
end

if aw.INTEROP_API==1 then
    -- Exercise the two examples in the shipped guide, with the reader installed first.
    local guide=assert(io.open('anvilweave-sdk/COMPATIBILITY.md','rb'))
    local section=assert(guide:read('a'):match('<a id="interop"></a>(.-)<a id='))
    guide:close()
    local examples={}
    for code in section:gmatch('```lua%s+(.-)```') do
        local id=assert(code:match("local%s+ID%s*=%s*'([^']+)'"))
        examples[id]=assert(load(code,'@'..id..'.lua','t',{reqscript=reqscript,type=type,dfhack_flags={module=true}}))
    end
    local function targets()
        return aw.debugSnapshot('stock_board',{kind='watch'}).entries
    end
    examples.stock_board()
    assert(aw.lifecycle('stock_board').running==1 and #targets()==0)
    examples.orchard()
    assert(aw.lifecycle('orchard').running==1 and targets()[1].value==20)
    local board,orchard=aw.mod('stock_board'),aw.mod('orchard')
    local ok,value,version=board:readShared('orchard','stock','^1.0.0')
    assert(ok and value.apples==12 and version=='1.0.0')
    local keys=board:sharedKeys('orchard','^1.0.0')
    assert(#keys==2 and keys[1].key=='stock' and keys[2].kind=='config')
    orchard:configure{target=30}
    assert(targets()[1].value==30)
    assert(orchard:unshare('target') and #targets()==0)
    assert(board:offShared('orchard','target','display'))
    print('SDK shared data examples passed.')
end
-- Two independent unpacked packages compete for one item. Isolate the world
-- and AW registry for each load order. Never access real files from the adapters.
local function deliveries(first,second)
    local active,saved,writes,cache=false,{},0,{}
    local function ready() return active end
    local host=setmetatable({dfhack_flags={module=true},qerror=error,print=log,
        df={global={world={frame_counter=1}}},
        dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,
            world={isFortressMode=ready},printerr=error,persistent={
                getSiteData=function(k,d) return saved[k] or d end,
                saveSiteData=function(k,v) saved[k]=v; writes=writes+1 end,
            }}},{__index=_G})
    host._G=host
    cache['internal/anvilweave/host-delivery']={
        supported=ready,material=ready,destination=ready,
        identity=function() return {world='sdk',site=12} end,
        bars=function() return {10,9,8,7,6,5,4,3,2,1} end,
        inspect=function(id)
            if id<3 then return nil,'busy' end
            if id==3 then return nil,'forbidden' end
            if id>10 then return nil,'missing' end
            return {id=id,pos={x=1,y=1,z=1},fingerprint='bar'..id}
        end,
    }
    cache['internal/anvilweave/host-ledger']={available=ready,read=function() return '' end,
        append=function() error('examples cannot commit a transfer') end}
    function host.reqscript(key)
        if not cache[key] then
            local env=setmetatable({},{__index=host})
            assert(loadfile('mods/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
            cache[key]=env
        end
        return cache[key]
    end
    local core=host.reqscript('anvilweave')
    local function sample(name,...)
        local entry='anvilweave-sdk/examples/'..name..'/scripts_modinstalled/'..name..'.lua'
        local env=setmetatable({dfhack_flags={module=not active}}, {__index=host})
        return assert(loadfile(entry,'t',env))(...)
    end
    for _,name in ipairs{first,second} do
        sample(name)
        assert(core.check((name:gsub('-','_')))==(core.DELIVERY_API==1))
    end
    if core.DELIVERY_API~=1 then return end
    local function enter(state)
        active=state
        host.dfhack.onStateChange.anvilweave(state and SC_MAP_LOADED or SC_MAP_UNLOADED)
    end
    enter(true)
    local guide=assert(io.open('anvilweave-sdk/COMPATIBILITY.md','rb'))
    local section=assert(guide:read('a'):match('<a id="delivery"></a>(.-)<a id='))
    guide:close()
    local code=assert(section:match('```lua%s+(.-)```'))
    local client=core.mod((first:gsub('-','_')))
    local inspected=assert(load(code,'@delivery-guide','t',{m=client,ipairs=ipairs}))()
    assert(inspected.id==4 and inspected.manifest.material=='INORGANIC:IRON')
    local stock=sample(first,'stock')
    assert(stock.total==10 and stock.available==7)
    assert(stock.items[1].reason=='busy' and stock.items[2].reason=='busy'
        and stock.items[3].reason=='forbidden' and stock.items[4].eligible)
    assert(sample(second,'inspect','4').manifest.objects==1)
    assert(#sample(first,'identity').id==64 and writes==0)
    local target=string.rep('e',64)
    assert(sample(first,'reserve','move17','4',target).soft)
    local result,reason,why=sample(second,'reserve','move17','4',target)
    assert(not result and reason=='reserved' and type(why)=='string')
    assert(sample(second,'stock').available==6)
    enter(false)
    enter(true)
    assert(sample(first,'status','move17').state=='reserved')
    assert(sample(first,'cancel','move17').state=='cancelled')
    assert(sample(second,'reserve','move18','4',target).state=='reserved')
    assert(sample(second,'cancel','move18').state=='cancelled')
    assert(sample(first,'stock').available==7)
    assert(not pcall(sample,first,'dispatch','move17'))
    enter(false)
end
deliveries('aw-depot','aw-quest')
deliveries('aw-quest','aw-depot')
print(aw.DELIVERY_API==1 and 'SDK delivery samples passed in both load orders.'
    or 'SDK delivery samples correctly blocked on an earlier AW.')
-- A different file trying to own the same ID must not bypass the registry.
aw.register('hill_forge',{version='0.1.0'})
reject('anvilweave doctor','hill-forge',false,'start')
assert(not plugin.onJobCompleted.anvilweave and aw.check('sand_forge'))
assert(#errors==0, table.concat(errors,'\n'))
print('SDK projects passed on AW '..aw.VERSION..': '..count..' compatible mods, '..(total-count)..' dependency blocks.')
