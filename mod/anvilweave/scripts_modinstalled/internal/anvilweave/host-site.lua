--@ module=true
-- Keep storage format, validation and migrations with their respective owners.
local function read_loaded()
    return dfhack.isSiteLoaded()
end

function loaded()
    local ok,value=pcall(read_loaded)
    return ok and value==true
end

function id() return df.global.plotinfo.site_id end

-- Stable across directory renames, translated world names, saves and reloads.
-- A copied world deliberately retains its origin. This is not proof of
-- freshness: a separate receipt is required to detect a divergent timeline.
function world_origin()
    local p=df.global.world.worldgen.worldgen_parms
    local parts={'worldgen-v1'}
    for _,k in ipairs({'seed','history_seed','name_seed','creature_seed'}) do
        local s=p[k]
        if type(s)~='string' or #s==0 then return end
        parts[#parts+1]=#s..':'..s
    end
    if not (p.dim_x>0 and p.dim_y>0) then return end
    parts[#parts+1]=p.dim_x..'x'..p.dim_y
    return table.concat(parts,'/')
end

function current()
    return dfhack.world.getCurrentSite and dfhack.world.getCurrentSite()
end

function read(path)
    local saved=dfhack.persistent.getSiteData(path)
    if saved==nil and dfhack.persistent.getSiteDataString then
        -- The JSON helper can map a top-level false/null to the default.
        assert(not dfhack.persistent.getSiteDataString(path),'invalid saved record for '..path)
    end
    return saved
end

-- DFHack may return nil on success. Callers distinguish an explicit refusal.
function write(path,record)
    return dfhack.persistent.saveSiteData(path,record)
end

function delete(path)
    return dfhack.persistent.deleteSiteData(path)
end
