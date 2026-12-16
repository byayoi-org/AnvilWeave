--@ module=true
-- Both media types resolve relative to the declaring Lua file.
local devices={CON=true,PRN=true,AUX=true,NUL=true,['CONIN$']=true,['CONOUT$']=true}
function relative(path,ext)
    assert(type(path)=='string' and #path<=240,'expected a relative media path')
    path=path:gsub('\\','/')
    assert(path:lower():sub(-#ext)==ext and path:sub(1,1)~='/' and
        not path:find('//') and not path:find('[%c:*?"<>|]'),'invalid relative media path')
    for part in path:gmatch('[^/]+') do
        local base=part:match('^[^.]*'):upper():gsub(' +$','')
        assert(not part:find('[. ]$') and not devices[base] and not base:match('^COM%d$')
            and not base:match('^LPT%d$'),'invalid media path component')
    end
    return path
end

function read_file(origin,relative_path,limit,invalid)
    if not origin or origin:sub(1,1)~='@' then return nil,'no_origin' end
    local dir=origin:sub(2):gsub('\\','/'):match('^.*/') or './'
    local path=dir..relative_path
    local f=io.open(path,'rb')
    if not f then return nil,'missing' end
    local ok,bytes=pcall(f.read,f,limit+1)
    f:close()
    if not ok or not bytes then return nil,invalid end
    if #bytes>limit then return nil,'too_large' end
    return bytes
end
