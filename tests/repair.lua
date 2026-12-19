-- Host and saves are simulated. No external modules, network or game files.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,site,reads,writes,calls={},nil,0,0,0
local function loaded() return site~=nil end
local function forbidden() calls=calls+1; error('unexpected side effect') end
local host='53.18-r1'
dfhack={onStateChange={},isMapLoaded=loaded,isSiteLoaded=loaded,world={isFortressMode=loaded},
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() reads=reads+1;return host end,
    getOSType=function() return 'windows' end,printerr=error,run_command=forbidden,run_command_silent=forbidden,
    persistent={getSiteData=function(k,d) return site[k] or d end,
        saveSiteData=function(k,v) writes=writes+1;site[k]=v end,deleteSiteData=forbidden}}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local reg=reqscript('internal/anvilweave/registry')
local watch=reqscript('internal/anvilweave/compat-watch')
assert(aw.REPAIR_API==1)
local function cli(...)
    local lines={}
    local env=setmetatable({dfhack_flags={},qerror=error,
        print=function(line) lines[#lines+1]=line end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/anvilweave.lua','t',env))('repair',...)
    return table.concat(lines,'\n')
end
local function add(id,spec,origin)
    spec.version=spec.version or '1.0.0'
    assert(reg.declare(id,spec,origin or '@private_origin/'..id))
end
local function switch(to)
    if site then site=nil;dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED) end
    site=to
    if site then dfhack.onStateChange.anvilweave(SC_MAP_LOADED) end
end
local function safe(value)
    if type(value)=='table' then
        assert(not getmetatable(value))
        for k,v in pairs(value) do safe(k);safe(v) end
    else
        assert(type(value)~='function' and not tostring(value):find('private_origin'))
    end
end
local function reject(x,code,id)
    local r,why,who=aw.repairAdvice(x)
    assert(not r and why==code and who==id,tostring(why))
end
local function get(candidates)
    local before=writes
    local r=assert(aw.repairAdvice(candidates))
    assert(r.scope=='registered' and writes==before and calls==0)
    safe(r)
    return r
end
local function find(r,id,code)
    for _,item in ipairs(r.items) do
        if item.target==id and item.code==code then return item end
    end
    error('expected '..id..' / '..code)
end
local function eq(t,s) assert(table.concat(t,',')==s,table.concat(t,',')..' vs '..s) end

assert(#get().items==0)
reject(false,'invalid_request')
reject(setmetatable({},{__pairs=forbidden,__metatable=false}),'invalid_request')
reject({['bad id']='1.0.0'},'invalid_request')
reject({a=false},'invalid_version','a')
reject({a='01.0.0'},'invalid_version','a')
reject({a='1.0.0'},'unknown_mod','a')
assert(not pcall(cli,'foo') and not pcall(cli,'a','1.0.0','a','2.0.0'))
add('orchard',{version='2.0.0'})
add('press',{requires={orchard='^2.0.0'}})
add('shop',{requires={press='*'}})
add('jam',{requires={orchard='>=2.0.0 <4.0.0'}})
add('taste',{optional={orchard='^2.0.0'}})
add('guard',{conflicts={orchard='2.0.1'}})
add('unrelated',{compatibility={dfhack='53.18-r1'}})
assert(#get().items==0)
local fort={}
switch(fort)
assert(watch.accept())
assert(writes==1)
switch(nil)
add('orchard',{version='3.0.0'})
assert(#get().items[1].previews==0,'leaked saved versions at title')
switch(fort)
-- Read persisted versions without establishing a session baseline or accepting changes.
reads=0
local r=get()
assert(reads==1 and r.blocked==2 and r.warnings==1 and #r.items==1 and not r.truncated)
local item=find(r,'orchard','version')
eq(item.owners,'press,taste')
eq(item.affected,'press,shop,taste')
eq(item.ranges,'=2.0.0,>=2.0.2 <3.0.0')
assert(item.direction=='downgrade')
assert(#item.rules==4 and item.found=='3.0.0')
local p=item.previews[1]
assert(p.id=='orchard' and p.source=='baseline' and p.version=='2.0.0' and p.fits)
eq(p.restored,'press,shop')
eq(p.gained,'taste')
assert(#p.blocked==0 and p.remaining==0)
local observed,_,stamp=watch.report()
assert(observed.pending and observed.counts.blocked==2)
-- The previously dormant ban is part of the intersection and the projection.
local changed=get({orchard='2.0.1'}).items[1]
assert(#changed.previews==2 and changed.previews[1].source=='candidate' and not changed.previews[1].fits)
eq(changed.previews[1].blocked,'guard,jam,orchard')
assert(changed.previews[1].remaining==5 and #changed.previews[1].restored==0)
assert(#get({orchard='2.0.0'}).items[1].previews==1)
local output=cli('orchard','2.0.1')
assert(output:find('1 warning.',1,true) and output:find('Look for an older release',1,true))
assert(output:find('OUTSIDE RANGE',1,true) and output:find('press, shop',1,true)
    and not output:find('private_origin') and not pcall(cli,'orchard','remove'))
assert(aw.check('orchard','3.0.0') and not aw.check('shop','*'))
assert(watch.dismiss(stamp))
item.rules[1].range='*';p.restored[1]='corrupted'
assert(get().items[1].rules[1].range~='*')
eq(get().items[1].previews[1].restored,'press,shop')
assert(not aw.compatibilityWatch().pending)
add('future',{requires={orchard='^4.0.0'}})
local hard=find(get(),'orchard','incompatible')
assert(#hard.ranges==0 and not hard.previews[1].fits and hard.previews[1].remaining==1)
eq(hard.previews[1].restored,'press,shop')
assert(reg.forget('future','@private_origin/future'))
switch({})
assert(#get().items[1].previews==0)
add('orchard',{version='2.0.0'})
assert(not aw.compatibilityWatch().changed,'advice initiated a watch baseline')
switch({['anvilweave.ui/compat-watch']={value={schema=99}}})
add('orchard',{version='3.0.0'})
assert(#get().items[1].previews==0 and writes==1)
switch(nil)
add('orchard',{version='2.0.0'})
add('suggestion',{optional={orchard='^3.0.0'}})
local soft=find(get({orchard='3.0.0'}),'orchard','optional_version')
assert(#soft.ranges==0 and not soft.previews[1].fits)
eq(soft.previews[1].lost,'taste')
eq(soft.previews[1].gained,'suggestion')
eq(soft.previews[1].blocked,'press,shop')
add('a',{requires={ghost='^1.0.0'}})
add('b',{requires={ghost='>=1.2.0'}})
local missing=find(get(),'ghost','missing')
eq(missing.ranges,'>=1.2.0 <2.0.0')
assert(#missing.previews==0)
reject({ghost='1.2.0'},'unknown_mod','ghost')
add('conflicting',{conflicts={orchard='^2.0.0'}})
local conflict=find(get(),'orchard','incompatible')
assert(#conflict.previews==2)
for _,sim in ipairs(conflict.previews) do
    assert(sim.source=='isolate' and sim.version==false)
    assert(sim.id=='orchard' or sim.id=='conflicting')
end
add('one',{exclusive={'slot'}})
add('two',{exclusive={'slot'}})
add('panel',{requires={one='*'}})
local exclusive=find(get(),'one','exclusive')
assert(exclusive.resource=='slot' and #exclusive.previews==2)
eq(exclusive.previews[2].restored,'one,panel')
add('dupe',{})
add('dupe',{},'@private_origin/copy')
reject({dupe='1.0.0'},'ambiguous_mod','dupe')
assert(not reg.declare('broken',{version='invalid'},'@private_origin/error'))
add('offline',{unavailable='private_origin with details'})
reject({offline='1.0.0'},'invalid_declaration','offline')
add('loop',{requires={loop2='*'}})
add('loop2',{requires={loop='*'}})
add('self',{conflicts={anvilweave='*'}})
host='53.17-r2'
local issues=get()
for id,code in pairs{dupe='duplicate_id',broken='invalid_declaration',offline='unavailable',
    loop='cycle',unrelated='host_version'} do
    assert(#find(issues,id,code).previews==0)
end
local core=find(issues,'anvilweave','conflict')
assert(#core.previews==1 and core.previews[1].id=='self')
add('modern',{requires={needed='>=2.0.0'}})
add('needed',{version='1.0.0'})
add('peer',{version='1.0.0'})
add('avoid',{conflicts={peer='1.0.0'}})
assert(find(get(),'needed','version').direction=='upgrade')
assert(find(get(),'peer','conflict').direction=='either')
assert(not cli():find('private_origin') and calls==0 and writes==1)
print('PASS repair advice, inactive bans, shared ranges, optional losses, baseline isolation, CLI and conflict alternatives')
