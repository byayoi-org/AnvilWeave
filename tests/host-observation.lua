-- The launcher badge must use the same host observation as the watch.
-- Independent callers must still see host and dependency changes immediately.
local modules={}
function reqscript(path)
    if not modules[path] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..path..'.lua','t',env))()
        modules[path]=env
    end
    return modules[path]
end
local calls,version,hack,platform=0,'v0.53.18 win64 STEAM','53.18-r1','WIN64'
local function ready() return true end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    getDFVersion=function() calls=calls+1;return version end,
    getDFHackVersion=function() calls=calls+1;return hack end,
    getOSType=function() calls=calls+1;return platform end,
    persistent={getSiteData=function(_,fallback) return fallback end}}
local function internal(key) return reqscript('internal/anvilweave/'..key) end
local reg=internal('registry')
reg.init('1.54.22')
local hosts,watch=internal('hosts'),internal('compat-watch')
assert(reg.declare('guard',{version='1.0.0',compatibility={df='53.18'}},'example'))
local previous=hosts.info()
assert(previous==hosts.info(previous) and previous~=hosts.info())
assert(previous.platform=='windows' and previous.df=='53.18')
watch.pending(true)
local _,sample=watch.pending(true)
assert(sample and not reg.has_blocked(sample))
calls=0
for _=1,100 do
    local pending,current=watch.pending(true)
    assert(not pending and current==sample and not reg.has_blocked(current))
end
assert(calls==300)
-- The registry can change between badge lookup and paint, e.g. during relayout.
assert(reg.declare('consumer',{version='1.0.0',requires={missing='*'}},'test'))
assert(reg.has_blocked(sample))
reg.forget('consumer','test')
assert(not reg.has_blocked())
version='53.19'
assert(reg.has_blocked() and hosts.info(previous)~=previous)
version='v0.53.18 win64 STEAM'
assert(not reg.has_blocked())
hack,platform='53.18-r2','linux'
local newer=hosts.info(previous)
assert(newer~=previous and newer.platform=='linux' and newer.dfhack==hack)
dfhack.getDFVersion=function() error('getter failed') end
local lost=hosts.info(newer)
assert(lost~=newer and not lost.df and not lost.df_raw and reg.has_blocked())
print('PASS shared launcher observation, live getters, relayout invalidation, host changes and failed reads')
