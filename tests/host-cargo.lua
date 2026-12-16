-- Five DF 53.17 material profiles, two independent local index assignments.
-- This exercises the real inventory and mutation adapters, not the protocol.
local root='internal/anvilweave/'
local scripts={}
function reqscript(name)
    if not scripts[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        scripts[name]=env
    end
    return scripts[name]
end
scripts[root..'components']={status=function() return 'absent' end}
local function vec(a,b,c,d,e,f)
    return setmetatable({[0]=a,b,c,d,e,f},{__len=function() return 6 end})
end
local function flags(text)
    local out={}
    for name in text:gmatch('%S+') do out[name]=true end
    return out
end
local function raw(id,kind,index,fl,value,density,liquid,mass,spec,melt,boil,yield,fracture,strain)
    local wood=kind=='WOOD'
    local token=wood and 'PLANT:'..id..':WOOD' or 'INORGANIC:'..id
    local info={mode=wood and 'plant' or 'inorganic',type=wood and 420 or 0,index=index,
        token=token,kind=kind,material={
            flags=flags(fl),material_value=value,solid_density=density,liquid_density=liquid,molar_mass=mass,
            heat={spec_heat=spec,melting_point=melt,boiling_point=boil},
            strength={max_edge=kind=='BAR' and 10000 or 1000,absorption=0,
                yield=yield,fracture=fracture,strain_at_yield=strain}}}
    info[info.mode]={id=id}
    return info
end
local metal='ITEMS_METAL ITEMS_BARRED ITEMS_SCALED ITEMS_HARD IS_METAL '..
    'ITEMS_WEAPON ITEMS_WEAPON_RANGED ITEMS_AMMO ITEMS_DIGGER ITEMS_ARMOR'
local rock='ITEMS_HARD ITEMS_QUERN '
local wood='ITEMS_HARD WOOD ITEMS_WEAPON ITEMS_WEAPON_RANGED ITEMS_AMMO ITEMS_ARMOR ITEMS_SIEGE_ENGINE'
local function rock_strength()
    return vec(15000,15000,15000,120000,15000,120000),
        vec(15000,15000,15000,120000,15000,120000),vec(100,100,100,100,100,100)
end
local profiles={
    raw('IRON','BAR',87,metal..' ITEMS_ANVIL',10,7850,6980,55845,450,12768,15150,
        vec(155000,155000,155000,542500,155000,542500),
        vec(310000,310000,310000,1085000,310000,1085000),vec(73,189,189,319,73,319)),
    raw('COPPER','BAR',3,metal,2,8930,8020,63546,385,11952,14611,
        vec(70000,70000,70000,245000,70000,245000),
        vec(220000,220000,220000,770000,220000,770000),vec(58,145,145,175,58,175)),
    raw('GRANITE','BOULDER',172,rock..'IS_STONE',1,2600,3300,36000,800,11440,14000,rock_strength()),
    raw('RUBY','ROUGH',151,rock..'IS_GEM',40,4005,3300,36000,800,11500,14000,rock_strength()),
    raw('OAK','WOOD',198,wood,1,700,-71534568,-71534568,420,60001,60001,
        vec(10000,40000,10000,10000,10000,10000),vec(10000,40000,10000,10000,10000,10000),
        vec(1000,1000,1000,1000,1000,1000)),
}

local release='53.17-r1'
local mats,objects={},{}
for _,m in ipairs(profiles) do mats[m.token]=m end
local function decode(t,index)
    for _,m in ipairs(profiles) do if m.type==t and m.index==index then return m end end
end
local function yes() return true end
local function no() return false end
local kinds={BAR=0,ROUGH=3,BOULDER=4,WOOD=5,BLOCKS=6,SMALLGEM=7}
local world={items={other={BAR={},ROUGH={},BOULDER={},WOOD={}}}}
df={item_type=kinds,item={find=function(id) return objects[id] end},
    tiletype={attrs={[1]={shape=7}}},tiletype_shape={FLOOR=7},global={item_next_id=1,world=world}}
local pos={x=2,y=3,z=4}
local worker={pos={x=6,y=3,z=4}}
local tile={designation={[2]={[3]={hidden=false,flow_size=0}}},temperature_1={[2]={[3]=10050}},
    walkable={[2]={[3]=1}},occupancy={[2]={[3]={building=0}}},tiletype={[2]={[3]=1}}}
local creates,removes,lookups=0,0,0
local function create(u,kind,sub,t,index)
    local material=assert(decode(t,index))
    assert(u==worker and sub==-1 and kind==kinds[material.kind])
    creates=creates+1
    local obj={id=df.global.item_next_id,mat_type=t,mat_index=index,kind=kind,sub=-1,
        dimension=kind==kinds.BAR and 150 or 1,wear_timer=0,temperature={whole=10050},
        general_refs={},specific_refs={},world_data_id=-1,world_data_subid=-1,production_zone_id=-1,
        flags={on_ground=true,removed=false,garbage_collect=false,owned=false,forbid=false,
            in_job=false,in_inventory=false,in_building=false,construction=false,trader=false,
            hostile=false,encased=false,hidden=false,dump=false,melt=false,on_fire=false,
            rotten=false,artifact=false,foreign=false,from_worldgen=false},
        flags2={whole=0,location_reserved=false},pos=worker.pos,
        getType=function(self) return self.kind end,
        getSubtype=function(self) return self.sub end,
        getDimension=function(self) return self.dimension end,
        getActualMaterial=function(self) return self.mat_type end,
        getActualMaterialIndex=function(self) return self.mat_index end,
        getStackSize=function(self) return self.stack or 1 end,
        getQuality=function(self) return self.quality or 0 end,
        getWear=function(self) return self.wear or 0 end,
        isImproved=no,hasImprovements=no,getMaker=function() return -1 end}
    if kind==kinds.BAR then obj.subtype=-1 end
    objects[obj.id]=obj
    table.insert(world.items.other[material.kind],1,obj)
    df.global.item_next_id=obj.id+1
    return {obj}
end
dfhack={getDFVersion=function() return 'v0.53.17 win64 STEAM' end,
    getDFHackVersion=function() return release end,getOSType=function() return 'windows' end,
    isSiteLoaded=yes,isMapLoaded=yes,world={isFortressMode=yes},
    units={getCitizens=function() return {worker} end,isActive=yes,isAlive=yes,isCitizen=yes,
        isSane=yes,isAdult=yes},
    maps={isValidTilePos=function(x,y,z) return x>=0 and x<16 and y==3 and z==4 end,
        getTileBlock=function() return tile end},
    matinfo={find=function(token) lookups=lookups+1;return mats[token] end,
        getToken=function(t,index) return assert(decode(t,index)).token end},
    items={getHolderUnit=no,getContainer=no,getOwner=no,canTrade=yes,
        checkMandates=function(obj) return not obj.embargo end,
        getPosition=function(obj) return obj.pos.x,obj.pos.y,obj.pos.z end,
        moveToGround=function(obj,p) obj.pos={x=p.x,y=p.y,z=p.z};return true end,
        createItem=create,
        remove=function(obj)
            removes=removes+1
            obj.flags.removed,obj.flags.garbage_collect=true,true
            return true
        end}}
local h=reqscript(root..'host-delivery')
local function denied(code,fn,...)
    local result,why=fn(...)
    assert(result==nil and why==code,('expected %s got %s'):format(code,tostring(why)))
end

local iron,copper,stone,gem,oak=table.unpack(profiles)
for round=1,2 do
    if round==2 then
        release='53.17-r2'
        for _,m in ipairs(profiles) do m.index=m.index+400 end
    end
    local ids={}
    for _,m in ipairs(profiles) do
        assert(h.material(m.token))
        local id=assert(h.create(pos,m.token))
        ids[m.token]=id
        local row=assert(h.inspect(id,true,m.token))
        assert(row.id==id and row.pos.x==pos.x and row.fingerprint:find(m.token,1,true))
        assert(table.concat(h.bars(m.token),',')==tostring(id))
        assert(objects[id].mat_index==m.index)
        if m==iron then
            assert(h.inspect(id).fingerprint==row.fingerprint)
            assert(table.concat(h.bars(),',')==tostring(id))
        else
            denied('unsupported_item',h.inspect,id)
            denied('unsupported_item',h.remove,id,true)
        end
        denied('unverified',h.absent,id)
        for _,other in ipairs(profiles) do
            if other~=m then denied('unsupported_item',h.remove,id,true,other.token) end
        end
    end
    for _,m in ipairs(profiles) do
        local id=ids[m.token]
        assert(h.remove(id,true,m.token))
        assert(h.absent(id) and #h.bars(m.token)==0)
        denied('missing',h.remove,id,true,m.token)
        objects[id].flags.garbage_collect=false
        denied('unverified',h.absent,id)
        objects[id]=nil
        assert(h.absent(id))
    end
    assert(creates==round*5 and removes==round*5)
end
print('PASS cargo host five profiles, distinct local indexes, AWX1 fingerprint and item postconditions')

for _,m in ipairs(profiles) do
    local token=m.token
    local function mismatch(t,k,value)
        local old=t[k]
        t[k]=value
        denied('material_unavailable',h.material,token)
        denied('material_unavailable',h.bars,token)
        denied('material_unavailable',h.inspect_many,token,{1},true)
        denied('material_unavailable',h.create,pos,token)
        t[k]=old
    end
    mismatch(mats,token,nil)
    mismatch(m[m.mode],'id','OTHER')
    mismatch(m.material,'material_value',0)
    mismatch(m.material,'solid_density',0)
    mismatch(m.material.heat,'melting_point',0)
    mismatch(m.material.strength.strain_at_yield,2,0)
    mismatch(m.material.flags,'ITEMS_HARD',false)
    mismatch(m.material.flags,'UNEXPECTED',true)
    local id=assert(h.create(pos,token))
    local obj=objects[id]
    local function reject(t,k,value,code)
        local old=t[k]
        t[k]=value
        denied(code or 'unsupported_item',h.inspect,id,true,token)
        denied(code or 'unsupported_item',h.remove,id,true,token)
        t[k]=old
    end
    reject(obj,'stack',2)
    reject(obj,'dimension',2)
    reject(obj,'quality',1)
    reject(obj,'wear',1)
    reject(obj,'hasImprovements',yes)
    reject(obj,'kind',m==gem and kinds.SMALLGEM or kinds.BLOCKS)
    reject(obj,m.kind=='BAR' and 'subtype' or 'sub',3)
    reject(obj,'embargo',true,'embargo')
    reject(obj.flags,'in_job',true,'busy')
    reject(obj.flags,'owned',true,'owned')
    assert(h.remove(id,true,token))
end
assert(creates==15 and removes==15)
denied('material_unavailable',h.create,pos,'INORGANIC:GOLD')
denied('material_unavailable',h.create,pos,'PLANT:PINE:WOOD')
denied('material_unavailable',h.create,pos,false)
denied('missing',h.absent,-1)
print('PASS cargo missing or changed RAW, wrong tree, refined stone, cut gem, stack and export rejection')

local ids={}
for i=1,64 do ids[i]=assert(h.create(pos,copper.token)) end
assert(table.concat(h.bars(copper.token),',')==table.concat(ids,','))
objects[ids[3]].flags.in_job=true
objects[ids[4]].embargo=true
local count=lookups
local page=h.inspect_many(copper.token,ids,true)
assert(#page==64 and count+1==lookups)
for i,row in ipairs(page) do
    assert(row.id==ids[i] and row.eligible==(i~=3 and i~=4))
    assert(not row.pos and not row.fingerprint)
end
assert(page[3].reason=='busy' and page[4].reason=='embargo')
ids[65]=123
denied('invalid_request',h.inspect_many,copper.token,ids,true)
release='53.17-r99'
denied('unsupported_host',h.absent,ids[1])
denied('unsupported_host',h.inspect_many,copper.token,{},true)
denied('unsupported_host',h.create,pos,copper.token)
denied('unsupported_host',h.remove,ids[1],true,copper.token)
assert(removes==15 and creates==79)
print('PASS 64-item export page uses one RAW lookup, bounded IDs and host downgrade')

release='53.17-r2'
local function orevec(a,b)
    return setmetatable({[0]=a,b},{__len=function() return 2 end})
end
local galena=raw('GALENA','BOULDER',981,rock..'IS_STONE',5,7500,3300,36000,800,12005,12305,rock_strength())
for _,row in ipairs{galena,{type=0,index=982,token='INORGANIC:LEAD'},{type=0,index=983,token='INORGANIC:SILVER'}} do
    table.insert(profiles,row)
    mats[row.token]=row
end
galena.inorganic.metal_ore={mat_index=orevec(982,983),probability=orevec(100,50)}
galena.inorganic.thread_metal={mat_index={}}
assert(h.material(galena.token))
galena.inorganic.metal_ore.probability[1]=49
denied('material_unavailable',h.material,galena.token)
galena.inorganic.metal_ore.probability[1]=50
galena.inorganic.thread_metal.mat_index={982}
denied('material_unavailable',h.material,galena.token)
galena.inorganic.thread_metal.mat_index={}
galena.material.solid_density=7501
denied('material_unavailable',h.material,galena.token)
assert(h.material(copper.token))
local source=reqscript(root..'host-items')
local old,visits=source.cargo_items,0
source.cargo_items=function(kind) visits=visits+1;return old(kind) end
local index={}
assert(#h.bars(copper.token,nil,index)==64)
assert(#h.bars('INORGANIC:IRON',nil,index)==0 and visits==1)
assert(#h.bars(copper.token,nil,{})==64 and visits==2)
print('PASS galena local ore outputs, probabilities, thread and density checks, single-pass BAR index')
