--@ module=true
-- Independent of world saves. Each irreversible operation is bracketed by
-- an intent and an observed result. The hash chain detects accidental damage,
-- not a player who controls the installation. Only one writer is supported.
local file=reqscript('internal/anvilweave/host-ledger')
local hash=reqscript('internal/anvilweave/sha256').digest
local limit=8*1024*1024
local root='anvilweave.delivery/1'
local after={debit_pending='debited',debited='released',released='credit_pending',
    credit_pending='credited',credited='complete'}

function digest(s)
    return type(s)=='string' and #s==64 and not s:find('[^a-f0-9]')
end

local function apply(rows,key,a,b,proof,state,destination,receipt)
    if not digest(key) or not digest(a) or not digest(b) or a==b or not digest(proof) then return end
    local old=rows[key]
    if not old then
        if state~='debit_pending' or destination~='-' or receipt~='-' then return end
    else
        if old.source~=a or old.target~=b or old.proof~=proof or old.state=='frozen' then return end
        if state~='frozen' and state~=after[old.state] then return end
        if state=='credit_pending' then
            if not digest(destination) then return end
        elseif old.destination~=destination then return end
        if state=='credited' then
            if not digest(receipt) then return end
        elseif old.receipt~=receipt then return end
    end
    rows[key]={key=key,source=a,target=b,proof=proof,state=state,destination=destination,receipt=receipt}
    return true
end

-- Reuse verified prefixes only after comparing every byte, including file length.
local cached
function load_log()
    local bytes=file.read(limit)
    if not bytes then return nil,'ledger_io' end
    if cached and bytes==cached.bytes then return cached end
    if bytes~='' and bytes:sub(-1)~='\n' then return nil,'ledger_corrupt' end
    local rows,tip={},root
    for line in bytes:gmatch('([^\n]*)\n') do
        local check,payload=line:match('^(%x+) (.*)$')
        if not check or hash(tip..'\n'..payload)~=check then return nil,'ledger_corrupt' end
        local key,a,b,proof,state,dest,receipt=payload:match('^(%x+) (%x+) (%x+) (%x+) ([a-z_]+) ([%x%-]+) ([%x%-]+)$')
        if not apply(rows,key,a,b,proof,state,dest,receipt) then return nil,'ledger_corrupt' end
        tip=check
    end
    cached={bytes=bytes,tip=tip,rows=rows}
    return cached
end

function advance(log,row,state,destination,receipt)
    local key=row.key
    local current=log.rows[key]
    destination=destination or (current and current.destination) or '-'
    receipt=receipt or (current and current.receipt) or '-'
    local one={[key]=current}
    if not apply(one,key,row.source,row.target,row.proof,state,destination,receipt) then
        return nil,'operation_conflict'
    end
    local payload=table.concat({key,row.source,row.target,row.proof,state,destination,receipt},' ')
    local tip=hash(log.tip..'\n'..payload)
    local line=tip..' '..payload..'\n'
    if #line+#log.bytes>limit then return nil,'ledger_full' end
    if file.read(limit)~=log.bytes then return nil,'ledger_changed' end
    if not file.append(line) then return nil,'ledger_io' end
    local expected=log.bytes..line
    if file.read(limit)~=expected then return nil,'ledger_io' end
    local rows={}
    for k,v in pairs(log.rows) do rows[k]=v end
    rows[key]=one[key]
    cached={bytes=expected,tip=tip,rows=rows}
    return cached
end
