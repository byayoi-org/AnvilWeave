-- Host checks must also work while DFHack scans installed scripts at the title.
local loaded,scans,version=false,0,'53.17-r2'
local modules,output={},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local listing='Name  State   Cmds Enabled\neventful loaded 0 n/a\ntest loaded 1 disabled\n'
local calls=0
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={getSiteData=function(_,d) return d end},
    getOSType=function() return 'windows' end,
    getDFHackVersion=function() return version end,
    getDFVersion=function() return 'v0.53.17 win64 STEAM' end,
    maps=setmetatable({getTileSize=function() calls=calls+1 end},
        {__index=function() error('must not execute index handlers') end}),
    run_command_silent=function(command,...)
        assert(command=='plug' and select('#',...)==0)
        scans=scans+1
        return listing,0
    end}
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
local r1,r2='53.17-r1','53.17-r2'
local range='>=53.17-r1 <53.18-r1'
local map={lua={'dfhack.maps.getTileSize'}}
local p=aw.probe{df='>=53.09 <=53.17',dfhack=range,lua=map.lua}
assert(p.ok and p.host.df=='53.17' and p.host.dfhack==r2 and #p.checks==3 and calls==0)
assert(aw.probe{dfhack='=53.17-r2'}.ok and not aw.probe{dfhack='>53.17-r2'}.ok)
version='53.17-r10'
assert(aw.probe{dfhack='>53.17-r9 <=53.17-r10'}.ok)
version='53.17-r2rc1'
assert(not aw.probe{dfhack=range}.ok and aw.probe{dfhack=version}.ok)
version=r2
assert(not aw.probe{lua={'dfhack.maps.fake'}}.ok and not aw.probe{lua={'dfhack.maps'}}.ok)
for _,bad in ipairs{{},{df='*'},{dfhack='53.17'},{dfhack='>=53.17-r2rc1'},{dfhack='53.17-r1 || 53.17-r2'},
        {df='=>53.17'},{df='53.17.1'},{features={}},{lua={}},{lua={'_G.os.execute'}},
        {lua={'dfhack..maps'}},{lua={'dfhack.x','dfhack.x'}},{lua={[2]='dfhack.x'}},
        {lua={'dfhack.fn()'}},{plugins={test={optional=true}}},{plugins={test={dfhack=range}}},
        {plugins={['../bad']={}}},{plugins={}},setmetatable({df='53.17'},{})} do
    assert(not pcall(aw.probe,bad))
end
assert(scans==0 and not pcall(aw.compatibility,'bad/id') and not pcall(aw.compatibility,nil,range))
for _,spec in ipairs{{},{features={}},{features={bad={}}},{lua=map.lua},{features={['bad/key']=map}}} do
    assert(not pcall(aw.register,'bad',{version='1.0.0',compatibility=spec}))
    assert(not aw.check('bad') and aw.unregister('bad'))
end

local rules={df='53.17',dfhack=range,features={size=map,old={dfhack=r1},
    native={plugins={eventful={dfhack=r2},test={enabled=true}}}}}
aw.register('lib',{version='1.0.0',compatibility=rules,plugin_checks={eventful={dfhack=r2}}})
aw.register('consumer',{version='1.0.0',requires={lib='^1.0.0'}})
rules.features.size.lua[1]='dfhack.broken'
assert(scans==0 and aw.check('consumer') and aw.compatibility('consumer').undeclared==1)
local report=aw.compatibility('lib',r1)
assert(scans==1 and #report.mods==1 and report.degraded==1 and report.unavailable==2)
assert(#report.changes==3 and report.changes[1].after and not report.changes[1].feature)
assert(report.changes[2].after and report.changes[2].feature=='native')
assert(report.changes[3].before and not report.changes[3].after and report.changes[3].feature=='old')
local mod=report.mods[1]
assert(mod.ok and mod.status=='degraded' and mod.features[1].checks[2].code=='plugin_disabled')
assert(mod.features[3].ok and calls==0)
local a=aw.audit('lib')
assert(scans==2 and #a.plugins==1 and a.compatibility.degraded==1 and a.warnings==2)
assert(a.compatibility.mods[1].action=='fallback' and mod.action=='plugin')
assert(a.issues[1].code=='feature_unavailable' and a.issues[1].severity=='warning')
local catalog=reqscript('internal/anvilweave/catalog')
local page=catalog.pages()[26]
local items=catalog.content(page,'lib')
assert(page.id=='compat' and items[1].id=='summary' and items[2].detail:find('UNAVAILABLE'))
assert(items[2].detail:find(mod.advice,1,true))
script('anvilweave','compat','*',r1)
script('anvilweave','doctor','lib')
script('anvilweave','compat','absent')
local text=table.concat(output,'\n')
assert(text:find(mod.advice,1,true))
assert(text:find('NO LONGER MATCHES') and text:find('NOW MATCHES') and text:find('WARN lib/old'))
assert(text:find('No registration for absent') and not pcall(script,'anvilweave','compat','lib',r1,'extra'))

version='53.18-r1'
assert(not aw.check('lib') and not aw.check('consumer') and aw.compatibility().blocked==2)
local issue=aw.diagnostics('lib').issues[1]
assert(issue.code=='host_version' and issue.advice:find('compat lib'))
version=nil
assert(aw.diagnostics('lib').issues[1].code=='host_unknown')
assert(#aw.compatibility('lib',r2).changes==0)
script('anvilweave','doctor','lib')
version=r2
assert(aw.check('consumer'))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local m,other=aw.mod('lib'),aw.mod('consumer')
assert(m:canUse('size') and not other:canUse('size'))
local function success(c) assert(c==m);return 5,'ok' end
local function fallback(c,why) assert(c==m and why:find('DFHack'));return 'fallback' end
local n,msg=m:withFeature('size',success,error)
assert(n==5 and msg=='ok' and m:withFeature('old',error,fallback)=='fallback')
local none,why=m:withFeature('missing',error)
assert(none==nil and why:find('undeclared'))
local retried=false
assert(not pcall(m.withFeature,m,'size',function() error('user failure') end,function() retried=true end))
assert(not retried and not m:canUse('native'))
listing=listing:gsub('disabled','enabled')
assert(m:canUse('native'))
listing=nil
assert(not m:canUse('native') and m:canUse('size'))
dfhack.maps.getTileSize=nil
assert(not m:canUse('size') and calls==0)
aw.register('lib',{version='1.0.0',compatibility={dfhack=r1}})
assert(not aw.tryMod('lib') and not aw.tryMod('consumer') and not pcall(m.canUse,m,'size'))
aw.register('lib',{version='1.0.0',compatibility={dfhack=r2}})
local fresh=aw.mod('lib')
assert(fresh~=m and aw.check('consumer'))
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not pcall(fresh.canUse,fresh,'native'))
-- Advice is detached and never starts a native inventory just to resolve a
-- top-level plugin_checks declaration. An audit reuses its one inventory.
local function row(id) return aw.compatibility(id).mods[1] end
local before=scans
local rule={profile='fortress-lua'}
aw.register('features_only',{version='1.0.0',compatibility={features={old={dfhack=r1}}}})
assert(row('features_only').action=='fallback' and aw.check('features_only'))
version=r1
assert(row('features_only').action=='unverified')
version='unknown'
assert(row('lib').action=='unverified')
version=r2
aw.register('bridge',{version='1.0.0',compatibility=rule,plugin_checks={eventful={}}})
aw.register('optional',{version='1.0.0',compatibility=rule,plugin_checks={missing={optional=true}}})
local bridge=row('bridge')
assert(bridge.ok and bridge.action=='plugin' and scans==before)
bridge.action,bridge.advice='declared_match',''
assert(row('bridge').action=='plugin' and row('bridge').advice:find('anvilweave plugins bridge'))
assert(aw.audit('bridge').compatibility.mods[1].action=='plugin')
listing='Name  State   Cmds Enabled\neventful loaded 0 n/a\n'
assert(aw.audit('bridge').compatibility.mods[1].action=='declared_match')
assert(aw.audit('optional').compatibility.mods[1].action=='fallback' and scans==before+3)
aw.register('missing_dep',{version='1.0.0',requires={other='^1.0.0'},compatibility=rule})
assert(row('missing_dep').action=='dependencies')
aw.register('left',{version='1.0.0',compatibility=rule,conflicts={right='^1.0.0'}})
aw.register('right',{version='1.0.0',compatibility=rule})
assert(row('left').action=='conflict' and row('right').action=='conflict')
aw.register('right',{version='1.0.0',compatibility={dfhack=r1}})
local mixed=row('right')
assert(mixed.action=='multiple' and mixed.advice:find('mod release') and mixed.advice:find('conflicting'))
assert(aw.unregister('left') and row('right').action=='check_mod')
aw.register('startup',{version='1.0.0',compatibility=rule,lifecycle={start=function() error('failed') end}})
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(row('startup').action=='lifecycle' and scans==before+3)
print('PASS host ranges, plugin and Lua checks, fallback, dependency blocks and upgrade comparison')
