--@ module=true
-- Fixed-order ASCII. AWX2 binds a detached, separately canonicalized body.
local hash=reqscript('internal/anvilweave/sha256').digest
MANIFEST=hash('1/BAR/INORGANIC:IRON/1/1/150/0/0')
local fields={'version','kind','service','kid','mod','delivery','direction','sender','source',
    'recipient','target','manifest','state','issued','expires','session','message','sig'}
local replies={order='reserved',grant='released',permit='claimed',confirmed='complete',frozen='frozen'}
local statuses={reserved=true,released=true,claimed=true,complete=true,frozen=true}
local requests={debit='released',claim='claimed',receipt='complete',freeze='frozen',query='query'}
function hex(s,n)
    return type(s)=='string' and #s==(n or 64) and not s:find('[^a-f0-9]')
end
function token(s)
    return type(s)=='string' and #s<=64 and s:match('^[A-Za-z0-9_][A-Za-z0-9_.%-]*$')~=nil
end
function route(m)
    return table.concat({m.service,m.mod,m.delivery,m.direction,m.sender,m.source,
        m.recipient,m.target,m.manifest},'|')
end
function mapping(m)
    if m.cargo then return 'awx2.'..hash('AWX2|'..route(m)) end
    return 'awx1.'..hash('AWX1|'..route(m))
end
function verify(cfg,wire,now,archived,cargo)
    if type(wire)~='string' or #wire>1024 or wire:find('[^!-~]') then return nil,'invalid_wire' end
    local m,i={},0
    for value in (wire..'|'):gmatch('([^|]*)|') do
        i=i+1
        if not fields[i] or value=='' then return nil,'invalid_wire' end
        m[fields[i]]=value
    end
    if i~=#fields then return nil,'invalid_wire' end
    if m.version~=(cargo and 'AWX2' or 'AWX1') then return nil,'protocol_version' end
    if not (m.kind=='status' and statuses[m.state] or replies[m.kind]==m.state or
            cargo and (m.kind=='offer' or m.kind=='status') and m.state=='offered') then
        return nil,'wrong_state'
    end
    if not (token(m.service) and token(m.kid) and token(m.mod) and token(m.sender)
        and token(m.recipient) and hex(m.delivery) and hex(m.source) and hex(m.target)
        and hex(m.session) and hex(m.message) and (m.direction=='forward' or m.direction=='reverse')
        and m.source~=m.target and m.sender~=m.recipient) then return nil,'invalid_wire' end
    if cargo then
        if not hex(m.manifest) then return nil,'invalid_manifest' end
        m.cargo=true
    elseif m.manifest~=MANIFEST then return nil,'invalid_manifest' end
    if not hex(m.sig,128) then return nil,'invalid_signature' end
    for _,k in ipairs{'issued','expires'} do
        if #m[k]>10 or not m[k]:match('^[1-9][0-9]*$') then return nil,'invalid_wire' end
        m[k]=tonumber(m[k])
    end
    if m.expires<=m.issued or m.expires-m.issued>(m.kind=='permit' and 15 or 300)
        or not archived and (m.issued>now or m.expires<=now) then return nil,'expired' end
    if m.service~=cfg.service or m.kid~=cfg.kid then return nil,'untrusted' end
    if not cfg.verify(cfg.public,wire:sub(1,-130),m.sig) then return nil,'invalid_signature' end
    return m
end
function request(cfg,r,kind,now,mid)
    local state=r.cargo and kind=='ready' and 'ready' or requests[kind]
    if not state or not hex(mid) then return nil,'invalid_request' end
    return table.concat({r.cargo and 'AWX2' or 'AWX1',kind,r.service,cfg.kid,r.mod,r.delivery,r.direction,r.sender,r.source,
        r.recipient,r.target,r.manifest,state,now,now+300,cfg.session,mid,'-'},'|')
end
