-- Compatibility watch on simulated site transitions. No DFHack process or disk saves.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local site,map,fortress=nil,false,false
local version,hack='53.17','53.17-r2'
local key='anvilweave.ui/compat-watch'
local modules,calls,writes,refuse={},0,0,false
local deletions,allow_delete=0,false
local function forbidden()
    calls=calls+1
    error('unexpected command, scan, delete or provider callback')
end
dfhack={onStateChange={},isMapLoaded=function() return map end,
    isSiteLoaded=function() return site~=nil end,world={isFortressMode=function() return fortress end},
    getDFVersion=function() return version end,getDFHackVersion=function() return hack end,
    getOSType=function() return 'windows' end,printerr=error,
    run_command=forbidden,run_command_silent=forbidden,persistent={
        getSiteData=function(k,fallback) if site[k]==nil then return fallback end return site[k] end,
        saveSiteData=function(k,v)
            writes=writes+1
            assert(k==key and type(v.value)=='table')
            if refuse=='drop' then return true end
            if refuse then return false end
            site[k]=v
        end,
        deleteSiteData=function(k)
            if k~=key or not allow_delete then return forbidden() end
            deletions=deletions+1
            site[k]=nil
        end,
    }}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
assert(aw.WATCH_API==1)
local watch=reqscript('internal/anvilweave/compat-watch')
local registry=reqscript('internal/anvilweave/registry')
local function change(next_site)
    if site then
        site,map,fortress=nil,false,false
        dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
    end
    if next_site then
        site,map,fortress=next_site,true,true
        dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    end
end
local function run(command,...)
    local lines={}
    local env=setmetatable({dfhack_flags={},qerror=error,
        print=function(line) lines[#lines+1]=line end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/anvilweave.lua','t',env))(command,...)
    return table.concat(lines,'\n')
end
local function cli(...) return run('version-watch',...) end
local function denied()
    local r,err=aw.compatibilityWatch()
    assert(r==nil and err=='fortress_required')
end
local function inspect(mode,expected)
    local n=writes
    local r,why,stamp=aw.compatibilityWatch()
    assert(r and not why and stamp==nil,'internal confirmation stamp leaked')
    assert(r.mode==mode and r.changed==(expected~=nil) and calls==0 and writes==n)
    local rows={}
    for _,m in ipairs(r.mods) do
        assert(not rows[m.id] and m.action,'missing action or duplicate row '..m.id)
        rows[m.id]=m
    end
    assert(#r.host==r.counts.host)
    for _,k in ipairs{'host','added','removed','updated','blocked','restored','lost','gained'} do
        local want=expected and expected[k] or 0
        assert(r.counts[k]==want,k..' expected '..want..', got '..tostring(r.counts[k]))
    end
    if not expected then assert(#r.mods==0 and #r.host==0) end
    return rows,r
end
local function transition(m,before,after,previous,proposed)
    assert(m.before==before and m.after==after and m.previous==previous and m.proposed==proposed,m.id)
end
local function mill(range)
    aw.register('mill',{version='1.0.0',requires={orchard=range}})
end

denied()
map,fortress=true,true
denied() -- A map without a site must not create a baseline.
site,fortress={},false
denied()
site,map=nil,false

aw.register('orchard',{version='2.0.0'})
mill('^2.0.0')
aw.register('bakery',{version='1.0.0',requires={mill='*'},optional={orchard='^2.0.0'}})
aw.register('future',{version='1.0.0',requires={orchard='^3.0.0'}})
aw.register('addon',{version='1.0.0'})
aw.register('labels',{version='1.0.0',optional={mill='*',bakery='*',addon='*'}})
aw.register('extras',{version='1.0.0',optional={future='*',guest='*'}})
aw.register('unrelated',{version='1.0.0',requires={absent='*'}})
aw.register('quiet',{version='1.0.0',plugin_checks={eventful={dfhack=hack}},
    ui={tools={title='Tools',buttons={{label='Run',action=forbidden}}}}})

local A,B={},{}
change(A)
inspect('session')
assert(writes==0 and not A[key])
-- A same-version declaration can block two consumers. Loss of both optional
-- links counts once for labels, and the already blocked mod is not a new issue.
mill('^3.0.0')
-- A one-observation registration batch must not trigger a launcher alert.
assert(not watch.pending(true))
assert(watch.pending(true))
local failed={blocked=2,lost=1}
local rows,r=inspect('session',failed)
transition(rows.mill,'ready','blocked','1.0.0','1.0.0')
transition(rows.bakery,'ready','blocked','1.0.0','1.0.0')
transition(rows.labels,'ready','ready','1.0.0','1.0.0')
assert(not rows.unrelated and not rows.future and #r.mods==3)
local output=cli()
assert(output:find('bakery',1,true) and output:find('mill',1,true) and output:find('labels',1,true))
assert(not pcall(cli,'accept','extra') and not pcall(cli,'reset') and writes==0)
r.counts.blocked=100
rows.labels.id='edited'
r.mods[1]=nil
assert(inspect('session',failed).labels)
local _,_,stamp=watch.report()
assert(stamp and watch.dismiss(stamp) and not watch.pending(true))
-- Dismissal never acknowledges the change as a new baseline.
assert(inspect('session',failed).labels and writes==0)
mill('^2.0.0')
inspect('session')
for _,operation in ipairs{watch.accept,watch.forget,watch.dismiss} do
    local ok,why=operation(stamp)
    assert(ok==nil and why=='stale' and writes==0)
end

assert(aw.unregister('addon'))
aw.register('guest',{version='1.1.0'})
rows=inspect('session',{removed=1,added=1,lost=1,gained=1})
transition(rows.addon,'ready','absent','1.0.0',nil)
transition(rows.guest,'absent','ready',nil,'1.1.0')
assert(rows.labels and rows.extras and writes==0)
-- Refused writes must not advance the in-memory reference.
refuse=true
local ok,err=watch.accept()
assert(ok==nil and err and not A[key])
refuse=false
inspect('session',{removed=1,added=1,lost=1,gained=1})
assert(aw.unregister('guest'))
aw.register('addon',{version='1.0.0'})
local n=writes
assert(watch.accept()==true and writes==n+1)
inspect('saved')
local saved=A[key]
assert(type(saved.value)=='table')

aw.register('orchard',{version='3.0.0'})
local upgrade={updated=1,blocked=2,restored=1,lost=1,gained=1}
rows=inspect('saved',upgrade)
transition(rows.orchard,'ready','ready','2.0.0','3.0.0')
transition(rows.future,'blocked','ready','1.0.0','1.0.0')
assert(rows.labels and rows.extras and rows.mill and rows.bakery and not rows.unrelated)
change(B)
inspect('session')
assert(not B[key])
change(A)
inspect('saved',upgrade)
assert(A[key]==saved and writes==n+1)

-- A temporary read failure must back off, then recover without a UI or API call.
change(A)
local read=dfhack.persistent.getSiteData
local attempts=0
dfhack.persistent.getSiteData=function(k,...)
    if k==key then
        attempts=attempts+1
        if attempts<=2 then error('site loading') end
    end
    return read(k,...)
end
assert(not watch.pending(true))
for i=1,6 do assert(not watch.pending(true)) end
assert(attempts==2 and watch.pending(true) and attempts==3)
dfhack.persistent.getSiteData=read
inspect('saved',upgrade)
assert(writes==n+1)
-- New host versions must be visible without loading a plugin inventory.
local initial=aw.VERSION
version,hack='53.18','53.18-r1'
aw.VERSION='1.99.0'
registry.init(aw.VERSION)
upgrade.host,upgrade.updated=2,2
rows,r=inspect('saved',upgrade)
transition(rows.anvilweave,'ready','ready',initial,aw.VERSION)
r.host[1].before='edited'
assert(select(2,inspect('saved',upgrade)).host[1].before~='edited')
assert(watch.accept()==true and writes==n+2)
change(A)
inspect('saved')
aw.VERSION=initial
registry.init(initial)
version,hack='53.17','53.17-r2'
change(B)
inspect('session') -- B's old in-memory baseline must have expired.
change(A)
inspect('saved',{host=2,updated=1})
-- Forget only after an explicit confirmation. A remains local to this session.
local _,_,clear=watch.report()
allow_delete=true
assert(watch.forget(clear) and not A[key] and deletions==1)
allow_delete=false
inspect('session')
-- A positive backend response without a stored value is not a successful save.
refuse='drop'
ok,err=watch.accept()
assert(ok==nil and err=='readback_failed' and not A[key])
refuse=false
inspect('session')
-- Protect a record damaged after the player opened the dialog.
assert(watch.accept())
local _,_,open=watch.report()
local damaged={value={schema=999}}
A[key]=damaged
n=writes
for _,operation in ipairs{watch.accept,watch.forget} do
    ok,err=operation(open)
    assert(ok==nil and err and A[key]==damaged and writes==n and deletions==1)
end

-- Invalid or future records must never be overwritten as if the site were new.
n=writes
local function bad_base(df,version)
    return {value={schema=1,host={df=df,dfhack='53.18-r1'},
        mods={anvilweave={ready=true,version=version}}}}
end
for _,record in ipairs{{},{value=false},{value={schema=999}},{value={}},
        bad_base('not-a-version','1.0.0'),bad_base('53.18','?'),bad_base('53.18','1.00.0')} do
    local bad={[key]=record}
    change(bad)
    local report,why=aw.compatibilityWatch()
    assert(report==nil and why)
    ok,err=watch.accept()
    assert(ok==nil and err and writes==n and bad[key]==record)
end
-- The existing debug watch allows these exact mod IDs. They must not
-- accidentally accept or erase a saved baseline.
change(B)
assert(run('watch','accept') and run('watch','forget'))
assert(not pcall(cli,'typo') and not pcall(cli,'accept','extra'))
assert(not B[key] and writes==n)
-- Explicit CLI actions, unlike inspection, persist changes once.
assert(cli('accept'):find('saved',1,true) and B[key] and writes==n+1)
cli('accept')
assert(run('watch','forget') and B[key] and writes==n+1)
allow_delete=true
assert(cli('forget'):find('session',1,true) and not B[key] and deletions==2)
allow_delete=false
change(nil)
denied()
assert(not pcall(cli,'accept') and calls==0 and writes==n+1)
-- Simulate an actual host upgrade while versions, declarations and
-- optional edges remain valid. Direct/indirect review must stay separate
-- from the legacy mods list. Do not probe an optional plugin here.
do
    local initial_df,initial_hack=version,hack
    version,hack='53.18','53.18-r1'
    local origin='@test/host-alert'
    local function declare(id,spec)
        spec.version='1.0.0'
        assert(registry.declare(id,spec,origin))
    end
    declare('review_exact',{compatibility={df='53.18'}})
    declare('review_host',{compatibility={dfhack='>=53.18-r1'}})
    declare('review_follow',{requires={review_host='*'}})
    declare('review_other',{})
    local prior=writes
    change({})
    assert(not watch.pending(true) and not watch.pending(true))
    version,hack='53.19','53.19-r1'
    assert(not watch.pending(true) and watch.pending(true))
    local live=aw.compatibilityWatch()
    assert(live.counts.host==2 and live.counts.blocked==1 and #live.mods==1)
    local affected={}
    for _,row in ipairs(live.review.items) do affected[row.id]=row end
    assert(affected.review_exact.kind=='blocked' and affected.review_exact.host[1]=='df')
    assert(affected.review_host.kind=='check' and affected.review_host.host[1]=='dfhack')
    assert(affected.review_follow.via=='indirect' and affected.review_follow.source=='review_host')
    assert(not affected.review_other and not live.review.unavailable)
    assert(cli():find('review_follow -> review_host',1,true))
    local notice=watch.notice()
    assert(notice.counts.check==live.review.counts.check and notice.items==nil)
    local count=notice.counts.check
    notice.counts.check=999
    live.review.items[1].chain[1]='tampered'
    assert(watch.notice().counts.check==count and aw.compatibilityWatch().review.items[1].chain[1]~='tampered')
    local _,_,original=watch.report()
    assert(watch.dismiss(original))
    declare('review_follow',{requires={review_host='*'}})
    assert(not watch.pending(true) and not watch.pending(true) and watch.is_current(original))
    -- Change only a ready dependency edge. The old projection stays equal
    -- but the actionable review changes, invalidating the old confirmation.
    declare('review_follow',{})
    assert(not watch.pending(true) and watch.pending(true))
    assert(not watch.is_current(original) and not watch.accept(original))
    assert(watch.notice().counts.check==count-1)
    assert(calls==0 and writes==prior)
    change(nil)
    for _,id in ipairs{'review_follow','review_host','review_exact','review_other'} do
        assert(registry.forget(id,origin))
    end
    version,hack=initial_df,initial_hack
    print('PASS simulated host update, retained availability, detached review, deduplication and changed graph')
end
-- Scale check. No extra projection or persistence on unchanged toolbar polls.
local model=reqscript('internal/anvilweave/watch-model')
local capture,projected,reads=model.capture,0,0
local project,reviews=registry.watch_review,0
registry.watch_review=function(...) reviews=reviews+1;return project(...) end
model.capture=function(...) projected=projected+1;return capture(...) end
dfhack.persistent.getSiteData=function(k,...)
    if k==key then reads=reads+1 end
    return read(k,...)
end
assert(registry.declare('bulk_lib',{version='1.0.0'},'batch'))
for i=1,1000 do
    assert(registry.declare('bulk_'..i,{version='1.0.0',requires={bulk_lib='^1.0.0'}},'batch'))
end
change({})
for i=1,1200 do assert(not watch.pending(true)) end
assert(projected==1 and reads==1)
assert(registry.declare('bulk_lib',{version='2.0.0'},'batch'))
assert(not watch.pending(true))
for i=1,1200 do assert(watch.pending(true)) end
local bulk=aw.compatibilityWatch()
assert(bulk.counts.blocked==1000 and bulk.counts.updated==1 and #bulk.mods==1001)
assert(projected==2 and reads==1 and writes==n+1 and calls==0)
assert(reviews==2 and #bulk.review.items==1000 and bulk.review.counts.blocked==1000)
change(nil)
print('PASS 1000 dependents, 2401 launcher polls, two graph projections, one baseline read')
print('PASS compatibility watch, site isolation, optional changes, read-only snapshots and corrupt record protection')
