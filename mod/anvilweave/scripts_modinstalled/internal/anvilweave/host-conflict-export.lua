--@ module=true
-- Only the explicit review-export command writes a snapshot. A report
-- never controls its destination, extension or basename.
function timestamp()
    return os.date('!%Y%m%dT%H%M%SZ')
end

function write(utc,text)
    assert(utc:match('^%d%d%d%d%d%d%d%dT%d%d%d%d%d%dZ$') and #text<=524288,'Invalid AWCS1 export')
    local root=dfhack.getDFPath()
    assert(type(root)=='string' and root:find('%S') and not root:find('%c'),'Game directory unavailable')
    local base='anvilweave-review-'..utc:sub(1,8)..'-'..utc:sub(10,15)
    for i=1,100 do
        local file=base..(i>1 and '-'..i or '')..'.tsv'
        local path=root..'/'..file
        if dfhack.filesystem.exists(path)==false then
            local handle=assert(io.open(path,'wb'),'Cannot create a conflict snapshot')
            local ok,wrote=pcall(handle.write,handle,text)
            local closed=handle:close()
            assert(ok and wrote and closed,'Cannot finish writing the conflict snapshot')
            return file
        end
    end
    error('No free snapshot filename. Try again in a moment.')
end
