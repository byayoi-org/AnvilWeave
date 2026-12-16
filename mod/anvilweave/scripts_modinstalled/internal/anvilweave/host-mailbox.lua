--@ module=true
-- Bounded local spool. The external adapter owns network I/O. All names
-- derive from a channel digest, never a message or a mod-supplied path.
local slots={freeze=true,frozen=true,q0=true,q1=true,out=true,ack=true,['in']=true}
local function path(base,channel,slot)
    assert(slots[slot] and #channel==64 and not channel:find('[^0-9a-f]'))
    return base:gsub('[/\\]+$','')..'/awm-'..channel..'.'..slot
end

function now() return os.time() end

-- Empty slot and I/O failure must be distinguishable.
function read(base,channel,slot,limit)
    local file,_,code=io.open(path(base,channel,slot),'rb')
    if not file then
        if code==2 then return false end
        return nil,'mailbox_io'
    end
    local data,err=file:read(limit+1)
    if not file:close() or err then return nil,'mailbox_io' end
    if not data or #data>limit then return nil,'mailbox_corrupt' end
    return data
end

function remove(base,channel,slot)
    local ok,_,code=os.remove(path(base,channel,slot))
    return ok or code==2
end

-- The caller holds the installation lock. A complete replacement is staged
-- beside the destination. Only replace the *older* local index generation.
-- The adapter owns .in and .ack and never writes .out.
function put(base,channel,slot,bytes)
    assert(slot=='q0' or slot=='q1' or slot=='out' or slot=='freeze')
    local dest=path(base,channel,slot)
    local tmp=dest..'.tmp'
    local f=io.open(tmp,'wb')
    if not f then return false end
    local ok=f:write(bytes) and f:flush()
    if not f:close() or not ok then return false end
    if slot~='out' and not remove(base,channel,slot) then return false end
    if not os.rename(tmp,dest) then return false end
    return read(base,channel,slot,#bytes)==bytes
end
