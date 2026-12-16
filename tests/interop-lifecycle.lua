-- Cross-mod notifications follow completed lifecycle transitions, including retries.
local loaded,serial=false,0
local modules,output,timers={},{},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(s) output[#output+1]=s end,persistent={getSiteData=function(_,d) return d end},
    getDFVersion=function() return 'v0.53.17 win64' end,getDFHackVersion=function() return '53.17-r2' end,
    timeout=function(n,unit,fn)
        serial=serial+1
        timers[serial]={amount=n,unit=unit,fn=fn}
        return serial
    end,
    timeout_active=function(id,cb) assert(cb==nil);timers[id]=nil end}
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
local function fire(n,unit,peek)
    for id,t in pairs(timers) do
        if t.amount==n and t.unit==unit then
            if peek then return t.fn end
            timers[id]=nil;t.fn();return
        end
    end
    error('missing timer '..n..' '..unit)
end
local aw=reqscript('anvilweave')
local function status(id) return assert(aw.lifecycle(id).mods[1]) end
local function change(event) dfhack.onStateChange.anvilweave(event) end
local seen,starts={},0
local viewer,source
local private={}
aw.register('a_view',{version='1.0.0',optional={z_supply='^1.0.0'},lifecycle={start=function(m)
    viewer=m
    m:onShared('z_supply','count','numbers',function(e)
        seen[#seen+1]=e.available and e.value or 'offline'
    end,'^2.0.0')
end}})
aw.register('z_supply',{version='1.0.0',lifecycle={retries=1,delay_ticks=50,start=function(m)
    starts=starts+1
    source=m
    m:shareData('count',-1,'2.0.0')
    if starts==1 then
        private.self=m:readShared('z_supply','count')
        private.consumer=viewer:readShared('z_supply','count')
        private.count=#viewer:sharedKeys('z_supply')
        return false,'fail once'
    end
    m:shareData('count',starts,'2.0.1')
end,stop=function()
    if starts==1 then private.stop=viewer:readShared('z_supply','count') end
end}})
assert(not viewer and not source)
loaded=true
change(SC_MAP_LOADED)
assert(status('z_supply').status=='retrying' and table.concat(seen,',')=='offline')
assert(private.self and private.consumer==false and private.count==0 and private.stop==false)
local retired=source
fire(50,'ticks')
assert(table.concat(seen,',')=='offline,2' and not pcall(retired.shareData,retired,'count',99))
script('anvilweave','status')
local log=table.concat(output,' ')
assert(log:find('share/data/count@2.0.1',1,true) and log:find('shared/z_supply/count/numbers',1,true))
assert(aw.restart('z_supply').status=='running')
assert(table.concat(seen,',')=='offline,2,3')
assert(aw.stop('z_supply').status=='stopped' and seen[4]=='offline')
assert(aw.restart('z_supply').status=='running' and seen[5]==4)
local initial=viewer
assert(aw.stop('a_view').status=='stopped')
source:shareData('count',15,'2.0.1')
assert(#seen==5 and not pcall(initial.sharedKeys,initial))
assert(aw.restart('a_view').status=='running' and seen[6]==15)
loaded=false
change(SC_MAP_UNLOADED)
assert(#seen==6 and not pcall(viewer.sharedKeys,viewer))
loaded=true
change(SC_MAP_LOADED)
assert(#seen==7 and seen[7]==5)

-- Re-registration of a configuration must respect new defaults and removals.
aw.register('settings_mod',{version='1.0.0',config={flag={default=false}}})
local settings=aw.mod('settings_mod')
local flags={}
settings:shareConfig('flag')
settings:onShared('settings_mod','flag','value',function(e) flags[#flags+1]=e end)
aw.register('settings_mod',{version='1.0.0',config={flag={default=true}}})
assert(#flags==2 and flags[2].value==true and flags[1].value==false)
aw.register('settings_mod',{version='1.0.0'})
assert(#flags==3 and not flags[3].available)
settings:shareData('flag',0)
aw.register('settings_mod',{version='1.0.1'})
assert(#flags==5 and not flags[5].available and not settings:readShared('settings_mod','flag'))

-- A callback can write again without recursing, but cannot lock up the game.
local depth,events=0,0
settings:onShared('settings_mod','loop','bad',function(e)
    if not e.available then return end
    assert(depth==0)
    depth,events=1,events+1
    settings:shareData('loop',e.value+1)
    depth=0
end)
settings:shareData('loop',1)
assert(events==16 and depth==0 and output[#output]:find('feedback loop',1,true))
assert(settings:offShared('settings_mod','loop','bad'))
settings:shareData('flag',100)
assert(flags[6].value==100)
settings:clear()
assert(#settings:sharedKeys()==0 and #flags==6)
print('AnvilWeave interop lifecycle tests passed')
