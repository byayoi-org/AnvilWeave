-- Pure host-policy checks and a simulated DFHack interface change. All
-- production files stay intact. No game, plugin, timer or file mutations.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local r1,r2,next_release='53.17-r1','53.17-r2','53.17-r3'
local current='53.18-r1'
local dfver,platform,release='v0.53.17 win64 STEAM','windows',r1
local loaded=false
local function in_game() return loaded end
local reads,rc,output=0,0,''
local api={getDFVersion=function() return dfver end,getDFHackVersion=function() return release end,
    getOSType=function() return platform end,printerr=error,onStateChange={},
    world={isFortressMode=in_game},isMapLoaded=in_game,isSiteLoaded=in_game,
    persistent={getSiteData=function(_,d) return d end},
    maps={getTileSize=function() return 90,100,8 end},
    units={getCitizens=function(all) assert(all);return {{id=10},{id=20}} end},
    run_command_silent=function(cmd,...)
        reads=reads+1
        assert(cmd=='smooth-movement' and select('#',...)==0)
        return output,rc
    end}
dfhack=api
df={global={world={frame_counter=1}}}
local base='mod/anvilweave/scripts_modinstalled/'
local function boot(update)
    local modules={}
    function reqscript(key)
        if not modules[key] then
            local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
            local path=base..key..'.lua'
            assert(loadfile(path,'t',env))()
            if update and key=='internal/anvilweave/host-policies' then
                local list=env.list
                env.list=function()
                    local rows=list()
                    table.insert(rows['fortress-lua'],{platform='windows',df='53.17',releases={next_release}})
                    table.insert(rows['fortress-lua'],{platform='windows',df='53.19',releases={'53.19-r1'}})
                    return rows
                end
            elseif update and key=='internal/anvilweave/hosts' then
                -- Only the new AW adapter knows the changed mock DFHack API.
                env.citizens=function() return api.units.roster() end
                env.dimensions=function() return table.unpack(api.maps.bounds()) end
            end
            modules[key]=env
        end
        return modules[key]
    end
    return reqscript('anvilweave')
end
-- Frozen SDK 0.4.9 output. No DF or DFHack objects are visible to the mod.
-- Do not regenerate this fixture as the SDK changes.
local function pulse(scan)
    local env={dfhack_flags={module=scan},qerror=error,pcall=pcall,type=type,tostring=tostring,
        reqscript=function(name) assert(name=='anvilweave');return reqscript(name) end}
    assert(loadfile('tests/fixtures/fortress-pulse-1.30.0.lua','t',env))('status')
end
local function install(aw)
    pulse(true)
    aw.register('town',{version='1.0.0',requires={anvilweave='^1.30.0'},
        compatibility={profile='fortress-lua',features={
            motion={profile='smooth-movement'},exact={dfhack=r1}}},
        lifecycle={start=function(m) m:watch('citizens',#m:cachedCitizenIds()) end}})
    aw.register('child',{version='1.0.0',requires={town='^1.0.0'}})
end
local rule={profile='fortress-lua'}
-- Broken session probes must not prevent title-screen diagnostics or let
-- invalid truthy results start a managed client. Repeat with the old SDK.
loaded=true
for _,field in ipairs{'isMapLoaded','isFortressMode','isSiteLoaded'} do
    local owner=field=='isFortressMode' and api.world or api
    for _,probe in ipairs{false,function() error('unavailable') end,function() return 0 end} do
        owner[field]=probe or nil
        local core=boot(false)
        pulse(true)
        assert(core.check('fortress_pulse') and core.lifecycle('fortress_pulse').waiting==1)
        assert(core.diagnostics('fortress_pulse').registered==1)
        if field~='isSiteLoaded' then
            assert(core.isFortressLoaded()==false and not core.tryMod('fortress_pulse'))
        end
        owner[field]=in_game
        api.onStateChange.anvilweave(SC_MAP_LOADED)
        assert(core.lifecycle('fortress_pulse').running==1)
        loaded=false
        api.onStateChange.anvilweave(SC_MAP_UNLOADED)
        loaded=true
    end
end
loaded=false
local aw=boot(false)
install(aw)
assert(aw.compatibility('fortress_pulse').mods[1].action=='declared_match')
assert(aw.compatibility('child').mods[1].action=='unverified')
local missing=aw.probe{profile='unit-renderer-v1'}
assert(not missing.ok and missing.checks[1].code=='component_unavailable')
assert(aw.components()['unit-renderer-v1'].state=='absent')
aw.register('render_probe',{version='1.0.0',compatibility={profile='unit-renderer-v1'}})
assert(aw.compatibility('render_probe').mods[1].action=='component')
local issue=aw.diagnostics('render_probe').issues[1]
assert(issue.profile=='unit-renderer-v1' and issue.advice:find('Verify the AW package'))
local p=aw.hostProfiles()
p['fortress-lua'][1].releases[3]=next_release
p['smooth-movement'][1].platform='linux'
assert(not aw.hostProfiles()['fortress-lua'][1].releases[3])
assert(not aw.isFortressLoaded() and not aw.mapSize())
assert(aw.check('child') and aw.probe(rule).host.platform=='windows')
assert(aw.probe{profile='smooth-movement'}.ok)
assert(not aw.probe{profile='fortress-lua',dfhack=r2}.ok)
for _,bad in ipairs{'missing',true,{},'../x',false} do
    assert(not pcall(aw.probe,{profile=bad}))
end
platform='linux'
assert(not aw.check('town') and not aw.check('child'))
platform=nil
assert(aw.diagnostics('town').issues[1].code=='host_unknown')
assert(aw.compatibility('town').mods[1].action=='unverified')
platform='win64'
assert(aw.check('child'))
dfver='v0.53.17 win64 STEAM experimental'
assert(not aw.check('child') and aw.probe{df='53.17'}.ok)
dfver='53.18'
assert(not aw.check('child'))
dfver='53.17'
assert(aw.check('child'))
for _,bad in ipairs{'53.17-r02','53.17-r2-dev','53.17-r2rc1','53.18-r1',next_release} do
    release=bad
    assert(not aw.check('town') and not aw.check('child') and not aw.smoothMovement())
    local issue=aw.diagnostics('town').issues[1]
    assert(issue.profile=='fortress-lua' and issue.advice:find('Update AnvilWeave'))
    local report=aw.compatibility('town',r2)
    assert(report.blocked==1 and #report.changes==2)
    for _,c in ipairs(report.changes) do assert(c.kind=='profile' and c.before and not c.after) end
end
release=r2
assert(aw.check('child') and aw.compatibility('town',r1).degraded==1 and reads==0)
assert(aw.compatibility('town').mods[1].action=='fallback')
local summary=reqscript('internal/anvilweave/compat').content(aw.compatibility())[1]
assert(summary.detail:find('AW profile fortress-lua [MATCH]',1,true))
local good='smooth-movement: disabled\r\n  sprite flipping: on\n lower z-level animation: off\n'
output=good
local movement=assert(aw.smoothMovement())
assert(not movement.enabled and movement.flip and not movement.zlevel and reads==1)
for _,s in ipairs{'',good..good,good:gsub('disabled','unknown'),(good:gsub('sprite','renamed'))} do
    output=s
    assert(not aw.smoothMovement())
end
rc,output=1,good
assert(not aw.smoothMovement())
local function sample(core)
    loaded=true
    api.onStateChange.anvilweave(SC_MAP_LOADED)
    pulse(false)
    local client=assert(core.tryMod('fortress_pulse'))
    assert(client:isListening('map.paused','census'))
    assert(core.lifecycle('fortress_pulse').mods[1].attempts==1)
    assert(core.debugSnapshot('fortress_pulse',{kind='watch'}).entries[1].value==2)
    assert(core.isFortressLoaded() and core.lifecycle('town').mods[1].status=='running')
    assert(core.debugSnapshot('town',{kind='watch'}).entries[1].value==2)
    local size=assert(core.mapSize())
    assert(size.x==90 and size.y==100 and size.z==8)
    size.x=0
    assert(core.mapSize().x==90)
    loaded=false
    api.onStateChange.anvilweave(SC_MAP_UNLOADED)
end
sample(aw)
-- Exercise the new pair against the real policy and the unchanged SDK client.
dfver,platform,release='v0.53.18 win64 STEAM','windows',current
rc,output=0,good
-- Host profiles accept both pairs. Never combine DF 53.18 with 53.17-r2.
local cross=aw.compatibility('town',r2)
assert(cross.previous_df=='53.17' and #cross.changes==0)
aw.register('pinned',{version='1.0.0',compatibility={profile='fortress-lua',df='53.17'}})
cross=aw.compatibility('pinned',r2)
assert(cross.mods[1].action=='check_mod' and #cross.changes==1)
assert(cross.changes[1].kind=='df' and cross.changes[1].before and not cross.changes[1].after)
assert(aw.unregister('pinned'))
assert(aw.check('child') and aw.probe{profile='smooth-movement'}.ok)
assert(not aw.probe{profile='fortress-lua',df='53.17'}.ok)
assert(aw.probe{profile='military-roster-v1'}.ok and aw.probe{profile='delivery-iron-v1'}.ok)
assert(not aw.probe{profile='unit-renderer-v1'}.ok and not aw.probe{profile='audio-v1'}.ok)
local before=reads
movement=assert(aw.smoothMovement())
assert(not movement.enabled and movement.flip and not movement.zlevel and reads==before+1)
sample(aw)
dfver,platform='53.18','win64'
assert(aw.check('child') and aw.probe{profile='smooth-movement'}.ok)
for _,bad in ipairs{
    {'53.18','windows',r1}, {'53.18','windows',r2}, {'53.17','windows',current},
    {'53.18','windows','53.18-r01'}, {'53.18','windows','53.18-r1-dev'},
    {'53.18','windows','53.18-r2'}, {'53.19','windows','53.19-r1'},
    {'53.18','linux',current}, {'53.18','osx',current},
    {'v0.53.18 win64 STEAM experimental','windows',current},
} do
    dfver,platform,release=table.unpack(bad)
    assert(not aw.check('town') and not aw.check('child'))
    assert(not aw.probe{profile='smooth-movement'}.ok and not aw.smoothMovement())
    assert(not aw.probe{profile='military-roster-v1'}.ok and not aw.probe{profile='delivery-iron-v1'}.ok)
    assert(reads==before+1,'Unsupported pair read the plugin')
end
dfver,platform='53.17','windows'
api.units.getCitizens=nil
api.maps.getTileSize=nil
api.units.roster=function() return {{id=10},{id=20}} end
api.maps.bounds=function() return {90,100,8} end
release=next_release
assert(not aw.check('town'))
assert(aw.compatibility('town').mods[1].action=='check_aw')
assert(aw.compatibility('child').mods[1].action=='dependencies')
aw.register('wide',{version='1.0.0',compatibility={dfhack='>=53.17-r1'}})
assert(aw.check('wide') and aw.compatibility('wide').mods[1].action=='unverified')
aw.register('both',{version='1.0.0',compatibility={profile='fortress-lua',dfhack=r1}})
local both=aw.compatibility('both').mods[1]
assert(both.action=='multiple' and both.advice:find('AW release') and both.advice:find('mod release'))
loaded=true
assert(not aw.mapSize())
assert(not pcall(pulse,false) and not aw.check('fortress_pulse'))
loaded=false
aw=boot(true)
install(aw)
assert(aw.compatibility('fortress_pulse').mods[1].action=='declared_match')
assert(aw.check('child') and not aw.smoothMovement())
local report=aw.compatibility('town',r2)
assert(report.degraded==1 and #report.changes==1 and report.changes[1].feature=='motion')
sample(aw)
dfver='53.19'
assert(not aw.check('town'))
release='53.19-r1'
assert(aw.check('town') and not aw.probe{profile='fortress-lua',df='53.17'}.ok)
sample(aw)
print('PASS exact profiles, cached host changes, adapter errors and unchanged Lua client across simulated upgrade')
