-- Count pause events in the current fortress session.
--@ enable=true
--@ module=true

function isEnabled()
    return lamp_session ~= nil and lamp_session.enabled
end

function getManager()
    return lamp_session and lamp_session.manager
end

function getPauseCount()
    return lamp_session and lamp_session.pauses or 0
end

if dfhack_flags.module then return end

local function stop()
    dfhack.onStateChange[_ENV] = nil
    lamp_session = nil
end

local function update(enabled, manager)
    if not enabled and not manager then
        stop()
        return
    end
    if not dfhack.isSiteLoaded() or not dfhack.world.isFortressMode() then
        qerror('Load a test fortress first.')
    end
    local session = {enabled=enabled, manager=manager, pauses=getPauseCount()}
    dfhack.onStateChange[_ENV] = function(event)
        if lamp_session ~= session then return end
        if event == SC_MAP_UNLOADED or event == SC_WORLD_UNLOADED then
            stop()
        elseif event == SC_PAUSED and session.enabled then
            session.pauses = session.pauses + 1
        end
    end
    lamp_session = session
end

local command = ...
if dfhack_flags.enable then
    if getManager() then qerror('Legacy Lamp is managed by another tool.') end
    update(dfhack_flags.enable_state == true, nil)
elseif command == 'external' then
    update(isEnabled(), 'fixture_tool')
elseif command == 'release' then
    update(isEnabled(), nil)
elseif command == nil or command == 'status' then
    print(('Legacy Lamp %s, pauses=%d, manager=%s'):format(
        isEnabled() and 'on' or 'off', getPauseCount(), getManager() or 'none'))
else
    qerror('Use enable legacy-lamp, disable legacy-lamp, or legacy-lamp [status|external|release].')
end
