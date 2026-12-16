-- Run stock-board in a loaded fortress. Orchard is optional.
--@ module=true
local ID = 'stock_board'
local ok, aw = pcall(reqscript, 'anvilweave')
if not ok or type(aw) ~= 'table' or aw.API ~= 1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('stock-board requires AnvilWeave 1.30.0 or later in 1.x.')
end
---@cast aw AW.Core

if dfhack_flags.module then
    aw.register(ID, {
        version='1.0.0',
        requires={anvilweave='^1.30.0'},
        optional={orchard='^2.0.0'},
        lifecycle=aw.LIFECYCLE_API==1 and {
            start=function(m)
                local updates=0
                m:watch('updates', updates)
                if aw.INTEROP_API ~= 1 then return end
                m:onShared('orchard', 'target', 'display', function(e)
                    updates=updates+1
                    m:watch('updates', updates)
                    if e.available and type(e.value)=='number' then
                        m:watch('target', e.value)
                    else
                        m:unwatch('target')
                    end
                end, '^1.0.0')
            end,
        } or nil,
    })
    return
end

local m, why = aw.tryMod(ID, 1)
if not m then qerror(why or 'Load a fortress and run anvilweave doctor.') end
local action, extra = ...
if extra or (action and action ~= 'status') then qerror('Usage: stock-board [status]') end
local drinks, stacks = m:cachedCountItems{type='DRINK'}
print(('Drinks: %d servings in %d stacks.'):format(drinks, stacks))
if aw.INTEROP_API ~= 1 then return end
local found, stock = m:readShared('orchard', 'stock', '^1.0.0')
if found and type(stock)=='table' and type(stock.apples)=='number' then
    print(('Orchard sample: %s apples.'):format(stock.apples))
end
local available, target = m:readShared('orchard', 'target', '^1.0.0')
if available then print('Harvest target: '..tostring(target)) end
