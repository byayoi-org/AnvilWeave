--@ module=true
-- All game-specific audio settings and native calls stay at this boundary.
local hosts=reqscript('internal/anvilweave/hosts')
local components=reqscript('internal/anvilweave/components')
local driver,failed

function status()
    if failed then return failed end
    if driver then return 'ready' end
    local state=components.status('audio-v1')
    if state~='verified' then return state end
    local h=hosts.info()
    if not hosts.accepts('audio-v1',h,h.dfhack) or _VERSION~='Lua 5.3' or
            string.packsize('T')~=8 or not package.loadlib then return 'unsupported' end
    return 'ready'
end

local function load_driver()
    local path,why=components.audio_path()
    if not path then return nil,why end
    local open=package.loadlib(path,'luaopen_anvilweave_audio')
    if not open then return nil,'load_failed' end
    local api=open()
    if type(api)~='table' then return nil,'unsupported' end
    for _,name in ipairs{'play','active','volume','stop','close'} do
        if type(api[name])~='function' then return nil,'unsupported' end
    end
    return api
end

-- Missing settings must not accidentally bypass the player's mute.
local function level(bus)
    local media=df.global.init.media
    if media.flag.SOUND_OFF then return 0 end
    local master=media.volume_master
    local volume
    if bus=='ui' then volume=media.volume_ui_fort else volume=media.volume_sfx_fort end
    if master>=0 and master<=255 and volume>=0 and volume<=255 then
        return master*volume/(255*255)
    end
end

function gain(bus)
    local ok,v=pcall(level,bus)
    if ok and v then return v end
    return nil,'settings_unavailable'
end

function play(slot,sample,volume)
    if not driver then
        local state=status()
        if state~='ready' then return false,state end
        local ok,result,why=pcall(load_driver)
        if not ok or not result then
            failed=ok and why or 'load_failed'
            return false,failed
        end
        driver=result
    end
    local ok,result,why=pcall(driver.play,slot,sample.pcm,sample.rate,sample.channels,volume)
    if not ok then return false,'play_failed' end
    return result,why
end

function active(slot)
    if not driver then return false end
    local ok,result=pcall(driver.active,slot)
    if ok then return result end
    return nil
end

function volume(slot,v)
    if not driver then return false end
    local ok,result=pcall(driver.volume,slot,v)
    return ok and result
end

function stop(slot)
    if not driver then return false end
    local ok,result=pcall(driver.stop,slot)
    return ok and result
end

function close()
    if driver then pcall(driver.close) end
end
