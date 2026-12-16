if action and action ~= 'status' then qerror(usage) end
local row = aw.lifecycle(ID).mods[1]
m:log(('Lifecycle %s. Starts %d. See anvilweave ui debug %s for pauses.'):format(
    row.status, row.attempts, ID))
