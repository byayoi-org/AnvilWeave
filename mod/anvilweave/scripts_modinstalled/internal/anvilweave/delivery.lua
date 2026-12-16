--@ module=true
-- Single-object handoff. Site data and the out-of-save witness cannot commit
-- together; never infer completion from a timeout, a missing item or a manifest.
local registry=reqscript('internal/anvilweave/registry')
local site=reqscript('internal/anvilweave/host-site')
local storage=reqscript('internal/anvilweave/storage')
local ledger=reqscript('internal/anvilweave/delivery-ledger')
local hash=reqscript('internal/anvilweave/sha256').digest
local copy=reqscript('internal/anvilweave/bus').copy_message
local path='anvilweave.delivery/v1'
local Transfer={}
Transfer.__index=Transfer
local messages={
    no_fortress='Load a fortress before using delivery.',
    unsupported_host='This host has not been verified for item delivery.',
    identity_unavailable='A stable world and fortress identity is required.',
    material_unavailable='The exact local material INORGANIC:IRON could not be verified.',
    unsupported_item='Only a plain, unworn, undecorated, single iron bar is supported.',
    invalid_manifest='Unexpected manifest fields or unsupported attributes.',
    invalid_format='Use delivery manifest format 1.',
    invalid_quantity='One object, one stack unit and 150 material units are required.',
    invalid_destination='Choose a valid, available local ground tile.',
    missing='Item is no longer present.',busy='Item is assigned to a job or in use.',
    forbidden='Item is forbidden.',held='Item is carried.',contained='Item is in a container.',
    owned='Item is owned.',embargo='Export is restricted by a mandate.',
    ineligible='The item is not eligible for delivery.',moved='Item moved since it was reserved.',
    changed='Item identity or attributes changed since reservation.',
    reserved='Item is soft-reserved by another operation.',
    invalid_operation='Use a short, stable operation ID within your registered mod.',
    invalid_target='Choose a different verified fortress ID.',
    invalid_request='Invalid item ID, export option or request.',
    not_registered='Register the mod before making a transfer.',
    operation_conflict='That operation already has different participants or contents.',
    not_found='No matching local operation.',cancelled='The reservation was cancelled.',
    committed='Only an uncommitted reservation can be cancelled.',
    not_released='The source must save, reload and verify the deduction before receipt.',
    approval_required='Approve this exact delivery and tile locally in the current session.',
    invalid_ticket='The ticket is invalid or is for another mod or fortress.',
    save_required='Save and reload this fortress before verifying physical results.',
    uncertain='An intent has no proven result. Stop and reconcile the saves and local log.',
    rollback='This fortress disagrees with the independent delivery log. Further transfer is blocked.',
    frozen='A conflicting save was observed. Reconcile both saves and the local log before continuing.',
    corrupt_record='Invalid delivery record. The original record was preserved.',
    write_failed='The site record could not be written and read back. Inspect before continuing.',
    ledger_io='The independent delivery log could not be reliably read or written.',
    ledger_changed='The delivery log changed. Use one game process per installation.',
    ledger_corrupt='The delivery log is damaged or incomplete. Do not replay deliveries.',
    ledger_full='Local delivery log capacity reached. Preserve the log for review.',
    unverified='The physical result could not be verified. Manual review is required.',
    creator_unavailable='A suitable local creator is unavailable.',
    create_failed='Item creation failed. Do not automatically retry.',
    remove_failed='Item removal failed. Do not automatically retry.',
    host_error='Host check failed. No automatic retry is allowed.',
    reentrant='A delivery is already running, or a storage callback is active.',
}
local function stop(code)
    error({reason=code},0)
end
local function need(value,code)
    if not value then stop(code or 'host_error') end
    return value
end
local function plain(t)
    return type(t)=='table' and getmetatable(t)==nil
end
local function shape(t,fields)
    if not plain(t) then return false end
    for k in pairs(t) do if not fields[k] then return false end end
    return true
end
local function token(s)
    return type(s)=='string' and #s<=96 and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')
end
local function number(v)
    if type(v)=='number' and v>=0 and v<=2147483647 then return math.tointeger(v) end
end
local function tile(t)
    need(shape(t,{x=true,y=true,z=true}) and number(t.x) and number(t.y) and number(t.z),'invalid_destination')
    return {x=number(t.x),y=number(t.y),z=number(t.z)}
end
local function coord(t) return ('%d,%d,%d'):format(t.x,t.y,t.z) end
local function manifest()
    return {format=1,type='BAR',material='INORGANIC:IRON',objects=1,units=1,dimension=150,quality=0,wear=0}
end
local function validate(m)
    need(plain(m) and m.format==1,'invalid_format')
    need(m.material=='INORGANIC:IRON','material_unavailable')
    need(m.objects==1 and m.units==1 and m.dimension==150,'invalid_quantity')
    local fields=manifest()
    for k,v in pairs(fields) do need(m[k]==v,'invalid_manifest') end
    for k in pairs(m) do need(fields[k]~=nil,'invalid_manifest') end
end
local function host() return reqscript('internal/anvilweave/host-delivery') end
local function identity(self)
    need(self.ready() and site.loaded(),'no_fortress')
    local raw=need(host().identity())
    need(plain(raw) and type(raw.world)=='string' and #raw.world>0 and number(raw.site),'identity_unavailable')
    local world=hash('aw.world/1/'..raw.world)
    local id=hash(('aw.fortress/1/%s/%d'):format(world,raw.site))
    return {id=id,world=world,site=number(raw.site),writable=host().supported()==true}
end
local function session(self)
    local who=identity(self)
    need(who.writable,'unsupported_host')
    return who.id
end
local function operation(owner,op)
    need(token(owner) and token(op),'invalid_operation')
    return hash('aw.handoff/1/'..owner..'/'..op)
end
local function stamp(id,mark,t)
    return hash(('%d/%s/%s'):format(id,mark,coord(t)))
end
local function proof(row)
    return hash(table.concat({'1/BAR/INORGANIC:IRON/1/1/150/0/0',row.key,row.source,row.target,
        row.export and 'export' or 'local',stamp(row.item,row.mark,row.pos)},'/'))
end
local function actual(id,export)
    need(number(id) and (export==nil or type(export)=='boolean'),'invalid_request')
    local info=need(host().inspect(number(id),export==true))
    need(info.id==id and type(info.fingerprint)=='string' and #info.fingerprint>0,'unverified')
    return {id=number(id),pos=tile(info.pos),mark=hash(info.fingerprint)}
end

local source_states={reserved=true,cancelled=true,debit_pending=true,debited=true}
local target_states={credit_pending=true,credited=true}
local function validate_record(record,here)
    assert(plain(record) and record.version==1 and record.fortress==here and plain(record.rows))
    local held={}
    for k,r in pairs(record.rows) do
        assert(plain(r) and operation(r.owner,r.operation)==k and r.key==k and ledger.digest(r.source)
            and ledger.digest(r.target) and r.source~=r.target and ledger.digest(r.proof))
        r.pos=tile(r.pos)
        if r.source==here then
            assert(source_states[r.state] and type(r.export)=='boolean' and number(r.item)
                and ledger.digest(r.mark) and r.proof==proof(r))
            r.item=number(r.item)
            if r.state=='reserved' or r.state=='debit_pending' then
                assert(not held[r.item])
                held[r.item]=k
            end
        else
            assert(r.target==here and target_states[r.state])
            if r.state=='credited' then
                assert(number(r.item) and ledger.digest(r.mark))
                r.item=number(r.item)
            end
        end
    end
    return held
end
local function journal(here)
    local ok,record=pcall(site.read,path)
    need(ok,'corrupt_record')
    if record==nil then return {version=1,fortress=here,rows={} },{} end
    -- Detach even on hosts that cache the deserialized site object.
    local valid,rows,held=pcall(function()
        local data={}
        for k,v in pairs(record) do if k~='rows' then data[k]=v end end
        data.rows={}
        for k,v in pairs(record.rows) do data.rows[k]=copy(v) end
        return data,validate_record(data,here)
    end)
    need(valid,'corrupt_record')
    return rows,held
end
local function stock_holds(here,held,except)
    local extra=need(reqscript('internal/anvilweave/cargo-ledger').holds(here))
    for id,delivery in pairs(extra) do
        if delivery~=except then held[id]=delivery end
    end
    return held
end
function Transfer:cargo_holds(except)
    local ok,rows=pcall(function()
        local here=session(self)
        local _,held=journal(here)
        return stock_holds(here,held,except)
    end)
    if ok then return rows end
    return nil,type(rows)=='table' and rows.reason or 'corrupt_record'
end
local function write(self,data,r)
    storage.writable()
    need(data.fortress==session(self),'identity_unavailable')
    data.rows[r.key]=r
    local ok,result=pcall(site.write,path,data)
    need(ok and result~=false,'write_failed')
    local saved=journal(data.fortress).rows[r.key]
    need(saved and saved.state==r.state and saved.proof==r.proof and saved.item==r.item
        and saved.mark==r.mark and coord(saved.pos)==coord(r.pos),'write_failed')
    self.dirty[r.key]=true
end
local function loadlog() return need(ledger.load_log()) end
local function move(log,r,state,dest,receipt)
    return need(ledger.advance(log,r,state,dest,receipt))
end

-- A local intent is never evidence of a physical result. A matching result
-- saved before a log append failed can be verified without repeating the effect.
local function conflict(here,r,e)
    if not e then
        if r and r.state~='reserved' and r.state~='cancelled' then return 'rollback' end
        return
    end
    if e.source~=here and e.target~=here then return 'operation_conflict' end
    if e.state=='frozen' then return 'frozen' end
    if r and (e.source~=r.source or e.target~=r.target or e.proof~=r.proof) then return 'rollback' end
    if e.source==here then
        if e.state=='debit_pending' and (not r or r.state~='debited') then return 'uncertain' end
        if not r or r.state~='debited' then return 'rollback' end
    elseif e.state=='debit_pending' or e.state=='debited' or e.state=='released' then
        if r then return 'rollback' end
    else
        if e.state=='credit_pending' and (not r or r.state~='credited') then return 'uncertain' end
        if not r or r.state~='credited' or e.destination~=hash(coord(r.pos)) then return 'rollback' end
        if e.state~='credit_pending' and e.receipt~=stamp(r.item,r.mark,r.pos) then return 'rollback' end
    end
end

local function context(self,owner,op,mutate)
    local here=session(self)
    local key=operation(owner,op)
    local data,held=journal(here)
    local log=loadlog()
    local r,e=data.rows[key],log.rows[key]
    -- Remote reservations share the stock index but are never local tickets.
    if r and (r.remote==true)~=(self.remote==true) then stop('operation_conflict') end
    local reason=conflict(here,r,e)
    if reason then
        if reason=='rollback' and e and mutate then move(log,e,'frozen') end
        stop(reason)
    end
    if mutate then
        -- A new operation number must not bypass evidence of a rolled-back save.
        for k,entry in pairs(log.rows) do
            if k~=key and (here==entry.source or here==entry.target) then
                local fault=conflict(here,data.rows[k],entry)
                if fault=='rollback' then move(log,entry,'frozen'); stop(fault) end
                if fault=='frozen' or fault=='uncertain' then stop(fault) end
            end
        end
        for k,row in pairs(data.rows) do
            if not log.rows[k] and conflict(here,row,nil) then stop('rollback') end
        end
    end
    return here,key,data,held,log,r,e
end

local function ticket(r)
    return {owner=r.owner,operation=r.operation,source=r.source,target=r.target,manifest=manifest()}
end
local function result(here,r,e)
    need(r,'not_found')
    local sending=here==r.source
    local res={role=sending and 'source' or 'target',operation=r.operation,source=r.source,target=r.target,
        manifest=manifest(),item_id=r.item,state=r.state,soft=r.state=='reserved'}
    if r.state=='debited' and e and e.state~='debit_pending' and e.state~='debited' then
        res.state='released'
        if not r.remote then res.ticket=ticket(r) end
    elseif r.state=='credited' and e and e.state=='complete' then res.state='complete' end
    return res
end
local methods={}
function methods.inspectDelivery(self,client,id,export)
    local here=session(self)
    local _,held=journal(here)
    stock_holds(here,held)
    local item=actual(id,export)
    need(not held[id],'reserved')
    return {id=item.id,pos=item.pos,manifest=manifest()}
end

function methods.deliveryStock(self,client,export)
    need(export==nil or type(export)=='boolean','invalid_request')
    local here=session(self)
    need(host().material())
    local _,held=journal(here)
    stock_holds(here,held)
    local ids=need(host().bars())
    table.sort(ids)
    local out={total=#ids,available=0,items={}}
    for i,id in ipairs(ids) do
        need(number(id) and id~=ids[i-1],'unverified')
        local item,reason=host().inspect(id,export==true)
        if item and held[id] then item,reason=nil,'reserved' end
        local row={id=id,eligible=not not item}
        if item then out.available=out.available+1
        else
            row.reason=reason or 'unverified'
            row.explanation=messages[row.reason] or messages.unverified
        end
        out.items[i]=row
    end
    return out
end

function methods.checkReceipt(self,client,m,pos)
    validate(m)
    session(self)
    local dest=tile(pos)
    need(host().material())
    need(host().destination(dest))
    return {manifest=manifest(),pos=dest}
end

function methods.reserveItem(self,client,op,id,target,export)
    need(number(id) and (export==nil or type(export)=='boolean'),'invalid_request')
    local here,key,data,held,log,r,e=context(self,client.id,op,true)
    need(ledger.digest(target) and target~=here,'invalid_target')
    if r then
        need(r.source==here and r.item==id and r.target==target and r.export==(export==true),'operation_conflict')
        return result(here,r,e)
    end
    need(not e,'operation_conflict')
    stock_holds(here,held)
    need(not held[id],'reserved')
    local item=actual(id,export)
    r={owner=client.id,operation=op,source=here,target=target,key=key,export=export==true,remote=self.remote,
        item=item.id,mark=item.mark,pos=item.pos,state='reserved'}
    r.proof=proof(r)
    write(self,data,r)
    return result(here,r)
end

function methods.cancelDelivery(self,client,op)
    local here,_,data,_,_,r=context(self,client.id,op,true)
    need(r,'not_found')
    if r.state=='cancelled' then return result(here,r) end
    need(r.state=='reserved','committed')
    r.state='cancelled'
    write(self,data,r)
    return result(here,r)
end

local function recheck(r)
    local item=actual(r.item,r.export)
    need(coord(item.pos)==coord(r.pos),'moved')
    need(item.mark==r.mark,'changed')
end
local function absent(id)
    local item,why=host().inspect(id,false)
    return not item and why=='missing'
end
local function dispatch(self,client,op,valid)
    local here,key,data,_,log,r,e=context(self,client.id,op,true)
    need(r,'not_found')
    need(r.source==here,'operation_conflict')
    if r.state=='debited' then return result(here,r,e) end
    need(r.state=='reserved','cancelled')
    recheck(r)
    if valid then need(valid(),'expired') end
    r.state='debit_pending'
    log=move(log,r,r.state)
    write(self,data,r)
    recheck(r)
    -- The AWX1 deadline may pass during durable writes. Never remove on
    -- expired authority; leave any existing intent for manual review.
    if valid then need(valid(),'expired') end
    need(host().remove(r.item,r.export))
    need(absent(r.item),'unverified')
    r.state='debited'
    write(self,data,r)
    log=move(log,r,r.state)
    return result(here,r,log.rows[key])
end

function methods.dispatchItem(self,client,op)
    return dispatch(self,client,op)
end

function methods.deliveryStatus(self,client,op)
    local here,_,_,_,_,r,e=context(self,client.id,op,false)
    return result(here,r,e)
end

function methods.verifyDelivery(self,client,op)
    local here,key,_,_,log,r,e=context(self,client.id,op,true)
    need(r,'not_found')
    need(e,'not_released')
    need(not self.dirty[key],'save_required')
    if here==r.source then
        if e.state=='debited' or e.state=='debit_pending' then
            if not absent(r.item) then move(log,r,'frozen');stop('unverified') end
            if e.state=='debit_pending' then log=move(log,r,'debited') end
            log=move(log,r,'released')
        end
    elseif e.state~='complete' then
        local ok,item=pcall(actual,r.item,false)
        if not ok or item.mark~=r.mark or coord(item.pos)~=coord(r.pos) then
            move(log,r,'frozen')
            stop('unverified')
        end
        if e.state=='credit_pending' then log=move(log,r,'credited',nil,stamp(r.item,r.mark,r.pos)) end
        log=move(log,r,'complete')
    end
    return result(here,r,log.rows[key])
end

local function receive_context(self,client,t,pos,mutate)
    need(shape(t,{owner=true,operation=true,source=true,target=true,manifest=true})
        and t.owner==client.id and ledger.digest(t.source) and ledger.digest(t.target),'invalid_ticket')
    validate(t.manifest)
    local dest=tile(pos)
    local here,key,data,_,log,r,e=context(self,client.id,t.operation,mutate)
    need(t.target==here and t.source~=here,'invalid_ticket')
    need(e,'not_released')
    need(e.source==t.source and e.target==t.target,'operation_conflict')
    if r then
        need(coord(dest)==coord(r.pos),'operation_conflict')
    else
        need(e.state=='released','not_released')
        methods.checkReceipt(self,client,t.manifest,dest)
    end
    return here,key,data,log,r,e,dest
end
function methods.approveDelivery(self,client,t,pos)
    local _,_,_,_,_,_,dest=receive_context(self,client,t,pos,false)
    -- A serialized ticket or copied handle is never itself a creation capability.
    local handle={}
    self.approvals[handle]={client=client,ticket=copy(t),pos=dest}
    return handle
end
function methods.receiveDelivery(self,client,handle)
    local a=self.approvals[handle]
    need(a and a.client==client,'approval_required')
    local here,key,data,log,r,e,dest=receive_context(self,client,a.ticket,a.pos,true)
    if r then return result(here,r,e) end
    r={key=key,owner=client.id,operation=a.ticket.operation,source=e.source,target=here,
        proof=e.proof,state='credit_pending',pos=dest}
    log=move(log,r,r.state,hash(coord(dest)))
    write(self,data,r)
    need(host().material())
    need(host().destination(dest))
    local id=need(host().create(dest))
    local made=actual(id,false)
    need(coord(made.pos)==coord(dest),'unverified')
    r.item,r.mark,r.state=made.id,made.mark,'credited'
    write(self,data,r)
    log=move(log,r,r.state,nil,stamp(r.item,r.mark,dest))
    return result(here,r,log.rows[key])
end

local function protect(fn,...)
    local ok,out=pcall(fn,...)
    if ok then return out end
    local reason=type(out)=='table' and out.reason or 'host_error'
    return nil,reason,messages[reason] or messages.host_error
end

local changing={reserveItem=true,cancelDelivery=true,dispatchItem=true,
    receiveDelivery=true,verifyDelivery=true,approveDelivery=true}
for method,fn in pairs(methods) do
    Transfer[method]=function(self,client,...)
        if self.busy or (changing[method] and not pcall(storage.writable)) then
            return nil,'reentrant',messages.reentrant
        end
        if changing[method] and not registry.check(client.id) then
            return nil,'not_registered',messages.not_registered
        end
        self.busy=true
        local result,reason,explanation=protect(fn,self,client,...)
        self.busy=false
        return result,reason,explanation
    end
end

-- Private bridge. The destination is a domain-separated route digest that
-- cannot be presented to approveDelivery in a local fortress.
local function preflight(self,client,op)
    local _,_,_,_,log,r=context(self,client.id,op,true)
    need(r and r.remote and r.state=='reserved','operation_conflict')
    need(#log.bytes+4096<=8*1024*1024,'ledger_full')
    recheck(r)
    return true
end
function Transfer:outbound(client,method,...)
    if self.busy or not pcall(storage.writable) then return nil,'reentrant' end
    if not registry.check(client.id) then return nil,'not_registered' end
    self.busy,self.remote=true,true
    local fn=method=='preflight' and preflight or method=='dispatchItem' and dispatch or methods[method]
    local result,reason,detail=protect(fn,self,client,...)
    self.busy,self.remote=false,nil
    return result,reason,detail
end

function Transfer:identity() return protect(identity,self) end
function Transfer:clear(client)
    for h,a in pairs(self.approvals) do
        if a.client==client then self.approvals[h]=nil end
    end
end
function Transfer:reset()
    self.dirty={}
    self.approvals=setmetatable({},{__mode='k'})
end

-- Do not replay on load. Inspect only installations that already have a witness.
-- A visible disagreement must also stop a later claim in another fortress.
local function reconcile(self)
    local log=loadlog()
    if not next(log.rows) then return end
    local here=session(self)
    local ok,data=pcall(journal,here)
    for k,e in pairs(log.rows) do
        if e.source==here or e.target==here then
            local why
            if ok then why=conflict(here,data.rows[k],e)
            else why='corrupt_record' end
            -- An unreadable save could be an older fork. Never leave an
            -- unclaimed release redeemable after observing that divergence.
            if (why=='rollback' or why=='corrupt_record') and e.state~='frozen' then
                log=move(log,e,'frozen')
            end
            if why then dfhack.printerr('[AnvilWeave] Delivery '..k:sub(1,12)..' / '..why..'. Run anvilweave delivery') end
        end
    end
end
function Transfer:loaded()
    -- Isolate unavailable hosts and broken media from other AW modules.
    if not reqscript('internal/anvilweave/host-ledger').available() then return end
    local _,reason=protect(reconcile,self)
    if reason then dfhack.printerr('[AnvilWeave] Delivery check: '..reason..'. Run anvilweave delivery') end
end

local function lines(self,owner,op)
    local who=identity(self)
    local out={'Fortress '..who.id..' / site '..who.site..(who.writable and ' / soft reservations' or ' / read only')}
    local data=journal(who.id)
    local log=loadlog()
    local keys={}
    for k,r in pairs(data.rows) do
        if (not owner or r.owner==owner) and (not op or r.operation==op) then
            keys[#keys+1]=k
        end
    end
    table.sort(keys)
    for _,k in ipairs(keys) do
        local r,e=data.rows[k],log.rows[k]
        local why=conflict(who.id,r,e)
        local label=why or result(who.id,r,e).state
        local detail=why and messages[why] or ((label=='debited' or label=='credited') and messages.save_required or '')
        out[#out+1]=r.owner..'/'..r.operation..'  '..label..'  '..detail
    end
    for k,e in pairs(log.rows) do
        if not data.rows[k] and (who.id==e.source or who.id==e.target) then
            local why=conflict(who.id,nil,e)
            if why and (not op or operation(owner,op)==k) then
                out[#out+1]=k:sub(1,12)..'  '..why..'  '..messages[why]
            end
        end
    end
    if #out==1 then out[2]='No local deliveries.' end
    return out
end
function Transfer:lines(owner,op)
    local rows,code,message=protect(lines,self,owner,op)
    return rows or {code..'  '..message}
end
function new(ready)
    local self=setmetatable({ready=ready},Transfer)
    self:reset()
    return self
end
