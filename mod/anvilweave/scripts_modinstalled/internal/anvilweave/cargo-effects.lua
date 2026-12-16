--@ module=true
-- Synchronous AWX2 item work. Never repeat a physical call to recover a receipt.
local cargo=reqscript('internal/anvilweave/cargo')
local book=reqscript('internal/anvilweave/cargo-ledger')
local items=reqscript('internal/anvilweave/host-delivery')
local hash=reqscript('internal/anvilweave/sha256').digest
local function fail(code,detail) error({code or 'uncertain',detail},0) end
local function need(v,code,_,detail)
    if not v then fail(code,detail) end
    return v
end
local function stamp(t)
    return hash(('%d/%s/%d/%d/%d'):format(t.id,t.fingerprint,t.pos.x,t.pos.y,t.pos.z))
end
local function layout(m)
    local out={}
    for i,line in ipairs(m.lines) do
        for _=1,line.objects do out[#out+1]={line=i,token=line.material} end
    end
    return out
end
local function matches(r,i,token)
    local t=r.items[i]
    local ok,valid=pcall(function()
        if r.role=='source' then return items.absent(t.id) end
        local found=items.inspect(t.id,false,token)
        return found and found.id==t.id and stamp(found)==t.mark
    end)
    return ok and valid
end
function describe(out,r)
    local m=need(cargo.parse(r.body))
    out.protocol,out.manifest,out.lines='AWX2',m,{}
    out.processed,out.unknown,out.remaining=r.done,r.pending,m.objects-r.done-r.pending
    out.failed_index=r.failed>0 and r.failed or (r.pending==1 and r.done+1 or nil)
    if r.state=='frozen' then out.mismatch=0 end
    local k=0
    for i,line in ipairs(m.lines) do
        local row={type=line.type,material=line.material,objects=line.objects,processed=0,unknown=0,remaining=0}
        if out.mismatch then row.mismatch=0 end
        for _=1,line.objects do
            k=k+1
            if k<=r.done then
                row.processed=row.processed+1
                if out.mismatch and not matches(r,k,line.material) then
                    row.mismatch,out.mismatch=row.mismatch+1,out.mismatch+1
                end
            elseif k<=r.done+r.pending then row.unknown=row.unknown+1
            else row.remaining=row.remaining+1 end
        end
        out.lines[i]=row
    end
    return out
end
function audit(r)
    if r.state=='credit_pending' or r.state=='debit_pending' then return 'uncertain' end
    local proof,why=book.stamped(r)
    if proof==nil then return why end
    local before=r.state=='reserved' or r.state=='granted'
    if proof==before then return 'rollback' end
end
function prepare(x,m,selection)
    local held=need(x.self.local_tx:cargo_holds(m.delivery))
    local chosen=need(cargo.select_items(m.body,selection,held))
    local plan={}
    for i,t in ipairs(chosen.items) do
        plan[i]={id=t.id,pos=t.pos,mark=stamp(t)}
    end
    return plan
end
function recheck(x,r)
    if not book.owns(r) then return nil,'reserved' end
    local ids={}
    for i,t in ipairs(r.items) do ids[i]=t.id end
    local ok,plan=pcall(prepare,x,r,ids)
    if not ok then
        if type(plan)=='table' then return nil,plan[1],plan[2] end
        return nil,'host_error'
    end
    for i,t in ipairs(plan) do
        local old=r.items[i]
        if t.mark~=old.mark then
            local a,b=t.pos,old.pos
            local code=(a.x~=b.x or a.y~=b.y or a.z~=b.z) and 'moved' or 'changed'
            return nil,code,{index=i,line=layout(need(cargo.parse(r.body)))[i].line,stage='dispatch'}
        end
    end
    return true
end
function destinations(r,positions)
    local checked=need(cargo.check(r.body,positions))
    return checked.positions
end
local function effect(r,i,token)
    local t=r.items[i]
    if r.role=='source' then
        local now=need(items.inspect(t.id,true,token))
        need(stamp(now)==t.mark,'changed')
        need(items.remove(t.id,true,token))
    else
        local id=need(items.create(t.pos,token))
        local now=need(items.inspect(id,false,token))
        need(now.id==id and now.pos.x==t.pos.x and now.pos.y==t.pos.y and now.pos.z==t.pos.z,'unverified')
        t.id,t.mark=id,stamp(now)
    end
end
function commit(x,r,positions,persist,freeze,valid)
    local send=r.role=='source'
    local plan=layout(need(cargo.parse(r.body)))
    if not send then
        r.items={}
        for i,pos in ipairs(destinations(r,positions)) do
            r.items[i]={id=0,pos=pos,mark=string.rep('0',64)}
        end
    end
    -- No mutation if the intent cannot be durably committed.
    persist(x,r,send and 'debit_pending' or 'credit_pending')
    x.self.dirty[r.delivery]=true
    local index
    local ok,err=pcall(function()
        for i,unit in ipairs(plan) do
            index=i
            r.pending=1
            persist(x,r)
            if i==1 and valid and not valid() then
                -- The intent is durable but we know no call was made.
                r.pending=0
                fail('expired')
            end
            effect(r,i,unit.token)
            r.done,r.pending=i,0
            persist(x,r)
        end
        index=nil
        if send then need(book.reserve(r,true)) end
        need(book.stamp(r))
        persist(x,r,send and 'debited' or 'credited')
    end)
    if not ok then
        local why=type(err)=='table' and err[1] or 'uncertain'
        r.failed=index or 0
        -- A failed append may have left only the previous intent on disk.
        -- If the disk is still unavailable, audit() freezes it on the next read.
        pcall(freeze,x,r,why)
        fail(why,{stage=send and 'dispatch' or 'receive',index=index,
            line=index and plan[index].line,next='Stop. Query status and reconcile the batch.'})
    end
end
function verify(r)
    local m=need(cargo.parse(r.body))
    for i,unit in ipairs(layout(m)) do
        if not matches(r,i,unit.token) then return nil,i,unit.line end
    end
    return true
end
