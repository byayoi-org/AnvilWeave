-- Supply the same callback guard as the DFHack runtime.
local function module(name)
    local env=setmetatable({},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/'..name..'.lua','t',env))()
    return env
end
local claims,sync=module('claims'),module('synchronous')
return {new=function(name,report) return claims.new(name,report,sync.call) end}
