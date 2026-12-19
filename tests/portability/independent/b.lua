-- External probe for the AW SDK test-clients harness. CC BY-NC-SA 4.0.
-- Codex AI trial. The SDK supplies two empty fortresses and a fresh process per order.
local aw, ctx = ...
if ctx.phase ~= 'loaded' then return end

local expectedSites = {'A', 'B', 'A'}
assert(ctx.site == expectedSites[ctx.index], 'unexpected site order')
local board = aw.mod('tap_ledger')
local hasOrchard = aw.check('orchard', '^2.0.0')
if ctx.order == 'reverse' then assert(hasOrchard, 'expected Orchard in reverse run') end
local orchard = hasOrchard and aw.mod('orchard')
local function verify(reserve, harvest)
    local ok, data, version = board:readShared('tap_ledger', 'snapshot', '^1.0.0')
    assert(ok, tostring(data))
    assert(version == '1.0.0', 'unexpected snapshot version')
    assert(data.drinks == 0 and data.stacks == 0, 'expected empty SDK inventory')
    assert(data.reserve == reserve and data.needed == reserve, 'incorrect local shortage')
    assert(data.harvest == harvest, 'unexpected Orchard value: '..tostring(data.harvest))
    local localStatus = reserve == 0 and 'reserve met' or ('brew %d more'):format(reserve)
    local target = harvest == false and 'Orchard target unavailable (local reserve only)'
        or ('Orchard harvest target %d'):format(harvest)
    local expected = ('Drinks 0 in 0 stacks | reserve %d | %s | %s'):format(reserve, localStatus, target)
    assert(data.summary == expected, 'unexpected report: '..tostring(data.summary))
    print(('tap_ledger %s #%d %s'):format(ctx.site, ctx.index, data.summary))
end

local beginning = ctx.index == 3 and 36 or 24
local expected = hasOrchard and (ctx.index == 3 and 43 or 20) or false
verify(beginning, expected)
if ctx.index == 1 then
    board:configure{reserve=36}
    verify(36, expected)
    if orchard then
        orchard:configure{target=43}
        verify(36, 43)
    end
elseif ctx.index == 2 then
    board:configure{reserve=0}
    verify(0, expected)
    if orchard then
        orchard:configure{target=0}
        verify(0, 0)
        orchard:unshare('target')
        verify(0, false)
        orchard:shareConfig('target', '1.0.0')
        verify(0, 0)
    end
end
