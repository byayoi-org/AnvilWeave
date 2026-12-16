-- Run orchard [target N] in a loaded fortress.
--@ module=true
local ID = 'orchard'
local ok, aw = pcall(reqscript, 'anvilweave')
if not ok or type(aw) ~= 'table' or aw.API ~= 1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('orchard requires AnvilWeave 1.42.0 or later in 1.x.')
end
---@cast aw AW.Core

if dfhack_flags.module then
    aw.register(ID, {
        version='2.0.0',
        requires={anvilweave='^1.42.0'},
        config={target={default=20, min=0, max=1000000, integer=true}},
        lifecycle=aw.LIFECYCLE_API==1 and {
            start=function(m)
                m:shareConfig('target', '1.0.0')
                m:shareData('stock', {apples=12}, '1.0.0')
            end,
        } or nil,
    })
    return
end

local m, why = aw.tryMod(ID, 1)
if not m then qerror(why or 'Load a fortress and run anvilweave doctor.') end
local action, raw, extra = ...
local usage = 'Usage: orchard [status | target N] (0 to 1000000)'
if action == 'target' then
    local n = raw and raw:match('^%d+$') and math.tointeger(raw)
    if not n or n > 1000000 or extra then qerror(usage) end
    m:configure{target=n}
elseif raw or (action and action ~= 'status') then
    qerror(usage)
end
print(('Orchard sample: 12 apples. Harvest target: %d.'):format(m:config('target')))
