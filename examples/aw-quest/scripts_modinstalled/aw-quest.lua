-- Run aw-quest in a loaded fortress. DFHack also scans this file at the title screen.
--@ module=true
local ID = 'aw_quest'
local ok, aw = pcall(reqscript, 'anvilweave')
if not ok or type(aw) ~= 'table' or aw.API ~= 1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('aw-quest needs AnvilWeave 1.43.0 or later in 1.x. Install it and restart DFHack.')
end
---@cast aw AW.Core

aw.register(ID, {
    version='0.1.0',
    requires={anvilweave='^1.43.0'},
})
if dfhack_flags.module then return end

local ready, why = aw.check(ID)
if not ready then qerror(tostring(why)..' Run anvilweave doctor.') end
local m, reason = aw.tryMod(ID, 1)
if not m then qerror(reason or 'Load a fortress first.') end
---@cast m AW.Client
if aw.DELIVERY_API~=1 then qerror('Delivery API 1 is unavailable.') end
local action,op,arg,target,extra=...
local usage='Usage: aw-quest [stock | identity | inspect ID | reserve OP ID TARGET | cancel OP | status OP]'

local function refusal(code,why)
    print(ID..' refused '..tostring(code)..' '..tostring(why))
    return nil,code,why
end

local function item_id(raw)
    if type(raw)=='string' and raw:match('^%d+$') then raw=math.tointeger(raw) end
    if math.type(raw)~='integer' or raw<0 then qerror(usage) end
    return raw
end

if not action or action=='stock' and not op then
    local report,code,why=m:deliveryStock()
    if not report then return refusal(code,why) end
    -- Suggest one candidate. Never reserve it until the user requests it.
    for _,item in ipairs(report.items) do
        if item.eligible then
            print(('Quest: iron bar %d is a candidate'):format(item.id))
            return report
        end
    end
    print('Quest: no eligible iron bar')
    return report
elseif action=='identity' and not op then
    local info,code,why=aw.fortressIdentity()
    if not info then return refusal(code,why) end
    print(info.id)
    return info
elseif action=='inspect' and not arg then
    local checked,code,why=m:inspectDelivery(item_id(op))
    if not checked then return refusal(code,why) end
    print(('%d  %s  %s'):format(checked.id,checked.manifest.type,checked.manifest.material))
    return checked
end

local result,code,why
if action=='reserve' and target and not extra then
    result,code,why=m:reserveItem(op,item_id(arg),target)
elseif action=='cancel' and op and not arg then
    result,code,why=m:cancelDelivery(op)
elseif action=='status' and op and not arg then
    result,code,why=m:deliveryStatus(op)
else
    qerror(usage)
end
if not result then return refusal(code,why) end
print(ID..' '..op..' '..result.state)
return result
