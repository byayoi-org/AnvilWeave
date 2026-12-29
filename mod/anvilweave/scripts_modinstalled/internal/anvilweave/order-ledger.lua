--@ module=true
-- The save and the installation can roll back independently. Either record
-- spends the key. No reader repairs or retries a pending transaction.
local lib='internal/anvilweave/'
local site=reqscript(lib..'host-site')
local log=reqscript(lib..'host-order-log')
local hash=reqscript(lib..'sha256').digest
local limit=4*1024*1024
local path='anvilweave/order-v1/'
local function digest(value)
    local out,budget={},16384
    local function push(v)
        budget=budget-#v
        assert(budget>=0)
        out[#out+1]=v
    end
    local function encode(v,depth)
        if type(v)=='table' then
            assert(depth<6 and getmetatable(v)==nil)
            local keys={}
            for k in pairs(v) do
                assert(type(k)=='string' and #keys<64)
                keys[#keys+1]=k
            end
            table.sort(keys)
            push('{')
            for _,k in ipairs(keys) do encode(k,depth+1);encode(v[k],depth+1) end
            push('}')
        elseif type(v)=='string' then push(#v..':');push(v)
        elseif type(v)=='boolean' then push(v and 'T' or 'F')
        else
            assert(type(v)=='number' and math.tointeger(v))
            push('i'..math.tointeger(v)..';')
        end
    end
    encode(value,0)
    return hash(table.concat(out))
end
local function origin()
    local id=site.id()
    if site.loaded() and math.type(id)=='integer' and id>=0 then return site.world_origin() end
end
function available()
    return not not (log.available() and origin())
end
function identify(m,id)
    return digest{mod=m.id,origin=assert(origin()),site=site.id(),id=id}
end
function signature(a) return digest(a) end

-- Parse only new bytes, but compare the entire known prefix on every use.
-- A short write or a replaced journal fails closed for this process.
local bytes,tip,records='','AWO1',{}
local function sync()
    local s=assert(log.read(limit))
    assert(#s<=limit and s:sub(1,#bytes)==bytes)
    if s==bytes then return end
    local p,prev,changes=#bytes+1,tip,{}
    while p<=#s do
        local last=assert(s:find('\n',p,true))
        assert(last-p<=300)
        local line=s:sub(p,last-1)
        local body,key,sig,proof,id,phase,sum=line:match('^((%x+) (%x+) (%x+) (%d+) ([PA])) (%x+)$')
        assert(body and #key==64 and #sig==64 and #proof==64 and hash(prev..body)==sum)
        local old=changes[key] or records[key]
        assert((not old and phase=='P') or
            (old and old.phase=='P' and phase=='A' and old.body==body:sub(1,-2)))
        changes[key]={body=body:sub(1,-2),id=tonumber(id),sig=sig,digest=proof,phase=phase}
        prev,p=sum,last+1
    end
    for k,r in pairs(changes) do records[k]=r end
    bytes,tip=s,prev
end
local function append(body)
    local line=body..' '..hash(tip..body)..'\n'
    local expected=bytes..line
    assert(#expected<=limit and log.append(line))
    sync()
    assert(bytes==expected)
end
local function save(payload,state)
    local k=path..payload.key
    local entry={payload=payload,state=state}
    local expected=digest(entry)
    assert(site.write(k,entry)~=false and digest(site.read(k))==expected)
end
function lookup(key,sig)
    sync()
    local r=records[key]
    local entry=site.read(path..key)
    if not r and entry==nil then return end
    local p
    if entry~=nil then
        p=entry.payload
        assert(p.v==1 and p.key==key and (entry.state=='pending' or entry.state=='applied'))
        assert(not r or (r.digest==digest(p) and r.sig==digest(p.action) and r.id==p.order_id))
    end
    if sig and sig~=(r and r.sig or digest(p.action)) then return nil,'request_conflict' end
    local reason
    if not r then reason='missing_journal'
    elseif not p then reason='missing_receipt'
    elseif r.phase~='A' or entry.state~='applied' then reason='incomplete' end
    return {state=reason and 'needs_review' or 'applied',reason=reason,
        order_id=r and r.id or p.order_id,observation='unknown'},nil,p
end
function commit(key,a,witness,apply)
    sync()
    assert(not records[key] and site.read(path..key)==nil)
    local p={v=1,key=key,action=a,proof=witness.proof,order_id=witness.order_id}
    local body=table.concat({key,digest(a),digest(p),p.order_id,''},' ')
    if #bytes+2*(#body+67)>limit then return nil,'journal_full' end
    append(body..'P')
    save(p,'pending')
    sync()
    assert(records[key].phase=='P')
    local ok,reason=apply(a,witness)
    if not ok then return nil,reason end
    save(p,'applied')
    append(body..'A')
    return true
end
