-- Mixed independent and all-or-none requests on one map.
local api=dofile('tests/fixtures/claims.lua')
local function name(k) assert(type(k)=='string' and k:match('^%a+$')) end
local a,b,c,d={id='alpha'},{id='bravo'},{id='charlie'},{id='delta'}
local xy,yx,yz={'x','y'},{'y','x'},{'y','z'}
local warnings,events={},{}
local q=api.new(name,function(msg) warnings[#warnings+1]=msg end)
local function owners(x,y,z)
    for i,key in ipairs({'x','y','z'}) do
        local ref=({x,y,z})[i]
        assert(q:holder(a,key)==(ref and ref.id),key)
        for _,candidate in ipairs({a,b,c,d}) do
            assert(q:owns(candidate,key)==(ref==candidate))
        end
    end
end

-- A blocked group doesn't evict a lower priority user on its free member.
assert(q:claim(c,'y',30))
assert(q:claim(b,'x',5))
local input={'y','x'}
local held,owner,err,conflict=q:claimMany(a,input,20,function(keys,nextOwners,why)
    assert(q:ownsMany(a,yx) and q:holder(c,'x')==a.id and q:holder(b,'y')==a.id)
    assert(not pcall(q.claimMany,q,d,yz,40))
    assert(not pcall(q.releaseMany,q,a,xy))
    assert(table.concat(keys)=='xy')
    events[#events+1]={nextOwners.x,nextOwners.y,why}
    keys[1]='z'
    nextOwners.x='bad'
end)
assert(not held and owner==c.id and not err and conflict=='y')
input[1]='q'
owners(b,c)
assert(not q:ownsMany(a,xy) and not q:release(a,'y') and not q:releaseMany(a,yz))
assert(not q:claimMany(a,xy,20) and #q:labels(a)==1)
local row=q:snapshot()[1]
assert(row.owner==b.id and row.waiting==1 and row.waiters[1].blocked_resource=='y')
assert(row.waiters[1].blocked_by==c.id and table.concat(row.waiters[1].resources)=='xy')
row.waiters[1].resources[1]='bad'
assert(q:snapshot()[1].waiters[1].resources[1]=='x')
assert(q:release(c,'y') and q:ownsMany(a,yx))
owners(a,a)
assert(not pcall(q.claim,q,a,'x',30) and not pcall(q.claimMany,q,a,yz,50))
assert(q:claim(d,'y',50))
owners(b,d)
assert(#events==1 and events[1][1]==b.id and events[1][2]==d.id and events[1][3]=='preempted')
q:clear(d)
owners(a,a)
assert(q:releaseMany(a,yx) and not q:releaseMany(a,xy))
assert(#events==2 and events[2][3]=='released' and events[2][1]==b.id and not events[2][2])
owners(b)
q:clear_clients()

-- No partially installed queues when a later handoff refuses.
local veto=true
assert(q:claim(b,'x',2,function() owners(b,c) end))
assert(q:claim(c,'y',1,function()
    owners(b,c)
    if veto then return false,'native still running' end
end))
held,owner,err=q:claimMany(a,yx,50)
assert(not held and owner==c.id and err:find('native still running',1,true))
assert(not q:releaseMany(a,xy) and #q:labels(a)==0 and #warnings==0)
owners(b,c)
veto=false
assert(q:claimMany(a,xy,50))
owners(a,a)
q:clear_clients()

-- Forced cleanup of one holder must not force a third party to detach.
local attempts=0
assert(q:claim(b,'x',5,function()
    attempts=attempts+1
    if attempts==1 then error('busy') end
end))
assert(q:claim(c,'y',30))
assert(not q:claimMany(a,xy,10))
q:clear(c)
owners(b)
assert(#warnings==1 and warnings[1]:find('busy') and attempts==1)
assert(q:claim(d,'z',2) and attempts==1)
assert(q:claimMany(a,yx,10) and attempts==2)
owners(a,a,d)
q:clear_clients()

-- Priority ties and overlapping sets give the same result for all arrival orders.
for _,order in ipairs{{a,b,c},{a,c,b},{b,a,c},{b,c,a},{c,a,b},{c,b,a}} do
    for _,client in ipairs(order) do
        if client==c then q:claim(c,'z',10)
        else q:claimMany(client,client==a and xy or yz,10) end
    end
    owners(a,a,c)
    assert(not q:claimMany(a,yx,9))
    owners(nil,b,b)
    assert(q:releaseMany(b,yz))
    owners(a,a,c)
    q:clear_clients()
end
-- Invalid data never changes the current request or the old callback.
local calls=0
assert(q:claimMany(a,xy,10,function(names,successors,why)
    calls=calls+1
    assert(why=='cleared' and not next(successors) and table.concat(names)=='xy')
end))
for _,bad in ipairs{false,1,'x',{}, {'x','x'}, {'x','?'}, {[2]='x'}, {'x',z='y'},
        setmetatable({'x'},{}),{'x',false}} do
    for _,f in ipairs{q.claimMany,q.releaseMany,q.ownsMany} do
        assert(not pcall(f,q,a,bad))
    end
    owners(a,a)
end
assert(not pcall(q.claimMany,q,a,xy,0.5))
assert(not pcall(q.claimMany,q,a,xy,10,1))
assert(not q:claimMany(b,yx,2))
assert(q:claimMany(a,{'z'},5) and not q:release(a,'z'))
assert(q:releaseMany(a,{'z'}))
q:clear_clients({[a]=true,[b]=true})
assert(calls==1 and #q:snapshot()==0 and #warnings==1)

-- A grouped veto must also roll back an attempted *single* request and
-- an owner lowering its own priority. Keep the preexisting waiter's rank.
local rejects=0
assert(q:claimMany(a,xy,25,function(keys,successors,why)
    assert(why=='preempted' and successors.x==nil and successors.y==b.id)
    assert(q:ownsMany(a,keys))
    rejects=rejects+1
    return false,'group still attached'
end))
assert(not q:claim(b,'y',9))
for _,demote in ipairs{true,false} do
    if demote then held,owner,err=q:claimMany(a,yx,6)
    else held,owner,err=q:claim(b,'y',40) end
    assert(not held and owner==a.id and err:find('group still attached',1,true))
    owners(a,a)
    local rows=q:snapshot()
    assert(rows[1].priority==25 and rows[2].waiters[1].priority==9)
end
assert(rejects==2 and q:claimMany(a,yx,25,function() end))
q:clear_clients()

-- A three-group chain changes two previously held sets in one operation.
assert(q:claimMany(b,{'y','z'},20))
assert(not q:claimMany(c,{'z','w'},10))
assert(q:claim(d,'w',1))
assert(q:claimMany(a,xy,30))
owners(a,a,c)
assert(q:ownsMany(c,{'w','z'}) and not q:owns(d,'w'))
q:clear_clients({[a]=true,[c]=true})
owners(nil,b,b)
assert(q:owns(d,'w'))
q:clear_clients()
assert(#warnings==1)
-- An opt-in holder can restore detached effects after a later participant fails.
local attached,trace,mode={x=true,y=true},{},'veto'
local function step(s) trace[#trace+1]=s end
local function seen(s) assert(table.concat(trace,',')==s,table.concat(trace,','));trace={} end
local adapter={
    prepare=function(keys,successors,reason)
        assert(reason=='preempted' and successors.x==c.id and keys[1]=='x')
        keys[1]='changed'
        step('px')
    end,
    release=function(keys)
        assert(keys[1]=='x' and q:owns(a,'x'))
        step('-x')
        attached.x=false
    end,
    rollback=function(keys,successors,reason)
        assert(q:ownsMany(a,keys) and successors.x==c.id and reason=='aborted')
        assert(not pcall(q.releaseMany,q,a,keys))
        attached.x=true
        step('+x')
    end,
}
local xz={'x','z'}
assert(q:claimMany(a,xz,4,adapter))
adapter.rollback=nil
assert(q:claimMany(a,xz,5))
assert(q:claim(b,'y',3,{
    prepare=function()
        step('py')
        if mode=='veto' then return false,'busy' end
    end,
    release=function()
        attached.y=false
        step('-y')
        if mode=='throw' then error('partial') end
    end,
    rollback=function()
        attached.y=true
        step('+y')
        if mode=='throw' then error('rollback failed') end
    end,
}))
held,owner,err=q:claimMany(c,xy,9)
assert(not held and owner==b.id and err:find('busy'))
seen('px,py')
mode='throw'
held,owner,err=q:claimMany(c,xy,9)
assert(not held and owner==b.id and err:find('partial') and attached.x and attached.y)
assert(#warnings==2 and warnings[2]:find('rollback failed'))
seen('px,py,-x,-y,+y,+x')
owners(a,b,a)
assert(not q:releaseMany(c,xy))
mode='ok'
assert(q:claimMany(c,xy,9))
seen('px,py,-x,-y')
owners(c,c)
assert(not attached.x and not attached.y)
assert(q:releaseMany(c,xy))
owners(a,b,a)
q:clear_clients()
seen('-x,-y')
for _,bad in ipairs{{},{release=name},{release=name,rollback=name,other=true},
    {release=name,rollback=name,prepare=0},setmetatable({},{})} do
    assert(not pcall(q.claim,q,a,'x',2,bad))
end

-- Withdrawal cannot be vetoed. A failed indirect takeover restores both
-- holders before a new plan is chosen.
assert(q:claim(d,'w',12))
assert(not q:claimMany(c,{'x','y','w'},9))
local function indirect(k,ok)
    return {release=function() step('-'..k);return ok end,rollback=function() step('+'..k) end}
end
assert(q:claim(a,'x',4,indirect('x',true)))
assert(q:claim(b,'y',3,indirect('y',false)))
assert(q:release(d,'w'))
seen('-x,-y,+y,+x')
owners(a,b)
assert(q:holder(d,'w')==nil and #warnings==3)
q:clear_clients()
print('AnvilWeave atomic resource groups, queue fallback and handoff veto tests passed')

-- Every phase, including mandatory cleanup and the error sink, must unwind
-- even when a client tries to leave the handoff half-finished.
for _,phase in ipairs{'prepare','release','rollback','detail','error'} do
    local warnings,rollbacks=0,0
    local pool=api.new(name,function()
        warnings=warnings+1
        coroutine.yield('parked reporter')
    end)
    local bad=setmetatable({},{__tostring=function() coroutine.yield('parked detail') end})
    assert(pool:claimMany(a,xy,1,{
        prepare=function()
            if phase=='prepare' then coroutine.yield('parked prepare') end
        end,
        release=function()
            if phase=='release' then coroutine.yield('parked release') end
            if phase=='error' then error(bad) end
            if phase=='detail' then return false,bad end
            return false,'declined'
        end,
        rollback=function()
            rollbacks=rollbacks+1
            if phase=='rollback' then coroutine.yield('parked rollback') end
        end,
    }))
    local t=coroutine.create(function()
        local held,owner,why=pool:claimMany(b,yz,2)
        assert(not held and owner==a.id and why)
        assert(pool:ownsMany(a,xy) and not pool:releaseMany(b,yz))
        assert(rollbacks==(phase=='prepare' and 0 or 1))
        assert(warnings==(phase=='rollback' and 1 or 0))
        assert(pool:releaseMany(a,xy))
        assert(warnings==(phase=='rollback' and 2 or 1))
        assert(pool:claimMany(c,yz,3))
    end)
    local ok,msg=coroutine.resume(t)
    assert(ok,msg)
    assert(coroutine.status(t)=='dead',phase)
end
print('PASS grouped handoff synchronous preflight, release, rollback, error detail and reporting')
