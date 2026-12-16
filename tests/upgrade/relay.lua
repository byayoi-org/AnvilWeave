-- Preserve the receiver's AWX1 journal, its site stamp and an in-flight
-- AWM1 message. Only the frozen core writes the initial bytes. The adapters
-- below stand in for one installation, never a live game or service.
local boot,baseline,target,copy=...
if boot(baseline).aw.REMOTE_API~=1 then return end
local now,seq=1800000000,0
local function clock() return now end
local function random()
    seq=seq+1
    return ('%064x'):format(seq)
end
local id,mid=random(),random()
local pos={x=7,y=1,z=2}
local signatures={}
local function issue(m,kind,nonce)
    local c=m:relayStatus()
    local permit=kind=='permit'
    local body=table.concat({'AWX1',kind,'test.local','key','depot',id,'forward','A',
        ('b'):rep(64),'B',c.fortress,'252d828f7711d507f684245a69fe96c4c21f10760e5f4096cd7f0f1288858b82',
        permit and 'claimed' or 'released',now,now+(permit and 15 or 300),c.session,nonce or random()},'|')
    local sig=random()..random()
    signatures[sig]=body
    return body..'|'..sig
end
local function start(dir,image)
    local slots=image.slots
    local h=boot(dir,{
        time={after=function() return {} end,cancel=function() return true end},
        mailbox={now=clock,
            read=function(_,_,slot) return slots[slot] or false end,
            put=function(_,_,slot,bytes) slots[slot]=bytes;return true end,
            remove=function(_,_,slot) slots[slot]=nil;return true end},
        relay={clock=clock,active=function() return false end,
            connect=function(mod,fortress)
                assert(mod=='depot')
                return {base='B',endpoint='B',service='test.local',kid='key',mode='test',
                    delivery=true,public=('a'):rep(64),fortress=fortress,stamp=mod..'/'..fortress,
                    online=true,random=random,verify=function(_,body,sig) return signatures[sig]==body end,
                    read=function() return image.log end,
                    append=function(previous,line)
                        assert(previous==image.log)
                        image.log=previous..line
                        return true
                    end}
            end},
        delivery={identity=function() return {world='B',site=7} end,
            supported=function() return true end,material=function() return true end,
            destination=function() return true end,
            create=function(tile)
                image.creates=image.creates+1
                image.item={id=91,pos=copy(tile),fingerprint='bar'}
                return image.item.id
            end,
            inspect=function() return copy(image.item) end},
    })
    h.aw.register('depot',{version='1.0.0',requires={anvilweave='^1.45.0'}})
    h.enter(image.site)
    return h,h.aw.mod('depot',1)
end

local image={site={},slots={},log='',creates=0}
local h,m=start(baseline,image)
local grant=issue(m,'grant')
local original=assert(m:importRemote(grant))
assert(original.state=='granted')
local handle=assert(m:approveRemote(id,pos))
local nonce=assert(m:remoteRequest(id,'claim'):match('|([^|]+)|%-$'))
local permit=issue(m,'permit',nonce)
assert(m:sendMessage('A','hello',{id=mid}).state=='queued')
assert(m:messagePump().sent and image.slots.out)
local pending=copy(image)
assert(m:receiveRemote(handle,permit).state=='credited')
h.leave()

-- Upgrade a separate snapshot taken before receipt. It must survive without
-- accepting the previous session's approval or reissuing the item.
local pending_log=pending.log
h,m=start(target,pending)
assert(m:remoteStatus(id).state=='granted')
local ok,reason=m:receiveRemote(handle,permit)
assert(not ok and reason=='approval_required')
assert(pending.log==pending_log and pending.creates==0 and h.writes==0)
h.leave()

-- Upgrade after receipt but before verification and ACK. Reconcile the
-- saved item once and recover a missing transport slot byte for byte.
local out=image.slots.out
image.slots.out=nil
h,m=start(target,image)
assert(m:remoteStatus(id).state=='credited')
assert(m:verifyRemote(id).state=='complete')
assert(m:remoteRequest(id,'receipt'):match('^AWX1|receipt|'))
assert(m:messageStatus(mid).state=='awaiting')
assert(m:messagePump().sent and image.slots.out==out)
image.slots.ack='AWM1|'..mid..'|acked'
assert(m:messagePump() and m:messageStatus(mid).state=='acked')
assert(not image.slots.out and not image.slots.ack)
h.leave()

local log=image.log
for _,dir in ipairs{target,baseline} do
    h,m=start(dir,image)
    local row=assert(m:importRemote(grant))
    assert(row.state=='complete' and row.operation==original.operation)
    assert(not m:approveRemote(id,pos))
    assert(m:sendMessage('A','hello',{id=mid}).state=='acked')
    assert(not m:messagePump().sent and not image.slots.out)
    assert(image.log==log and image.creates==1 and h.writes==0)
    h.leave()
end
print('PASS AWX1 upgrade before and after receipt, stale approval refused, AWM1 retry and ACK, old reader replay')
