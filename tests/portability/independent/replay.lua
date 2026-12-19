-- Community API regression. Both trial archives stay byte-for-byte unchanged.
local aw, ctx = ...
if ctx.phase~='loaded' then return end
local quota, ledger = aw.mod('hearth_quota'), aw.mod('tap_ledger')
local provider = aw.check('orchard') and aw.mod('orchard')
local offset = ctx.order=='forward' and 0 or 100
local a, b = {35+offset,36+offset,43+offset}, {12+offset,0,0}
local changed = {38+offset,39+offset,46+offset}
local function verify(t)
    assert(quota:config('minimum')==t[1], 'lost minimum')
    assert(ledger:config('reserve')==t[2], 'lost reserve')
    local ok, data = ledger:readShared('tap_ledger','snapshot','^1.0.0')
    assert(ok and data.reserve==t[2] and data.needed==t[2], 'stale snapshot')
    assert(data.harvest==(provider and t[3] or false), 'stale optional provider')
    if provider then assert(provider:config('target')==t[3], 'lost provider target') end
end
local function write(t)
    quota:configure{minimum=t[1]}
    ledger:configure{reserve=t[2]}
    if provider then provider:configure{target=t[3]} end
    verify(t)
end
if ctx.stage=='baseline' then
    if ctx.index==3 then verify(a)
    else
        verify{20,24,20}
        write(ctx.site=='A' and a or b)
    end
elseif ctx.stage=='restart' or ctx.stage=='downgrade' then
    verify(ctx.site=='A' and changed or b)
else
    assert(ctx.stage=='candidate')
    verify(({a,b,changed})[ctx.index])
    if ctx.index==1 then write(changed) end
end
print(('verified %s %s %s #%d provider=%s'):format(
    ctx.stage,ctx.order,ctx.site,ctx.index,tostring(provider~=nil)))
return true,ctx.stage
