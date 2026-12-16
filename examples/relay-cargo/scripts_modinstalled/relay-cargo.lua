-- Public API only. Invoke each step explicitly in the appropriate local UI.
--@ module=true
local ID = 'relay_cargo'
local ok,aw=pcall(reqscript,'anvilweave')
if not ok or aw.CARGO_API~=1 then
    if dfhack_flags.module then return end
    qerror('Requires AnvilWeave 1.47.x or later in 1.x')
end
aw.register(ID, {
    version='1.0.0',
    requires={anvilweave='^1.47.0'},
})

function plan(m)
    return m:planCargo({{type='BAR',material='INORGANIC:IRON',objects=3},
                        {type='BAR',material='INORGANIC:COPPER',objects=2}})
end
function preflight(m,offer,body,positions)
    return m:preflightCargo(offer,body,positions)
end
function reserve(m,order,p)
    assert(p.ok,'Insufficient eligible stock')
    return m:bindRemoteCargo(order,p.manifest.body,p.selection)
end
function send_confirmed(m,delivery)
    return m:dispatchRemote(delivery)
end
function evidence_after_reload(m,delivery)
    local r,why,msg,detail=m:verifyRemote(delivery)
    if not r then return nil,why,msg,detail end
    return m:remoteRequest(delivery,r.role=='source' and 'debit' or 'receipt')
end
function import(m,wire,body)
    return m:importRemoteCargo(wire,body)
end
function approve_confirmed(m,delivery,positions)
    local handle,why,msg,detail=m:approveRemote(delivery,positions)
    if not handle then return nil,why,msg,detail end
    local claim,c,e,d=m:remoteRequest(delivery,'claim')
    if not claim then return nil,c,e,d end
    return claim,handle
end
function receive(m,handle,permit)
    return m:receiveRemote(handle,permit)
end
if dfhack_flags.module then return end
local m=aw.mod(ID)
local p=assert(plan(m))
print(p.manifest.body)
print(p.manifest.digest)
for _,r in ipairs(p.lines) do print(r.material,r.available,r.missing) end
