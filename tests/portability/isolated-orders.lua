-- Each direction and process starts with clean local files. Only the two
-- simulated sites for this order should carry over from the earlier core.
local aw, ctx = ...
if ctx.phase ~= 'loaded' then return end
if ctx.index == 1 then
    local path = 'client-local-cache.txt'
    local previous = io.open(path, 'rb')
    if previous then
        local source = previous:read('*a')
        previous:close()
        error('Local file leaked from '..source..' into '..ctx.stage..'/'..ctx.order)
    end
    local file = assert(io.open(path, 'wb'))
    assert(file:write(ctx.stage, '/', ctx.order))
    assert(file:close())
end

local orchard = aw.mod('orchard')
local value = (ctx.order == 'forward' and 30 or 40) + (ctx.site == 'A' and 1 or 2)
if ctx.stage == 'baseline' and ctx.index < 3 then
    assert(orchard:config('target') == 20)
    orchard:configure{target=value}
end
assert(orchard:config('target') == (ctx.stage == 'fresh' and 20 or value))
return true
