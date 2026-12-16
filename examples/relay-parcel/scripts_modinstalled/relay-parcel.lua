-- Parcel demonstration. No item operation runs on registration or on message arrival.
--@ module=true
local ID = 'relay_parcel'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or type(aw)~='table' or aw.API~=1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('relay-parcel requires AnvilWeave 1.45.0 or later in 1.x.')
end
---@cast aw AW.Core

if dfhack_flags.module then
    local approval
    aw.register(ID, {
        version='1.0.0',
        requires={anvilweave='^1.45.0'},
        lifecycle={start=function() approval=nil end,stop=function() approval=nil end},
    })

    -- Keep the handle only in memory. AW checks the exact client and session.
    function approve(m,id,pos)
        approval=nil
        local handle,code,why=m:approveRemote(id,pos)
        if not handle then return nil,code,why end
        approval={client=m,handle=handle}
        return m:remoteRequest(id,'claim')
    end
    function receive(m,permit)
        local a=approval
        approval=nil
        if not a or a.client~=m then return nil,'approval_required','Confirm a local tile first.' end
        return m:receiveRemote(a.handle,permit)
    end
    return
end

local m,why=aw.tryMod(ID,1)
if not m then qerror(why or 'Load a fortress and run anvilweave doctor.') end
if aw.REMOTE_API~=1 then qerror('Remote delivery API 1 is unavailable.') end
local function checked(value,code,detail)
    if not value then qerror(tostring(code)..' '..tostring(detail)) end
    return value
end
local function natural(raw)
    if type(raw)=='string' and raw:match('^%d+$') then return math.tointeger(raw) end
end
local action,id,arg,y,z,confirm,extra=...
local usage='relay-parcel [status [ID] | stock | bind ORDER ITEM | dispatch ID confirm | cancel ID | verify ID | request ID debit|receipt|query|freeze | check WIRE | import WIRE | approve ID X Y Z confirm | receive PERMIT confirm | freeze ID confirm]'
if extra then qerror(usage) end
if not action or action=='status' and not id then
    local s=checked(m:relayStatus())
    print(('Remote %s / online %s / %s'):format(tostring(s.remote),tostring(s.online),s.reason or 'ready'))
    return
elseif action=='stock' and not id then
    local stock=checked(m:deliveryStock(true))
    print(('Exportable bars %d / %d'):format(stock.available,stock.total))
    for _,r in ipairs(stock.items) do
        if r.eligible then print('Eligible local item '..r.id) end
    end
    return
elseif not id then qerror(usage) end

local result
if action=='approve' and confirm=='confirm' and natural(arg) and natural(y) and natural(z) then
    local pos={x=natural(arg),y=natural(y),z=natural(z)}
    print(checked(reqscript('relay-parcel').approve(m,id,pos)))
    return
elseif y then qerror(usage)
elseif action=='request' and (arg=='debit' or arg=='receipt' or arg=='query' or arg=='freeze') then
    print(checked(m:remoteRequest(id,arg)))
    return
elseif action=='bind' and natural(arg) then result=checked(m:bindRemote(id,natural(arg)))
elseif action=='dispatch' and arg=='confirm' then result=checked(m:dispatchRemote(id))
elseif action=='receive' and arg=='confirm' then result=checked(reqscript('relay-parcel').receive(m,id))
elseif action=='freeze' and arg=='confirm' then result=checked(m:freezeRemote(id))
elseif arg then qerror(usage)
elseif action=='cancel' then result=checked(m:cancelRemote(id))
elseif action=='verify' then result=checked(m:verifyRemote(id))
elseif action=='check' then result=checked(m:checkRemote(id))
elseif action=='import' then result=checked(m:importRemote(id))
elseif action=='status' then result=checked(m:remoteStatus(id))
else qerror(usage) end
print(('Parcel %s / %s'):format(result.id or '-',result.state or 'validated'))
return result
