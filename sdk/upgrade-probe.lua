-- Example for Orchard 2.0.0. Keep probes outside the frozen mod ZIP.
local aw, ctx = ...
if ctx.phase~='loaded' then return end
assert(ctx.stage~='fresh','Use -CarrySaves')
local orchard = aw.mod('orchard')
local a = ctx.order=='forward' and 31 or 41
local b = ctx.order=='forward' and 17 or 27
local function expect(n)
    local actual = orchard:config('target')
    assert(actual==n, ('%s %s site %s #%d: expected target %d, got %s'):format(
        ctx.stage, ctx.order, ctx.site, ctx.index, n, tostring(actual)))
end
if ctx.stage=='baseline' then
    expect(ctx.index==3 and a or 20)
    if ctx.index<3 then orchard:configure{target=ctx.site=='A' and a or b} end
    expect(ctx.site=='A' and a or b)
elseif ctx.stage=='restart' or ctx.stage=='downgrade' then
    expect(ctx.site=='A' and a+1 or b)
    return true,ctx.stage
else
    assert(ctx.stage=='candidate')
    -- Assert before any write. Neither a default nor a swapped order should pass.
    expect(({a,b,a+1})[ctx.index])
    if ctx.index==1 then
        orchard:configure{target=a+1}
        expect(a+1)
    end
end
return true
