--@ module=true
-- Only a confirmed UI export or the explicit review-export command writes
-- a snapshot. A report never controls its destination, extension or basename.
function timestamp()
    return os.date('!%Y%m%dT%H%M%SZ')
end

local function publish(tmp,path,text)
    local opened,handle=pcall(io.open,tmp,'wb')
    assert(opened and handle,'Cannot create a conflict snapshot')
    local ok,wrote=pcall(function() return handle:write(text) and handle:flush() end)
    local finished,closed=pcall(handle.close,handle)
    if ok and wrote and finished and closed then
        -- A second export might have claimed the final name during the write.
        local checked,moved=pcall(function()
            return dfhack.filesystem.exists(path)==false and os.rename(tmp,path)
        end)
        if checked and moved then return end
    end
    -- Only remove the staging file opened above. Never remove a final TSV,
    -- an occupied staging name, or a path we failed to open.
    local cleaned,removed=pcall(os.remove,tmp)
    assert(cleaned and removed,'Conflict export failed. A temporary file may remain.')
    error('Cannot finish writing the conflict snapshot')
end

function write(utc,text)
    assert(utc:match('^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$') and #text<=524288,'Invalid AWCS1 export')
    local root=dfhack.getDFPath()
    assert(type(root)=='string' and root:find('%S') and not root:find('%c'),'Game directory unavailable')
    assert(type(os.rename)=='function' and type(os.remove)=='function','Local snapshot export unavailable')
    local base='anvilweave-review-'..utc:sub(1,8)..'-'..utc:sub(10,15)
    for i=1,100 do
        local file=base..(i>1 and '-'..i or '')..'.tsv'
        local path=root..'/'..file
        local tmp=path..'.tmp'
        if dfhack.filesystem.exists(path)==false and dfhack.filesystem.exists(tmp)==false then
            publish(tmp,path,text)
            return file
        end
    end
    error('No free snapshot filename. Try again in a moment.')
end
