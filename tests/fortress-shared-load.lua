-- Compare the same workload on paused, unsaved QA copies. No item operations.
local guard,phase,side=...
local function norm(s) return (s:gsub('\\','/'):gsub('/+$','')) end
local root=norm(dfhack.getDFPath())
assert(guard=='test-copy' and (side=='A' or side=='B') and dfhack.isSiteLoaded())
assert(df.global.pause_state and df.global.init.media.flag.SOUND_OFF)
assert(root==norm(dfhack.filesystem.getBaseDir()) and norm(dfhack.getSavePath())==root..'/save/QA_'..side)
local aw=reqscript('anvilweave')
local id='aw_qa_share'
assert(not aw.check(id))
local n,publishes=200,150
local function clock() return os.clock()*1000 end
local function benchmark()
    aw.register(id,{version='1.0.0'})
    local m=aw.mod(id)
    -- A common workload is also available on cores predating shared data.
    local hits=0
    for i=1,n do m:listen(id,'pulse','b'..i,function() hits=hits+1 end) end
    local idle,burst={},{}
    for i=0,5 do
        local t=clock()
        for j=1,3000 do assert(m:emit('empty',j)==0) end
        idle[i]=clock()-t
        t=clock()
        for j=1,publishes do assert(m:emit('pulse',j)==n) end
        burst[i]=clock()-t
    end
    assert(hits==6*n*publishes and #aw.performance().failures==0)
    print('BUS SAMPLES',table.concat(idle,','),table.concat(burst,','))
    table.sort(idle);table.sort(burst)
    print('PASS bus',aw.VERSION,'median ms empty3000 / sends150x200',idle[3],burst[3])
    if not aw.INTEROP_API then return end
    local function trial()
        local events=0
        local function receive(e)
            assert(e.available and e.value==math.floor(events/n))
            events=events+1
        end
        local t=clock()
        for i=1,3000 do m:shareData('empty',i) end
        local idle=clock()-t
        m:shareData('test',0)
        t=clock()
        for i=1,n do m:onShared(id,'test','l'..i,receive,'^1.0.0') end
        local setup=clock()-t
        assert(events==n)
        t=clock()
        for i=1,publishes do m:shareData('test',i) end
        local send=clock()-t
        assert(events==n*(publishes+1))
        for i=1,n do assert(m:offShared(id,'test','l'..i)) end
        return idle,setup,send
    end
    trial()
    local a,b,c={},{},{}
    for i=1,5 do a[i],b[i],c[i]=trial() end
    print('SAMPLES',table.concat(a,','),table.concat(b,','),table.concat(c,','))
    table.sort(a);table.sort(b);table.sort(c)
    assert(#aw.performance().failures==0)
    print('PASS benchmark',aw.VERSION,'median ms empty3000 / subscribe200 / sends150x200',a[3],b[3],c[3])
end
assert(phase=='measure')
local ok,err=xpcall(benchmark,debug.traceback)
aw.unregister(id)
assert(ok,err)
