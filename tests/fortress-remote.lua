-- Two independent silent portable test installations. No log transport.
local guard,phase,requested,wire=...
local function normalize(path) return path:gsub('\\','/'):gsub('/+$','') end
local root=normalize(dfhack.getDFPath())
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root:lower():match('^d:/appdataaa/temp/aw%-x145%-[a-f0-9]+%-r[12]%-[ab]$'))
assert(root==normalize(dfhack.filesystem.getBaseDir()) and df.global.init.media.flag.SOUND_OFF)
local save=normalize(dfhack.getSavePath())
local side=save==root..'/save/QA_A' and 'A' or save==root..'/save/QA_B' and 'B'
assert(side and (not requested or side==requested))
local h=reqscript('internal/anvilweave/host-delivery')
local identity=assert(h.identity())
assert(identity.site==(side=='A' and 1538 or 1598) and h.supported() and h.material())
local function floor()
    for _,u in ipairs(dfhack.units.getCitizens(true)) do
        local p=u.pos
        for r=0,12 do
            for dy=-r,r do
                for dx=-r,r do
                    if math.max(math.abs(dx),math.abs(dy))==r then
                        local pos={x=p.x+dx,y=p.y+dy,z=p.z}
                        if h.destination(pos) then return pos end
                    end
                end
            end
        end
    end
    error('No eligible delivery tile near the QA citizens')
end

local aw=reqscript('anvilweave')
assert(aw.VERSION=='1.45.0' and aw.API==1 and aw.REMOTE_API==1)
local function must(value,reason) assert(value,reason);return value end
local m=aw.mod('relay_parcel')
local pkg=reqscript('relay-parcel')
local inbox=aw.mod('relay_inbox')
local cap=m:relayStatus()
assert(cap.trusted and cap.mode=='test' and cap.writable and cap.endpoint==side,cap.reason)
assert(not inbox:relayStatus().remote and not inbox:remoteStatus())
local function stock(n)
    local inv=must(m:deliveryStock(true))
    assert(inv.total==n,tostring(inv.total))
    return inv.items
end
local function op()
    local list=must(m:remoteStatus())
    assert(#list==1)
    return list[1].id
end
local output
if phase=='dispatch' then
    assert(side=='A')
    local id=must(m:checkRemote(wire)).id
    local item
    for _,r in ipairs(stock(10)) do if r.eligible then item=r.id;break end end
    local r=must(m:bindRemote(wire,assert(item)))
    assert(r.state=='reserved' and #r.operation<=96)
    assert(m:bindRemote(wire,item).operation==r.operation)
    assert(not m:dispatchItem(r.operation) and not m:cancelDelivery(r.operation))
    assert(must(m:dispatchRemote(id)).state=='debited')
    assert(must(m:dispatchRemote(id)).state=='debited')
    assert(not m:remoteRequest(id,'debit') and not m:cancelRemote(id))
    assert(select(2,m:verifyRemote(id))=='save_required')
    stock(9)
elseif phase=='debit' then
    assert(side=='A')
    local id=op()
    assert(must(m:verifyRemote(id)).state=='released')
    output=must(m:remoteRequest(id,'debit'))
    stock(9)
elseif phase=='approve' then
    assert(side=='B')
    local pos=floor()
    assert(not m:importRemote(wire:sub(1,-2)..(wire:sub(-1)=='0' and '1' or '0')))
    assert(not inbox:importRemote(wire))
    local id=must(m:checkRemote(wire,pos)).id
    assert(#must(m:remoteStatus())==0)
    assert(must(m:importRemote(wire)).state=='granted')
    assert(must(m:importRemote(wire)).state=='granted')
    assert(not m:receiveRemote({},wire))
    output=must(pkg.approve(m,id,pos))
    stock(0)
elseif phase=='receive' then
    assert(side=='B')
    local id=op()
    local r=must(pkg.receive(m,wire))
    assert(r.state=='credited' and not pkg.receive(m,wire))
    assert(not m:remoteRequest(id,'receipt') and select(2,m:verifyRemote(id))=='save_required')
    stock(1)
elseif phase=='receipt' then
    assert(side=='B')
    local id=op()
    assert(must(m:verifyRemote(id)).state=='complete')
    output=must(m:remoteRequest(id,'receipt'))
    stock(1)
elseif phase=='confirm' then
    assert(side=='A')
    assert(must(m:importRemote(wire)).state=='confirmed')
    assert(must(m:importRemote(wire)).state=='confirmed')
    stock(9)
elseif phase=='audit' then
    local id=op()
    local r=must(m:remoteStatus(id))
    assert(r.state==(side=='A' and 'confirmed' or 'complete') and not r.notice,r.reason)
    assert(not m:receiveRemote({},wire))
    if side=='A' then assert(must(m:dispatchRemote(id)).state=='confirmed')
    else assert(not m:approveRemote(id,floor())) end
    stock(side=='A' and 9 or 1)
    output=must(m:remoteRequest(id,'query'))
else error('unknown QA phase') end
print('PASS AWX1',side,phase,op(),m:deliveryStock().total)
if output then print('OUTPUT',output) end
