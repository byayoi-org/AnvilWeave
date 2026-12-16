--@ module=true
-- One trusted, offline installation. No paths, executables or filenames from a mod.
local function path()
    return dfhack.filesystem.getBaseDir():gsub('[/\\]+$','')..'/anvilweave-delivery-v1.log'
end

function available()
    local fs=rawget(dfhack,'filesystem')
    return fs and fs.getBaseDir and fs.exists
end

function read(limit)
    local name=path()
    local file,_,code=io.open(name,'rb')
    if not file then
        if code==2 and not dfhack.filesystem.exists(name) then return '' end
        return nil
    end
    local size=file:seek('end')
    local bytes
    if size and size<=limit and file:seek('set',0) then
        bytes=file:read('a')
    end
    if not file:close() or not bytes or #bytes~=size then return nil end
    return bytes
end

function append(line)
    local file=io.open(path(),'ab')
    if not file then return false end
    local ok=file:write(line) and file:flush()
    return file:close() and not not ok
end
