-- Standalone Lua. Real order log adapter with RAM-backed files. No game,
-- real saves, native commands or background jobs are used by this suite.
local function load_module(name,env)
    env=setmetatable(env or {},{__index=_G})
    local dir='mod/anvilweave/scripts_modinstalled/internal/anvilweave/'
    assert(loadfile(dir..name..'.lua','t',env))()
    return env
end
local sha=load_module('sha256')
local function key(i) return ('%064x'):format(i) end
local function chain(...)
    local data,tips,prev='','','AWO1'
    for _,v in ipairs{...} do
        local id,phase=v[1],v[2]
        local body=table.concat({key(id),key(10),key(v[3] or 20),id,phase},' ')
        prev=sha.digest(prev..body)
        tips=tips..prev..'\n'
        data=data..body..' '..prev..'\n'
    end
    return data,tips
end
local one,ack,two,done={1,'P'},{1,'A'},{2,'P'},{2,'A'}
local data,tips=chain(one,ack,two,done)
local function fixture()
    local fixture={bytes=data,tips=tips,files=0,reads=0,hashes=0,writes=0}
    local function open(path,mode)
        if mode~='rb' then
            fixture.writes=fixture.writes+1
            error('unexpected write')
        end
        fixture.files=fixture.files+1
        local ext=assert(path:match('%.(%a+)$'))
        local bytes=fixture.bytes
        if ext=='tips' then bytes=fixture.tips end
        if bytes==nil then return nil,'not found',2 end
        return {
            seek=function(_,op)
                if fixture.oversize==ext then return 5*1024*1024 end
                return op=='end' and #bytes or 0
            end,
            read=function(_,size)
                assert(size==#bytes+1)
                if fixture.short==ext then return bytes:sub(1,-2) end
                return bytes
            end,
            close=function() return fixture.close_error~=ext end,
        }
    end
    local fs={getBaseDir=function() return '/memory' end,exists=function() return false end}
    local adapter=load_module('host-order-log',{dfhack={filesystem=fs},io={open=open}})
    local modules={
        ['host-order-log']=adapter,
        ['host-site']={read=function() fixture.reads=fixture.reads+1 end},
        sha256={digest=function(s)
            fixture.hashes=fixture.hashes+1
            return sha.digest(s)
        end},
    }
    fixture.journal=load_module('order-ledger',{reqscript=function(k)
        return assert(modules[k:match('[^/]+$')])
    end})
    return fixture
end
local function checking(f,checked,total,limit)
    local result,err,payload,progress=f.journal.lookup(key(1),nil,limit or 1)
    assert(result==nil and payload==nil and err=='journal_checking')
    assert(progress.checked_lines==checked and progress.total_lines==total)
    progress.checked_lines,progress.total_lines=100000,100000
end
local function found(f,id,limit)
    local result,err,payload,progress=f.journal.lookup(key(id),nil,limit)
    assert(result.order_id==id and result.reason=='missing_receipt' and not err and not payload and not progress)
end
local function rejected(f)
    local prior=f.reads
    assert(not pcall(f.journal.lookup,key(1)))
    assert(f.writes==0 and f.reads==prior)
end

-- A request already present on the first line is withheld until both files
-- have passed. The two full reads are independent of the number of slices.
do
    local f=fixture()
    for i=1,3 do
        checking(f,i,4)
        assert(f.files==2 and f.hashes==i and f.reads==0)
    end
    found(f,2,1)
    assert(f.files==4 and f.hashes==4 and f.reads==1)
    found(f,1)
    assert(f.files==6 and f.hashes==4 and f.reads==2)
    local r,err=f.journal.lookup(key(1),key(11),1)
    assert(not r and err=='request_conflict')
    assert(not f.journal.lookup(key(99),nil,1))
end
-- A synchronous caller may join another reader's in-progress validation.
-- Appended bytes are the only lines hashed after a successful check.
do
    local f=fixture()
    f.bytes,f.tips=chain(one,ack)
    checking(f,1,2)
    found(f,1)
    assert(f.hashes==2 and f.files==4)
    f.bytes,f.tips=data,tips
    checking(f,3,4)
    found(f,2)
    assert(f.hashes==4 and f.files==8)
    f.bytes,f.tips=chain(one,ack)
    rejected(f)
    f.bytes,f.tips=data,tips
    found(f,1)
    f.tips=tips:sub(1,-66)
    rejected(f)
end
-- The two files can change between calls. A final mismatch discards the
-- entire staged index. Retrying the intact files hashes all lines again.
for _,mutate in ipairs{
    function(f) f.bytes=data:sub(1,-2) end,
    function(f) f.tips=tips:sub(1,-66) end,
    function(f) f.bytes=data:gsub(' P ',' A ',1) end,
    function(f) f.tips=('f'):rep(64)..tips:sub(65) end,
    function(f) f.bytes,f.tips=chain(one,ack,two,done,{3,'P'}) end,
    function(f) f.bytes,f.tips=chain(one,ack) end,
    function(f) f.short='log' end,
    function(f) f.short='tips' end,
    function(f) f.close_error='tips' end,
    function(f) f.oversize='log' end,
} do
    local f=fixture()
    checking(f,2,4,2)
    mutate(f)
    rejected(f)
    assert(f.hashes==4)
    f.bytes,f.tips,f.short,f.close_error,f.oversize=data,tips,nil,nil,nil
    found(f,1)
    assert(f.hashes==8)
end
-- Bad phase changes must be refused even with a well-formed checksum chain.
for _,lines in ipairs{{ack},{one,one},{one,ack,ack},{one,{1,'A',21}}} do
    local f=fixture()
    f.bytes,f.tips=chain(table.unpack(lines))
    rejected(f)
end
do
    local f=fixture()
    f.bytes=data:gsub(' P ',' A ',1)
    rejected(f)
    f.bytes,f.tips=data,tips:sub(1,-66)
    rejected(f)
    f.bytes,f.tips=data,tips:sub(1,-2)
    rejected(f)
    f.bytes,f.tips=nil,tips
    rejected(f)
    f.bytes,f.tips=data,nil
    rejected(f)
    f.bytes,f.tips=nil,nil
    assert(not f.journal.lookup(key(1)))
    assert(f.reads==1)
    f.bytes,f.tips=data,tips
    checking(f,1,4)
    f.tips=tips:sub(1,-66)
    local applied=false
    assert(not pcall(f.journal.commit,key(3),{},{order_id=3,proof={}},function() applied=true end))
    assert(f.writes==0 and f.reads==1 and not applied)
end
print('PASS order ledger: budget, shared cold start, byte recheck, rollback, malformed pairs, short reads, atomic retry')
