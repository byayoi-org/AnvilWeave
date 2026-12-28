--@ module=true
-- Horizontal art direction shared by opt-in particles. region_daily_winds
-- describes morning land/sea and mountain/valley tendencies only. Neither
-- the amplitude nor the visual return cycle is a live velocity reading.
local root='internal/anvilweave/'
local cycle={0,1,2,1,0,-1,-2,-1}
local function coord(n)
    return type(n)=='number' and n>=0 and n<=32767 and math.tointeger(n)
end

local function region()
    local site=reqscript(root..'host-site').current()
    local pos=site and site.pos
    if not pos or not coord(pos.x) or not coord(pos.y) then return end
    return reqscript(root..'hosts').region_biome(pos.x,pos.y)
end

local function morning(biome)
    local flags=biome and biome.wind
    if not flags then return end
    local function bit(v)
        if v==1 or v==true then return true end
        if v==0 or v==false then return false end
    end
    local function direction(name)
        local a,b=bit(flags[name..'_1']),bit(flags[name..'_2'])
        if a~=nil and b~=nil then return a or b end
    end
    local e,w=direction('east'),direction('west')
    if e==nil or w==nil then return end
    if e~=w then return e and 1 or -1 end
    if e then return end
    local n,s=direction('north'),direction('south')
    if n~=nil and s~=nil and n~=s then return 0 end
end

-- DFHack's region_map_entry exposes field_AIRMASS_X/Y as signed int16.
-- Their units are unspecified. Use the X sign for horizontal art only,
-- never as local wind speed. A zero X includes vertical airflow.
local function components(biome)
    return biome.air_x,biome.air_y
end

local function component(v)
    return type(v)=='number' and v>=-32768 and v<=32767 and math.tointeger(v)
end

-- One opt-in source per loaded world. The public wrapper authenticates the
-- owner. Release the callback on unload and discard in-flight stale samples.
local provider,reading
function set_provider(owner,callback)
    if type(owner)~='string' or owner=='' or callback~=nil and type(callback)~='function' then
        return nil,'argument'
    end
    if provider and provider.owner~=owner then return nil,'provider_busy' end
    provider=callback and {owner=owner,read=callback}
    return true
end

function clear_provider()
    provider,reading=nil,nil
    return true
end

local function sign(x)
    return x<0 and -1 or x>0 and 1 or 0
end

-- Octants in map coordinates (+Y south). This describes the input vector,
-- not a measured local wind speed. Zero horizontal input can still point N/S.
local function heading(x,y)
    local h=x<0 and 'W' or 'E'
    local v=y<0 and 'N' or 'S'
    if x==0 then return y~=0 and v or 'none' end
    if math.abs(y)<math.abs(x)*0.414213562373095 then return h end
    if math.abs(x)<math.abs(y)*0.414213562373095 then return v end
    return v..h
end

local function normalized(n)
    return type(n)=='number' and n>=-1 and n<=1
end

local function external()
    local source=provider
    if source and not reading then
        reading=source
        local valid,value=pcall(source.read)
        if reading==source then reading=nil end
        if source~=provider or not valid then return end
        if type(value)=='table' then
            local x,y=rawget(value,'x'),rawget(value,'y')
            if normalized(x) and normalized(y) then
                return sign(x),'provider',{live=true,scope='provider',value=x,x=x,y=y,heading=heading(x,y)}
            end
        elseif normalized(value) then
            return sign(value),'provider',{live=true,scope='provider',value=value}
        end
    end
end

local function regional(biome,scope)
    if biome then
        local read,x,y=pcall(components,biome)
        if read and component(x) and component(y) then
            return sign(x),'region_airmass',{air_x=x,air_y=y,live=false,scope=scope,heading=heading(x,y)}
        end
        local known,value=pcall(morning,biome)
        if known and value~=nil then return value,'region_morning',{live=false,scope=scope} end
    end
end

local function site_reading()
    local ok,biome=pcall(region)
    if ok then
        local s,tag,info=regional(biome,'site_region')
        if s then return s,tag,info end
    end
    return nil,'unavailable'
end

local function visible(x,y,z)
    if not (coord(x) and coord(y) and coord(z)) then return false end
    local host=reqscript(root..'hosts')
    local w,h,d=host.dimensions()
    if x>=w or y>=h or z>=d then return false end
    local b=host.tile_block(x,y,z)
    if not b then return false end
    local hidden=b.designation[x%16][y%16].hidden
    return hidden==false or hidden==0
end

local function tile_region(x,y,z)
    local maps=dfhack and dfhack.maps
    if not maps or not maps.getTileBiomeRgn then return end
    local a,b=maps.getTileBiomeRgn(x,y,z)
    if coord(a) and coord(b) then return a,b end
end

local function biome_at(a,b)
    return reqscript(root..'hosts').region_biome(a,b)
end

local function tile_reading(a,b)
    local ok,biome=pcall(biome_at,a,b)
    if ok then return regional(biome,'tile_region') end
end

-- No coordinates retains the 0.39 site observation. A visible tile may
-- belong to a different region. Missing tile-biome support falls back
-- to the site, never to a neighbour or a synthetic animation cycle.
function observed(x,y,z)
    local at=x~=nil or y~=nil or z~=nil
    if at then
        local ok,valid=pcall(visible,x,y,z)
        if not ok or not valid then return nil,'unavailable' end
    end
    local s,tag,info=external()
    if s then return s,tag,info end
    if at then
        local ok,a,b=pcall(tile_region,x,y,z)
        if ok and a then
            s,tag,info=tile_reading(a,b)
            if s then return s,tag,info end
        end
    end
    return site_reading()
end

-- Internal, for visible flags already validated by keep.lua. Cache only
-- labels for this projection. Never retain host objects across frames.
local function flag(s)
    return s==1 and 'east' or s==-1 and 'west' or 'still'
end

function flag_reader()
    local override=external()
    if override then
        local label=flag(override)
        return function()return label end
    end
    local labels,default={}
    return function(x,y,z)
        local ok,a,b=pcall(tile_region,x,y,z)
        local k=ok and a and ((a<<16)|b) or -1
        if labels[k] then return labels[k] end
        local reading=k~=-1 and tile_reading(a,b)
        if reading then labels[k]=flag(reading)
        else
            default=default or flag(site_reading())
            labels[k]=default
        end
        return labels[k]
    end
end

local function site_morning()
    return morning(region())
end

local function read_time()
    return reqscript(root..'host-time').year_tick()
end

function sample()
    local ok,t=pcall(read_time)
    if not ok or type(t)~='number' or t<0 or not math.tointeger(t) then
        return 0,'unavailable',0
    end
    local amount=cycle[(t%1200)//150+1]
    local known,basis=pcall(site_morning)
    if known and basis~=nil then return amount*basis,'region_morning',basis end
    return amount,'visual_cycle',1
end
