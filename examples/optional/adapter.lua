-- Optional AnvilWeave integration. Copy into your mod's own script directory.
--@ module=true

local function lookup(id, mode)
    local aw = reqscript('anvilweave')
    if aw.API ~= 1 or type(aw.VERSION) ~= 'string' or not aw.VERSION:match('^1%.%d+%.%d+$') then
        return nil, 'expected AnvilWeave 1.x'
    end
    if mode == 'base' then
        -- Only pre-1.1 packages use the throwing API. Never bypass a denial
        -- from tryMod by retrying through mod.
        if aw.VERSION:match('^1%.0%.') then return aw.mod(id, 1) end
    elseif mode ~= nil then
        return nil, 'unknown adapter mode'
    elseif aw.COOP_API ~= 1 then
        return nil, 'AnvilWeave cooperation API 1 unavailable'
    end
    return aw.tryMod(id, 1)
end

-- No registration, negative cache, or retained fortress handles. Call once
-- when setting up the integration and again on the next map load.
function connect(id, mode)
    local ok, client, why = pcall(lookup, id, mode)
    if ok and type(client)=='table' and rawget(client,'id')==id then return client end
    if not ok then why = client end
    return nil, type(why)=='string' and why or 'AnvilWeave client unavailable'
end
