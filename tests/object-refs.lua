-- Object identity is checked against the live host, not a one-tick cache.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,modules=false,{}
local function ready() return loaded end
local u={id=8,stamp=101,hist_figure_id=17,birth_year=9,birth_time=5,race=2,job={}}
local i={id=8,stamp=201,flags={},stack=4,getType=function() return 0 end,
    getQuality=function() return 1 end,getStackSize=function(self) return self.stack end}
local b={id=8,stamp=301,kind=1,centerx=1,centery=2,z=3,jobs={},
    getType=function(self) return self.kind end,getSubtype=function() return 2 end,
    getCustomType=function() return -1 end,getBuildStage=function() return 3 end,
    getMaxBuildStage=function() return 3 end}
local j={id=8,stamp=401,job_type=1,flags={},items={},completion_timer=7,reaction_name=''}
local head={next={next={item=j}}}
df={global={world={frame_counter=10,jobs={list=head},buildings={all={b}},items={other={IN_PLAY={i}}}}},
    job={is_instance=function(_,obj) return obj==j end},
    unit={find=function(id) if id==8 then return u end end},
    item={find=function(id) if id==8 then return i end end},
    building={find=function(id) if id==8 then return b end end},
    item_type={[0]='FOOD'},building_type={[1]='Workshop'},workshop_type={[2]='Kitchen'},
    job_type={[1]='Eat',attrs={}},sizeof=function(obj) return 12,obj.stamp end}
local function pos() return 1,2,3 end
local selectedItem,selectedBuilding
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    gui={getSelectedItem=function(quiet) assert(quiet) return selectedItem end,
        getSelectedBuilding=function(quiet) assert(quiet) return selectedBuilding end},
    printerr=function(message)
        assert(message:find('stopped keeper:',1,true),message)
    end,persistent={getSiteData=function() end},
    units={getPosition=pos,getReadableName=function() return 'Test' end,isAlive=ready,isActive=ready},
    items={isCasteMaterial=function() return true end,getPosition=pos},
    maps={isValidTilePos=function(x,y,z) return x==1 and y==2 and z==3 end},
    matinfo={find=function(token)
        if token=='INORGANIC:IRON' then
            return {getToken=function() return token end,toString=function() return 'iron' end,
                type=0,index=7,mode='inorganic'}
        end
    end},
    buildings={getName=function() return 'Kitchen' end,findAtTile=function(x,y,z)
        assert(x==1 and y==2 and z==3)
        return b
    end},
    job={getWorker=function() end,getHolder=function(obj) if obj==j then return b end end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
assert(aw.OBJECT_API==1)
local function change(code)
    loaded=code==SC_MAP_LOADED
    dfhack.onStateChange.anvilweave(code)
end
change(SC_MAP_LOADED)
local m,other=aw.mod('keeper'),aw.mod('observer')
-- Exercise the public forwarding layer as well as the underlying adapters.
assert(m:selectedItem()==nil and m:selectedBuilding()==nil)
selectedItem,selectedBuilding=i,b
assert(m:selectedItem()==i and m:selectedBuilding()==b and m:item(8)==i and m:building(8)==b)
assert(m:buildingAt{x=1,y=2,z=3}==b and not m:buildingAt{x=65537,y=2,z=3})
assert(m:buildings{complete=true}[1]==b and #m:buildings{complete=false}==0)
assert(m:jobBuilding(j)==b and not m:jobBuilding(nil) and not pcall(m.jobBuilding,m,i))
local mat=assert(m:material('INORGANIC:IRON'))
assert(mat.index==7 and mat.name=='iron' and not m:material('INORGANIC:MISSING'))
assert(m:items{limit=1}[1]==i)
i.flags.removed=true
assert(other:selectedItem()==nil and other:selectedBuilding()==b and #other:items()==0)
i.flags.removed=false
selectedItem,selectedBuilding=nil,nil
local function reject(expected,value,reason)
    assert(value==nil and reason==expected,tostring(reason))
end
for _,kind in ipairs{'unit','item','building','job'} do
    reject('missing',m:objectRef(kind,9))
    for _,id in ipairs{-1,0.1,2147483648,'8',{},false} do
        assert(not pcall(m.objectRef,m,kind,id))
    end
end
assert(not pcall(m.objectRef,m,'invalid',8))
reject('invalid_ref',m:resolveRef({id=8}))
local unit=assert(m:objectRef('unit',8))
assert(not next(unit) and not pcall(function() unit.id=1 end))
assert(not pcall(m.set,m,'token',{ref=unit}))
reject('invalid_ref',other:resolveRef(unit))
local info=assert(m:resolveRef(unit))
assert(info.histfig_id==17 and info.name=='Test' and not info.stamp)
info.pos.x=99
assert(m:resolveRef(unit).pos.x==1)
u.birth_time=6
reject('replaced',m:resolveRef(unit))
u.birth_time=5
reject('invalid_ref',m:resolveRef(unit))
local item=assert(m:objectRef('item',8))
i.stack=2
assert(m:resolveRef(item).stack==2)
i.stamp=202
reject('replaced',m:resolveRef(item))
item=assert(m:objectRef('item',8))
i.flags.removed=true
reject('missing',m:resolveRef(item))
i.flags.removed=false
reject('invalid_ref',m:resolveRef(item))
i.flags.garbage_collect=true
reject('missing',m:objectRef('item',8))
i.flags.garbage_collect=false
local building=assert(m:objectRef('building',8))
local row=assert(m:resolveRef(building))
assert(row.type=='Workshop' and row.subtype=='Kitchen' and row.complete)
b.kind=2
reject('replaced',m:resolveRef(building))
b.kind=1
local job=assert(m:objectRef('job',8))
assert(m:jobInfo(8).timer==7)
j.completion_timer=3
assert(m:resolveRef(job).timer==3)
head.next.next.item=nil
reject('missing',m:resolveRef(job))
head.next.next.item=j
reject('invalid_ref',m:resolveRef(job))
job=assert(m:objectRef('job',8))
j.job_type=3
reject('replaced',m:resolveRef(job))
local record=assert(m:objectRef('unit',8))
local sizeof=df.sizeof
df.sizeof=function() error('backend unavailable') end
reject('unavailable',m:objectRef('unit',8))
reject('unavailable',m:resolveRef(record))
df.sizeof=function() return 12,nil end
reject('unavailable',m:objectRef('item',8))
df.sizeof=sizeof
assert(m:resolveRef(record).id==8)
m:clear()
reject('invalid_ref',m:resolveRef(record))
local old=m:objectRef('unit',8)
change(SC_MAP_UNLOADED)
change(SC_MAP_LOADED)
assert(not pcall(m.selectedItem,m) and not pcall(m.selectedBuilding,m))
assert(not pcall(m.resolveRef,m,old))
m=aw.mod('keeper')
reject('invalid_ref',m:resolveRef(old))
local fresh=assert(m:objectRef('unit',8))
assert(m:resolveRef(fresh).histfig_id==17)

-- Keeping a token cannot keep the former object alive, and the registry
-- must not retain abandoned tokens while the client continues to run.
local weak=setmetatable({},{__mode='v'})
local function retain_only_token()
    weak[1]=u
    weak[2]=assert(m:objectRef('building',8))
    u=nil
end
retain_only_token()
collectgarbage('collect')
collectgarbage('collect')
assert(not weak[1] and not weak[2])
reject('missing',m:resolveRef(fresh))

-- A blocked registration retires the old client even on the same map.
local token=assert(m:objectRef('building',8))
aw.register('keeper',{version='1.0.0',unavailable='Disabled for test'})
assert(not pcall(m.resolveRef,m,token))
aw.register('keeper',{version='1.0.0'})
reject('invalid_ref',aw.mod('keeper'):resolveRef(token))
change(SC_WORLD_UNLOADED)
print('PASS four live object kinds, replacement, missing data, isolation, cleanup and map changes')
