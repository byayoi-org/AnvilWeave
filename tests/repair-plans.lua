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
assert(aw.REPAIR_PLANS_API==1)
local function cli(...)
    local lines={}
    local env=setmetatable({dfhack_flags={},qerror=error,
        print=function(line) lines[#lines+1]=line end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/anvilweave.lua','t',env))('plans',...)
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
    local r,why,who=aw.repairPlans(x)
    assert(not r and why==code and who==id,tostring(why))
end
local function get(candidates)
    local before=writes
    local r=assert(aw.repairPlans(candidates))
    assert(r.scope=='registered' and writes==before and calls==0)
    safe(r)
    return r
end

local function eq(t,s) assert(table.concat(t,',')==s,table.concat(t,',')..' vs '..s) end
local function reset()
    switch(nil)
    modules={}
    aw=reqscript('anvilweave')
    reg=reqscript('internal/anvilweave/registry')
    watch=reqscript('internal/anvilweave/compat-watch')
end
local function provider(name,version) add(name,{version=version}) end
assert(get().evaluated==0 and #get().plans==0 and not get().truncated)
reject(setmetatable({},{__metatable=false,__pairs=forbidden}),'invalid_request')
reject({a=setmetatable({},{__index=forbidden,__len=forbidden})},'invalid_version','a')
reject({a=false},'invalid_version','a')
reject({a='remove'},'invalid_version','a')
reject({a={}},'invalid_request','a')
reject({a={'1.0.0',[3]='3.0.0'}},'invalid_request','a')
reject({a={1,2}},'invalid_version','a')
reject({a={'2.0.0','1.0.0',extra=true}},'invalid_request','a')
reject({a={'1.0.0','1.0.0','1.0.0','1.0.0','1.0.0','1.0.0','1.0.0','1.0.0','1.0.0'}},'too_many_versions','a')
reject({unknown='1.0.0'},'unknown_mod','unknown')
reject({['x !']='1.0.0'},'invalid_request')
add('dup',{});add('dup',{},'@private_origin/two')
reject({dup='1.0.0'},'ambiguous_mod','dup')
add('offline',{unavailable='private_origin'})
reject({offline='1.0.0'},'invalid_declaration','offline')
assert(not pcall(cli,'x') and not pcall(cli,'x','remove'))
reset()

-- Neither candidate on its own fixes both branches. A third unchanged
-- declaration must not earn an extra step or trigger another simulation.
provider('fruit','2.0.0')
provider('mill','3.0.0')
provider('unrelated','1.0.0')
add('pie',{requires={fruit='^2.0.0',mill='^2.0.0'}})
add('shop',{requires={pie='*'}})
add('extra',{optional={fruit='^2.0.0',mill='^2.0.0'}})
add('host',{compatibility={dfhack=host}})
local fort={}
switch(fort)
assert(watch.accept() and writes==1)
switch(nil)
provider('fruit','3.0.0')
provider('unrelated','2.0.0')
switch(fort)
local w,_,stamp=watch.report()
assert(w.pending)
local input={mill={'2.0.1','2.0.0','2.0.0','3.0.0'},fruit={'2.0.0','2.0.2'}}
reads=0
local r=get(input)
assert(reads==1 and r.targets==2 and r.evaluated==8 and #r.plans==8 and not r.truncated)
assert(input.mill[1]=='2.0.1' and #input.mill==4)
local best=r.plans[1]
assert(best.status=='recommended' and #best.steps==2 and best.remaining==0 and #best.removed==0)
assert(best.steps[1].source=='candidate' and best.steps[2].source=='candidate')
eq(best.restored,'pie,shop')
eq(best.gained,'extra')
assert(best.changes.fruit=='2.0.0' and best.changes.mill=='2.0.0')
assert(not best.changes.unrelated)
best.steps[1].id='stale'; best.restored[1]='stale';best.changes.fruit=false
assert(r.plans[2].steps[1].id=='fruit' and r.plans[2].restored[1]=='pie')
local mix=get({mill='2.0.0'})
assert(mix.evaluated==3 and #mix.plans==3)
assert(mix.plans[1].steps[1].source=='baseline' and mix.plans[1].steps[2].source=='candidate')
assert(mix.plans[1].changes.fruit=='2.0.0' and not aw.check('pie','*'))
local text=cli('mill','2.0.0','mill','2.0.1')
assert(text:find('Evaluated 5',1,true) and text:find('[recommended]',1,true))
assert(not text:find('private_origin') and text==cli('mill','2.0.1','mill','2.0.0'))
assert(aw.compatibilityWatch().pending and watch.dismiss(stamp))
assert(get().evaluated==1 and not aw.compatibilityWatch().pending)
switch({})
assert(get().evaluated==0 and get({mill='2.0.0'}).evaluated==1)
switch(nil)
assert(get().evaluated==0 and writes==1)
reset()

-- Optional version mismatch hidden behind an upstream failure.
provider('source','2.0.0')
add('lib',{version='2.0.0',requires={source='^2.0.0'}})
add('view',{optional={lib='^2.0.0'}})
switch({})
assert(watch.accept())
provider('source','3.0.0')
add('lib',{version='3.0.0',requires={source='^2.0.0'}})
local masked=get()
assert(masked.evaluated==3 and #masked.plans[1].steps==1)
eq(masked.plans[1].restored,'lib')
eq(masked.plans[2].gained,'view')
reset()

-- Removals are distinct from recoveries and can never be recommended.
for _,id in ipairs{'red','green','blue'} do add(id,{exclusive={'slot'}}) end
add('badge',{requires={blue='*'}})
local x=get()
assert(x.evaluated==7 and #x.plans==3)
for _,p in ipairs(x.plans) do
    assert(p.status=='isolation' and #p.removed==2 and #p.steps==2)
    for _,id in ipairs(p.removed) do assert(p.changes[id]==false and id~='anvilweave') end
    assert(#p.restored+#p.removed+p.remaining==x.blocked)
end
eq(x.plans[1].restored,'badge,blue')
add('anti',{conflicts={anvilweave='*'}})
for _,p in ipairs(get().plans) do assert(p.changes.anvilweave==nil) end
reset()

-- Broad searches still try jointly useful changes near the end of the
-- alphabet, without padding the proposed fix with unrelated client changes.
local choices={}
for i=1,80 do
    local id=('a%03d'):format(i)
    provider(id,'1.0.0');choices[id]='2.0.0'
end
for _,id in ipairs{'z1','z2'} do provider(id,'1.0.0');choices[id]={'1.0.1','2.0.0'} end
add('joint',{requires={z1='^2.0.0',z2='^2.0.0'}})
local im=reqscript('internal/anvilweave/impact')
local actual,project=0,im.project
im.project=function(...) actual=actual+1;return project(...) end
local broad=get(choices)
assert(broad.truncated and broad.evaluated==64 and actual==64 and broad.limit==64)
assert(#broad.plans[1].steps==2 and broad.plans[1].remaining==0)
eq(broad.plans[1].restored,'joint')
reset()
for i=1,12 do add('slot'..i,{exclusive={'common'}}) end
local shared=get()
assert(shared.truncated and shared.evaluated==64 and shared.omitted==4)
assert(shared.plans[1].status=='isolation' and #shared.plans[1].removed==11)
reset()
for i=1,6 do
    provider('p'..i,'1.0.0')
    add('a'..i,{requires={['p'..i]='^2.0.0'}})
end
local six={}
for i=1,6 do six['p'..i]='2.0.0' end
local all=get(six)
assert(not all.truncated and all.evaluated==63 and all.omitted==55)
assert(#all.plans[1].steps==6 and #all.plans[1].restored==6)
assert(calls==0 and writes==2)
print('PASS joint plans, alternatives, baseline isolation, CLI, read-only results, 63 exhaustive and 64 bounded trials')
