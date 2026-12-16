--@ module=true
-- Append-only, installation-local. Never merge a server's history or another
-- site's file. Each snapshot is independently bounded. Native CAS checks the
-- complete file and a separately flushed tail witness before every write.
local hash=reqscript('internal/anvilweave/sha256').digest
local wire=reqscript('internal/anvilweave/wire')
local copy=reqscript('internal/anvilweave/bus').copy_message
local fields={'service','mod','delivery','direction','sender','source','recipient','target','manifest',
    'role','state','session','expires','trust','mark','reason','denied','ack'}
local transitions={
    source={reserved={cancelled=true,debit_pending=true},debit_pending={debited=true},
        debited={released=true},released={confirmed=true},confirmed={},cancelled={}},
    target={granted={credit_pending=true},credit_pending={credited=true},credited={complete=true},complete={}}
}
local batch=reqscript('internal/anvilweave/cargo-ledger')
local cap=8388608
local function check(r,old)
    local steps=transitions[r.role]
    if not (steps and (steps[r.state] or r.state=='frozen') and wire.hex(r.delivery)
        and wire.hex(r.source) and wire.hex(r.target) and wire.token(r.service) and wire.token(r.mod)
        and wire.token(r.sender) and wire.token(r.recipient) and wire.hex(r.session) and wire.hex(r.trust)
        and (r.cargo and wire.hex(r.manifest) or r.manifest==wire.MANIFEST) and wire.hex(r.mark) and (r.direction=='forward' or r.direction=='reverse')
        and type(r.expires)=='number' and r.expires>=1 and r.expires<=9999999999
        and wire.token(r.reason) and wire.token(r.denied) and (r.ack=='yes' or r.ack=='no')) then return false end
    if not old then
        return r.state=='frozen' or r.role=='source' and r.state=='reserved' or r.role=='target' and r.state=='granted'
    end
    if wire.route(r)~=wire.route(old) or r.role~=old.role or r.cargo~=old.cargo then return false end
    if r.cargo and (r.body~=old.body or r.done<old.done or r.done>old.done+1 or
            r.done>old.done and old.pending~=1) then return false end
    return r.state==old.state or r.state=='frozen' or old.state~='frozen' and steps[old.state][r.state]
end
local function encode(r,unmarked)
    local values={}
    for i,k in ipairs(fields) do values[i]=r[k] end
    if r.cargo then values[#values+1]=batch.encode(r,unmarked) end
    return table.concat(values,'|')
end
local function decode(str,second)
    local r,i={},0
    local main,extra,preview=str
    if second then
        local pos=0
        for _=1,#fields do
            pos=str:find('|',pos+1,true)
            if not pos then return end
        end
        main,extra=str:sub(1,pos-1),str:sub(pos+1)
    end
    for v in (main..'|'):gmatch('([^|]*)|') do
        i=i+1
        if not fields[i] then return end
        r[fields[i]]=v
    end
    if second then
        local ok,why
        ok,why,preview=batch.decode(r,extra)
        if not ok then return nil,why end
    end
    r.expires=tonumber(r.expires)
    -- An unmarked preview record is checked against its exact original encoding.
    local unmarked=second and extra:sub(1,2)=='2;'
    if i==#fields and r.expires and encode(r,unmarked)==str then return r,nil,preview end
end
local cache={}
local function load_one(cfg,version)
    local cached=cache[version]
    local second=version=='AWX2'
    local bytes,why=cfg.read()
    if not bytes then return nil,why end
    if cached and cached.bytes==bytes and cached.base==cfg.base then return cached end
    local log={base=cfg.base,bytes=bytes,tip=version,rows={},count=0}
    local previews={}
    if bytes~='' and bytes:sub(-1)~='\n' then return nil,'ledger_corrupt' end
    for line in bytes:gmatch('([^\n]*)\n') do
        local tip,raw=line:match('^(%x+) (.+)$')
        if #line>(second and 4096 or 1024) or not tip or tip~=hash(log.tip..'\n'..raw) then return nil,'ledger_corrupt' end
        local r,why,preview=decode(raw,second)
        if why then return nil,why end
        if not r then return nil,'ledger_corrupt' end
        local prior=log.rows[r.delivery]
        if not check(r,prior) then return nil,'ledger_corrupt' end
        if second then
            -- Each delivery can upgrade once. Pin the historical site digest
            -- only at its first durable effect, never at an intent or retry.
            if preview and prior and not previews[r.delivery] then return nil,'ledger_corrupt' end
            previews[r.delivery]=preview and true
            if prior then
                r.previewProof=prior.previewProof
                if preview and prior.state~=r.state and (r.state=='debited' or r.state=='credited') then
                    r.previewProof=hash(wire.mapping(r)..'/'..preview)
                end
            end
        end
        if not prior then log.count=log.count+1 end
        log.rows[r.delivery],log.tip=r,tip
    end
    cache[version]=log
    return log
end
function load(cfg)
    local old,code=load_one(cfg,'AWX1')
    if not old then return nil,code end
    if not cfg.cargo then return old end
    local driver,why=cfg.cargo()
    local new
    if driver then new,why=load_one(driver,'AWX2') end
    if why=='ledger_catalog_newer' then return nil,why end
    local log={old=old,batch=new,driver=driver,cargo_error=why,rows={},count=old.count,bytes=old.bytes}
    for id,r in pairs(old.rows) do log.rows[id]=r end
    if new then
        for id,r in pairs(new.rows) do
            if log.rows[id] then return nil,'operation_conflict' end
            log.rows[id]=r
        end
    end
    return log
end
function get(log,id)
    if log.rows[id] then return copy(log.rows[id]) end
end
function room(log,fresh,second)
    if second then
        if not log.batch then return nil,log.cargo_error or 'adapter_version' end
        if fresh and log.batch.count>=128 or #log.batch.bytes+20*4096>cap-2048*1024 then
            return nil,'ledger_full'
        end
        return true
    end
    -- Leave space for up to 256 outstanding effects, rollbacks and notices.
    if (fresh and log.count>=256) or #log.bytes>cap-2048*1024 then return nil,'ledger_full' end
    return true
end
function append(cfg,log,r)
    local merged=log
    if log.rows[r.delivery] and log.rows[r.delivery].cargo~=r.cargo then return nil,'operation_conflict' end
    if r.cargo then
        if not log.batch then return nil,log.cargo_error or 'adapter_version' end
        cfg,log=log.driver,log.batch
        if not log.rows[r.delivery] and log.count>=128 then return nil,'ledger_full' end
    elseif log.old then log=log.old end
    local old=log.rows[r.delivery]
    if not check(r,old) then return nil,'operation_conflict' end
    -- Replay metadata survives copies and C2 appends, but cannot be supplied
    -- or replaced by an append and is never serialized into the ledger.
    if r.cargo and r.previewProof~=(old and old.previewProof) then return nil,'operation_conflict' end
    local raw=encode(r)
    if old and encode(old)==raw then return true end
    local tip=hash(log.tip..'\n'..raw)
    local block=tip..' '..raw..'\n'
    if #block>(r.cargo and 4096 or 1024) or #log.bytes+#block>cap then return nil,'ledger_full' end
    local ok,code=cfg.append(log.bytes,block)
    if not ok then cache[r.cargo and 'AWX2' or 'AWX1']=nil;return nil,code end
    if not old then log.count=log.count+1 end
    log.bytes,log.tip,log.rows[r.delivery]=log.bytes..block,tip,copy(r)
    merged.rows[r.delivery]=log.rows[r.delivery]
    if not r.cargo then merged.bytes,merged.count=log.bytes,log.count end
    return true
end
