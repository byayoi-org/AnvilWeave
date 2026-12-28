-- Sliced operations use real AW codecs and a memory-only directory. Pass
-- --stress as the first argument to exercise all 99 version slots.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
local stress=arg[1]=='--stress'
if stress then arg[1]=arg[2] end
local env,mods,doc,meta,files,root,old,oldzip,new,newzip=
    assert(loadfile(dir..'/kit47.lua'))('ui-fixture')
local c,id=mods['ascii-v1/collection'],meta.id
local sha=setmetatable({},{__index=env})
assert(loadfile(dir..'/../sha256.lua','t',sha))()
mods['ascii-v1/sha256']=sha
local cuts=0
local function cut() cuts=cuts+1 end
assert(sha.digest('abc',cut)=='ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad')
for _,v in ipairs{'',('a'):rep(55),('b'):rep(56),('c'):rep(64),newzip} do
    assert(sha.digest(v,cut)==mods.sha256.digest(v))
end
assert(cuts>=#newzip//2048)
local clock=function()return math.floor(os.clock()*1000) end
env.dfhack.getTickCount=clock
local budget=8
local stats={}
local function run(job,inspect)
    local n,max,elapsed,phases=0,0,0,{}
    while true do
        local start=os.clock()
        local done,a,b=job:step(budget)
        local ms=(os.clock()-start)*1000
        max,elapsed=math.max(max,ms),elapsed+ms
        n=n+1
        assert(n<=20000 and n==job.steps)
        if done then
            assert(job.done and not job:cancel())
            local finished,again,extra=job:step()
            assert(finished and again==a and extra==b)
            stats={steps=n,peak=max,ms=elapsed,phases=phases}
            return a,b
        end
        assert(not a and not b and not job.done)
        assert(job.index>=0 and job.index<=job.total)
        phases[job.phase]=(phases[job.phase] or 0)+1
        if inspect then inspect(job) end
    end
end
local function perform(op,...) return run(assert(c.begin_job(op,...))) end
local function measured(op,...)
    local a,b=perform(op,...)
    print(('job %s  %.0f ms / %d steps, max %.1f ms'):format(op,stats.ms,stats.steps,stats.peak))
    return a,b
end
local function checkClean()
    for path in pairs(files) do assert(not path:find('%.awtmp') and not path:find('%.awbak')) end
    assert(files[root..old]==oldzip and files[root..new]==newzip)
end
assert(not c.begin_job('install',id))
local suspended=assert(c.begin_job('history',id))
assert(not suspended:step())
assert(suspended:cancel())
local done,result,issue=suspended:step()
assert(done and not result and issue=='cancelled' and not suspended:cancel())
-- One blocked or cancelled job cannot affect any other coroutine or caller.
env.dfhack.getTickCount=nil
local idle=assert(c.begin_job('compare',id,1,2))
assert(not idle:step() and not idle:step())
local rows=perform('history',id)
assert(#rows==2 and stats.steps>10 and stats.phases.history)
assert(idle:cancel())
env.dfhack.getTickCount=function()return 0 end
local pos=#newzip//2
files[root..new]=newzip:sub(1,pos-1)..string.char(newzip:byte(pos)~1)..newzip:sub(pos+1)
local invalid,wrong=perform('history',id)
assert(not invalid and wrong=='invalid_history' and stats.steps>2)
files[root..new]=newzip
env.dfhack.getTickCount=clock
local initial=assert(measured('compare',id,1,2))
assert(initial.from.numeric==1 and initial.to.numeric==2 and initial.latest)
assert(stats.steps>2 and stats.phases.compare)
local patch=initial.delta
local check=assert(c.begin_job('export_delta',initial))
while check.phase~='commit' do assert(not check:step(budget)) end
assert(check:cancel() and not files[root..'dfhack-config/'..patch])
checkClean()
local function stale(op,input,path)
    local saved=files[path]
    local changed=false
    local a,b=run(assert(c.begin_job(op,input)),function(job)
        if job.phase=='commit' then
            files[path]='modified'
            changed=true
        end
    end)
    assert(changed and not a and b=='stale_update',tostring(b))
    assert(files[path]=='modified')
    files[path]=saved
    checkClean()
end
stale('export_delta',initial,root..old)
assert(perform('export_delta',initial)=='dfhack-config/'..patch)
local list=perform('delta_list',id)
assert(#list==1 and list[1]==patch)
local patchPath=root..'dfhack-config/'..patch
local bytes=assert(files[patchPath])
assert(c.export_delta(c.compare(id,1,2)) and files[patchPath]==bytes)
files[root..new]=nil
local function receive(fn)
    return run(assert(c.begin_job('apply_delta',id,patch)),function(job)
        if job.phase=='commit' then fn() end
    end)
end
local bad,why=receive(function()files[patchPath]='changed' end)
assert(not bad and why=='stale_update' and not files[root..new])
files[patchPath]=bytes
assert(receive(function()end)==new and files[root..new]==newzip)
local rebuilt=assert(perform('apply_delta',id,patch))
assert(files[root..rebuilt]==newzip)
local third=assert(perform('upgrade',id,'patch'))
local ready=perform('preflight',doc,third)
assert(ready.ready and ready.filename and not files[root..ready.filename])
local function publish(fn)
    return run(assert(c.begin_job('publish_zip',doc,third)),function(job)
        if job.phase=='commit' then fn() end
    end)
end
local marker=root..'mods/'..id
local failed,r=publish(function()files[marker]='appeared' end)
assert(not failed and not r.ready and r.issue=='stale_update')
files[marker]=nil
local occupied=root..'dfhack-config/aw-pack-'..id..'-99.zip'
failed,r=publish(function()files[occupied]=oldzip end)
assert(not failed and not r.ready and r.issue=='stale_update' and not files[root..ready.filename])
files[occupied]=nil
local stored,report=publish(function()end)
assert(stored==ready.filename and report.ready)
local compared=assert(perform('compare',id,1,3))
stale('rollback',compared,root..new)
assert(perform('rollback',compared))
assert(#perform('history',id)==4)
checkClean()
print('PASS all nine sliced operations, original SHA, stale checks, isolated cancellation and last-moment edits')
if not stress then return end
for i=5,98 do
    assert(c.publish_zip(doc,{id=id,title='v'..i,version='1.'..i..'.0',numeric=i}))
end
local baseline=os.clock()
local history=assert(c.history(id))
print(('sync history of 98 archives %.1f ms'):format((os.clock()-baseline)*1000))
assert(#history==98)
local sliced=assert(measured('history',id))
assert(stats.steps>2 and #sliced==#history)
for i=1,#history do
    assert(sliced[i].numeric==history[i].numeric and sliced[i].filename==history[i].filename)
end
local compare=assert(measured('compare',id,1,98))
assert(measured('export_delta',compare))
assert(measured('apply_delta',id,compare.delta))
assert(measured('rollback',compare))
assert(#perform('history',id)==99)
checkClean()
print('PASS compared 98 releases, restored into last slot, no original files replaced')

