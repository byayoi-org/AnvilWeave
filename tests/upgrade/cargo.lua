-- Use the original core to write each AWX2 boundary before changing versions.
-- The test host supplies separate in-memory installation logs and save images.
local boot,baseline,target,copy=...
if boot(baseline).aw.CARGO_API~=1 then return end
local body='2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
local digest='6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da'
local now,seq,signed=1800000000,0,{}
local function random()
    seq=seq+1
    return ('%064x'):format(seq)
end
local id,tiles=random(),{}
local A={name='A',site={},items={},effects=0,log=''}
local B={name='B',site={},items={},effects=0,log=''}
for i=1,5 do
    tiles[i]={x=i+10,y=1,z=2}
    A.items[i]={pos=tiles[i],material=i<=2 and 'INORGANIC:COPPER' or 'INORGANIC:IRON'}
end
local function start(dir,save)
    local h=boot(dir,{
        time={after=function() return {} end,cancel=function() return true end},
        relay={clock=function() return now end,active=function() return false end,
            connect=function(mod,fortress)
                return {base=save.name,endpoint=save.name,service='test.local',kid='key',mode='test',
                    delivery=true,public=('a'):rep(64),fortress=fortress,stamp=mod..'/'..fortress,
                    online=true,random=random,verify=function(_,text,sig) return signed[sig]==text end,
                    read=function() return '' end,append=function() error('AWX1 write') end,
                    cargo=function()
                        return {base=save.name..'/dfhack-config',read=function() return save.log end,
                            append=function(old,block)
                                assert(old==save.log)
                                save.log=old..block
                                return true
                            end}
                    end}
            end},
        delivery={identity=function() return {world=save.name,site=7} end,
            supported=function() return true end,material=function() return true end,
            destination=function() return true end,
            inspect=function(key,_,token)
                local item=save.items[key]
                if not item or item.material~=token then return nil,'missing' end
                return {id=key,pos=copy(item.pos),fingerprint=token..key}
            end,
            absent=function(key) return not save.items[key] end,
            remove=function(key,export,token)
                assert(save.name=='A' and export and save.items[key].material==token)
                save.items[key]=nil
                save.effects=save.effects+1
                return true
            end,
            create=function(pos,token)
                assert(save.name=='B')
                save.effects=save.effects+1
                local key=90+save.effects
                save.items[key]={pos=copy(pos),material=token}
                return key
            end},
    })
    h.aw.register('depot',{version='1.0.0',requires={anvilweave='^1.47.0'}})
    h.enter(save.site)
    return h,h.aw.mod('depot',1)
end
local a,source=start(baseline,A)
local b,sink=start(baseline,B)
local from,to=source:relayStatus().fortress,sink:relayStatus().fortress
local function issue(m,kind,nonce)
    local state=({order='reserved',grant='released',permit='claimed'})[kind]
    local text=table.concat({'AWX2',kind,'test.local','key','depot',id,'forward','A',from,
        'B',to,digest,state,now,now+(kind=='permit' and 15 or 300),m:relayStatus().session,nonce or random()},'|')
    local sig=random()..random()
    signed[sig]=text
    return text..'|'..sig
end
local order=issue(source,'order')
assert(source:bindRemoteCargo(order,body,{1,2,3,4,5}).state=='reserved')
local reserved=copy(A)
assert(source:dispatchRemote(id).state=='debited')
a.leave()
local grant=issue(sink,'grant')
assert(sink:importRemoteCargo(grant,body).state=='granted')
local handle=assert(sink:approveRemote(id,tiles))
local nonce=assert(sink:remoteRequest(id,'claim'):match('|([^|]+)|%-$'))
local permit=issue(sink,'permit',nonce)
local offered=copy(B)
assert(sink:receiveRemote(handle,permit).state=='credited')
b.leave()

-- Neither a reservation nor a local approval authorizes a new game session.
local cancelled=copy(reserved)
a,source=start(target,cancelled)
assert(source:remoteStatus(id).state=='reserved')
assert(select(2,source:dispatchRemote(id))=='wrong_binding')
assert(source:cancelRemote(id).state=='cancelled' and cancelled.effects==0)
a.leave()
b,sink=start(target,offered)
assert(sink:remoteStatus(id).state=='granted')
assert(select(2,sink:receiveRemote(handle,permit))=='approval_required')
assert(offered.effects==0 and b.writes==0)
b.leave()

for _,save in ipairs{A,B} do
    local send=save==A
    local final=send and 'released' or 'complete'
    local proof=send and 'debit' or 'receipt'
    local h,m=start(target,save)
    local row=assert(m:remoteStatus(id))
    assert(row.protocol=='AWX2' and row.manifest.body==body and row.manifest.digest==digest)
    assert(row.state==(send and 'debited' or 'credited') and row.processed==5)
    assert(row.lines[1].processed==2 and row.lines[2].processed==3)
    assert(m:verifyRemote(id).state==final)
    assert(m:remoteRequest(id,proof):match('^AWX2|'..proof..'|'))
    h.leave()
    local bytes=save.log
    for _,dir in ipairs{baseline,target} do
        h,m=start(dir,save)
        assert(m:remoteStatus(id).state==final)
        if send then assert(m:dispatchRemote(id).state==final)
        else
            assert(m:importRemoteCargo(grant,body).state==final)
            assert(not m:approveRemote(id,tiles))
        end
        assert(save.log==bytes and save.effects==5 and h.writes==0)
        h.leave()
    end

    -- Restore only the older map, retaining the upgraded installation log.
    local previous=copy(send and reserved or offered)
    previous.log=bytes
    h,m=start(target,previous)
    row=assert(m:remoteStatus(id))
    assert(row.state=='frozen' and row.mismatch==5 and row.lines[1].mismatch==2 and row.lines[2].mismatch==3)
    assert(not m:remoteRequest(id,proof) and previous.effects==0)
    h.leave()
end
print('PASS AWX2 3 iron + 2 copper upgrade, stale session refusal, old reader replay and rollback on both sides')
