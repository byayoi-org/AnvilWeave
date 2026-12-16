-- Use the unmodified AW Silk Road 0.1.1 offline host fixture in the staging tree.
-- The legacy warehouse and quest commands expose reservation, not dispatch.
-- The harness exercises the rest of the unchanged public AW client contract.
local h=dofile('tests/host.lua')
local aw=h.aw
assert(aw.API==1 and aw.DELIVERY_API==1)
local first=assert(os.getenv('AW_FIRST_EXAMPLE'))
assert(first=='aw-depot' or first=='aw-quest')
local second=first=='aw-depot' and 'aw-quest' or 'aw-depot'
local function client(name) return aw.mod((name:gsub('-','_'))) end
local function command(name,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,print=function() end},{__index=_G})
    return assert(loadfile('mod/'..name..'/scripts_modinstalled/'..name..'.lua','t',env))(...)
end
local function rejected(expected,value,why)
    assert(value==nil and why==expected,'expected '..expected..', got '..tostring(why))
end
for _,name in ipairs{first,second} do
    command(name)
    assert(aw.check((name:gsub('-','_')),'0.1.0'))
end
local function offline(m)
    if aw.VERSION=='1.43.0' or aw.VERSION=='1.44.0' then return end
    assert(aw.REMOTE_API==1 and aw.MESSAGE_API==1)
    local status=m:relayStatus()
    assert(status.messaging==false and status.remote==false and status.trusted==false and status.online==false)
    assert(status.reason=='offline' or status.reason=='unsupported_host',tostring(status.reason))
end
local function transfer(from,to,name,peer)
    h.enter(to)
    local target=command(name,'identity')
    assert(target.writable and h.count()==0)
    h.enter(from)
    offline(client(name))
    local stock=command(name,'stock')
    assert(stock.total==1 and stock.available==1)
    local id=tostring(stock.items[1].id)
    local op='AR0001'
    assert(command(name,'inspect',id).manifest.objects==1)
    assert(command(name,'reserve','withdraw',id,target.id).soft)
    rejected('reserved',command(peer,'reserve','collision',id,target.id))
    assert(command(name,'cancel','withdraw').state=='cancelled')
    assert(command(name,'reserve',op,id,target.id).soft)
    h.enter(from)
    assert(command(name,'status',op).state=='reserved')
    local m=client(name)
    assert(m:dispatchItem(op).state=='debited' and h.count()==0)
    rejected('save_required',m:verifyDelivery(op))
    h.enter(from)
    local r=assert(client(name):verifyDelivery(op))
    assert(r.state=='released' and r.ticket and h.count()==0)
    h.enter(to)
    local pos={x=5,y=6,z=1}
    rejected('invalid_ticket',client(peer):approveDelivery(r.ticket,pos))
    m=client(name)
    local approved=assert(m:approveDelivery(r.ticket,pos))
    assert(m:receiveDelivery(approved).state=='credited' and h.count()==1)
    assert(m:receiveDelivery(approved).state=='credited' and h.count()==1)
    rejected('save_required',m:verifyDelivery(op))
    h.enter(to)
    m=client(name)
    rejected('approval_required',m:receiveDelivery(approved))
    assert(m:verifyDelivery(op).state=='complete' and h.count()==1)
    assert(m:receiveDelivery(assert(m:approveDelivery(r.ticket,pos))).state=='complete' and h.count()==1)
    h.enter(from)
    assert(command(name,'status',op).state=='released' and h.count()==0)
end
transfer('A','B',first,second)
transfer('B','A',second,first)
h.enter('A')
assert(h.count()==1)
h.leave()
h.release='53.17-r999'
h.enter('A')
local info=assert(aw.fortressIdentity())
assert(not info.writable)
offline(client(first))
rejected('unsupported_host',command(first,'reserve','future','10',('a'):rep(64)))
rejected('unsupported_host',client(second):dispatchItem('AR0001'))
rejected('unsupported_host',client(second):checkReceipt({format=1,type='BAR',material='INORGANIC:IRON',
    objects=1,units=1,dimension=150,quality=0,wear=0},{x=5,y=6,z=1}))
assert(h.count()==1)
h.leave()
print('PASS '..aw.VERSION..' offline '..first..' then '..second..', two local transfers, same ID, replay, unknown host')
