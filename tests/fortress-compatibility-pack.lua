-- Run only on silent, portable QA copies. Install the same two SDK zips
-- throughout. The driver controls title transitions and actual saves.
local guard,phase,side=...
local function norm(s) return (s:gsub('\\','/'):gsub('/+$','')) end
local root=norm(dfhack.getDFPath())
assert(guard=='test-copy' and (side=='A' or side=='B') and dfhack.isSiteLoaded())
assert(df.global.pause_state and df.global.init.media.flag.SOUND_OFF)
assert(root==norm(dfhack.filesystem.getBaseDir()) and norm(dfhack.getSavePath())==root..'/save/QA_'..side)
local aw=reqscript('anvilweave')
local function command(line)
    local text,rc=dfhack.run_command_silent(line)
    assert(rc==0,text)
    return text
end
local function check(target,updates)
    local watches={}
    for _,r in ipairs(aw.debugSnapshot('stock_board',{kind='watch'}).entries) do
        watches[r.key]=r.value
    end
    assert(watches.updates==updates and watches.target==target,
        ('expected %s/%d, got %s/%s'):format(tostring(target),updates,tostring(watches.target),tostring(watches.updates)))
    local text=command('stock-board')
    assert(text:find('Drinks: %d+ servings'))
    if target then
        assert(text:find('Harvest target: '..target..'%f[%D]') and text:find('12 apples'),text)
        assert(aw.mod('orchard'):config('target')==target)
    else
        assert(not text:find('Harvest target') and not text:find('12 apples'),text)
    end
end
assert(aw.check('stock_board') and aw.lifecycle('stock_board').running==1)
if phase=='soak' then
    assert(side=='B' and aw.VERSION=='1.44.0')
    check(20,1)
    local id='aw_qa_pulse'
    assert(not aw.check(id))
    aw.register(id,{version='1.0.0',optional={orchard='^2.0.0'}})
    local m=aw.mod(id)
    local r={start=df.global.world.frame_counter,count=0,events=0}
    local function current()
        return dfhack.isSiteLoaded() and norm(dfhack.getSavePath())==root..'/save/QA_B'
    end
    local function pulse()
        if not current() then return end
        local ok,err=pcall(function()
            r.count=r.count+1
            m:shareData('tick',r.count)
            assert(r.events==r.count*32)
            if r.count%30==0 then
                assert(select(2,m:readShared('orchard','target'))==20)
                assert(#aw.diagnostics('stock_board').shared==0)
            end
        end)
        if not ok or r.count==600 then
            df.global.pause_state=true
            r.finish=df.global.world.frame_counter
            if not ok then r.error=tostring(err) end
            return
        end
        dfhack.timeout(10,'ticks',pulse)
    end
    m:provide('result',function() return r end)
    for i=1,32 do
        m:onShared(id,'tick','view'..i,function(e)
            if e.available then assert(e.value==r.count);r.events=r.events+1 end
        end)
    end
    dfhack.timeout(10,'ticks',pulse)
    df.global.pause_state=false
elseif phase=='result' then
    assert(side=='B')
    local ok,r=aw.mod('aw_qa_pulse'):call('aw_qa_pulse','result')
    assert(ok and r.finish,'interrupted before deadline')
    assert(not r.error,r.error)
    assert(r.finish-r.start>=6000 and r.events==19200 and #aw.performance().failures==0)
    check(20,1)
    print('PASS simulation ticks, publications, notifications, callback failures',r.finish-r.start,r.count,r.events,0)
elseif phase=='clean' then
    assert(side=='A' and aw.check('aw_qa_pulse'))
    local m=aw.mod('aw_qa_pulse')
    assert(not m:readShared(m.id,'tick') and not m:call(m.id,'result'))
    assert(#aw.diagnostics(m.id).shared==0)
    check(44,1)
elseif phase=='legacy' then
    assert(aw.VERSION=='1.41.0' and not aw.check('orchard') and aw.lifecycle('orchard').blocked==1)
    check(nil,0)
elseif phase=='solo' then
    assert(aw.VERSION=='1.44.0' and not aw.check('orchard') and #aw.lifecycle('orchard').mods==0)
    check(nil,1)
    local report=aw.diagnostics('stock_board')
    assert(report.blocked==0 and report.warnings==0 and report.shared[1].reason=='missing')
    assert(command('anvilweave diagnostics stock_board'):find('Optional provider absent',1,true))
elseif phase=='restart' then
    check(43,1)
    local old=aw.mod('orchard')
    assert(not pcall(old.configure,old,{target=-1}))
    check(43,1)
    aw.stop('orchard')
    check(nil,2)
    assert(command('anvilweave diagnostics stock_board'):find('Provider stopped',1,true))
    aw.restart('orchard')
    assert(not pcall(old.configure,old,{target=1}))
    check(43,3)
    assert(#aw.diagnostics('stock_board').shared==0)
    command('orchard target 44')
    command('orchard target 44')
    check(44,4)
else
    local mode,n=phase:match('^(%a+)(%d+)$')
    assert(n and (mode=='read' or mode=='set'))
    if mode=='set' then
        assert(side=='A')
        command('orchard target '..n)
    end
    check(tonumber(n),mode=='set' and 2 or 1)
end
print('PASS independent packages',aw.VERSION,side,phase)
