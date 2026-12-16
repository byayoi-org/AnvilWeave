if action and action ~= 'status' then qerror(usage) end
m:withFeature('dimensions', function(client)
    local w, h, z = dfhack.maps.getTileSize()
    client:log(('Map size %d x %d x %d'):format(w, h, z))
end, function(client, missing)
    client:log('Map dimensions unavailable. '..missing)
end)
