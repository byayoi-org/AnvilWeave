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

-- One installation-wide, immutable input snapshot. Readers may share
-- validation work across calls, but cannot see the staged rows. No scheduler,
-- save references or permissions are retained here.
local bytes,tip,records='','AWO1',{}
local witness,checked,pending=log.snapshot and '' or nil,0,nil
local function snapshot()
    if log.snapshot then
        local data,tips=log.snapshot(limit)
        assert(type(data)=='string' and #data<=limit and type(tips)=='string'
            and #tips%65==0 and #tips<=limit//256*65)
        return data,tips
    end
    -- Older adapters already validate the witness before returning the log.
    local data=assert(log.read(limit))
    assert(#data<=limit)
    return data
end
local function start()
    local s,tips=snapshot()
    if s==bytes then assert(tips==witness);return end
    assert(#s>#bytes and s:sub(1,#bytes)==bytes)
    if tips then assert(tips:sub(1,#witness)==witness) end
    local total=tips and #tips//65 or select(2,s:gsub('\n',''))
    assert(total>checked and #s>=total*257 and #s<=total*301)
    return {data=s,tips=tips,p=#bytes+1,prev=tip,changes={},rows=checked,total=total}
end
local function sync(max_lines)
    if max_lines~=nil then
        assert(math.type(max_lines)=='integer' and max_lines>=1 and max_lines<=128)
    end
    local resumed=pending
    pending=nil -- any parse or read failure discards this attempt
    local work=resumed or start()
    if not work then return end
    local s,tips,p,prev,changes=work.data,work.tips,work.p,work.prev,work.changes
    local stop=max_lines and work.rows+max_lines
    while p<=#s do
        local last=assert(s:find('\n',p,true))
        assert(last-p>=256 and last-p<=300 and work.rows<work.total)
        if tips then
            local index=work.rows*65+1
            assert(s:sub(last-64,last)==tips:sub(index,index+64))
        end
        local line=s:sub(p,last-1)
        local body,key,sig,proof,id,phase,sum=line:match('^((%x+) (%x+) (%x+) (%d+) ([PA])) (%x+)$')
        assert(body and #key==64 and #sig==64 and #proof==64 and hash(prev..body)==sum)
        local old=changes[key] or records[key]
        local prefix=body:sub(1,-2)
        assert((not old and phase=='P') or
            (old and old.phase=='P' and phase=='A' and old.body==prefix))
        changes[key]={body=phase=='P' and prefix or nil,id=tonumber(id),sig=sig,digest=proof,phase=phase}
        prev,p=sum,last+1
        work.rows=work.rows+1
        if work.rows==stop and p<=#s then
            assert(work.rows<work.total)
            work.p,work.prev=p,prev
            pending=work
            return {checked_lines=work.rows,total_lines=work.total}
        end
    end
    assert(work.rows==work.total)
    if resumed then
        local final,final_tips=snapshot()
        assert(final==s and final_tips==tips)
    end
    if checked==0 then records=changes
    else for k,r in pairs(changes) do records[k]=r end end
    bytes,witness,tip,checked=s,tips,prev,work.rows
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
function lookup(key,sig,max_lines)
    local progress=sync(max_lines)
    if progress then return nil,'journal_checking',nil,progress end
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
