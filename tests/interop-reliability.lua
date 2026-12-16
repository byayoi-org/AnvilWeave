-- Offline checks for shared notification cost, fairness and coroutine handoff.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,errors,site={},{},nil
local function ready() return site~=nil end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function(msg) errors[#errors+1]=msg end,persistent={
        getSiteData=function(k) return site[k] end,
        saveSiteData=function(k,v) site[k]=v end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
aw.register('orchard',{version='2.0.0',config={goal={default=11}}})
aw.register('board',{version='1.0.0',optional={orchard='^2.0.0'}})
aw.register('other',{version='1.0.0'})
site={}
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local issues=reqscript('internal/anvilweave/runtime').shared_issues
local supplier,reader,other=aw.mod('orchard'),aw.mod('board'),aw.mod('other')

-- Count actual dependency lookups instead of timing a particular machine.
local registry=reqscript('internal/anvilweave/registry')
local access,checks,calls,n=registry.shared_access,0,0,100
registry.shared_access=function(...)
    checks=checks+1
    return access(...)
end
supplier:shareData('stock',0)
local function receive() calls=calls+1 end
for i=1,n do reader:onShared('orchard','stock','row'..i,receive,'^1.0.0') end
registry.shared_access=access
assert(calls==n and checks<=3*n,'initial delivery rescanned existing listeners')
local replacement={}
reader:onShared('orchard','stock','row1',function(e) replacement[#replacement+1]=e.value end)
supplier:shareData('stock',10)
assert(calls==2*n-1 and table.concat(replacement,',')=='0,10')

local added=0
local function subscribe_next()
    added=added+1
    if added<32 then reader:onShared('orchard','stock','next'..added,subscribe_next) end
end
subscribe_next()
assert(added==32 and #errors==0)
for i=1,31 do reader:offShared('orchard','stock','next'..i) end

supplier:shareConfig('goal')
local goals={}
reader:onShared('orchard','goal','watch',function(e) goals[#goals+1]=e.value end)
-- A long chain of distinct routes is not a feedback loop.
for i=1,32 do
    other:onShared('other','step'..i,'forward',function(e)
        if not e.available then return end
        if i==32 then supplier:configure{goal=88}
        else other:shareData('step'..(i+1),true) end
    end)
end
other:shareData('step1',true)
assert(#errors==0 and supplier:config('goal')==88 and table.concat(goals,',')=='11,88')

-- A genuine loop must not discard a different mod's simultaneous commit.
local feedback=0
other:onShared('other','loop','again',function(e)
    if not e.available or e.value==100 then return end
    feedback=feedback+1
    if feedback==16 then supplier:configure{goal=90} end
    other:shareData('loop',e.value+1)
end)
other:shareData('loop',1)
assert(feedback==16 and #errors==1 and errors[1]:find('other/loop',1,true))
assert(supplier:config('goal')==90 and table.concat(goals,',')=='11,88,90')
local limited=issues('other')
assert(#limited==1 and limited[1].reason=='feedback_limit' and limited[1].listener=='again')
assert(#issues('board')==0)
other:shareData('loop',100)
assert(#issues()==0)
other:offShared('other','loop','again')
assert(#issues()==0)

-- A child coroutine called by a live observer queues work without re-entry.
local during
other:onShared('other','nested','run',function(e)
    if not e.available then return end
    local child=coroutine.create(function() supplier:configure{goal=91} end)
    assert(coroutine.resume(child))
    during=goals[#goals]
end)
other:shareData('nested',true)
assert(during==90 and goals[#goals]==91)

-- A suspended middle observer cannot stall other publishers or the remaining
-- listeners. Its late error must not unregister a newer, successful delivery.
local first,middle,last={},{},{}
local function append(list,value) list[#list+1]=value end
reader:onShared('orchard','wave','a',function(e)
    if e.available then append(first,e.value) end
end)
reader:onShared('orchard','wave','b',function(e)
    if not e.available then return end
    append(middle,e.value)
    if e.value==1 then
        supplier:configure{goal=92}
        coroutine.yield('paused')
        error('late observer failure')
    end
end)
reader:onShared('orchard','wave','c',function(e)
    if e.available then append(last,e.value) end
end)
local paused=coroutine.create(function() supplier:shareData('wave',1) end)
local ok,why=coroutine.resume(paused)
assert(ok and why=='paused' and #last==0)
supplier:shareData('stock',20)
assert(#first==1 and #middle==1 and last[1]==1 and goals[#goals]==92 and replacement[3]==20)
supplier:shareData('wave',2)
assert(coroutine.resume(paused) and coroutine.status(paused)=='dead')
assert(#errors==2 and errors[2]:find('late observer failure',1,true))
assert(#issues('board')==0)
supplier:shareData('wave',3)
for _,seen in ipairs({first,middle,last}) do assert(table.concat(seen,',')=='1,2,3') end

-- Handoff alone does not excuse a broken observer if nothing replaced it.
local broken=0
local failure=coroutine.create(function()
    reader:onShared('orchard','bad','watch',function()
        broken=broken+1
        coroutine.yield('failed')
        error('unreplaced observer failure')
    end)
end)
assert(coroutine.resume(failure) and coroutine.status(failure)=='suspended')
supplier:shareData('wave',4)
assert(coroutine.resume(failure) and coroutine.status(failure)=='dead')
supplier:shareData('bad',1)
assert(broken==1 and #errors==3 and errors[3]:find('unreplaced observer failure',1,true))
local failed=issues('board')
assert(#failed==1 and failed[1].reason=='listener_error' and failed[1].id=='board')
assert(failed[1].provider=='orchard' and failed[1].key=='bad' and failed[1].listener=='watch')
failed[1].reason='modified'
assert(issues('board')[1].reason=='listener_error')
reader:onShared('orchard','bad','watch',function() end)
assert(#issues('board')==0)

-- Never-ending registration under fresh names still has a global bound.
local created=0
local function spawn()
    created=created+1
    if created<300 then other:onShared('other','fresh'..created,'again',spawn) end
end
spawn()
assert(created<300 and #errors==4 and errors[4]:find('other/fresh',1,true))
supplier:configure{goal=93}
assert(goals[#goals]==93)
other:clear()
assert(#issues()==0)

-- Reasons stay current across changes between two unavailable states. No
-- duplicate unavailable event is necessary for the diagnostics reader.
aw.register('panel',{version='1.0.0',optional={garden='^2.0.0'}})
local panel=aw.mod('panel')
local events={}
panel:onShared('garden','fruit','watch',function(e) events[#events+1]=e end,'^3.0.0')
local function issue(reason,expected,actual)
    local rows=issues('panel')
    assert(#rows==1 and rows[1].reason==reason)
    assert(rows[1].expected==expected and rows[1].actual==actual)
    assert(rows[1].value==nil and rows[1].fn==nil)
    local report=aw.diagnostics('panel')
    local item=report.shared[1]
    assert(#report.shared==1 and item.waiting and item.reason==reason)
    assert(item.advice and item.message:find('garden/fruit',1,true))
    assert(item.expected==expected and item.actual==actual)
    if reason=='missing' then assert(report.blocked==0 and report.warnings==0) end
    item.reason='edit'
    assert(aw.diagnostics('panel').shared[1].reason==reason)
end
issue('missing')
aw.register('garden',{version='1.0.0',requires={absent='*'}})
issue('blocked')
aw.register('garden',{version='1.0.0'})
issue('mod_version','^2.0.0','1.0.0')
aw.register('garden',{version='2.0.0'})
issue('not_shared')
local garden=aw.mod('garden')
local versions=reqscript('internal/anvilweave/versions')
local matches,comparisons=versions.matches,0
versions.matches=function(actual,expected)
    if expected=='^3.0.0' then comparisons=comparisons+1 end
    return matches(actual,expected)
end
for i=1,20 do garden:shareData('fruit',i,'1.0.0') end
issue('interface_version','^3.0.0','1.0.0')
assert(#events==1 and comparisons==1)
for i=1,20 do garden:shareData('fruit',i,'3.1.0') end
assert(#events==21 and comparisons==2 and #issues('panel')==0)
versions.matches=matches
aw.register('panel',{version='1.0.0'})
issue('undeclared')
assert(not panel:readShared('garden','fruit') and events[#events].value==nil)
assert(not pcall(panel.onShared,panel,'garden','fruit','denied',function() end))
aw.register('panel',{version='1.0.0',optional={garden='^2.0.0'}})
assert(events[#events].value==20 and #issues('panel')==0)

-- Keep only the latest 32 faults. Exception strings and payloads never
-- enter the summary. Owner retirement and map changes release the history.
local function fail() error('private exception') end
for i=1,35 do panel:onShared('garden','fruit','fail'..i,fail) end
local faults=aw.diagnostics('panel')
assert(#faults.shared==32 and faults.warnings==32 and faults.blocked==0)
assert(faults.issues[1].code=='shared_listener_error')
assert(not faults.issues[1].message:find('private'))
local recent=issues('panel')
assert(#recent==32 and recent[1].listener=='fail4' and recent[32].listener=='fail35')
for _,row in ipairs(recent) do
    for key,value in pairs(row) do
        assert(key=='id' or key=='provider' or key=='key' or key=='listener' or key=='reason')
        assert(type(value)=='string' and not value:find('private',1,true))
    end
end
panel:clear()
assert(#issues()==0)
reader:onShared('orchard','stock','fault',fail)
assert(#issues()==1)
site=nil
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#issues()==0)
-- A required declaration still takes precedence over an optional range.
site={}
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
aw.register('two_ranges',{version='1.0.0',requires={garden='^2.0.0'},optional={garden='^9.0.0'}})
aw.mod('garden'):shareData('fruit',8)
assert(select(2,aw.mod('two_ranges'):readShared('garden','fruit'))==8)
print('AnvilWeave interop reliability tests passed')
