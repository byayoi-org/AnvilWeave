-- Different installed packages cannot borrow another registered client.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local cache={}
df={global={world={frame_counter=0}}}
local function ready() return true end
dfhack={onStateChange={},isSiteLoaded=ready,isMapLoaded=ready,world={isFortressMode=ready},
    printerr=error,persistent={getSiteData=function() end}}
function reqscript(key)
    if not cache[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        cache[key]=env
    end
    return cache[key]
end
local aw=reqscript('anvilweave')
local function entry(package,name,body)
    local filename='@/game/mods/'..package..'/scripts_modinstalled/'..name..'.lua'
    return assert(load(body,filename,'t',{aw=aw,assert=assert}))
end
entry('one','one',"aw.register('one',{version='1.0.0'})")()
local client=aw.mod('one')
for _,method in ipairs{'receiveRemote','remoteRequest','approveRemote','sendMessage','importRemote'} do
    local other=entry('two','two',"local m=...;local v,code=m:"..method.."();assert(not v and code=='permission_denied')")
    other(client)
end
entry('one','internal/one/settings',"local m=...;local result=m:relayStatus();assert(result and not result.remote)")(client)
print('PASS installed package boundaries and independent offline client')
