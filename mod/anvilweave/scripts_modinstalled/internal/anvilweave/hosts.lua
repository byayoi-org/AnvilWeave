--@ module=true
local policies=reqscript('internal/anvilweave/host-policies').list()

function profiles()
    local result={}
    for key,rows in pairs(policies) do
        result[key]={}
        for i,p in ipairs(rows) do
            result[key][i]={df=p.df,platform=p.platform,releases={table.unpack(p.releases)}}
        end
    end
    return result
end

function known(key) return policies[key]~=nil end

-- On the first explicit warmup only, avoid DFHack resolving an uncached
-- script twice. These modules only define readers and are bound by the
-- simulation service. Leave the host's environments and lifecycle intact.
local inventory_modules={
    ['internal/anvilweave/simulation']=true,
    ['internal/anvilweave/sim-snapshot']=true,
    ['internal/anvilweave/sim-inventory']=true,
    ['internal/anvilweave/sim-access']=true,
}
function inventory_reader(path,preparing)
    if inventory_modules[path] then
        inventory_modules[path]=nil
        if preparing and type(dfhack.run_script_with_env)=='function' then
            local h=info()
            if accepts('fortress-lua',h,h.dfhack) then
                local _,module=dfhack.run_script_with_env(nil,path,{module=true,module_strict=true})
                return assert(module,'inventory module missing')
            end
        end
    end
    return reqscript(path)
end

function accepts(key,h,release)
    for _,p in ipairs(policies[key]) do
        if h.platform==p.platform and h.df==p.df and
                (h.df_raw==p.df or (p.platform=='windows' and h.df_raw=='v0.'..p.df..' win64 STEAM')) then
            for _,allowed in ipairs(p.releases) do
                if allowed==release then return true end
            end
        end
    end
    return false
end

function describe(key)
    local labels={}
    for i,p in ipairs(policies[key]) do
        labels[i]=('%s DF %s / %s'):format(p.platform,p.df,table.concat(p.releases,' or '))
    end
    if #labels==0 then
        local state,file=reqscript('internal/anvilweave/components').status(key)
        return ('component %s%s'):format(state or 'unavailable',file and ' '..file or ''),state
    end
    return table.concat(labels,' | ')
end

local function read(getter)
    local ok,s=pcall(getter)
    if ok and type(s)=='string' and s:find('%S') then return s end
end
function release() return read(dfhack.getDFHackVersion) end
-- Only the registry supplies its private previous snapshot. Re-read all
-- three getters so a replaced host or a failed getter is noticed immediately.
function info(previous)
    local raw=read(dfhack.getDFVersion)
    local platform=read(dfhack.getOSType)
    if platform then
        platform=platform:lower()
        if platform=='win32' or platform=='win64' then platform='windows' end
    end
    local hack=release()
    if previous and previous.df_raw==raw and previous.platform==platform and
            previous.dfhack==hack then return previous end
    local df=raw and raw:match('^v?([^%s]+)')
    if df then
        df=df:gsub('^0%.(%d+%.%d+)$','%1')
        if not df:match('^%d+%.%d+$') then df=nil end
    end
    return {df=df,df_raw=raw,dfhack=hack,platform=platform}
end

-- One refresh for the whole audit, regardless of how many mods depend on
-- the same plugin. Never pass mod-controlled arguments to a command.
function plugin_inventory()
    local ok, text, rc = pcall(dfhack.run_command_silent, 'plug')
    if not ok or rc~=0 or type(text)~='string' then return end
    local rows, header, incomplete = {}, false, false
    for line in text:gmatch('[^\r\n]+') do
        if line:match('^%s*Name%s+State%s+Cmds%s+Enabled%s*$') then
            header = true
        elseif line:find('%S') then
            local name,state,flag = line:match('^%s*(%S+)%s+(%S+)%s+%d+%s+(%S+)%s*$')
            if name and (flag=='enabled' or flag=='disabled' or flag=='n/a') then
                local previous=rows[name]
                if not previous then
                    rows[name]={state=state,flag=flag}
                elseif previous.state~=state or previous.flag~=flag then
                    -- Never let a later row resolve contradictory evidence.
                    rows[name]={state='unknown',flag='n/a'}
                    incomplete=true
                end
            else
                incomplete = true
            end
        end
    end
    if header then return rows, incomplete end
end

-- Keep registration and diagnostics available if a host query disappears.
-- Only explicit booleans establish a live session (0 is truthy in Lua).
local function read_fortress(require_map)
    return (not require_map or dfhack.isMapLoaded()==true) and dfhack.world.isFortressMode()==true
end

local function check_fortress(require_map)
    local ok,active=pcall(read_fortress,require_map)
    return ok and active
end

function fortress_mode() return check_fortress(false) end
-- A process-local identity hint for a freshly looked-up object. Never
-- dereference, serialize or return this value to a consumer.
function supports_instance_stamp() return type(df.sizeof)=='function' end
function instance_stamp(obj)
    local _,value=df.sizeof(obj)
    if type(value)=='number' and math.tointeger(value) and value>0 then return value end
end

function find_unit(id) return df.unit.find(id) end
function unit_name(u) return dfhack.units.getReadableName(u) end
function unit_position(u) return dfhack.units.getPosition(u) end
function is_citizen(u) return dfhack.units.isCitizen(u) end
function is_active(u) return dfhack.units.isActive(u) end
function sim_visible(u) return dfhack.units.isVisible(u) end
function sim_box(a)
    return dfhack.units.getUnitsInBox(a.x1,a.y1,a.z1,a.x2,a.y2,a.z2)
end
function sim_animal(u) return dfhack.units.isAnimal(u) end
function is_alive(u) return dfhack.units.isAlive(u) end
function is_dead(u) return dfhack.units.isDead(u) end
function service_facts(u)
    local units=dfhack.units
    return units.isAdult(u),units.isSane(u),units.isCitizen(u,true),units.isFortControlled(u)
end
function stress_category(u) return dfhack.units.getStressCategory(u) end
function profession_name(u) return dfhack.units.getProfessionName(u) end
function physical_value(u,key) return dfhack.units.getPhysicalAttrValue(u,key) end
function mental_value(u,key) return dfhack.units.getMentalAttrValue(u,key) end
function effective_skill(u,key) return dfhack.units.getEffectiveSkill(u,key) end
function total_experience(u,key) return dfhack.units.getExperience(u,key,true) end
function eligible_worker(u,labor)
    local units=dfhack.units
    return units.isAdult(u) and units.isAlive(u) and units.isActive(u)
        and units.isSane(u) and units.isCitizen(u)
        and (labor==nil or units.isValidLabor(u,labor))
end

function valid_tile(x,y,z) return dfhack.maps.isValidTilePos(x,y,z) end
function tile_visible(x,y,z) return dfhack.maps.isTileVisible(x,y,z) end
function walkable_group(pos) return dfhack.maps.getWalkableGroup(pos) end
function access_supported()
    local maps,units=dfhack.maps,dfhack.units
    return not not (maps and maps.isValidTilePos and maps.isTileVisible and maps.getTileBlock
        and maps.getWalkableGroup and units and units.getCitizens and units.isCitizen
        and units.isActive and units.isAlive and units.isAdult and units.isSane)
end
function tile_block(x,y,z) return dfhack.maps.getTileBlock(x,y,z) end
function plant_at(x,y,z) return dfhack.maps.getPlantAtTile(x,y,z) end

-- Optional world data has an explicit unknown state. Do not turn an
-- unreadable weather or region into a fabricated observation.
local function optional(getter,...)
    if not getter then return end
    local ok,value=pcall(getter,...)
    if ok then return value end
end
function weather()
    return optional(dfhack.maps and dfhack.maps.getCurrentWeather)
end
function biome_type(x,y)
    return optional(dfhack.maps and dfhack.maps.getBiomeType,x,y)
end
function region_biome(x,y)
    return optional(dfhack.maps and dfhack.maps.getRegionBiome,x,y)
end

-- Keep native calls behind one adapter. Missing reads must not turn into
-- an empty population, bogus coordinates or a partially restored setting.
function in_fortress()
    return check_fortress(true)
end

function citizens()
    return dfhack.units.getCitizens(true)
end

local function dimension(v)
    return type(v)=='number' and math.tointeger(v) and v>0
end

function dimensions()
    local x,y,z=dfhack.maps.getTileSize()
    assert(dimension(x) and dimension(y) and dimension(z),'Invalid map dimensions')
    return x,y,z
end

-- Reading a plugin's state is explicit and separate from the read-only
-- version checks. Never guess "off" when DFHack changes a status label.
local flags={
    ['smooth-movement']={key='enabled',yes='enabled',no='disabled'},
    ['sprite flipping']={key='flip',yes='on',no='off'},
    ['lower z-level animation']={key='zlevel',yes='on',no='off'},
}
function movement(h)
    if not accepts('smooth-movement',h,h.dfhack) then
        return nil,'Unsupported smooth-movement host'
    end
    local ok,text,rc=pcall(dfhack.run_command_silent,'smooth-movement')
    if not ok or rc~=0 or type(text)~='string' then return nil,'smooth-movement is unavailable' end
    local state={}
    for line in text:gmatch('[^\r\n]+') do
        local label,value=line:match('^%s*(.-):%s*(.-)%s*$')
        local flag=flags[label]
        if flag then
            if state[flag.key]~=nil or (value~=flag.yes and value~=flag.no) then
                return nil,'Unexpected smooth-movement field '..label
            end
            state[flag.key]=value==flag.yes
        end
    end
    if state.enabled==nil or state.flip==nil or state.zlevel==nil then
        return nil,'Incomplete smooth-movement status'
    end
    return state
end

-- Walkable groups are a transient map index. During reindexing both a
-- positive and a negative comparison may describe an earlier map.
function route_pending() return df.global.world.reindex_pathfinding end
function passage_shape(p)
    local b=tile_block(p.x,p.y,p.z)
    if not b then return end
    local tile=b.tiletype[p.x%16][p.y%16]
    return df.tiletype_shape[df.tiletype.attrs[tile].shape]
end
function passage_building(p)
    local buildings=reqscript('internal/anvilweave/host-buildings')
    local b=buildings.at(p.x,p.y,p.z)
    if not b then return end
    local name=df.building_type[buildings.kind(b)]
    if name=='Door' or name=='Hatch' then return name,b.door_flags.closed end
    if name=='Bridge' then return name,b.gate_flags.raised end
    if name=='Floodgate' then return name,b.gate_flags.closed end
end
function existing_route(u,target)
    local path=u.path
    local dest=path.dest
    if dest.x~=target.x or dest.y~=target.y or dest.z~=target.z then return end
    local v=path.path
    local n=#v.x
    if n<1 or #v.y~=n or #v.z~=n then return end
    -- Report only a path DF has already stored for this exact endpoint.
    if v.x[n-1]==target.x and v.y[n-1]==target.y and v.z[n-1]==target.z then return n end
end
