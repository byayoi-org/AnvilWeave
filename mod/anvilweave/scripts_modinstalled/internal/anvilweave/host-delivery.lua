--@ module=true
-- Synchronous native boundary. Keep each lookup, validation and mutation in
-- the same suspended game step. Never persist a pointer or numeric raw index.
local host=reqscript('internal/anvilweave/hosts')
local site=reqscript('internal/anvilweave/host-site')
local items=reqscript('internal/anvilweave/host-items')
local TOKEN='INORGANIC:IRON'
BAR_DIMENSION=150 -- DF material units in one complete bar, not a stack size

-- Never retain a native matinfo across calls. Each world resolves this
-- stable token to its own local raw index. Omitting it always means AWX1.
local function flagset(list)
    local expected={}
    for key in list:gmatch('%S+') do expected[key]=true end
    return expected
end
local metal='ITEMS_HARD ITEMS_METAL IS_METAL ITEMS_BARRED ITEMS_SCALED '..
    'ITEMS_WEAPON ITEMS_WEAPON_RANGED ITEMS_AMMO ITEMS_DIGGER ITEMS_ARMOR'
local profiles={
    [TOKEN]={id='IRON',kind='BAR',dimension=BAR_DIMENSION,
        flags=flagset(metal..' ITEMS_ANVIL'),
        value=10,solid=7850,liquid=6980,mass=55845,heat=450,melt=12768,boil=15150,
        edge=10000,absorption=0,
        yield={155000,155000,155000,542500,155000,542500},
        fracture={310000,310000,310000,1085000,310000,1085000},
        strain={73,189,189,319,73,319}},
    ['INORGANIC:COPPER']={id='COPPER',kind='BAR',dimension=BAR_DIMENSION,
        flags=flagset(metal),
        value=2,solid=8930,liquid=8020,mass=63546,heat=385,melt=11952,boil=14611,
        edge=10000,absorption=0,
        yield={70000,70000,70000,245000,70000,245000},
        fracture={220000,220000,220000,770000,220000,770000},
        strain={58,145,145,175,58,175}},
    ['INORGANIC:GRANITE']={id='GRANITE',kind='BOULDER',dimension=1,
        flags=flagset('ITEMS_HARD ITEMS_QUERN IS_STONE'),
        value=1,solid=2600,liquid=3300,mass=36000,heat=800,melt=11440,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:RUBY']={id='RUBY',kind='ROUGH',dimension=1,
        flags=flagset('ITEMS_HARD ITEMS_QUERN IS_GEM'),
        value=40,solid=4005,liquid=3300,mass=36000,heat=800,melt=11500,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    -- DF 53.17 uses a negative unset sentinel for both quantities on oak.
    ['PLANT:OAK:WOOD']={id='OAK',kind='WOOD',dimension=1,
        flags=flagset('ITEMS_HARD WOOD ITEMS_WEAPON ITEMS_WEAPON_RANGED ITEMS_AMMO ITEMS_ARMOR ITEMS_SIEGE_ENGINE'),
        value=1,solid=700,liquid=-71534568,mass=-71534568,heat=420,melt=60001,boil=60001,
        edge=1000,absorption=0,
        yield={10000,40000,10000,10000,10000,10000},
        fracture={10000,40000,10000,10000,10000,10000},
        strain={1000,1000,1000,1000,1000,1000}},
    ['INORGANIC:GOLD']={id='GOLD',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=30,solid=19320,liquid=17310,mass=196967,heat=129,melt=11915,boil=15141,
        edge=10000,absorption=0,
        yield={50000,50000,50000,175000,50000,175000},
        fracture={100000,100000,100000,350000,100000,350000},
        strain={64,185,185,97,64,97}},
    ['INORGANIC:SILVER']={id='SILVER',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_AMMO ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED ITEMS_WEAPON'),
        value=10,solid=10490,liquid=9320,mass=107868,heat=230,melt=11731,boil=13892,
        edge=10000,absorption=0,
        yield={100000,100000,100000,350000,100000,350000},
        fracture={170000,170000,170000,595000,170000,595000},
        strain={120,333,333,350,120,350}},
    ['INORGANIC:TIN']={id='TIN',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=2,solid=7280,liquid=6990,mass=118710,heat=210,melt=10417,boil=14684,
        edge=10000,absorption=0,
        yield={12000,12000,12000,42000,12000,42000},
        fracture={100000,100000,100000,350000,100000,350000},
        strain={24,66,66,724,24,724}},
    ['INORGANIC:ZINC']={id='ZINC',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=2,solid=7135,liquid=6570,mass=65380,heat=390,melt=10755,boil=11633,
        edge=10000,absorption=0,
        yield={50000,50000,50000,175000,50000,175000},
        fracture={150000,150000,150000,525000,150000,525000},
        strain={46,116,116,250,46,250}},
    ['INORGANIC:NICKEL']={id='NICKEL',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=2,solid=8800,liquid=7810,mass=58693,heat=444,melt=12619,boil=15243,
        edge=10000,absorption=0,
        yield={20000,20000,20000,70000,20000,70000},
        fracture={160000,160000,160000,560000,160000,560000},
        strain={10,26,26,39,10,39}},
    ['INORGANIC:LEAD']={id='LEAD',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=2,solid=11340,liquid=10660,mass=207200,heat=130,melt=10589,boil=13148,
        edge=10000,absorption=0,
        yield={10000,10000,10000,35000,10000,35000},
        fracture={12000,12000,12000,42000,12000,42000},
        strain={63,179,179,760,63,760}},
    ['INORGANIC:BRONZE']={id='BRONZE',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_AMMO ITEMS_ARMOR ITEMS_BARRED ITEMS_DIGGER ITEMS_HARD ITEMS_METAL ITEMS_SCALED ITEMS_WEAPON ITEMS_WEAPON_RANGED'),
        value=5,solid=8250,liquid=8020,mass=80000,heat=435,melt=11868,boil=14140,
        edge=10000,absorption=0,
        yield={172000,172000,172000,602000,172000,602000},
        fracture={241000,241000,241000,843500,241000,843500},
        strain={156,420,420,523,156,523}},
    ['INORGANIC:BRASS']={id='BRASS',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=7,solid=8550,liquid=8000,mass=64000,heat=377,melt=11656,boil=14068,
        edge=10000,absorption=0,
        yield={83000,83000,83000,290500,83000,290500},
        fracture={290000,290000,290000,1015000,290000,1015000},
        strain={75,198,198,301,75,301}},
    ['INORGANIC:STEEL']={id='STEEL',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_AMMO ITEMS_ANVIL ITEMS_ARMOR ITEMS_BARRED ITEMS_DIGGER ITEMS_HARD ITEMS_METAL ITEMS_SCALED ITEMS_WEAPON ITEMS_WEAPON_RANGED'),
        value=30,solid=7850,liquid=6980,mass=55845,heat=500,melt=12718,boil=14968,
        edge=10000,absorption=0,
        yield={430000,430000,430000,1505000,430000,1505000},
        fracture={720000,720000,720000,2520000,720000,2520000},
        strain={215,556,556,940,225,940}},
    ['INORGANIC:PLATINUM']={id='PLATINUM',kind='BAR',dimension=150,
        flags=flagset('IS_METAL ITEMS_BARRED ITEMS_HARD ITEMS_METAL ITEMS_SCALED'),
        value=40,solid=21400,liquid=19770,mass=195084,heat=130,melt=13182,boil=16885,
        edge=10000,absorption=0,
        yield={100000,100000,100000,350000,100000,350000},
        fracture={200000,200000,200000,700000,200000,700000},
        strain={60,164,164,152,60,152}},
    ['INORGANIC:HEMATITE']={id='HEMATITE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=8,solid=5260,liquid=3300,mass=36000,heat=800,melt=12736,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:MAGNETITE']={id='MAGNETITE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=8,solid=5046,liquid=3300,mass=36000,heat=800,melt=12768,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:LIMONITE']={id='LIMONITE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=8,solid=3796,liquid=3300,mass=36000,heat=800,melt=11500,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:MALACHITE']={id='MALACHITE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=2,solid=3800,liquid=3300,mass=36000,heat=800,melt=10295,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:GALENA']={id='GALENA',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=5,solid=7500,liquid=3300,mass=36000,heat=800,melt=12005,boil=12305,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:MARBLE']={id='MARBLE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=2,solid=2780,liquid=3300,mass=36000,heat=800,melt=11485,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:BASALT']={id='BASALT',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=1,solid=2850,liquid=3300,mass=36000,heat=800,melt=12160,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:SLATE']={id='SLATE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=1,solid=2750,liquid=3300,mass=36000,heat=800,melt=11500,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:LIMESTONE']={id='LIMESTONE',kind='BOULDER',dimension=1,
        flags=flagset('IS_STONE ITEMS_HARD ITEMS_QUERN'),
        value=2,solid=2710,liquid=3300,mass=36000,heat=800,melt=11485,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:SAPPHIRE']={id='SAPPHIRE',kind='ROUGH',dimension=1,
        flags=flagset('IS_GEM ITEMS_HARD ITEMS_QUERN'),
        value=40,solid=4005,liquid=3300,mass=36000,heat=800,melt=11500,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['INORGANIC:EMERALD']={id='EMERALD',kind='ROUGH',dimension=1,
        flags=flagset('IS_GEM ITEMS_HARD ITEMS_QUERN'),
        value=40,solid=2770,liquid=3300,mass=36000,heat=800,melt=11500,boil=14000,
        edge=1000,absorption=0,
        yield={15000,15000,15000,120000,15000,120000},
        fracture={15000,15000,15000,120000,15000,120000},
        strain={100,100,100,100,100,100}},
    ['PLANT:BIRCH:WOOD']={id='BIRCH',kind='WOOD',dimension=1,
        flags=flagset('ITEMS_AMMO ITEMS_ARMOR ITEMS_HARD ITEMS_SIEGE_ENGINE ITEMS_WEAPON ITEMS_WEAPON_RANGED WOOD'),
        value=1,solid=650,liquid=-71534568,mass=-71534568,heat=420,melt=60001,boil=60001,
        edge=1000,absorption=0,
        yield={10000,40000,10000,10000,10000,10000},
        fracture={10000,40000,10000,10000,10000,10000},
        strain={1000,1000,1000,1000,1000,1000}},
    ['PLANT:MAPLE:WOOD']={id='MAPLE',kind='WOOD',dimension=1,
        flags=flagset('ITEMS_AMMO ITEMS_ARMOR ITEMS_HARD ITEMS_SIEGE_ENGINE ITEMS_WEAPON ITEMS_WEAPON_RANGED WOOD'),
        value=1,solid=540,liquid=-71534568,mass=-71534568,heat=420,melt=60001,boil=60001,
        edge=1000,absorption=0,
        yield={10000,40000,10000,10000,10000,10000},
        fracture={10000,40000,10000,10000,10000,10000},
        strain={1000,1000,1000,1000,1000,1000}},
    ['PLANT:WILLOW:WOOD']={id='WILLOW',kind='WOOD',dimension=1,
        flags=flagset('ITEMS_AMMO ITEMS_ARMOR ITEMS_HARD ITEMS_SIEGE_ENGINE ITEMS_WEAPON ITEMS_WEAPON_RANGED WOOD'),
        value=1,solid=390,liquid=-71534568,mass=-71534568,heat=420,melt=60001,boil=60001,
        edge=1000,absorption=0,
        yield={10000,40000,10000,10000,10000,10000},
        fracture={10000,40000,10000,10000,10000,10000},
        strain={1000,1000,1000,1000,1000,1000}},
    ['PLANT:PINE:WOOD']={id='PINE',kind='WOOD',dimension=1,
        flags=flagset('ITEMS_AMMO ITEMS_ARMOR ITEMS_HARD ITEMS_SIEGE_ENGINE ITEMS_WEAPON ITEMS_WEAPON_RANGED WOOD'),
        value=1,solid=510,liquid=-71534568,mass=-71534568,heat=420,melt=60001,boil=60001,
        edge=1000,absorption=0,
        yield={10000,40000,10000,10000,10000,10000},
        fracture={10000,40000,10000,10000,10000,10000},
        strain={1000,1000,1000,1000,1000,1000}},
}

-- The output material and its probability matter even when the rock has
-- the expected physical properties. Resolve IDs locally, never by RAW index.
local ores={
    HEMATITE={{'IRON',100}},MAGNETITE={{'IRON',100}},LIMONITE={{'IRON',100}},
    MALACHITE={{'COPPER',100}},GALENA={{'LEAD',100},{'SILVER',50}},
    MARBLE={},BASALT={},SLATE={},LIMESTONE={},
}
local function valid_ore(raw,expected)
    local ore=raw.metal_ore
    if not ore or not ore.mat_index or not ore.probability or not raw.thread_metal or
            not raw.thread_metal.mat_index or #ore.mat_index~=#expected or #ore.probability~=#expected or
            #raw.thread_metal.mat_index~=0 then return false end
    for i,row in ipairs(expected) do
        if ore.probability[i-1]~=row[2] or
                items.material_token(0,ore.mat_index[i-1])~='INORGANIC:'..row[1] then return false end
    end
    return true
end

function supported()
    local h=host.info()
    return host.accepts('delivery-iron-v1',h,h.dfhack) and host.in_fortress() and site.loaded()
end

function identity()
    if not host.in_fortress() or not site.loaded() then return nil,'identity_unavailable' end
    local ok,world=pcall(site.world_origin)
    local id=site.id()
    if not ok or not world or not math.tointeger(id) or id<0 then return nil,'identity_unavailable' end
    return {world=world,site=id}
end

-- A matching name alone does not establish equivalence in a modded world.
local function matches(vector,expected)
    if not vector or #vector~=#expected then return false end
    for i,v in ipairs(expected) do if vector[i-1]~=v then return false end end
    return true
end

local function resolve(token)
    local legacy=token==nil
    if legacy then token=TOKEN end
    local p=profiles[token]
    if not p then return end
    local mi=items.find_material(token)
    if not mi or not mi.index or mi.index<0 or not mi.type or mi.type<0 or
            items.material_token(mi.type,mi.index)~=token then return end
    if p.kind=='WOOD' then
        if mi.mode~='plant' or not mi.plant or mi.plant.id~=p.id then return end
    elseif mi.mode~='inorganic' or mi.type~=0 or not mi.inorganic or mi.inorganic.id~=p.id then
        return
    end
    if ores[p.id] and not valid_ore(mi.inorganic,ores[p.id]) then return end
    local m=mi.material
    if not (m and m.flags and m.heat and m.strength and
            m.material_value==p.value and m.solid_density==p.solid and m.liquid_density==p.liquid and
            m.molar_mass==p.mass and m.heat.spec_heat==p.heat and m.heat.melting_point==p.melt and
            m.heat.boiling_point==p.boil and m.strength.max_edge==p.edge and
            m.strength.absorption==p.absorption and matches(m.strength.yield,p.yield) and
            matches(m.strength.fracture,p.fracture) and matches(m.strength.strain_at_yield,p.strain)) then return end
    if legacy then
        if not (m.flags.IS_METAL and m.flags.ITEMS_METAL) then return end
    else
        -- Reject both missing and additional crafting uses in modified RAWs.
        for k in pairs(p.flags) do if not m.flags[k] then return end end
        for k,v in pairs(m.flags) do if v and not p.flags[k] then return end end
    end
    return mi,p
end

function material(token)
    if not supported() then return nil,'unsupported_host' end
    if not resolve(token) then return nil,'material_unavailable' end
    return true
end

local function same_material(obj,mi)
    return items.material_type(obj)==mi.type and items.material_index(obj)==mi.index
end

function bars(token,check_time,index)
    if not supported() then return nil,'unsupported_host' end
    local mi,p=resolve(token)
    if not mi then return nil,'material_unavailable' end
    -- This cache belongs to one synchronous stock/plan request only.
    if index then
        local group=index[p.kind]
        if not group then
            group={}
            index[p.kind]=group
            for i,obj in ipairs(items.cargo_items(p.kind)) do
                if check_time and i%256==0 then check_time() end
                if items.live(obj) then
                    local typ,idx=items.material_type(obj),items.material_index(obj)
                    if typ and idx then
                        local bytype=group[typ] or {}
                        group[typ]=bytype
                        local list=bytype[idx] or {}
                        bytype[idx]=list
                        list[#list+1]=obj.id
                    end
                end
            end
        end
        local bytype=group[mi.type]
        return bytype and bytype[mi.index] or {}
    end
    local ids={}
    for i,obj in ipairs(items.cargo_items(p.kind)) do
        if check_time and i%256==0 then check_time() end
        if items.live(obj) and same_material(obj,mi) then ids[#ids+1]=obj.id end
    end
    table.sort(ids)
    return ids
end

local function coord(v)
    return type(v)=='number' and math.tointeger(v) and v>=0 and v<=32767
end

-- Never allocate map blocks or put a shipment into a wall, liquid,
-- building, hidden tile, ramp, open space or inaccessible unwalkable tile.
local function safe_floor(x,y,z)
    if not (coord(x) and coord(y) and coord(z) and host.valid_tile(x,y,z)) then return false end
    local block=host.tile_block(x,y,z)
    if not block then return false end
    local i,j=x%16,y%16
    local d=block.designation[i][j]
    local t=df.tiletype.attrs[block.tiletype[i][j]]
    local temp=block.temperature_1[i][j]
    return d.hidden==false and d.flow_size==0 and t.shape==df.tiletype_shape.FLOOR and
        block.occupancy[i][j].building==0 and block.walkable[i][j]>0 and temp>=9000 and temp<=11000
end

local function creator()
    for _,u in ipairs(host.citizens()) do
        if host.eligible_worker(u) and host.valid_tile(u.pos.x,u.pos.y,u.pos.z) then return u end
    end
end

function destination(pos)
    if not supported() then return nil,'unsupported_host' end
    if type(pos)~='table' or getmetatable(pos) or not safe_floor(pos.x,pos.y,pos.z) then
        return nil,'invalid_destination'
    end
    if not creator() then return nil,'creator_unavailable' end
    return true
end

local function check_item(id,export,token,mi,p)
    if type(id)~='number' or not math.tointeger(id) or id<0 or id>2147483647 then return nil,'missing' end
    local obj=items.live(items.find(id))
    if not obj or obj.id~=id then return nil,'missing' end
    if not mi then return nil,'material_unavailable' end
    if items.kind(obj)~=df.item_type[p.kind] or not same_material(obj,mi) then return nil,'unsupported_item' end
    local f=obj.flags
    if f.in_job~=false or obj.flags2.location_reserved~=false then return nil,'busy' end
    if f.forbid~=false then return nil,'forbidden' end
    if items.container(obj) then return nil,'contained' end
    if f.in_inventory~=false or items.holder(obj) then return nil,'held' end
    if f.owned~=false or items.owner(obj) then return nil,'owned' end
    if f.on_ground~=true or f.in_building~=false or f.construction~=false or f.trader~=false or
            f.hostile~=false or f.encased~=false or f.hidden~=false or f.dump~=false or
            f.melt~=false or f.on_fire~=false or f.rotten~=false or obj.flags2.whole~=0 or
            #obj.general_refs~=0 or #obj.specific_refs~=0 then return nil,'ineligible' end
    if items.cargo_subtype(obj,p.kind)~=-1 or obj.mat_type~=mi.type or obj.mat_index~=mi.index or
            items.quantity(obj)~=1 or obj:getDimension()~=p.dimension or
            items.wear(obj)~=0 or obj.wear_timer~=0 or items.quality(obj)~=0 or
            obj:isImproved()~=false or obj:hasImprovements()~=false or
            f.artifact~=false or f.foreign~=false or f.from_worldgen~=false or
            obj.history_info or obj.magic or (obj.contaminants and #obj.contaminants>0) or
            obj.temperature.whole<9000 or obj.temperature.whole>11000 then
        return nil,'unsupported_item'
    end
    if export then
        if items.export_allowed(obj)~=true then return nil,'embargo' end
        if items.can_trade(obj)~=true then return nil,'ineligible' end
    end
    local x,y,z=items.position(obj)
    if not (host.valid_tile(x,y,z) and x==obj.pos.x and y==obj.pos.y and z==obj.pos.z) then
        return nil,'ineligible'
    end
    local block=host.tile_block(x,y,z)
    if not block or block.designation[x%16][y%16].hidden~=false then return nil,'ineligible' end
    -- DF allocates sequential IDs within the world. Age, temperature and
    -- position change over time; position is checked separately at commit.
    local fingerprint=table.concat({p.kind=='BAR' and 'bar-v1' or p.kind,token or TOKEN,id,
        obj:getMaker(),obj.world_data_id,obj.world_data_subid,obj.production_zone_id},'/')
    return {id=id,pos={x=x,y=y,z=z},fingerprint=fingerprint},obj
end

local function inspect_item(id,export,token)
    if not supported() then return nil,'unsupported_host' end
    local mi,p=resolve(token)
    return check_item(id,export,token,mi,p)
end

-- Inspection only. Keep the resolved raw local to this synchronous page.
-- Mutating operations always redo the complete material and item checks.
function inspect_many(token,ids,export)
    if not supported() then return nil,'unsupported_host' end
    if type(ids)~='table' or getmetatable(ids) or #ids>64 then return nil,'invalid_request' end
    local mi,p=resolve(token)
    if not mi then return nil,'material_unavailable' end
    local rows={}
    for i=1,#ids do
        local item,why=check_item(ids[i],export,token,mi,p)
        if item then rows[i]={id=ids[i],eligible=true}
        else rows[i]={id=ids[i],eligible=false,reason=why} end
    end
    return rows
end

function inspect(id,export,token)
    local row,why=inspect_item(id,export,token)
    if not row then return nil,why end
    return row
end

function absent(id)
    if not supported() then return nil,'unsupported_host' end
    if type(id)~='number' or not math.tointeger(id) or id<0 or id>2147483647 then return nil,'missing' end
    -- DF retains the removed object until garbage collection. Reacquire by
    -- ID instead of reading the original native pointer after removal.
    local check=items.find(id)
    if check and (items.live(check) or not items.discarded(check)) then return nil,'unverified' end
    return true
end

function remove(id,export,token)
    local row,obj=inspect_item(id,export,token)
    if not row then return nil,obj end
    if items.remove(obj)~=true then return nil,'unverified' end
    return absent(id)
end

function create(pos,token)
    local ok,why=destination(pos)
    if not ok then return nil,why end
    local mi,p=resolve(token)
    if not mi then return nil,'material_unavailable' end
    local worker=creator()
    if not worker then return nil,'creator_unavailable' end
    local expected=items.next_id()
    local made=items.create_cargo(worker,p.kind,mi.type,mi.index)
    if not made or #made~=1 or made[1].id~=expected or items.next_id()~=expected+1 then
        return nil,'unverified'
    end
    local obj=made[1]
    if obj.pos.x~=pos.x or obj.pos.y~=pos.y or obj.pos.z~=pos.z then
        if items.move_to_ground(obj,pos)~=true then return nil,'unverified' end
    end
    local row=inspect(expected,false,token)
    if not row or row.pos.x~=pos.x or row.pos.y~=pos.y or row.pos.z~=pos.z then
        return nil,'unverified'
    end
    return expected
end
