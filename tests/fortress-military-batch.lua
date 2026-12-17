-- Paused disposable QA copy only. Never creates squads or changes assignments.
-- ('test-copy', number_of_squads, repetitions [, first_roster_index])
local guard,n,reps,start=...
assert(guard=='test-copy' and df.global.pause_state and dfhack.isSiteLoaded())
assert(dfhack.world.isFortressMode() and dfhack.getSavePath():gsub('\\','/'):match('/QA_[%w_-]+$'))
assert(math.type(n)=='integer' and n>=1 and n<=8)
reps,start=reps or 9,start or 1
assert(math.type(reps)=='integer' and reps>=1 and reps<=25)
assert(math.type(start)=='integer' and start>=1)
local aw=reqscript('anvilweave')
local host=reqscript('internal/anvilweave/host-military')
local original,reads=host.read,0
local key='qa_aw_batch_check'
for _,entry in ipairs(aw.diagnose()) do assert(entry.id~=key) end
local function claims()
    local values={}
    for _,v in ipairs(aw.claims()) do values[#values+1]=v.resource..'/'..v.owner..'/'..v.waiting end
    table.sort(values)
    return table.concat(values,';'),#values
end
local function orders(r)
    local values={}
    for _,s in ipairs(r.squads) do
        local v=assert(df.squad.find(s.id))
        values[#values+1]=v.assigned_army_controller_id..'/'..#v.orders
        for _,p in ipairs(v.positions) do values[#values+1]=#p.orders end
    end
    return table.concat(values,',')
end
local function verify(a,b)
    for _,k in ipairs{'ok','squad_id','revision','assigned','present','eligible','skipped'} do
        assert(a[k]==b[k],k)
    end
    assert(table.concat(a.reasons,'/')==table.concat(b.reasons,'/'))
end
local function run()
    local m=aw.mod(key,1)
    local cap=assert(m:militaryCapabilities())
    assert(cap.batch_planning and cap.item_claims and not cap.depart and not cap.recall and not cap.exclusive)
    local r=assert(m:squadRoster())
    assert(#r.squads>=start+n-1,'insufficient real squads')
    local select,sizes,expected,all={},{},{},true
    for i=1,n do
        local s=r.squads[start+i-1]
        select[i]={squad_id=s.id,revision=s.revision}
        sizes[i]=s.assigned
    end
    local before,count=claims()
    local native=orders(r)
    local tick=df.global.cur_year_tick
    -- Only count passes through the real adapter during this synchronous test.
    -- No retained references, background hooks, caching or simulated host data.
    host.read=function(...) reads=reads+1;return original(...) end
    for i,v in ipairs(select) do
        expected[i]=assert(m:planExpedition(v.squad_id,v.revision))
        all=all and expected[i].ok
    end
    local function batch()
        local result=assert(m:planExpeditions(select))
        assert(result.ok==all and #result.plans==n)
        for i,p in ipairs(result.plans) do verify(p,expected[i]) end
    end
    local function single()
        for i,v in ipairs(select) do verify(assert(m:planExpedition(v.squad_id,v.revision)),expected[i]) end
    end
    batch()
    local function elapsed(fn,scans)
        reads=0
        local t=dfhack.getTickCount()
        fn()
        assert(reads==scans)
        return dfhack.getTickCount()-t
    end
    local many,one={},{}
    for i=1,reps do
        if i%2==1 then many[i]=elapsed(batch,1);one[i]=elapsed(single,n)
        else one[i]=elapsed(single,n);many[i]=elapsed(batch,1) end
    end
    table.sort(many);table.sort(one)
    local mid=(reps+1)//2
    assert(before==claims() and native==orders(r) and tick==df.global.cur_year_tick)
    print(('AW benchmark n=%d sizes=%s roster=%d members=%d samples=%d batch_ms=%d single_ms=%d batch_reads=1 single_reads=%d claims_before=%d claims_after=%d orders_added=0 match=true ok=%s')
        :format(n,table.concat(sizes,'+'),#r.squads,r.assigned,reps,many[mid],one[mid],n,count,count,tostring(all)))
end
aw.register(key,{version='1.0.0',requires={anvilweave='^1.54.0'}})
local ok,err=xpcall(run,debug.traceback)
host.read=original
aw.unregister(key)
if not ok then error(err) end
