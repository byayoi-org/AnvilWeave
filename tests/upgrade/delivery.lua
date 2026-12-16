-- Capture each handoff boundary on the frozen core. Use only in-memory
-- items, site records and journal bytes, with no game or filesystem adapter.
local boot,baseline,target,copy=...
if boot(baseline).aw.DELIVERY_API~=1 then return end
local op,pos='iron-1',{x=7,y=1,z=2}
local function load_site(dir,sim,side,warning)
    local save=sim[side]
    local h=boot(dir,{ledger={
        available=function() return true end,
        read=function() return sim.log end,
        append=function(line) sim.log=sim.log..line;return true end,
    },delivery={
        supported=function() return true end,
        identity=function() return {world=side,site=7} end,
        material=function() return true end,
        destination=function() return true end,
        inspect=function(id)
            if not save.items[id] then return nil,'missing' end
            return {id=id,pos=copy(save.items[id]),fingerprint=side..'-'..id}
        end,
        remove=function(id)
            sim.removes=sim.removes+1
            save.items[id]=nil
            if sim.interrupt then error('lost removal result') end
            return true
        end,
        create=function(dest)
            sim.creates=sim.creates+1
            save.items[92]=copy(dest)
            if sim.interrupt then error('lost creation result') end
            return 92
        end,
    }})
    h.aw.register('depot',{version='1.0.0',requires={anvilweave='^1.43.0'}})
    h.enter(save.records)
    if warning then
        assert(#h.errors==1 and h.errors[1]:find(warning,1,true),table.concat(h.errors,'\n'))
        h.errors={}
    end
    return h,h.aw.mod('depot',1)
end

local function receive(m,sim)
    local handle=assert(m:approveDelivery(sim.ticket,pos))
    return m:receiveDelivery(handle)
end
local stages={
    function(dir,sim)
        local h,m=load_site(dir,sim,'alpha')
        assert(m:deliveryStatus(op).state=='reserved')
        local sent=assert(m:dispatchItem(op))
        assert(sent.state=='debited' and not sent.ticket)
        h.leave()
    end,
    function(dir,sim)
        local h,m=load_site(dir,sim,'alpha')
        assert(m:deliveryStatus(op).state=='debited')
        sim.ticket=copy(assert(m:verifyDelivery(op).ticket))
        assert(sim.ticket.manifest.material=='INORGANIC:IRON' and sim.ticket.manifest.units==1)
        h.leave()
    end,
    function(dir,sim)
        local h,m=load_site(dir,sim,'beta')
        assert(receive(m,sim).state=='credited')
        h.leave()
    end,
    function(dir,sim)
        local h,m=load_site(dir,sim,'beta')
        assert(m:deliveryStatus(op).state=='credited' and m:verifyDelivery(op).state=='complete')
        h.leave()
    end,
}

local function replay(dir,sim)
    local log=sim.log
    local a,sender=load_site(dir,sim,'alpha')
    assert(sender:dispatchItem(op).state=='released' and a.writes==0)
    a.leave()
    local b,receiver=load_site(dir,sim,'beta')
    assert(receive(receiver,sim).state=='complete' and b.writes==0)
    b.leave()
    assert(sim.log==log and sim.removes==1 and sim.creates==1)
    assert(not next(sim.alpha.items) and sim.beta.items[92].x==pos.x)
end

local old={alpha={records={},items={[4]={x=4,y=1,z=2}}},beta={records={},items={}},
    log='',removes=0,creates=0}
local b=load_site(baseline,old,'beta')
local destination=b.aw.fortressIdentity().id
b.leave()
local a,m=load_site(baseline,old,'alpha')
assert(a.aw.fortressIdentity().id~=destination)
assert(m:reserveItem(op,4,destination).state=='reserved')
a.leave()
local snapshots={copy(old)}
for i,step in ipairs(stages) do
    step(baseline,old)
    snapshots[i+1]=copy(old)
end
for index,image in ipairs(snapshots) do
    local sim=copy(image)
    for i=index,#stages do stages[i](target,sim) end
    replay(target,sim)
    replay(baseline,sim)
end

-- Old host lost the result of a physical mutation. Never repeat either
-- effect just because a new core now owns the same operation.
local function interrupted(image,side)
    local sim=copy(image)
    local h,client=load_site(baseline,sim,side)
    sim.interrupt=true
    if side=='alpha' then assert(not client:dispatchItem(op))
    else assert(not receive(client,sim)) end
    h.leave()
    sim.interrupt=false
    assert(sim.removes==1 and sim.creates==(side=='beta' and 1 or 0))
    local log,creates=sim.log,sim.creates
    h,client=load_site(target,sim,side,'uncertain')
    local result,reason=client:verifyDelivery(op)
    assert(not result and reason=='uncertain')
    if side=='alpha' then result,reason=client:dispatchItem(op)
    else result,reason=client:approveDelivery(sim.ticket,pos) end
    assert(not result and reason=='uncertain')
    assert(h.writes==0 and sim.log==log and sim.removes==1 and sim.creates==creates)
    h.leave()
end
interrupted(snapshots[1],'alpha')
interrupted(snapshots[3],'beta')

-- The save rolled back, while the independent journal did not.
local fork=copy(old)
fork.alpha=copy(snapshots[1].alpha)
local h,client=load_site(target,fork,'alpha','rollback')
local result,reason=client:dispatchItem(op)
assert(not result and reason=='frozen' and h.writes==0)
h.leave()
h,client=load_site(target,fork,'beta','frozen')
result,reason=client:approveDelivery(fork.ticket,pos)
assert(not result and reason=='frozen' and h.writes==0 and fork.removes==1 and fork.creates==1)
h.leave()
print('PASS in-memory iron handoff at 5 upgrade boundaries, one removal and creation, 2 interrupted effects, rollback freeze')
