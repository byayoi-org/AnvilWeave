-- Local, paused QA only. No supplied positions, orders, watches or path exports.
-- assert(assert(loadfile('fortress-obstacle-survey.lua'))('test-copy'))
local guard=...
if guard~='test-copy' or select('#',...)~=1 then return nil,'invalid_argument' end
if not (dfhack.isSiteLoaded() and dfhack.world.isFortressMode() and df.global.pause_state
    and (dfhack.getSavePath() or ''):gsub('\\','/'):match('/QA_[%w_-]+$')) then
    return nil,'paused_test_copy_required'
end
local aw=reqscript('anvilweave')
if not aw.check('anvilweave','^1.52.0') or aw.TERRAIN_API~=1 or aw.BUILDING_API~=1 then
    return nil,'unsupported'
end
local tag='qa_aw_obstacle_survey'
for _,mod in ipairs(aw.diagnose()) do if mod.id==tag then return nil,'id_in_use' end end
local function same(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function barriers(m)
    local g=df.global
    local d=g.plotinfo.main.custom_difficulty
    local flags,speeds={},{}
    for _,k in ipairs{'sieges','no_digging_invaders','no_deconstructing_invaders','no_building_invaders'} do
        if type(d.flags[k])=='boolean' then flags[#flags+1]=d.flags[k] end
    end
    for _,k in ipairs{'invader_deconstruct_speed','invader_deconstruct_path_weight',
        'invader_dig_speed','invader_dig_path_weight_horizontal','invader_dig_path_weight_vertical',
        'invader_vertical_dig_day_delay','invader_construct_speed','invader_construct_path_weight'} do
        if type(d[k])=='number' then speeds[#speeds+1]=d[k] end
    end
    return {tick=g.world.frame_counter,paused=g.pause_state,jobs=g.job_next_id,items=g.item_next_id,
        units=g.unit_next_id,buildings=g.building_next_id,blocks=#g.world.map.map_blocks,
        flags=flags,speeds=speeds,claims=aw.claims(),roster=assert(m:squadRoster())}
end
local function position(p) return {x=p.x,y=p.y,z=p.z} end
local function designation(p)
    if dfhack.maps.isValidTilePos(p) then return dfhack.maps.getTileFlags(p) end
end
-- Gate native detail reads on visibility. Keep one local sample per class.
-- The bounds are search budgets, so no sample does not imply absence.
local terrain={STONE=true,SOIL=true,MINERAL=true,LAVA_STONE=true}
local function select_samples()
    local samples,anchor,group={},nil,nil
    local function consider(p)
        local d=designation(p)
        if not d then return end
        if d.hidden then samples.hidden=samples.hidden or p;return end
        local a=df.tiletype.attrs[dfhack.maps.getTileType(p)]
        local shape,material=df.tiletype_shape[a.shape],df.tiletype_material[a.material]
        local function save(k) samples[k]=samples[k] or p end
        if d.flow_size>0 then save('liquid') end
        if d.traffic==df.tile_traffic.Restricted then save('restricted') end
        local structure=dfhack.buildings.findAtTile(p)
        if structure then
            if structure:getType()==df.building_type.Door then save('door') end
            if structure:getType()==df.building_type.Bridge then save('bridge') end
            return
        end
        if shape=='WALL' or shape=='FLOOR' then
            if material=='CONSTRUCTION' then save('constructed_'..shape:lower()) end
            if terrain[material] then save('natural_'..shape:lower()) end
            if shape=='FLOOR' and anchor and not samples.disconnected then
                local id=dfhack.maps.getWalkableGroup(p)
                if id>0 and id~=group and not dfhack.maps.canWalkBetween(anchor,p) then save('disconnected') end
            end
        end
    end
    for _,u in ipairs(dfhack.units.getCitizens()) do
        local p=position(u.pos)
        local d=designation(p)
        if d and not d.hidden and dfhack.maps.getWalkableGroup(p)>0 then
            anchor,group=p,dfhack.maps.getWalkableGroup(p)
            break
        end
    end
    local world=df.global.world
    for i,b in ipairs(world.buildings.all) do
        if i>=4096 then break end
        consider{x=b.centerx,y=b.centery,z=b.z}
    end
    for i,c in ipairs(world.event.constructions) do
        if i>=4096 then break end
        consider(position(c.pos))
    end
    local blocks=world.map.map_blocks
    -- Complement the dense sample with sparse probes on other elevations.
    local sparse=math.min(2048,#blocks)
    for n=0,sparse-1 do
        local start=blocks[(n*#blocks)//sparse].map_pos
        consider{x=start.x+4,y=start.y+4,z=start.z}
        consider{x=start.x+12,y=start.y+12,z=start.z}
    end
    local limit=math.min(128,#blocks)
    for n=0,limit-1 do
        local start=blocks[(n*#blocks)//limit].map_pos
        for i=0,15 do for j=0,15 do
            consider{x=start.x+i,y=start.y+j,z=start.z}
        end end
    end
    return samples,anchor
end
-- Never allocate a block to inspect geology. Do not guess exact material for
-- veins, lava, or unsupported shapes from the geological layer underneath.
local function material(p,t,d,building,kind)
    local mat
    if kind=='door' or kind=='bridge' then
        mat=dfhack.matinfo.decode(building)
    elseif t.material=='CONSTRUCTION' then
        local c=dfhack.constructions.findAtTile(p)
        if c and c.pos.x==p.x and c.pos.y==p.y and c.pos.z==p.z then mat=dfhack.matinfo.decode(c) end
    elseif t.material=='STONE' or t.material=='SOIL' then
        local r=dfhack.maps.getRegionBiome(dfhack.maps.getTileBiomeRgn(p))
        local geo=r and df.world_geo_biome.find(r.geo_index)
        local layer=geo and geo.layers[d.geolayer_index]
        if layer and layer.mat_index>=0 then mat=dfhack.matinfo.decode(0,layer.mat_index) end
    end
    if mat and mat.material then return {mat.type,mat.index} end
end
local function read(m,p,kind,anchor)
    local t=m:tile(p)
    local d=designation(p)
    assert(d and t and t.visible==not d.hidden)
    if not t.visible then
        assert(kind=='hidden')
        for k in pairs(t) do assert(k=='pos' or k=='visible') end
        return {status='redacted'}
    end
    assert(kind~='hidden')
    local a=df.tiletype.attrs[dfhack.maps.getTileType(p)]
    assert(t.material==df.tiletype_material[a.material] and t.shape==df.tiletype_shape[a.shape])
    assert(t.depth==d.flow_size and t.dig==df.tile_dig_designation[d.dig])
    local b=m:buildingAt(p)
    local native=dfhack.buildings.findAtTile(p)
    assert(b==native)
    local f={tile=t,designation=d.whole,group=dfhack.maps.getWalkableGroup(p),
        restricted=d.traffic==df.tile_traffic.Restricted}
    if b then
        local info=assert(m:buildingInfo(b))
        assert(info.id==b.id and info.type==df.building_type[b:getType()] and m:buildingContains(b,p))
        f.building={id=b.id,kind=info.type,stage=info.stage,ready=info.complete}
        if info.type=='Door' then f.locked=b.door_flags.forbidden end
    end
    local decoded,mat=pcall(material,p,t,d,b,kind)
    if decoded then f.material=mat end
    local aq,water=pcall(dfhack.maps.isTileAquifer,p)
    if aq then f.aquifer=water end
    if anchor and f.group>0 then
        local visible=designation(anchor)
        if visible and not visible.hidden then f.connected=dfhack.maps.canWalkBetween(anchor,p) end
    end
    return f
end
local function survey()
    local m=aw.mod(tag,1)
    local before=barriers(m)
    local points,anchor=select_samples()
    local lines={}
    for _,kind in ipairs{'natural_wall','constructed_wall','natural_floor','constructed_floor',
        'door','bridge','liquid','restricted','disconnected','hidden'} do
        local point=points[kind]
        local label='no_sample'
        if point then
            local a=read(m,point,kind,anchor)
            local b=read(m,point,kind,anchor)
            assert(same(a,b))
            if a.status then label=a.status
            else
                local link=a.connected==nil and 'unknown' or (a.connected and 'same_group' or 'different_group')
                label=('checked material=%s walk=%s liquid=%s aquifer=%s restricted=%s'):format(
                    a.material and 'resolved' or 'unknown',link,a.tile.depth>0 and 'present' or 'dry',
                    a.aquifer==nil and 'unknown' or tostring(a.aquifer),tostring(a.restricted))
                if a.building then label=label..' completed='..tostring(a.building.ready) end
                if a.locked~=nil then label=label..' forbidden='..tostring(a.locked) end
            end
        end
        lines[#lines+1]='AW obstacle '..kind..' '..label
    end
    assert(same(before,barriers(m)))
    for _,line in ipairs(lines) do print(line) end
    print(('PASS AW obstacle snapshot unchanged difficulty_flags=%d/4 parameters=%d/8 '..
        'route=unknown protection=unknown collapse=unknown permission=false'):format(#before.flags,#before.speeds))
    return true
end
aw.register(tag,{version='1.0.0',requires={anvilweave='^1.52.0'}})
local ok,result=pcall(survey)
aw.unregister(tag)
if not ok then return nil,'unverified_or_changed' end
return result
