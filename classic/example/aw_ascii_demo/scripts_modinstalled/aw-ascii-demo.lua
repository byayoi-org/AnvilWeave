--@ module=true
-- Cosmetic marks, enabled by command only. Only live mode reads terrain.
local aw=reqscript('anvilweave')
local id='aw_ascii_demo'
aw.register(id,{version='0.5.0',requires={anvilweave='^1.54.21'}})

local function pair(x,y,z,left,right)
    return {{id='left',x=x,y=y,z=z,atlas=left,index=0},
            {id='right',x=x+5,y=y,z=z,atlas=right,index=0,layer=1,opacity=255}}
end

-- One marker per 16x16 region, anchored to the world even at clipped edges.
local function center(r)
    local mid=r.size//2
    local x=r.x1+(mid-r.x1)%r.size
    local y=r.y1+(mid-r.y1)%r.size
    if x<=r.x2 and y<=r.y2 then return x,y end
end

local function grid(r)
    local x,y=center(r)
    if not x then return {} end
    local even=(x//r.size+y//r.size+r.z)%2==0
    return {{x=x,y=y,z=r.z,atlas=even and 'probe' or 'stripe',index=0}}
end

-- One fresh designation per requested region, even when paused. Never
-- inspect liquid on hidden tiles or keep a game object between calls.
local function landmark(r)
    local x,y=center(r)
    if not x then return {} end
    local ok,d=pcall(dfhack.maps.getTileFlags,x,y,r.z)
    if not ok or not d or d.hidden~=false then return {} end
    local depth=d.flow_size
    if type(depth)~='number' then return {} end
    return {{x=x,y=y,z=r.z,atlas=depth>0 and 'stripe' or 'probe',index=0}}
end

function stop()
    if handle then handle:stop() end
    handle,markers=nil,nil
end

function swap()
    if not handle or handle:status().closed then return nil,'not_started' end
    if not markers then return nil,'not_pair' end
    if not (handle.setTiles and handle.patchTiles) then return nil,'requires_ascii_0.3' end
    -- Keep the original world coordinates even if the camera has moved.
    local left,right=markers[1],markers[2]
    local changed=pair(left.x,left.y,left.z,right.atlas,left.atlas)
    local ok,why=handle:patchTiles(changed,{})
    if ok then markers=changed end
    return ok,why
end

function refresh()
    if not handle or handle:status().closed then return nil,'not_started' end
    if markers then return nil,'not_regions' end
    return handle:invalidateRegions()
end

local function open_demo(stream,watch)
    -- Preserve active fixed markers if an older component cannot stream.
    if stream and handle and not handle:status().closed and
            not (handle.onRegion and handle.invalidateRegions) then
        return nil,'requires_ascii_0.4'
    end
    if not dfhack.findScript('anvilweave-ascii') then return nil,'not_installed' end
    local map=reqscript('anvilweave-ascii')
    if map.API~=1 then return nil,'unsupported_api' end
    local cap,why=map.capability()
    if not cap then return nil,why end
    if watch and not (cap.terrain_watch and cap.adaptive and cap.composition) then
        return nil,'requires_ascii_0.5'
    end
    if watch and not (dfhack.maps and dfhack.maps.getTileFlags) then return nil,'terrain_unavailable' end
    local v,err=map.viewport()
    if not v or (not stream and v.x2-v.x1<5) then return nil,err or 'no_area' end
    stop()
    local h,code=map.open(aw.mod(id,1))
    if not h then return nil,code end
    if stream and not (h.onRegion and h.invalidateRegions) then
        h:stop()
        return nil,'requires_ascii_0.4'
    end
    for _,key in ipairs{'probe','stripe'} do
        local n,failure=h:atlas(key,key..'.png',16,16)
        if not n then h:stop();return nil,failure end
    end
    local ok,failure,tiles
    if watch then
        if not h.composition then h:stop();return nil,'requires_ascii_0.5' end
        ok,failure=h:composition{group='aw.demo.landmark',priority=0}
        if ok then
            ok,failure=h:onRegion(landmark,{prefetch=0,loads_per_frame=4,max_regions=128,
                budget_us=900,watch='terrain',checks_per_frame=1})
        end
    elseif stream then
        ok,failure=h:onRegion(grid,{prefetch=1,loads_per_frame=4,max_regions=128})
    else
        local x,y=(v.x1+v.x2-5)//2,(v.y1+v.y2)//2
        tiles=pair(x,y,v.z,'probe','stripe')
        if h.setTiles and h.patchTiles then
            ok,failure=h:setTiles(tiles)
        else
            -- Classic ASCII 0.2 still supports the original two fixed markers.
            ok,failure=h:onFrame(function() return tiles end)
        end
    end
    if not ok then h:stop();return nil,failure end
    handle,markers=h,tiles
    return true
end

function start()
    return open_demo(false)
end

function regions()
    return open_demo(true)
end

function live()
    return open_demo(true,true)
end

if not dfhack_flags.module then
    if (...)=='stop' then stop()
    else
        local actions={swap=swap,regions=regions,live=live,refresh=refresh}
        local action=actions[...] or start
        local ok,why=action()
        if not ok then print('ASCII markers unavailable ('..why..')') end
    end
end
