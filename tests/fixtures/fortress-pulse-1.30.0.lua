-- Run fortress-pulse in a loaded fortress. DFHack also scans this file at the title screen.
--@ module=true
local ID = 'fortress_pulse'
local ok, aw = pcall(reqscript, 'anvilweave')
if not ok or type(aw) ~= 'table' or aw.API ~= 1 or not aw.register then
    if dfhack_flags.module then return end
    qerror('fortress-pulse needs AnvilWeave 1.30.0 or later in 1.x. Install it and restart DFHack.')
end
---@cast aw AW.Core

aw.register(ID, {
    version='0.1.0',
    requires={anvilweave='^1.30.0'},
    compatibility=aw.HOST_API==1 and {profile='fortress-lua'} or nil,
    lifecycle=aw.HOST_API==1 and {
        start=function(client)
            local function update()
                client:watch('citizens', #client:cachedCitizenIds())
            end
            client:on('map.paused', 'census', update)
            update()
        end,
    } or nil,
})
if dfhack_flags.module then return end

local ready, why = aw.check(ID)
if not ready then qerror(tostring(why)..' Run anvilweave doctor.') end
local m, reason = aw.tryMod(ID, 1)
if not m then qerror(reason or 'Load a fortress first.') end
---@cast m AW.Client
local action, extra = ...
local usage = 'Usage: fortress-pulse [status]'
if extra then qerror(usage) end

-- Your mod starts here. Use public methods on m for this fortress only.
if action and action ~= 'status' then qerror(usage) end
m:log(('Citizens: %d. See anvilweave ui debug %s for the last sample.'):format(
    #m:cachedCitizenIds(), ID))
