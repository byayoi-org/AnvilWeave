-- Run in standalone Lua. Each core gets a fresh host and module cache. Only
-- plain save data and journal bytes survive a simulated restart.
local function copy(v)
    if type(v)~='table' then return v end
    local out={}
    for k,x in pairs(v) do out[k]=copy(x) end
    return out
end

local function boot(dir,adapters)
    local h={writes=0,errors={}}
    local function loaded() return h.site~=nil end
    local host=setmetatable({
        SC_MAP_LOADED=1,SC_MAP_UNLOADED=2,SC_WORLD_UNLOADED=3,SC_PAUSED=4,SC_UNPAUSED=5,
        df={global={world={frame_counter=0}}},qerror=error,
        dfhack={onStateChange={},isSiteLoaded=loaded,isMapLoaded=loaded,
            world={isFortressMode=loaded},printerr=function(s) h.errors[#h.errors+1]=s end,
            persistent={
                getSiteData=function(k,default)
                    if h.site[k]==nil then return default end
                    return copy(h.site[k])
                end,
                saveSiteData=function(k,v)
                    if h.fail then return false end
                    h.site[k]=copy(v)
                    h.writes=h.writes+1
                end,
                deleteSiteData=function(k) h.site[k]=nil;h.writes=h.writes+1 end,
            }},
    },{__index=_G})
    host._G=host
    local cache={}
    for key,adapter in pairs(adapters or {}) do
        cache['internal/anvilweave/host-'..key]=adapter
    end
    function host.reqscript(key)
        if not cache[key] then
            local env=setmetatable({dfhack_flags={module=true}},{__index=host})
            assert(loadfile(dir..'/scripts_modinstalled/'..key..'.lua','t',env))()
            cache[key]=env
        end
        return cache[key]
    end
    local aw=host.reqscript('anvilweave')
    h.aw=aw
    function h.command(...)
        local env=setmetatable({dfhack_flags={module=false},print=function() end},{__index=host})
        assert(loadfile(dir..'/scripts_modinstalled/anvilweave.lua','t',env))(...)
    end
    function h.scan(core,name)
        local parent=assert(core:match('^(.*)/anvilweave$'))
        local path=parent..'/'..name..'/scripts_modinstalled/'..name..'.lua'
        local env=setmetatable({dfhack_flags={module=true}},{__index=host})
        assert(loadfile(path,'t',env))()
    end
    local change=assert(host.dfhack.onStateChange.anvilweave)
    function h.enter(site)
        assert(not loaded())
        h.site=site
        change(host.SC_MAP_LOADED)
    end
    function h.pause() change(host.SC_PAUSED) end
    function h.leave()
        h.site=nil
        change(host.SC_MAP_UNLOADED)
        change(host.SC_WORLD_UNLOADED)
        assert(#h.errors==0,table.concat(h.errors,'\n'))
    end
    return h
end

-- Offline instrumentation can build its own isolated reference runtime.
if ...=='get_test_host' then return boot end
local folder=assert(debug.getinfo(1,'S').source:match('^@(.+[/\\])'))
local baseline=assert(os.getenv('AW_BASELINE_DIR'),'missing AW_BASELINE_DIR')
local target=assert(os.getenv('AW_TARGET_DIR'),'missing AW_TARGET_DIR')
for _,test in ipairs{'api','records','controls','demo','sharing','delivery','relay','cargo'} do
    assert(loadfile(folder..test..'.lua','t'))(boot,baseline,target,copy)
end
