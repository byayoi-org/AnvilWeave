--@ module=true
local ID = 'cargo_stock'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or aw.CARGO_API~=1 then
    if dfhack_flags.module then return end
    qerror('Requires AnvilWeave 1.47.x or later in 1.x')
end
aw.register(ID, {
    version='1.0.0',
    requires={anvilweave='^1.47.0'},
})
if dfhack_flags.module then return end
local stock=assert(aw.mod('cargo_stock'):cargoStock())
for _,row in ipairs(stock.lines) do print(row.type,row.material,row.available,row.total,row.reason or '') end
