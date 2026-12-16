--@ module=true
-- Only a local player file can enable a pinned component. Never load from a
-- mod path, an endpoint-provided path, a save, or a caller-supplied table.
local hosts=reqscript('internal/anvilweave/hosts')
local hash=reqscript('internal/anvilweave/sha256').digest
local wire=reqscript('internal/anvilweave/wire')
local pinned,driver
local function read(path,limit)
    local f,_,err=io.open(path,'rb')
    if not f then
        if err==2 and not dfhack.filesystem.exists(path) then return '' end
        return nil,'ledger_io'
    end
    local size=f:seek('end')
    local data=size and size<=limit and f:seek('set',0) and f:read('a')
    if not f:close() or not data or #data~=size then return nil,'ledger_io' end
    return data
end
local function component(base,digest)
    if driver then
        if pinned~=base..digest then return nil,'adapter_version' end
        return driver
    end
    local h=hosts.info()
    if not hosts.accepts('delivery-iron-v1',h,h.dfhack) or _VERSION~='Lua 5.3'
        or string.packsize('T')~=8 or not package.loadlib then return nil,'unsupported_host' end
    local path=base..'/awrelay.dll'
    local bytes=read(path,4*1024*1024)
    if not bytes or bytes=='' then return nil,'adapter_missing' end
    if hash(bytes)~=digest then return nil,'adapter_version' end
    local open=package.loadlib(path,'luaopen_awrelay')
    if not open then return nil,'adapter_missing' end
    local api=open()
    if type(api)~='table' or api.api~=1 then return nil,'adapter_version' end
    for _,key in ipairs{'random','verify','lock','check','commit'} do
        if type(api[key])~='function' then return nil,'adapter_version' end
    end
    pinned,driver=base..digest,api
    return api
end
function active()
    local fs=rawget(dfhack,'filesystem')
    return fs and fs.getBaseDir and fs.exists and
        fs.exists(fs.getBaseDir():gsub('[/\\]+$','')..'/anvilweave-relay-v1.conf')
end
function clock() return os.time() end
function connect(id,fortress)
    local fs=rawget(dfhack,'filesystem')
    if not fs or not fs.getBaseDir or not fs.exists then return nil,'offline' end
    local base=fs.getBaseDir():gsub('[/\\]+$','')
    local text=read(base..'/anvilweave-relay-v1.conf',4096)
    if not text or text=='' then return nil,'offline' end
    local mode,service,kid,public,endpoint,bound,digest,permissions=text:match(
        '^AWC1|(%a+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([%w_.=,%-]+)\r?\n?$')
    if not (wire.token(service) and wire.token(kid) and wire.hex(public) and wire.token(endpoint)
        and wire.hex(bound) and wire.hex(digest) and (mode=='test' or mode=='live')
        and (mode=='test')==(service:sub(1,5)=='test.')) then return nil,'untrusted' end
    if bound~=fortress then return nil,'wrong_binding' end
    local allow={}
    for item in (permissions..','):gmatch('([^,]*),') do
        local mod,role=item:match('^([^=]+)=(%a+)$')
        if not wire.token(mod) or allow[mod] or (role~='delivery' and role~='messages') then
            return nil,'untrusted'
        end
        allow[mod]=role
    end
    if not allow[id] then return nil,'permission_denied' end
    local api,err=component(base,digest)
    if not api then return nil,err end
    local ok,why=api.lock(base)
    if not ok then return nil,why end
    local pulse=read(base..'/aw-relay-online.txt',256) or ''
    local s,e,t=pulse:match('^([^|]+)|([^|]+)|(%d+)\r?\n?$')
    local age=clock()-(tonumber(t) or 0)
    return {base=base,service=service,endpoint=endpoint,public=public,kid=kid,fortress=bound,
        stamp=text,random=api.random,verify=api.verify,mode=mode,delivery=allow[id]=='delivery',
        online=s==service and e==endpoint and age>=0 and age<=6 or false,
        -- The original bridge can lock a second existing local root. Never
        -- append version-2 rows to the AWX1 file, even during recovery.
        cargo=fs.exists(base..'/dfhack-config') and function()
            local dir=base..'/dfhack-config'
            local locked,reason=api.lock(dir)
            if not locked then return nil,reason end
            return {base=dir,read=function()
                local bytes,why=read(dir..'/anvilweave-remote-v1.log',8388608)
                if not bytes then return nil,why end
                local valid,err=api.check(dir,bytes)
                if not valid then return nil,err end
                return bytes
            end,append=function(prev,block) return api.commit(dir,prev,block) end}
        end or nil,
        read=function()
            local data,reason=read(base..'/anvilweave-remote-v1.log',8388608)
            if not data then return nil,reason end
            local valid,code=api.check(base,data)
            if not valid then return nil,code end
            return data
        end,
        append=function(prev,block) return api.commit(base,prev,block) end}
end
