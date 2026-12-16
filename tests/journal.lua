-- Exercise the public API and command paths, including failures with profiling off.
local modules,loaded,out,errors={},false,{},{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local timer
df={global={world={frame_counter=120}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},getDFVersion=function() return 'mock' end,
    getDFHackVersion=function() return 'test' end,
    timeout=function(_,unit,fn) assert(unit=='ticks');timer=fn;return 1 end,
    timeout_active=function() timer=nil end,printerr=function(s) errors[#errors+1]=s end}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) out[#out+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local function command(...) script('anvilweave',...) end
local function reject(...) assert(not pcall(...),'expected rejection') end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local view=reqscript('internal/anvilweave/debugview')
local snapshot=aw.debugSnapshot
local function rows(owner,kind,level) return snapshot(owner,{kind=kind,level=level}).entries end
assert(aw.DEBUG_API==1 and catalog.pages()[19].id=='debug')
assert(#catalog.content({id='debug'})==0)
reject(snapshot)
reject(aw.setTrace,true)
reject(aw.debugReport)
reject(command,'report')
aw.register('alpha',{version='1.0.0'})
aw.register('beta',{version='1.1.0'})
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
a:log('hello')
assert(out[#out]=='[AnvilWeave/alpha] hello')
a:logAt('warn','stock\nlow')
a:logAt('debug','detail')
b:logAt('error','beta-private')
assert(#errors==0 and not snapshot().tracing)
assert(#rows(nil,'log')==4 and #rows(nil,'log','warn')==2)
local r=rows('alpha','log','warn')
assert(#r==1 and r[1].message=='stock low' and r[1].tick==120)
r[1].message='edited'
assert(rows('alpha','log','warn')[1].message=='stock low')
a:logAt('info',string.rep('你',200))
assert(utf8.len(rows('alpha')[1].message)==173)
reject(a.logAt,a,'critical','x')
reject(snapshot,'bad/id')
for _,opts in ipairs{{bad=1},{level=false},{level='bad'},{kind='debug'},{limit=0},{limit=769},{limit=1.1}} do
    reject(snapshot,nil,opts)
end
assert(a:watch('size',false) and b:watch('size','other'))
local rev=snapshot().revision
assert(a:watch('size',false) and snapshot().revision==rev)
assert(a:watch('size',0) and #rows(nil,'watch')==2)
r=rows('alpha','watch')[1]
assert(r.value==0 and r.changes==1 and r.key=='size')
r.value=1
assert(rows('alpha','watch')[1].value==0 and a:unwatch('size') and not a:unwatch('size'))
for _,v in ipairs{{},function() end,math.huge,0/0,'bad\nline',string.rep('x',241)} do reject(a.watch,a,'key',v) end
reject(a.watch,a,'bad/key',1)
for i=1,32 do assert(a:watch('k'..i,i)) end
assert(not a:watch('extra',true) and a:watch('k32',false))
a:clear()
assert(#rows(nil,'watch')==1 and #rows('alpha','log')==4)

-- Payload and reply contents must stay out of the journal. A targeted
-- trace should survive many callbacks from an unrelated publisher.
local c=aw.mod('gamma')
c:provide('cost',function(data) return data end)
b:listen('alpha','send','test',function(payload,source)
    assert(source=='alpha' and payload.secret=='not-in-report')
    local ok,reply=b:call('gamma','cost','hidden-reply')
    assert(ok and reply=='hidden-reply')
    b:log('reply ok')
end)
a:emit('send',{secret='not-in-report'})
assert(#rows(nil,'trace')==0)
reject(aw.setTrace,1)
reject(aw.setTrace,true,'bad/id')
reject(aw.setTrace,false,'beta')
command('trace','on','alpha')
assert(snapshot().tracing and snapshot().trace_owner=='alpha')
aw.profile('start')
assert(a:emit('send',{secret='not-in-report'})==1)
for i=1,400 do assert(b:call('gamma','cost',false)) end
r=rows('alpha','trace')
assert(#r==2 and r[1].label=='service/cost' and r[1].owner=='gamma' and r[1].source=='beta')
assert(r[2].label=='listen/alpha/send/test' and r[2].owner=='beta' and r[2].source=='alpha')
assert(r[1].parent==r[2].seq and r[1].ms>=0 and r[2].outcome=='ok')
assert(rows('beta','log')[1].parent==r[2].seq)
assert(aw.performance('gamma').calls==401)
assert(a:post('send',{secret='not-in-report'})=='queued')
df.global.world.frame_counter=121
timer()
r=rows('alpha','trace')
assert(#r==6 and r[1].outcome=='delivered' and r[4].outcome=='queued')
assert(r[1].tick==121 and r[4].tick==120)
assert(a:emit('nobody',true)==0)
assert(not a:call('nobody','cost',true))
assert(#rows('alpha','trace','warn')==2)
a:provide('loop',function()
    local ok,reason=a:call('alpha','loop',false)
    assert(not ok and reason:find('recursive',1,true))
end)
assert(b:call('alpha','loop',false))
local blocked=rows('alpha','trace','warn')[1]
assert(blocked.outcome=='blocked' and blocked.reason:find('recursive',1,true))
aw.profile('stop')
b:provide('fault',function() error('intentional') end)
assert(not a:call('beta','fault'))
local problem=rows('beta','log','error')[1]
local failed=rows('alpha','trace','error')[1]
assert(problem.message:find('intentional',1,true) and not problem.message:find('stack traceback',1,true))
assert(problem.source=='alpha' and problem.label=='service/fault' and problem.parent==failed.seq)
assert(failed.outcome=='failed' and failed.owner=='beta' and #errors==1)
local report=aw.debugReport()
for _,text in ipairs{'alpha  1.0.0','intentional','callback_error','service/fault','Parent #','queue/send','ms self'} do
    assert(report:find(text,1,true),text)
end
assert(not report:find('not-in-report',1,true) and not report:find('hidden-reply',1,true))
local subset=aw.debugReport('alpha')
assert(not subset:find('beta-private',1,true) and subset:find('service/fault',1,true))
command('trace','off')
local n=#rows(nil,'trace')
a:on('map.paused','crash',function() error('broken listener') end)
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(#errors==2 and #rows(nil,'trace')==n)
assert(rows('alpha','log','error')[1].label=='map.paused/crash')
command('logs','alpha','error')
assert(out[#out]:find('broken listener',1,true))
command('watch','beta')
assert(out[#out]:find('size = other',1,true))
command('trace','show','alpha')
reject(command,'trace','off','alpha')
reject(command,'logs','bad/id')
reject(command,'logs','alpha','bad')
assert(#view.content('alpha',4)==2)
local watches=view.content(nil,5)
assert(#watches==1 and watches[1].action=='Filter mod')
assert(#catalog.content({id='debug'},'alpha',nil,nil,nil,nil,6)==#rows('alpha','trace'))

-- Export only by explicit command. Use a virtual filesystem to simulate
-- a duplicate timestamp, permissions and a failure while closing the file.
local root='mock/data/'
local exists,content,path,fail=0,nil,nil,nil
dfhack.filesystem={getBaseDir=function() return root end,
    exists=function(p) exists=exists+1;return exists==1 end}
modules['internal/anvilweave/debugview'].io={open=function(p,mode)
    if fail=='open' then return nil,'denied' end
    path=p
    assert(mode=='wb')
    return {write=function(_,s) if fail=='write' then return nil,'full' end;content=s;return true end,
        close=function() if fail=='close' then return nil,'failed close' end;return true end}
end}
reject(command,'report','../../wrong')
assert(exists==0)
command('report','alpha')
assert(path:match('^mock/data/anvilweave%-%d+%-%d+%-2%.txt$') and content==aw.debugReport('alpha'))
for _,mode in ipairs{'open','write','close'} do fail=mode;reject(command,'report') end
aw.setTrace(true)
for i=1,300 do a:log(i);a:emit('x',true) end
local s=snapshot()
assert(#s.entries==513 and s.overwritten_logs>0 and s.overwritten_traces>0)
local page=snapshot(nil,{limit=2})
assert(page.matched==513 and #page.entries==2 and page.entries[2].message=='300')
assert(#rows(nil,'log')==256 and #rows(nil,'trace')==256)

-- Suspended callbacks keep independent ancestry. Unload inside a callback
-- invalidates the old frame even when it subsequently fails.
map(false)
reject(a.watch,a,'size',1)
a:log('late console only')
map(true)
assert(not snapshot().tracing and #snapshot().entries==0)
a,b=aw.mod('alpha'),aw.mod('beta')
a:provide('yield',function() coroutine.yield();a:log('resumed');return true end)
aw.setTrace(true)
local co=coroutine.create(function() b:call('alpha','yield') end)
assert(coroutine.resume(co))
b:log('outside')
assert(not rows('beta','log')[1].parent)
assert(coroutine.resume(co))
assert(rows('alpha','log')[1].parent==rows('alpha','trace')[1].seq)
a:on('map.paused','unload',function() map(false);error('closed') end)
dfhack.onStateChange.anvilweave(SC_PAUSED)
map(true)
assert(#snapshot().entries==0 and not snapshot().tracing)
print('PASS debug journal, watches, scoped tracing, nesting, queue, isolation, export and cleanup')
