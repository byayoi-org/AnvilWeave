-- Exercise the native adapter and its actual item/site shims against a small
-- host with a nonzero local iron index. The transaction layer has its own tests.
local release,loaded='53.17-r2',true
local modules={}
function reqscript(id)
    local m=modules[id]
    if not m then
        m=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..id..'.lua','t',m))()
        modules[id]=m
    end
    return m
end
local iron={mode='inorganic',type=0,index=87,inorganic={id='IRON'},material={
    flags={IS_METAL=true,ITEMS_METAL=true},material_value=10,solid_density=7850,
    liquid_density=6980,molar_mass=55845,
    heat={spec_heat=450,melting_point=12768,boiling_point=15150},
    strength={max_edge=10000,absorption=0}}}
local function vector(...)
    local fields={...}
    local data={}
    for i,v in ipairs(fields) do data[i-1]=v end
    return setmetatable(data,{__len=function() return #fields end})
end
iron.material.strength.yield=vector(155000,155000,155000,542500,155000,542500)
iron.material.strength.fracture=vector(310000,310000,310000,1085000,310000,1085000)
iron.material.strength.strain_at_yield=vector(73,189,189,319,73,319)
local function bar(id,index)
    return {id=id,mat_type=0,mat_index=index or 87,dimension=150,subtype=-1,
        general_refs={},specific_refs={},world_data_id=-1,world_data_subid=-1,production_zone_id=-1,
        flags={on_ground=true,removed=false,garbage_collect=false,owned=false,forbid=false,
            in_job=false,in_inventory=false,in_building=false,construction=false,trader=false,
            hostile=false,encased=false,hidden=false,dump=false,melt=false,on_fire=false,
            rotten=false,artifact=false,foreign=false,from_worldgen=false},
        flags2={whole=0,location_reserved=false},temperature={whole=10050},wear_timer=0,
        pos={x=2,y=3,z=4},
        getType=function() return 0 end,
        getDimension=function(b) return b.dimension end,
        getActualMaterial=function() return 0 end,
        getActualMaterialIndex=function(b) return b.mat_index end,
        getStackSize=function(b) return b.count or 1 end,
        getQuality=function(b) return b.quality or 0 end,
        getWear=function(b) return b.wear or 0 end,
        isImproved=function(b) return b.decorated==true end,
        hasImprovements=function() return false end,
        getMaker=function() return -1 end}
end
local bars={bar(1),bar(2,5),bar(3),bar(4)}
bars[3].flags.removed=true
bars[4].flags.in_job=true
local params={seed='a',history_seed='bc',name_seed='n',creature_seed='c',dim_x=65,dim_y=65}
df={item_type={BAR=0},item={find=function(id) return bars[id] end},
    tiletype={attrs={[1]={shape=7},[2]={shape=8}}},tiletype_shape={FLOOR=7},
    global={item_next_id=5,plotinfo={site_id=19},world={items={other={BAR=bars}},
        worldgen={worldgen_parms=params}}}}
local function yes() return true end
local tile={designation={[0]={[3]={hidden=false,flow_size=0}},[2]={[3]={hidden=false,flow_size=0}}},temperature_1={[2]={[3]=10050}},
    walkable={[2]={[3]=1}},occupancy={[2]={[3]={building=0}}},tiletype={[2]={[3]=1}}}
local worker={pos={x=0,y=3,z=4}}
local workers={worker}
local token='INORGANIC:IRON'
local moves,creates,removes=0,0,0
dfhack={getDFVersion=function() return 'v0.53.17 win64 STEAM' end,
    getDFHackVersion=function() return release end,getOSType=function() return 'windows' end,
    isSiteLoaded=function() return loaded end,isMapLoaded=yes,world={isFortressMode=yes},
    units={getCitizens=function() return workers end,isActive=yes,isAlive=yes,isCitizen=yes,
        isSane=yes,isAdult=yes},
    maps={isValidTilePos=function(x,y,z) return x>=0 and x<16 and y==3 and z==4 end,
        getTileBlock=function() return tile end},
    matinfo={find=function(t) assert(t==token);return iron end,getToken=function(t,i)
        assert(t==0 and i==87)
        return token
    end},
    items={getHolderUnit=function(b) return b.held end,getContainer=function(b) return b.bin end,
        getOwner=function(b) return b.owner end,canTrade=yes,
        checkMandates=function(b) return not b.embargo end,
        getPosition=function(b) return b.pos.x,b.pos.y,b.pos.z end,
        moveToGround=function(b,p)
            moves=moves+1
            b.pos={x=p.x,y=p.y,z=p.z}
            return true
        end,
        createItem=function(u,k,sub,t,i)
            creates=creates+1
            assert(u==worker and k==0 and sub==-1 and t==0 and i==87)
            local b=bar(df.global.item_next_id)
            b.pos.x=0
            bars[b.id]=b
            df.global.item_next_id=b.id+1
            return {b}
        end,
        remove=function(b)
            removes=removes+1
            b.flags.removed,b.flags.garbage_collect=true,true
            return true
        end}}
modules['internal/anvilweave/components']={status=function() return 'absent' end}
local h=reqscript('internal/anvilweave/host-delivery')
local function denied(reason,fn,...)
    local ok,why=fn(...)
    assert(ok==nil and why==reason,('expected %s got %s'):format(reason,tostring(why)))
end
assert(h.supported() and h.BAR_DIMENSION==150 and h.material())
local pos={x=2,y=3,z=4}
local world=h.identity().world
params.seed,params.history_seed='ab','c'
assert(h.identity().world~=world)
params.seed=''
denied('identity_unavailable',h.identity)
params.seed,params.history_seed='a','bc'
df.global.plotinfo.site_id=20
assert(h.identity().world==world and h.identity().site==20)
loaded=false
denied('identity_unavailable',h.identity)
loaded=true
release='53.17-r3'
assert(not h.supported() and h.identity().world==world)
denied('unsupported_host',h.create,pos)
denied('unsupported_host',h.remove,1)
denied('unsupported_host',h.inspect,1)
release='53.17-r1'
assert(h.supported())
iron.material.material_value=11
denied('material_unavailable',h.material)
denied('material_unavailable',h.create,pos)
denied('material_unavailable',h.remove,1)
iron.material.material_value=10
assert(table.concat(h.bars(),',')=='1,4')
denied('unsupported_item',h.inspect,2)
denied('missing',h.inspect,3)
denied('missing',h.inspect,99)
denied('busy',h.remove,4)
for _,test in ipairs{
    {'dimension',149,'unsupported_item'},{'count',2,'unsupported_item'},{'wear',1,'unsupported_item'},
    {'quality',1,'unsupported_item'},{'decorated',true,'unsupported_item'},{'flags.forbid',true,'forbidden'},
    {'flags.in_inventory',true,'held'},{'held',worker,'held'},{'bin',{},'contained'},{'owner',{},'owned'},
    {'flags.dump',true,'ineligible'},{'general_refs',{{}},'ineligible'},
    {'flags2.location_reserved',true,'busy'},{'contaminants',{{}},'unsupported_item'},
} do
    local b=bars[1]
    local prop,key=test[1]:match('^([^.]+)%.(.+)$')
    local target=prop and b[prop] or b
    key=key or test[1]
    local old=target[key]
    target[key]=test[2]
    denied(test[3],h.inspect,1)
    denied(test[3],h.remove,1)
    target[key]=old
end
bars[1].embargo=true
assert(h.inspect(1,false))
denied('embargo',h.inspect,1,true)
denied('embargo',h.remove,1,true)
bars[1].embargo=false
local sample=h.inspect(1,true)
sample.pos.x=8
assert(bars[1].pos.x==2 and h.inspect(1).fingerprint==sample.fingerprint)
workers={}
denied('creator_unavailable',h.destination,pos)
denied('creator_unavailable',h.create,pos)
workers={worker}
denied('invalid_destination',h.destination,{x=0/0,y=3,z=4})
denied('invalid_destination',h.destination,{x=65538,y=3,z=4})
denied('invalid_destination',h.destination,{x=2.5,y=3,z=4})
for _,test in ipairs{
    {tile.designation[2][3],'hidden',true},{tile.designation[2][3],'flow_size',1},
    {tile.occupancy[2][3],'building',4},{tile.walkable[2],3,0},{tile.tiletype[2],3,2},
    {tile.temperature_1[2],3,11500},
} do
    local t,k,v=table.unpack(test)
    local before=t[k]
    t[k]=v
    denied('invalid_destination',h.create,pos)
    t[k]=before
end
assert(creates==0 and removes==0 and moves==0)
assert(h.create(pos)==5 and h.inspect(5).pos.x==2 and creates==1 and moves==1)
assert(h.remove(5) and removes==1)
denied('missing',h.remove,5)
assert(removes==1)
dfhack.items.remove=yes
denied('unverified',h.remove,1)
dfhack.items.moveToGround=yes
denied('unverified',h.create,pos)
dfhack.items.createItem=function() return {} end
denied('unverified',h.create,pos)
print('AnvilWeave physical delivery adapter tests passed')
