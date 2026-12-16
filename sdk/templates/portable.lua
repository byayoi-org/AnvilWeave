if action and action ~= 'status' then qerror(usage) end
m:log(('Citizens: %d. See anvilweave ui debug %s for the last sample.'):format(
    #m:cachedCitizenIds(), ID))
