--@ module=true
-- Independent source and target witnesses. Network callbacks never run item
-- effects. A service grant allows review; only a fresh, session-bound permit
-- can commit the approved local position.
local wire=reqscript('internal/anvilweave/wire')
local ledger=reqscript('internal/anvilweave/remote-ledger')
local hash=reqscript('internal/anvilweave/sha256').digest
local host=reqscript('internal/anvilweave/host-relay')
local site=reqscript('internal/anvilweave/host-site')
local storage=reqscript('internal/anvilweave/storage')
local registry=reqscript('internal/anvilweave/registry')
local items=reqscript('internal/anvilweave/host-delivery')
local copy=reqscript('internal/anvilweave/bus').copy_message
local timer=reqscript('internal/anvilweave/host-time')
local mailbox=reqscript('internal/anvilweave/host-mailbox')
local cargo=reqscript('internal/anvilweave/cargo')
local batch=reqscript('internal/anvilweave/cargo-ledger')
local effects=reqscript('internal/anvilweave/cargo-effects')
local Remote={}
Remote.__index=Remote
local function fail(code,detail) error({code or 'host_error',detail},0) end
local function need(v,code,detail,extra)
    if not v then fail(code,extra or detail) end
    return v
end
local function binding(cfg,r)
    return (r.source==cfg.fortress and r.sender==cfg.endpoint and 'source')
        or (r.target==cfg.fortress and r.recipient==cfg.endpoint and 'target')
end
local function owns(x,r)
    return r.service==x.cfg.service and r.mod==x.client.id and binding(x.cfg,r)==r.role
end
local function trust(c) return hash(c.mode..'|'..c.kid..'|'..c.public) end
local function clear_session(self,client)
    self.sessions[client]=nil
    for handle,a in pairs(self.handles) do
        if a.client==client then self.handles[handle]=nil end
    end
end
function Remote:context(client)
    if not registry.check(client.id) then return nil,'not_registered' end
    local who,code=self.local_tx:identity()
    if not who then return nil,code end
    local ok,cfg,why=pcall(host.connect,client.id,who.id)
    if not ok or not cfg then
        clear_session(self,client)
        return nil,ok and why or 'adapter_missing'
    end
    local s=self.sessions[client]
    if not s or s.stamp~=cfg.stamp or s.fortress~=who.id then
        clear_session(self,client)
        s={stamp=cfg.stamp,fortress=who.id,session=cfg.random(),claims={}}
        self.sessions[client]=s
    end
    -- An observed disconnect invalidates every outstanding local decision.
    -- Preserve ordinary inbox subscriptions; a later claim gets a fresh nonce.
    if not cfg.online and next(s.claims) then
        for handle,a in pairs(self.handles) do
            if a.client==client then self.handles[handle]=nil end
        end
        s.claims={}
    end
    cfg.session,cfg.writable=s.session,who.writable
    return cfg
end
function Remote:relayStatus(client)
    local who=self.local_tx:identity()
    local c,code=self:context(client)
    local out={messaging=c~=nil,remote=false,trusted=c~=nil,online=false,reason=code,
        writable=who and who.writable or false,fortress=who and who.id}
    if c then
        out.mode,out.online,out.session,out.service,out.endpoint=c.mode,c.online,c.session,c.service,c.endpoint
        if not c.delivery then out.reason='permission_denied'
        elseif not c.writable then out.reason='unsupported_host'
        else
            local log,err=ledger.load(c)
            if not log then out.reason=err
            elseif not c.online then out.reason='offline'
            else out.remote=true end
        end
    end
    return out
end
local next_step={
    reserved='Confirm dispatch or cancel.',debit_pending='Check save and log before continuing.',
    debited='Save, reload and verify debit.',released='Send debit evidence. Await a signed confirmation.',
    granted='Confirm a tile and request a unique claim.',credit_pending='Reconcile local creation.',
    credited='Save, reload and verify receipt.',complete='Send the receipt. Do not create again.',
    confirmed='Settled at source.',frozen='Send freeze notification and reconcile manually.',
    cancelled='Cancelled before debit.'}
local function result(r)
    local out={id=r.delivery,operation=wire.mapping(r),state=r.state,role=r.role,
        reason=r.reason~='none' and r.reason or nil,notice=r.state=='frozen' and r.ack=='no',
        conflict=r.denied~='none' and r.denied or nil,
        retryable=r.state=='complete' or r.state=='released' or r.state=='frozen',
        next=next_step[r.state]}
    if r.cargo then return effects.describe(out,r) end
    return out
end
local function persist(x,r,state)
    r.state=state or r.state
    need(ledger.append(x.cfg,x.log,r))
end
local function source(x,r,method,...)
    return x.self.local_tx:outbound(x.client,method,wire.mapping(r),...)
end
-- A save restored from before a cancellation can still contain this hold.
-- Only release matching, known-untouched source reservations.
local function release_unused(x,r)
    if r.role~='source' then return end
    -- The terminal state is already durable. If the site cannot write
    -- now, retain the hold and retry on a later audit. Local cleanup must
    -- never block freeze notices or their acknowledgements for either protocol.
    if r.cargo then
        if r.done==0 and r.pending==0 and batch.owns(r) then batch.reserve(r,true) end
    elseif r.state=='cancelled' or r.reason=='frozen' then
        -- AWX1 holds live in the single-item journal. Even a restored
        -- reservation is ineligible for cleanup if its witness has an intent.
        local s=source(x,r,'deliveryStatus')
        if s and s.state=='reserved' and s.target==hash('remote-target/'..wire.route(r))
            and hash(wire.route(r)..'/'..s.item_id)==r.mark then
            source(x,r,'cancelDelivery')
        end
    end
end
local function freeze(x,r,code,ack)
    if r.state~='frozen' then
        r.reason=code
        if ack then r.ack='yes' end
        persist(x,r,'frozen')
    elseif ack and r.ack~='yes' then
        r.ack='yes'
        persist(x,r)
    end
    if r.ack=='no' then x.self:schedule(x.client.id) end
    release_unused(x,r)
    return result(r)
end
local function refuse(x,r,code)
    if r and r.denied=='none' then
        r.denied=code
        persist(x,r)
    end
    fail(code)
end
local function item_stamp(info)
    return hash(('%d/%s/%d/%d/%d'):format(info.id,info.fingerprint,info.pos.x,info.pos.y,info.pos.z))
end
local function slot(r) return 'anvilweave.remote/v1/'..wire.mapping(r) end
local function local_record(r)
    local ok,saved=pcall(site.read,slot(r))
    if not ok then fail('corrupt_record') end
    if saved~=nil then
        need(type(saved)=='table' and saved.version==1 and saved.route==wire.mapping(r)
            and saved.fortress==r.target and type(saved.item)=='number' and wire.hex(saved.mark),'corrupt_record')
    end
    return saved
end
local function audit(x,r)
    if r.state=='frozen' or r.state=='cancelled' then return release_unused(x,r) end
    if r.cargo then
        local why=effects.audit(r)
        if why then freeze(x,r,why) end
        return
    end
    local pending=r.state=='debit_pending' or r.state=='credit_pending'
    if r.role=='source' then
        local s,why=source(x,r,'deliveryStatus')
        if r.state=='reserved' and not s and why=='not_found' then return end
        if not s then
            if why=='ledger_io' or why=='ledger_busy' then fail(why) end
            return freeze(x,r,why or 'rollback')
        end
        if pending and s.state=='debited' then return persist(x,r,'debited') end
        if r.state=='debited' and s.state=='released' then return persist(x,r,'released') end
        if r.state=='reserved' and s.state=='cancelled' then return persist(x,r,'cancelled') end
        if s.state~=(r.state=='confirmed' and 'released' or r.state) then
            return freeze(x,r,pending and 'uncertain' or 'rollback')
        end
    else
        local ok,row=pcall(local_record,r)
        if not ok then return freeze(x,r,'corrupt_record') end
        if r.state=='granted' and not row then return end
        if pending and row then
            r.mark=row.mark
            return persist(x,r,'credited')
        end
        if r.state=='granted' or not row or row.mark~=r.mark then
            return freeze(x,r,pending and 'uncertain' or 'rollback')
        end
    end
end
local function current(x,id,allow_frozen)
    need(wire.hex(id),'invalid_operation')
    local r=need(ledger.get(x.log,id),x.log.cargo_error or 'not_found')
    need(owns(x,r),'wrong_binding')
    audit(x,r)
    if not allow_frozen then need(r.state~='frozen','frozen') end
    return r
end
local function before_effect(x,second)
    need(x.cfg.online,'offline')
    need(not x.log.cargo_error,x.log.cargo_error)
    need(ledger.room(x.log,false,second))
    -- Do not allow a new number to bypass a known fork.
    for id,prior in pairs(x.log.rows) do
        if prior.service==x.cfg.service and prior.mod==x.client.id and binding(x.cfg,prior) then
            current(x,id)
        end
    end
end
local function envelope(x,bytes,record,second,body)
    local m=need(wire.verify(x.cfg,bytes,host.clock(),false,second))
    if second then
        need(x.log.batch,x.log.cargo_error or 'adapter_version')
        local manifest=need(cargo.parse(body))
        need(manifest.digest==m.manifest,'invalid_manifest')
        m.body=body
    end
    local r=ledger.get(x.log,m.delivery)
    local conflict=r and (r.cargo~=m.cargo or wire.route(m)~=wire.route(r))
    -- Keep the public collision error, but never append a diagnostic to
    -- another client's, endpoint's or fortress's installation record.
    local unbound=conflict and 'operation_conflict' or 'wrong_binding'
    m.role=binding(x.cfg,m)
    need(m.mod==x.client.id and m.role,unbound)
    if m.kind=='order' then
        need(m.role=='source' and m.session==x.cfg.session,unbound)
    elseif m.kind=='grant' or m.kind=='permit' or m.kind=='offer' then
        need(m.role=='target',unbound)
        if m.kind=='permit' then
            need(m.session==x.cfg.session,conflict and 'operation_conflict' or 'claim_required')
        end
    elseif m.kind=='confirmed' then need(m.role=='source',unbound) end
    if conflict then
        if record and owns(x,r) and r.role==m.role then refuse(x,r,'operation_conflict') end
        fail('operation_conflict')
    end
    return m,r
end
local function init(x,m,prior_order)
    need(ledger.room(x.log,not x.log.rows[m.delivery],m.cargo))
    if m.cargo then m.done,m.pending,m.failed,m.items=0,0,0,{} end
    m.ack='no'
    m.reason,m.denied,m.trust,m.mark='none','none',trust(x.cfg),hash(wire.route(m))
    -- A delayed copy must not shorten a renewed order. Still recheck the
    -- selection and recover missing site holds in both bind paths.
    if prior_order and prior_order.session==m.session and prior_order.trust==m.trust then
        m.expires=math.max(m.expires,prior_order.expires)
    end
    m.sig,m.message,m.kind,m.issued,m.version=nil,nil,nil,nil,nil
    return m
end
local function destination(x,pos)
    local check=need(x.self.local_tx:checkReceipt(x.client,{format=1,type='BAR',material='INORGANIC:IRON',
        objects=1,units=1,dimension=150,quality=0,wear=0},pos))
    return check.pos
end
local methods={}
function methods.remoteStatus(x,id)
    if id then return result(current(x,id,true)) end
    need(not x.log.cargo_error,x.log.cargo_error)
    local out={}
    for key,r in pairs(x.log.rows) do
        if owns(x,r) then
            out[#out+1]=result(current(x,key,true))
        end
    end
    table.sort(out,function(a,b) return a.id<b.id end)
    return out
end
function methods.preflightCargo(x,bytes,body,positions)
    local m,r=envelope(x,bytes,false,true,body)
    need(m.kind=='offer','wrong_state')
    if r then need(r.state=='granted','wrong_state') end
    before_effect(x,true)
    need(ledger.room(x.log,not r,true))
    effects.destinations(m,positions)
    return need(wire.request(x.cfg,m,'ready',host.clock(),m.message))
end
function methods.checkRemoteCargo(x,bytes,body,positions)
    local m,r=envelope(x,bytes,false,true,body)
    if r then need(r.state~='frozen','frozen') end
    if positions~=nil then
        need(m.kind=='offer' or m.kind=='grant','wrong_state')
        effects.destinations(m,positions)
    end
    return {id=m.delivery,kind=m.kind,role=m.role,state=m.state,expires=m.expires,manifest=need(cargo.parse(body))}
end
function methods.bindRemoteCargo(x,bytes,body,selection)
    local m,old=envelope(x,bytes,true,true,body)
    need(m.kind=='order','wrong_state')
    if old then
        local r=current(x,m.delivery)
        if r.state~='reserved' then return result(r) end
    end
    before_effect(x,true)
    local r=init(x,m,old)
    r.items=effects.prepare(x,r,selection)
    if old and batch.encode(old)~=batch.encode(r) then refuse(x,old,'operation_conflict') end
    need(batch.stamped(r)==false,'rollback')
    persist(x,r,'reserved')
    local held,why=batch.reserve(r)
    if not held then
        if batch.reserve(r,true) then persist(x,r,'cancelled') end
        fail(why)
    end
    return result(r)
end
function methods.bindRemote(x,bytes,item)
    local m,old=envelope(x,bytes,true)
    need(m.kind=='order','wrong_state')
    need(type(item)=='number' and math.type(item)=='integer' and item>=0,'invalid_request')
    local mark=hash(wire.route(m)..'/'..item)
    if old then
        if old.mark~=mark then refuse(x,old,'operation_conflict') end
        local prior=current(x,m.delivery)
        if prior.state~='reserved' then return result(prior) end
    end
    before_effect(x)
    local r=init(x,m,old)
    r.mark=mark
    if not old then need(x.self.local_tx:inspectDelivery(x.client,item,true)) end
    -- Persist the mapping before reserving inventory. If the site write fails
    -- the same order can resume or cancel; no unaddressable hold is left.
    persist(x,r,'reserved')
    need(source(x,r,'reserveItem',item,hash('remote-target/'..wire.route(r)),true))
    return result(r)
end
function methods.cancelRemote(x,id)
    local r=current(x,id)
    if r.state=='cancelled' then return result(r) end
    need(r.state=='reserved','committed')
    if r.cargo then
        need(batch.reserve(r,true))
        persist(x,r,'cancelled')
        return result(r)
    end
    local ok,why=source(x,r,'cancelDelivery')
    if not ok and why~='not_found' then fail(why) end
    persist(x,r,'cancelled')
    return result(r)
end
function methods.dispatchRemote(x,id)
    local r=current(x,id)
    need(r.role=='source' and r.state~='cancelled','wrong_state')
    if r.state~='reserved' then return result(r) end
    before_effect(x,r.cargo)
    need(r.trust==trust(x.cfg) and r.session==x.cfg.session,'wrong_binding')
    need(host.clock()<r.expires,'expired')
    if r.cargo then
        local valid,why,detail=effects.recheck(x,r)
        if not valid then
            need(batch.reserve(r,true))
            r.failed=detail and detail.index or 0
            persist(x,r,'cancelled')
            fail(why,detail)
        end
        effects.commit(x,r,nil,persist,freeze,function() return host.clock()<r.expires end)
        return result(r)
    end
    need(source(x,r,'preflight'))
    need(host.clock()<r.expires,'expired')
    persist(x,r,'debit_pending')
    local ok,why=source(x,r,'dispatchItem',function() return host.clock()<r.expires end)
    if not ok then freeze(x,r,why or 'uncertain');fail(why) end
    persist(x,r,'debited')
    return result(r)
end

function methods.checkRemote(x,bytes,pos)
    local m,r=envelope(x,bytes,false)
    if r then need(r.state~='frozen','frozen') end
    if pos~=nil then
        need(m.kind=='grant','wrong_state')
        destination(x,pos)
    end
    return {id=m.delivery,kind=m.kind,role=m.role,state=m.state,expires=m.expires}
end
local function import(x,bytes,second,body)
    local m,r=envelope(x,bytes,true,second,body)
    if m.kind=='frozen' or m.kind=='status' and m.state=='frozen' then
        if not r then r=init(x,m);r.state=nil end
        return freeze(x,r,'frozen',true)
    end
    if r then r=current(x,r.delivery) end
    if m.kind=='grant' then
        if not r or r.state=='granted' then
            if second then
                need(batch.stamped(m)==false,'rollback')
                for i,line in ipairs(need(cargo.parse(body)).lines) do
                    local ok,why=items.material(line.material)
                    if not ok then fail(why,{stage='import',line=i}) end
                end
            else need(not local_record(m),'rollback') end
            -- An older copy in transit must not undo a successful renewal.
            if r and r.trust==trust(x.cfg) and r.expires>=m.expires then
                return result(r)
            end
            r=init(x,m)
            persist(x,r,'granted')
        end
    elseif m.kind=='confirmed' then
        need(r and (r.state=='released' or r.state=='confirmed'),'wrong_state')
        persist(x,r,'confirmed')
    elseif m.kind=='status' then
        need(r,'not_found')
        local out=result(r)
        out.server=m.state
        return out
    else fail('wrong_state') end
    return result(r)
end
function methods.importRemote(x,bytes) return import(x,bytes,false) end
function methods.importRemoteCargo(x,bytes,body) return import(x,bytes,true,body) end
function methods.approveRemote(x,id,pos)
    local r=current(x,id)
    need(r.state=='granted','wrong_state')
    need(host.clock()<r.expires,'expired')
    need(r.trust==trust(x.cfg),'untrusted')
    need(x.cfg.online,'offline')
    before_effect(x,r.cargo)
    local dest=r.cargo and effects.destinations(r,pos) or destination(x,pos)
    local session=x.self.sessions[x.client]
    local handle={}
    local a={client=x.client,id=id,pos=dest,session=x.cfg.session,nonce=x.cfg.random()}
    x.self.handles[handle]=a
    session.claims[id]=a
    return handle
end
local function mint(x,r,pos,permit)
    need(items.material())
    need(items.destination(pos))
    local now=host.clock()
    need(now<permit.expires and now<r.expires,'expired')
    local item=need(items.create(pos))
    local got=need(items.inspect(item,false))
    need(got.id==item and got.pos.x==pos.x and got.pos.y==pos.y and got.pos.z==pos.z,'unverified')
    local mark=item_stamp(got)
    local record={version=1,route=wire.mapping(r),fortress=r.target,item=item,mark=mark}
    need(site.write(slot(r),record)~=false,'write_failed')
    local saved=local_record(r)
    need(saved and saved.item==item and saved.mark==mark,'write_failed')
    return mark
end
function methods.receiveRemote(x,handle,bytes)
    need(x.cfg.online,'offline')
    local a=x.self.handles[handle]
    local session=x.self.sessions[x.client]
    need(a and a.client==x.client and a.session==x.cfg.session and session.claims[a.id]==a,'approval_required')
    local prior=current(x,a.id)
    local m=envelope(x,bytes,false,prior.cargo,prior.body)
    need(m.kind=='permit' and m.delivery==a.id and m.message==a.nonce and a.requested,'claim_required')
    local r=prior
    need(r.state=='granted','wrong_state')
    need(r.trust==trust(x.cfg),'untrusted')
    need(host.clock()<r.expires,'expired')
    before_effect(x,r.cargo)
    if r.cargo then
        x.self.handles[handle],session.claims[a.id]=nil,nil
        need(batch.stamped(r)==false,'rollback')
        effects.commit(x,r,a.pos,persist,freeze,function()
            local now=host.clock()
            return now<m.expires and now<r.expires
        end)
        return result(r)
    end
    need(not local_record(r),'rollback')
    local dest=destination(x,a.pos)
    x.self.handles[handle],session.claims[a.id]=nil,nil
    persist(x,r,'credit_pending')
    x.self.dirty[a.id]=true
    local ok,mark=pcall(mint,x,r,dest,m)
    if not ok then
        local reason=type(mark)=='table' and mark[1] or 'uncertain'
        freeze(x,r,reason)
        fail(reason)
    end
    r.mark=mark
    persist(x,r,'credited')
    return result(r)
end
function methods.verifyRemote(x,id)
    local r=current(x,id)
    if r.cargo and (r.state=='debited' or r.state=='credited') then
        need(not x.self.dirty[id],'save_required')
        local verified,index,line=effects.verify(r)
        if not verified then
            r.failed=index
            freeze(x,r,'unverified')
            fail('unverified',{line=line,index=index,stage='verify'})
        end
        persist(x,r,r.role=='source' and 'released' or 'complete')
    elseif r.state=='debited' then
        local ok,why=source(x,r,'verifyDelivery')
        if not ok then
            if why~='save_required' then freeze(x,r,why or 'uncertain') end
            fail(why)
        end
        need(ok.state=='released','unverified')
        persist(x,r,'released')
    elseif r.state=='credited' then
        need(not x.self.dirty[id],'save_required')
        local row=local_record(r)
        local ok,item=pcall(items.inspect,row.item,false)
        if not (ok and item and item.id==row.item and item_stamp(item)==r.mark) then
            freeze(x,r,'unverified')
            fail('unverified')
        end
        persist(x,r,'complete')
    else
        need(r.state=='released' or r.state=='confirmed' or r.state=='complete','wrong_state')
    end
    return result(r)
end
function methods.freezeRemote(x,id) return freeze(x,current(x,id,true),'frozen') end
function methods.remoteRequest(x,id,kind)
    local r=current(x,id,true)
    local mid
    if kind=='claim' then
        local a=x.self.sessions[x.client].claims[id]
        need(a,'approval_required')
        need(r.state=='granted','wrong_state')
        need(host.clock()<r.expires,'expired')
        need(x.cfg.online,'offline')
        before_effect(x,r.cargo)
        mid=a.nonce
        a.requested=true
    elseif kind=='debit' then need(r.state=='released','wrong_state')
    elseif kind=='receipt' then need(r.state=='complete','wrong_state')
    elseif kind=='freeze' then need(r.state=='frozen','wrong_state')
    else need(kind=='query','invalid_request') end
    return need(wire.request(x.cfg,r,kind,host.clock(),mid or x.cfg.random()))
end
local function prepare(self,client)
    local cfg=need(self:context(client))
    need(cfg.delivery,'permission_denied')
    need(cfg.writable,'unsupported_host')
    return {self=self,cfg=cfg,client=client,log=need(ledger.load(cfg))}
end
local function run(self,client,fn,...)
    storage.writable()
    local x=prepare(self,client)
    return fn(x,...)
end
for name,fn in pairs(methods) do
    Remote[name]=function(self,client,...)
        if self.busy or not pcall(storage.writable) then return nil,'reentrant','Finish the current operation.' end
        self.busy=true
        local ok,res=pcall(run,self,client,fn,...)
        self.busy=false
        if ok then return res end
        local code=type(res)=='table' and res[1] or 'host_error'
        local detail=type(res)=='table' and type(res[2])=='table' and res[2] or {}
        detail.stage=detail.stage or name
        if code=='ledger_catalog_newer' then
            detail.next='Preserve both saves and ledgers. Restore a compatible AW version and restart. Do not replay.'
            return nil,code,'This AWX2 ledger requires a newer material catalog. '..detail.next,detail
        end
        detail.next=detail.next or 'Check local status before retrying. Never repeat a physical effect.'
        return nil,code,'Remote delivery '..code..'. Check the local status before retrying.',detail
    end
end
-- Local planning needs neither a network configuration nor a native module.
local function browse(self,client,method,a,b)
    need(registry.check(client.id),'not_registered')
    if method=='cargoCapabilities' then
        local cap=self:relayStatus(client)
        cap.protocols={AWX1=true,AWX2=true}
        cap.limits={lines=5,objects=8,body=512,frame=1024,page=64,batches=128,scan_ms=cargo.SCAN_MS}
        cap.catalog=need(cargo.catalog())
        if cap.remote then
            local x=prepare(self,client)
            local room,why=ledger.room(x.log,true,true)
            if not room then cap.reason=why end
            for id,r in pairs(x.log.rows) do
                if r.service==x.cfg.service and r.mod==client.id and binding(x.cfg,r) and r.state=='frozen' then
                    cap.reason='frozen'
                end
            end
        end
        cap.send,cap.receive=false,false
        for _,row in ipairs(cap.catalog) do
            row.send=row.send and cap.remote and not cap.reason
            row.receive=row.receive and cap.remote and not cap.reason
            cap.send,cap.receive=cap.send or row.send,cap.receive or row.receive
        end
        return cap
    end
    if method=='checkCargo' then return need(cargo.check(a,b)) end
    local held=need(self.local_tx:cargo_holds())
    if method=='cargoStock' then return need(cargo.stock(a,b,held)) end
    return need(cargo.plan(a,held))
end
for _,key in ipairs{'cargoCapabilities','cargoStock','planCargo','checkCargo'} do
    Remote[key]=function(self,client,...)
        local ok,out=pcall(browse,self,client,key,...)
        if ok then return out end
        local code=type(out)=='table' and out[1] or 'host_error'
        return nil,code,'Cargo '..code..'. Check eligibility and the request.',
            type(out)=='table' and type(out[2])=='table' and out[2] or {stage=key,next='Review request.'}
    end
end
-- Only safety notices are automatic. Approval, debit and receipt are never
-- driven by mailbox contents. Monitor IDs live separately from user clients.
local function service_notices(self,monitor)
    local x=prepare(self,monitor)
    local channel=hash(table.concat({'AWM1',x.cfg.service,monitor.id,x.cfg.endpoint,x.cfg.fortress},'|'))
    local base=x.cfg.base
    local pending
    for id,row in pairs(x.log.rows) do
        if row.mod==monitor.id and row.service==x.cfg.service and binding(x.cfg,row) then
            local r=current(x,id,true)
            if r.state=='frozen' and r.ack=='no' and (not pending or id<pending.delivery) then pending=r end
        end
    end
    if not pending then
        if x.log.cargo_error then fail(x.log.cargo_error) end
        return false
    end
    local ack=mailbox.read(base,channel,'frozen',1024)
    if ack then
        local m=wire.verify(x.cfg,ack,host.clock(),false,pending.cargo)
        if m and m.kind=='frozen' and wire.route(m)==wire.route(pending) then
            freeze(x,pending,'frozen',true)
            mailbox.remove(base,channel,'freeze')
            mailbox.remove(base,channel,'frozen')
            return true
        end
        mailbox.remove(base,channel,'frozen')
    end
    if x.cfg.online then
        local now=host.clock()
        if monitor.pending~=pending.delivery or now-(monitor.sent or 0)>=5 or not mailbox.read(base,channel,'freeze',1024) then
            local body=wire.request(x.cfg,pending,'freeze',now,x.cfg.random())
            if body and mailbox.put(base,channel,'freeze',body) then
                monitor.sent,monitor.pending=now,pending.delivery
            end
        end
    end
    return true
end
function Remote:schedule(id)
    if self.notices[id] then return end
    local state={id=id}
    self.notices[id]=state
    local function tick()
        if self.notices[id]~=state then return end
        local ok,more=pcall(service_notices,self,state)
        if self.notices[id]~=state then return end
        if not ok then
            local code=type(more)=='table' and more[1]
            more=code=='ledger_busy' or code=='ledger_io' or code=='write_failed'
        end
        if not more then
            clear_session(self,state)
            self.notices[id]=nil
            return
        end
        state.timer=timer.after(30,'frames',tick)
    end
    local ok,job=pcall(timer.after,1,'frames',tick)
    if ok and job then state.timer=job else self.notices[id]=nil end
end
function Remote:loaded()
    if not host.active() then return end
    for _,row in ipairs(registry.diagnose()) do
        if row.ok and row.id~='anvilweave' then self:schedule(row.id) end
    end
end
function Remote:clear(client) clear_session(self,client) end
function Remote:reset()
    for _,job in pairs(self.notices or {}) do if job.timer then timer.cancel(job.timer) end end
    self.notices={}
    self.handles=setmetatable({},{__mode='k'})
    self.sessions,self.dirty={},{}
end
function new(local_tx)
    local self=setmetatable({local_tx=local_tx},Remote)
    self:reset()
    return self
end
