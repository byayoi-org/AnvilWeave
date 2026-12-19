--@ module=true
-- The SDK writes a data file separately. No access at module load, and no
-- caller-controlled directory, filename or other file named by the report.
local LIMIT=128*1024

local function contents(file)
    local size=file:seek('end')
    if not size or size<0 then return nil,'unavailable','read_failed' end
    if size>LIMIT then return nil,'invalid','too_large' end
    if file:seek('set',0)~=0 then return nil,'unavailable','read_failed' end
    local text,err=file:read(LIMIT+1)
    if size==0 and not text and not err then text='' end
    if not text or #text~=size then return nil,'unavailable','read_failed' end
    return text
end

function read()
    local ok,base=pcall(dfhack and dfhack.getDFPath)
    if not ok or type(base)~='string' or base=='' or base:find('%c') then
        return nil,'unavailable','read_failed'
    end
    local opened,file,_,errno=pcall(io.open,base..'/dfhack-config/anvilweave-review.tsv','rb')
    if not opened then return nil,'unavailable','read_failed' end
    if not file then
        if errno==2 then return nil,'absent','not_found' end
        return nil,'unavailable','read_failed'
    end
    local success,text,status,reason=pcall(contents,file)
    local closed,result=pcall(file.close,file)
    if not success or not closed or not result then return nil,'unavailable','read_failed' end
    return text,status,reason
end
