--@ module=true
-- One local writer. Keep a second append-only witness so losing a whole
-- suffix of the journal is detectable even with an equally old save.
local function base()
    local fs=rawget(dfhack,'filesystem')
    if not fs or not fs.getBaseDir or not fs.exists then return end
    local dir=fs.getBaseDir()
    if type(dir)~='string' or dir=='' then return end
    return dir:gsub('[/\\]+$','')..'/anvilweave-orders-v1'
end

local function contents(file,limit)
    local size=file:seek('end')
    if not size then return nil,'ledger_io' end
    if size==0 or size>limit then return nil,'ledger_corrupt' end
    if not file:seek('set',0) then return nil,'ledger_io' end
    local bytes=file:read(size+1)
    if not bytes or #bytes~=size then return nil,'ledger_io' end
    return bytes
end

local function bytes(path,limit)
    local file,_,code=io.open(path,'rb')
    if not file then
        if code==2 and dfhack.filesystem.exists(path)==false then return '' end
        return nil,'ledger_io'
    end
    local ok,data,err=pcall(contents,file,limit)
    if not file:close() or not ok then return nil,'ledger_io' end
    return data,err
end

function available() return base()~=nil end

-- Read both bounded files together. The ledger checks the independent tips
-- in the same pass as the chain and rereads this pair before publishing a
-- multi-call result. These raw bytes are never evidence on their own.
function snapshot(limit)
    local name=base()
    if not name then return nil end
    local data=bytes(name..'.log',limit)
    local witness=bytes(name..'.tips',limit//256*65)
    if not data or not witness or #witness%65~=0 then return nil end
    return data,witness
end

-- Keep the original checked adapter for callers that only need the log.
function read(limit)
    local data,witness=snapshot(limit)
    if not data then return nil end
    local p,index=1,1
    while p<=#data do
        local last=data:find('\n',p,true)
        if not last or last-p<256 or last-p>300 or
            data:sub(last-64,last)~=witness:sub(index,index+64) then return nil end
        p,index=last+1,index+65
    end
    if index==#witness+1 then return data end
end

local function write(file,line)
    return file:write(line) and file:flush()
end
local function add(path,line)
    local file=io.open(path,'ab')
    if not file then return false end
    local ok,wrote=pcall(write,file,line)
    return file:close() and ok and not not wrote
end

-- flush/close and the caller's exact read-back detect common failures.
-- Neither OS-level durability nor atomic commits across files are assumed.
function append(line)
    local name=base()
    return name and #line>=256 and #line<=301 and add(name..'.log',line) and add(name..'.tips',line:sub(-65))
end
