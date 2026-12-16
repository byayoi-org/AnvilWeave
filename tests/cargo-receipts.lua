-- Independent AWX2 byte fixtures. Do not use the current writer to derive
-- historical proofs. Rehash even the negative cases so replay reaches audit.
local site={}
local modules={
    ['host-site']={read=function(k) return site[k] end,
        write=function() error('historical audit must not write site data') end},
    ['host-delivery']={},['host-time']={},
}
function reqscript(path)
    local name=assert(path:match('^internal/anvilweave/([%w%-]+)$'))
    if not modules[name] then
        local env=setmetatable({},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..path..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local function module(name) return reqscript('internal/anvilweave/'..name) end
local hash=module('sha256').digest
local book,effects=module('cargo-ledger'),module('cargo-effects')
local body='2;BOULDER/INORGANIC:GALENA/1/1/1/0/0'
local function fixture(role)
    local id=hash(role)
    local route=table.concat({'test','depot',id,'forward','A',hash('A'),'B',hash('B'),hash(body)},'|')
    local key='awx2.'..hash('AWX2|'..route)
    local slot='anvilweave.cargo/v1/'..key
    local function extra(marker,x,done,pending)
        local item=x and table.concat({7,x,5,6,hash('item')},',') or ''
        return table.concat({marker..body,done,pending,0,item},'|')
    end
    local function receipt(marker,x)
        site[slot]=marker and {version=1,proof=hash(key..'/'..extra(marker,x,1,0))}
    end
    local tip,bytes='AWX2',''
    local function push(state,marker,x,done,pending)
        local row=table.concat({route,role,state,hash('session'),123456,hash('trust'),
            hash('mark'),'none','none','no',extra(marker,x,done or 1,pending or 0)},'|')
        tip=hash(tip..'\n'..row)
        bytes=bytes..tip..' '..row..'\n'
    end
    local driver={base='test',read=function() return bytes end,
        append=function(prev,delta)
            assert(bytes==prev and delta:find('|C2:'..body,1,true))
            bytes=bytes..delta
            return true
        end}
    local cfg={base='test',read=function() return '' end,cargo=function() return driver end}
    local function replay()
        modules['remote-ledger']=nil
        local ledger=module('remote-ledger')
        local log,why=ledger.load(cfg)
        if not log or log.cargo_error then return nil,why or log.cargo_error end
        return ledger.get(log,id),function(r)
            local ok,err=ledger.append(cfg,log,r)
            if not ok then return nil,err end
            return ledger.get(assert(ledger.load(cfg)),id)
        end
    end
    local pending=role=='source' and 'debit_pending' or 'credit_pending'
    if role=='source' then push('reserved','',4,0) else push('granted','',nil,0) end
    push(pending,'',4,0,1)
    push(pending,'',4,1)
    return push,receipt,replay
end
for _,role in ipairs{'source','target'} do
    local effect=role=='source' and 'debited' or 'credited'
    local next_state=role=='source' and 'released' or 'complete'
    local push,receipt,replay=fixture(role)
    receipt('',4)
    -- Even a complete site proof cannot turn the last pending row into success.
    assert(effects.audit(replay())=='uncertain')
    push(effect,'',4)
    local r,append=replay()
    assert(not effects.audit(r))
    assert(select(2,book.stamp(r))=='operation_conflict')
    receipt(nil)
    assert(effects.audit(r)=='rollback')
    receipt('C2:',4)
    assert(effects.audit(r)=='corrupt_record')
    receipt('',4)
    r.previewProof=nil
    assert(select(2,append(r))=='operation_conflict')
    r,append=replay()
    r.denied='expired'
    assert(book.stamped(assert(append(r))) and book.stamped(replay()))
    push(next_state,'',4)
    assert(select(2,replay())=='ledger_corrupt')

    push,receipt,replay=fixture(role)
    push(effect,'',4)
    -- Matching the latest row AND the site is insufficient if both changed.
    push(effect,'',9)
    push(next_state,'C2:',9)
    receipt('',9)
    assert(effects.audit(replay())=='corrupt_record')

    push,receipt,replay=fixture(role)
    push(effect,'C2:',4)
    receipt('',4)
    assert(effects.audit(replay())=='corrupt_record')
    receipt('C2:',4)
    assert(not effects.audit(replay()))
    r,append=replay()
    r.previewProof=hash('injected')
    assert(select(2,append(r))=='operation_conflict')
    push(next_state,'C3:',4)
    assert(select(2,replay())=='ledger_catalog_newer')
end
print('PASS AWX2 historical site proofs, pending, first effect, strict C2, cache, metadata and downgrade guards')
