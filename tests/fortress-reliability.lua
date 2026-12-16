-- Disposable QA copy only. Start while paused, unpause, then run check at the automatic pause.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
local save=dfhack.getSavePath()
assert(save:gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
assert(aw.AVAILABILITY_API==1 and aw.HANDOFF_API==1)
local id='aw_reliability_probe'
local probe=aw.mod(id)
if phase=='check' then
    local ok,row=probe:call(id,'result')
    assert(ok and row.done and row.expired,'No automatic expiry')
    assert(#probe:stat(row.unit,'strength').sources==0)
    probe:clear()
    print('PASS actual expiry, baseline restoration and cleanup')
    return
end
assert(phase=='start')
local provider,consumer='aw_qa_provider','aw_qa_consumer'
assert(aw.diagnostics(provider).registered==0 and aw.diagnostics(consumer).registered==0)
aw.register(provider,{version='1.0.0',unavailable='Unsupported QA host'})
aw.register(consumer,{version='1.0.0',requires={[provider]='*'}})
local issue=aw.diagnostics(consumer).issues[1]
assert(not aw.check(consumer) and issue.cause_code=='unavailable' and issue.cause_owner==provider)
aw.register(provider,{version='1.0.0'})
assert(aw.check(consumer))
local a,b=aw.mod(provider),aw.mod(consumer)
local x,y='aw_qa.layer','aw_qa.pose'
local attached={true,true}
local trace={}
local function adapter(i)
    return {
        prepare=function() assert(attached[1] and attached[2]) end,
        release=function(_,_,why)
            attached[i]=false
            if why=='preempted' and i==2 then return false,'still busy' end
        end,
        rollback=function(_,_,why)
            assert(why=='aborted' and not attached[i])
            attached[i]=true
            trace[#trace+1]=i
        end,
    }
end
assert(a:claim(x,10,adapter(1)))
assert(b:claim(y,5,adapter(2)))
local held,owner,why=probe:claimMany({x,y},20)
assert(not held and owner==consumer and why:find('still busy'))
assert(table.concat(trace)== '21' and attached[1] and attached[2] and a:owns(x) and b:owns(y))
assert(aw.unregister(consumer) and aw.unregister(provider))
assert(not probe:holder(x) and not probe:holder(y))
print('PASS unavailable dependency, re-registration, reverse handoff and cleanup')
local u=assert(probe:citizens()[1])
local s=probe:stat(u,'strength')
assert(#s.sources==0 and s.value<s.max)
local row={unit=u.id,base=s.value}
probe:provide('result',function() return row end)
probe:buff(row.unit,'strength','expiry',{add=1,duration='5t'})
assert(u.body.physical_attrs.STRENGTH.value==row.base+1)
assert(dfhack.timeout(10,'ticks',function()
    if not dfhack.isSiteLoaded() or dfhack.getSavePath()~=save then return end
    df.global.pause_state=true
    row.expired=df.unit.find(row.unit).body.physical_attrs.STRENGTH.value==row.base
    row.done=true
end))
print('Unpause for 10 ticks to test expiry')
