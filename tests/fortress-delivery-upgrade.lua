-- Read back the verified AW 1.43 delivered-A/B pair and its copied witness.
local guard,phase,side=...
local function norm(s) return (s:gsub('\\','/'):gsub('/+$','')) end
local root=norm(dfhack.getDFPath())
assert(guard=='test-copy' and (side=='A' or side=='B') and dfhack.isSiteLoaded())
assert(df.global.pause_state and df.global.init.media.flag.SOUND_OFF)
assert(root==norm(dfhack.filesystem.getBaseDir()) and norm(dfhack.getSavePath())==root..'/save/QA_'..side)
local aw=reqscript('anvilweave')
assert(aw.VERSION=='1.44.0' and phase=='audit' and aw.DELIVERY_API==1)
assert(aw.check('aw_depot') and aw.check('aw_quest'))
local who=assert(aw.fortressIdentity())
assert(who.writable and who.site==(side=='A' and 1538 or 1598))
local m=aw.mod('aw_depot')
local op='qa-one-v1'
local expected=side=='A' and 'released' or 'complete'
local n=side=='A' and 9 or 1
local record=dfhack.persistent.getSiteDataString('anvilweave.delivery/v1')
assert(record and m:deliveryStatus(op).state==expected)
local stock=assert(m:deliveryStock())
assert(stock.total==n)
for i=1,3 do
    local result=assert(m:verifyDelivery(op))
    assert(result.state==expected)
    if side=='A' then
        assert(m:dispatchItem(op).state=='released')
    else
        assert(stock.items[1].id==result.item_id)
    end
    assert(m:deliveryStock().total==n)
end
assert(record==dfhack.persistent.getSiteDataString('anvilweave.delivery/v1'))
print('PASS 1.43 -> 1.44 iron',side,expected,n,'x3, site record unchanged')
