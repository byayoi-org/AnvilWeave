-- AWM1 uses opaque data only and never interprets message bodies as code.
local modules,timers,seq,now={},{},0,1700000000
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
dfhack={
    timeout=function(amount,unit,fn)
        assert(amount==4 and unit=='frames')
        seq=seq+1
        timers[seq]=fn
        return seq
    end,
    timeout_active=function(id,fn) assert(fn==nil);timers[id]=nil end,
}
local function fire()
    local id,fn=next(timers)
    assert(fn and not next(timers,id))
    timers[id]=nil
    fn()
end
local hash=reqscript('internal/anvilweave/sha256').digest
local messages=reqscript('internal/anvilweave/messages')
local n=0
local function random() n=n+1;return hash(tostring(n)) end
local function conf(name)
    return {service='test.qa',endpoint=name,fortress=hash(name),base='root'..name,
        session=random(),random=random,online=true}
end
local alice,bob,other={id='mail_test'},{id='mail_test'},{id='other'}
local a,b=conf('alice'),conf('bob')
local config={[alice]=a,[bob]=b,[other]=a}
local function context(client) return config[client],'disabled' end
local storage,fail={},false
local spool={
    now=function() return now end,
    read=function(base,channel,slot,limit)
        local bytes=storage[base..channel..slot]
        if not bytes then return false end
        if #bytes>limit then return nil,'mailbox_corrupt' end
        return bytes
    end,
    remove=function(base,channel,slot)
        storage[base..channel..slot]=nil
        return true
    end,
    put=function(base,channel,slot,bytes)
        if fail==slot or fail==true then return false end
        storage[base..channel..slot]=bytes
        return true
    end,
}
local callbacks=0
local function invoke(entry,event)
    callbacks=callbacks+1
    return pcall(entry.fn,event)
end
local function slot(client,name)
    local c=config[client]
    local channel=hash(table.concat({'AWM1',c.service,client.id,c.endpoint,c.fortress},'|'))
    return c.base..channel..name
end
local function reject(reason,out,why,detail)
    assert(not out and reason==why and type(detail)=='string',tostring(why))
end
local function start() return messages.new(context,invoke,spool) end
local sender,receiver=start(),start()
local id=random()
local body="os.exit(1)|foo"..string.char(0)..'\n'..string.char(255)
local inbox,status={},{}
a.online=false
config[alice]=nil
reject('disabled',sender:sendMessage(alice,'bob',body))
assert(not next(storage) and not next(timers))
config[alice]=a
for _,options in ipairs{false,{ttl=0},{ttl=1.5},{ttl=86401},{id='bad'},{id=id,approval=true}} do
    reject('invalid_message',sender:sendMessage(alice,'bob',body,options))
end
reject('invalid_message',sender:sendMessage(alice,'bad|actor',body))
reject('invalid_message',sender:sendMessage(alice,'bob',{}))
reject('invalid_message',sender:sendMessage(alice,'bob',string.rep('x',4097)))
local msg=sender:sendMessage(alice,'bob',body,{id=id})
assert(msg.state=='queued' and msg.id==id and msg.expires==now+300)
assert(sender:sendMessage(alice,'bob',body,{id=id}).state=='queued')
reject('message_conflict',sender:sendMessage(alice,'bob','other',{id=id}))
reject('message_conflict',sender:sendMessage(alice,'carol',body,{id=id}))
reject('message_missing',sender:messageStatus(other,id))
assert(not sender:messagePump(alice).online)
assert(not storage[slot(alice,'out')])
local cancelled=sender:sendMessage(alice,'bob',body)
assert(sender:cancelMessage(alice,cancelled.id).state=='cancelled')
local expired=sender:sendMessage(alice,'bob','expired',{ttl=1})
now=now+2
fire()
assert(sender:messageStatus(alice,expired.id).state=='expired')
local _,late=next(timers)
sender:reset()
assert(not next(timers))
late()
assert(not next(timers))

-- Reopen the same durable queue and emit once. A lost/out-of-order ACK
-- may only result in retransmission of the original envelope.
sender=start()
a.session=random()
a.online=true
assert(sender:onMessage(alice,'status',function(e) status[#status+1]=e end))
assert(sender:messageStatus(alice,id).state=='queued')
fire()
assert(status[1].state=='awaiting')
local out,ack,recv=slot(alice,'out'),slot(alice,'ack'),slot(bob,'in')
local bytes=assert(storage[out])
local prefix='AWM1|test.qa|mail_test|alice|'..a.fortress..'|bob|-|'..id..'|'
assert(bytes:sub(1,#prefix)==prefix)
reject('message_committed',sender:cancelMessage(alice,id))
storage[out]=nil
sender:reset()
sender=start()
storage[ack]='AWM1|'..random()..'|acked'
assert(sender:messagePump(alice).sent)
assert(storage[out]==bytes and not storage[ack])
storage[ack]='AWM1|'..id..'|acked'
fail=true
reject('mailbox_io',sender:messagePump(alice))
assert(storage[out]==bytes and storage[ack])
fail=false
assert(sender:messagePump(alice))
assert(sender:messageStatus(alice,id).state=='acked')
assert(not storage[out] and not storage[ack])
sender:reset()
assert(sender:messageStatus(alice,id).state=='acked')
assert(sender:messageStatus(alice,cancelled.id).state=='cancelled')
assert(sender:messageStatus(alice,expired.id).state=='expired')
assert(not next(timers))
-- Restart between committing the terminal result and removing an old slot.
sender:reset()
storage[out],storage[ack]=bytes,'AWM1|'..id..'|acked'
assert(not sender:messagePump(alice).sent)
assert(not storage[out] and not storage[ack])

local wire=bytes:gsub('|%-|','|'..b.fortress..'|')
storage[recv]=wire
assert(not receiver:messagePump(bob).received and storage[recv])
local function watch(e)
    assert(e.kind=='message' and e.from=='alice' and e.source==a.fortress)
    inbox[#inbox+1]=e
end
assert(receiver:onMessage(bob,'a',function(e) e.body='mutated' end))
assert(receiver:onMessage(bob,'b',watch))
fire()
assert(#inbox==1 and inbox[1].body==body and not storage[recv])
storage[recv]=wire
fire()
assert(#inbox==1 and not storage[recv])
receiver:reset()
receiver=start()
b.session=random()
assert(receiver:onMessage(bob,'b',watch))
storage[recv]=wire
fire()
assert(#inbox==1 and not storage[recv])
storage[recv]=wire:sub(1,-3)..'01'
reject('message_conflict',receiver:messagePump(bob))
assert(#inbox==1 and not storage[recv])
for _,bad in ipairs{wire:gsub('mail_test','other'),wire:gsub('test.qa','test.qb'),
        wire:gsub(b.fortress,a.fortress),wire:gsub('bob','alice'),wire:gsub('AWM1','AWX1'),
        wire..'|unknown',wire..'0',string.rep('x',9217)} do
    storage[recv]=bad
    reject('invalid_message',receiver:messagePump(bob))
    assert(not storage[recv] and #inbox==1)
end

-- A different fortress or service never sees old slots or old listeners.
local newer=wire:gsub(id,random())
storage[recv]=newer
local old=b
config[bob]=conf('bob')
config[bob].fortress=random()
fire()
assert(storage[recv] and #inbox==1)
assert(not next(timers))
config[bob]=old
assert(receiver:onMessage(bob,'b',watch))
assert(receiver:messagePump(bob).received)
assert(#inbox==2)
storage[recv]=wire:gsub(id,random())
local _,oldfn=next(timers)
receiver:clear(bob)
oldfn()
assert(#inbox==2 and storage[recv] and not next(timers))
now=now+301
assert(receiver:onMessage(bob,'b',watch))
fire()
assert(#inbox==2 and not storage[recv])
assert(receiver:offMessage(bob,'b'))
receiver:reset()

-- Delayed callbacks cannot reenter the same pump or fire a second listener
-- after teardown. The message remains available if no listener accepted it.
local fresh=wire:gsub(id,random()):gsub('|1700000000|1700000300|','|'..now..'|'..(now+300)..'|')
storage[recv]=fresh
local guarded=false
assert(receiver:onMessage(bob,'a',function()
    local v,why=receiver:messagePump(bob)
    guarded=not v and why=='reentrant'
    receiver:reset()
end))
assert(receiver:onMessage(bob,'b',watch))
fire()
assert(guarded and #inbox==2 and not next(timers) and storage[recv])
assert(receiver:onMessage(bob,'a',function() error('listener failure') end))
fire()
assert(storage[recv])
assert(receiver:onMessage(bob,'b',watch))
fire()
assert(#inbox==3 and not storage[recv])
receiver:reset()

-- Across channels, only one gets a turn per timer and each has its own
-- channel identity even when the local ID and remote endpoint coincide.
local queue=start()
local original_service=a.service
local shared_id=random()
assert(queue:sendMessage(alice,'bob','a',{id=shared_id}))
assert(queue:sendMessage(other,'bob','b',{id=shared_id}))
fire()
local second=slot(other,'out')
assert(storage[out] and not storage[second])
fire()
assert(storage[second] and storage[out]~=storage[second])
a.service='test.other'
reject('message_missing',queue:messageStatus(other,shared_id))
queue:reset()
a.service=original_service
for _,client in ipairs{alice,other} do
    storage[slot(client,'ack')]='AWM1|'..shared_id..'|acked'
    assert(queue:messagePump(client))
    assert(queue:messageStatus(client,shared_id).state=='acked')
end
queue:reset()
sender:reset()

-- Quotas, deterministic recovery from local write failure, and damage checks.
local ids={}
a.online=false
for i=1,16 do
    ids[i]=assert(sender:sendMessage(alice,'bob',string.rep('x',4096))).id
end
reject('queue_full',sender:sendMessage(alice,'bob','full'))
sender:reset()
sender=start()
assert(sender:messageStatus(alice,ids[16]).state=='queued')
assert(sender:cancelMessage(alice,ids[16]))
fail=true
reject('mailbox_io',sender:sendMessage(alice,'bob','failed'))
fail=false
assert(sender:sendMessage(alice,'bob','replacement'))
a.online=true
fail='out'
reject('mailbox_io',sender:messagePump(alice))
assert(sender:messageStatus(alice,ids[1]).state=='awaiting')
fail=false
assert(sender:messagePump(alice).sent)
sender:reset()
local q0=slot(alice,'q0')
storage[q0]=storage[q0]:sub(1,-2)
reject('mailbox_corrupt',start():messageStatus(alice,ids[1]))
print('PASS durable AWM1 queues, restart, duplicate/reordered ACKs, isolation, expiry, callbacks and quotas')

-- Exercise the registered public client and the real lifecycle. Reuse only
-- the in-memory mailbox and frame timer, with no external relay or item API.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local world,online='first',false
local function ready() return world~=nil end
df={global={world={frame_counter=0}}}
dfhack.onStateChange={}
dfhack.isMapLoaded,dfhack.isSiteLoaded=ready,ready
dfhack.world={isFortressMode=ready}
dfhack.persistent={getSiteData=function() end}
dfhack.printerr=error
storage,timers={},{}
modules={
    ['internal/anvilweave/host-mailbox']=spool,
    ['internal/anvilweave/host-ledger']={available=function() return false end},
    ['internal/anvilweave/host-delivery']={
        identity=function() return {world=world,site=7} end,
        supported=function() return false end},
    ['internal/anvilweave/host-relay']={
        active=function() return false end,
        connect=function(mod,fortress)
            if mod~='mail_test' then return nil,'permission_denied' end
            return {base='installation',service='test.qa',endpoint='alice',fortress=fortress,
                stamp=fortress,random=random,online=online,delivery=false}
        end},
}
local aw=reqscript('anvilweave')
assert(aw.MESSAGE_API==1)
aw.register('mail_test',{version='1.0.0'})
aw.register('blocked',{version='1.0.0'})
local m=aw.mod('mail_test')
local denied=aw.mod('blocked')
reject('permission_denied',denied:onMessage('events',watch))
reject('permission_denied',denied:offMessage('events'))
reject('permission_denied',denied:messagePump())
reject('permission_denied',denied:messageStatus(id))
reject('permission_denied',denied:cancelMessage(id))
assert(not next(storage) and not next(timers))

local changes={}
local function record(event) changes[#changes+1]=event end
assert(m:onMessage('events',record))
assert(m:offMessage('events') and m:offMessage('events')==false)
assert(m:onMessage('events',record))
local queued=assert(m:sendMessage('bob','one'))
local idle=assert(m:messagePump())
assert(not idle.online and not idle.sent and not idle.received)
assert(m:messageStatus(queued.id).state=='queued')
assert(m:cancelMessage(queued.id).state=='cancelled')
local sent=assert(m:sendMessage('bob','two'))
online=true
assert(m:messagePump().sent)
assert(#changes==1 and changes[1].kind=='status' and changes[1].id==sent.id and changes[1].state=='awaiting')
reject('message_committed',m:cancelMessage(sent.id))

local function switch(name)
    dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
    world=name
    dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
    return aw.mod('mail_test')
end
local _,delayed=next(timers)
m=switch('second')
delayed()
reject('message_missing',m:messageStatus(sent.id))
assert(m:offMessage('events')==false and not m:messagePump().sent)
assert(m:sendMessage('bob','different world',{id=sent.id}))
assert(m:messagePump().sent and #changes==1)
m=switch('first')
assert(m:offMessage('events')==false and m:messageStatus(queued.id).state=='cancelled')
assert(m:messageStatus(sent.id).state=='awaiting' and #changes==1)
print('PASS public AWM1 client, permission denial, offline cancellation, callbacks and map isolation')
