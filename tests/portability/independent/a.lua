-- Hearth Quota regression probe by Codex (AI trial).
-- Adapted from the AnvilWeave SDK CLIENT-TEST.md example by 月之神社同人社区.
-- CC BY-NC-SA 4.0 https://creativecommons.org/licenses/by-nc-sa/4.0/
-- Added site/order, write-back and live debug assertions. Keep outside the mod ZIP.
local aw, ctx = ...
if ctx.phase ~= 'loaded' then return end
local id = 'hearth_quota'
local site = ({'A', 'B', 'A'})[ctx.index]
local before = ({20, 20, 35})[ctx.index]
local after = ({35, 12, 35})[ctx.index]
assert(ctx.site == site, 'unexpected site sequence')
local m = aw.mod(id)
assert(m:config('minimum') == before, 'wrong setting at load '..ctx.index)
local watch = {}
for _, row in ipairs(aw.debugSnapshot(id, {kind='watch'}).entries) do
    if row.key and watch[row.key] == nil then watch[row.key] = row.value end
end
local count = #m:cachedCitizenIds()
assert(tonumber(watch.citizens) == count, 'wrong citizen sample')
assert(tonumber(watch.minimum) == before, 'wrong threshold sample')
assert(tonumber(watch.balance) == count - before, 'wrong balance')
if ctx.index < 3 then m:configure{minimum=after} end
assert(m:config('minimum') == after, 'setting did not persist in this session')
print(('hearth_quota %s %d/%s citizens=%d minimum=%d balance=%d saved=%d'):format(
    ctx.order, ctx.index, site, count, before, count - before, after))
