-- API 1 client over detached native fixtures. No game, files or art packs.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,api=aw.df,aw.dfhack
local world=df.global.world
local function enum(...)
    local t={}
    for i,k in ipairs{...} do t[i-1],t[k]=k,i-1 end
    return t
end
local function yes() return true end
local version='53.18-r1'
api.getDFHackVersion=function() return version end
api.getDFVersion=function() return '53.18' end
api.getOSType=function() return 'windows' end
df.item_type=enum('BARREL','BAR','BLOCKS','BUCKET','FOOD','WEAPON')
df.general_ref_type=enum('CONTAINS_ITEM','CONTAINED_IN_ITEM','BUILDING_HOLDER','UNIT_HOLDER','OTHER')
df.specific_ref_type=enum('JOB')
df.job_type=enum('BringItemToDepot')
df.inv_item_role_type=enum('Hauled','Weapon','Worn')
df.building_type=enum('Workshop','Door','Bridge')
df.tiletype={attrs={[0]={shape=0}}}
df.tiletype_shape=enum('STAIR_UP')
world.reindex_pathfinding=false
local function pos(x,z) return {x=x,y=3,z=z or 1} end
local u={id=7,pos=pos(1),hist_figure_id=30,inventory={},military={squad_id=11,squad_position=0},
    path={dest=pos(2),path={x={[0]=2,2},y={[0]=3,3},z={[0]=1,1}}}}
df.unit={find=function(k) if k==7 then return u end end}
df.squad={find=function(k)
    return {positions={[0]={occupant=30,equipment={assigned_items={5}}},true}}
end}
api.units={getPosition=function(unit) return unit.pos.x,unit.pos.y,unit.pos.z end,isAlive=yes,isActive=yes}
local building={id=90,x1=2,x2=2,y1=3,y2=3,z=1,getType=function() return 0 end}
df.building={find=function(k) if k==90 then return building end end}
api.buildings={containsTile=yes,findAtTile=function(x)
    if x==8 then return {getType=function() return 1 end,door_flags={closed=true}} end
    if x==9 then return {getType=function() return 2 end,gate_flags={raised=true}} end
end}
local block={items={},tiletype={}}
for i=0,15 do block.tiletype[i]={[3]=0} end
local map_reads=0
api.maps={
    isValidTilePos=function(x,y,z) return x>=0 and x<16 and y>=0 and y<16 and z<3 end,
    isTileVisible=function(x) return x~=14 end,
    getTileBlock=function() return block end,
    getWalkableGroup=function(p)
        assert(p.x~=14,'hidden group accessed')
        map_reads=map_reads+1
        return p.x==15 and 0 or p.x==13 and 7 or 2
    end,
}
local by_id,play={},{}
world.items={other={IN_PLAY=play}}
df.item={find=function(n) return by_id[n] end}
local mat={type=0,index=7,getToken=function() return 'INORGANIC:IRON' end}
api.matinfo={find=function(s) if s=='INORGANIC:IRON' then return mat end end,
    decode=function() return mat end}
api.items={getPosition=function(obj)
        assert(not obj.box,'no recursive position reads')
        return obj.pos.x,obj.pos.y,obj.pos.z
    end,getContainer=function(obj) return obj.box end,getOwner=function() end,
    getHolderUnit=function(obj) return obj.held end,isCasteMaterial=function() return false end,
    canTrade=yes,checkMandates=yes}
local function add(type,x,n)
    local key=#play+1
    local flags={on_ground=true,in_inventory=false,container=false,foreign=false}
    for name in ('removed garbage_collect already_uncategorized rotten forbid dump melt trader hostile '
        ..'owned in_job in_building construction encased hidden on_fire artifact spider_web dead_dwarf murder'):gmatch('%S+') do
        flags[name]=false
    end
    local o={id=key,flags=flags,flags2={location_reserved=false,utterly_destroyed=false},
        pos=pos(x),specific_refs={},general_refs={},qty=n,wear=0,
        getType=function() return df.item_type[type] end,
        getWear=function(it) return it.wear end,getQuality=function() return 2 end,
        getActualMaterial=function() return 0 end,getActualMaterialIndex=function() return 7 end,
        getStackSize=function(it) return it.qty end,isBuildMat=function() return type=='BLOCKS' end,
        isFoodStorage=function() return type=='BARREL' end}
    by_id[key],play[key]=o,o
    block.items[#block.items+1]=key
    return o
end
local barrel=add('BARREL',1,1)
local blocks=add('BLOCKS',2,5)
local bucket=add('BUCKET',3,1)
local bar=add('BAR',4,7)
local sword=add('WEAPON',5,1)
local hidden=add('BAR',14,4)
local function link(t,key)
    return {getType=function() return df.general_ref_type[t] end,item_id=key}
end
local function inside(child,box)
    child.flags.on_ground=false
    child.flags.in_inventory=true
    child.box=box
    box.flags.container=true
    table.insert(child.general_refs,link('CONTAINED_IN_ITEM',box.id))
    table.insert(box.general_refs,link('CONTAINS_ITEM',child.id))
end
local function has(row,code)
    for _,entry in ipairs(row.blockers) do if entry.code==code then return true end end
end
local function fails(expected,res,why) assert(not res and expected==why, tostring(why)..' expected '..expected) end
for _,name in ipairs{'access','other'} do aw.register(name,{version='1.0.0'}) end
h.enter({})
local m,other=aw.mod('access'),aw.mod('other')
local writes=h.writes
local example=assert(loadfile('sdk/simulation-example.lua','t'))()
local fallback={}
function fallback:scanSnapshot(key,opt,cb)
    assert(key=='example.inventory' and opt.inventory and opt.summary_only)
    cb({done=true})
    return 'revision'
end
local received
assert(example.inventory(fallback,function(v) received=v end))
assert(received.done)
function fallback:prepareInventoryScan(key,mode,cb)
    assert(key=='example.inventory' and mode=='summary')
    cb(nil,'unsupported_host')
    return true
end
assert(example.inventory(fallback,function(v,err) received=err end))
assert(received=='unsupported_host')
assert(not example.inventory(nil,function() end))
-- The summary fast path must preserve every aggregate, even if individual
-- blockers are not constructed. Compare the full and sliced results.
local function parity(c,f)
    local rows=assert(m:inventoryPage(0,32,{context=c,filter=f}))
    local total=assert(m:inventorySummary(f,c))
    local snap=assert(m:createSnapshot{inventory=true,summary_only=true,budget=2,
        context=c,filter=f,refresh=true})
    for _=1,6 do
        if snap.done then break end
        snap=assert(m:continueSnapshot(snap.revision,2))
    end
    local s=snap.sections.inventory
    assert(snap.done and s.consistent and s.count==0 and s.scanned==rows.scanned)
    assert(total.complete==rows.complete and s.complete==rows.complete)
    for _,k in ipairs{'total','available','excluded','unknown','stacks','unknown_stacks','concealed','skipped'} do
        assert(rows[k]==total[k] and rows[k]==s.summary[k],k)
    end
    assert(m:cancelSnapshot(snap.revision))
end
parity()
parity({unit_id=7})
parity({from=pos(1)})
parity({purpose='construction'},{type='BLOCKS',material='INORGANIC:IRON',minQuality=2})
-- DFHack vectors start at 0. Check both a nonzero page offset and a
-- partial final page against the equivalent 1-based test vector.
do
    local native=setmetatable({},{__len=function() return #play end})
    for i,it in ipairs(play) do native[i-1]=it end
    world.items.other.IN_PLAY=native
    local p=assert(m:inventoryPage(1,2))
    assert(p.rows[1].id==blocks.id and p.rows[2].id==bucket.id and p.next_offset==3)
    local tail=assert(m:inventorySummary(nil,{offset=4,budget=3}))
    assert(tail.done and tail.scanned==2 and tail.available==1 and tail.concealed==1)
    world.items.other.IN_PLAY=play
end
-- Aliased native vetoes must preserve their public reason codes. A
-- missing flag is uncertainty, even next to a row with all flags clear.
for _,pair in ipairs{{'already_uncategorized','removed'},{'construction','building'},
        {'in_building','building'},{'forbid','forbidden'}} do
    blocks.flags[pair[1]]=true
    assert(has(m:itemAvailability(2),pair[2]) and m:inventorySummary().excluded==5)
    blocks.flags[pair[1]]=nil
    assert(m:inventorySummary().unknown==5)
    blocks.flags[pair[1]]=false
end
-- The same-tile visibility index and the reusable summary row live for
-- exactly one synchronous page. A later page must see visibility changes.
do
    local old,reads,cover=api.maps.isTileVisible,0,false
    api.maps.isTileVisible=function(x)
        if x==2 then reads=reads+1;return not cover end
        return old(x)
    end
    bar.pos=pos(2)
    assert(m:inventorySummary().available==15 and reads==1)
    cover=true
    local hidden_rows=assert(m:inventorySummary())
    assert(reads==2 and hidden_rows.concealed==3 and hidden_rows.available==3)
    api.maps.isTileVisible=old
    bar.pos=pos(4)
    bucket.qty=nil
    local uncertain=assert(m:inventorySummary())
    assert(not uncertain.complete and uncertain.unknown_stacks==1 and uncertain.available==14)
    bucket.qty=1
end
-- Cached parent membership still checks each reverse link and honors both
-- claim namespaces. Rechecking in another call sees changed parent flags.
do
    inside(blocks,barrel)
    inside(bar,barrel)
    table.insert(barrel.general_refs,link('CONTAINS_ITEM',4))
    local rows=assert(m:inventoryPage(0,6)).rows
    assert(rows[2].available==5 and has(rows[4],'container_unknown'))
    assert(m:inventorySummary().unknown==7)
    table.remove(barrel.general_refs)
    local position,reads=api.items.getPosition,0
    api.items.getPosition=function(it)
        if it==barrel then reads=reads+1 end
        return position(it)
    end
    assert(m:inventorySummary().available==15 and reads==1)
    -- A page starting at a child must check the root from scratch.
    assert(m:inventorySummary(nil,{offset=1,budget=3}).available==13 and reads==2)
    barrel.pos=pos(14)
    local hidden=assert(m:inventorySummary())
    assert(hidden.concealed==4 and hidden.available==2)
    barrel.pos=pos(1)
    api.items.getPosition=position
    barrel.flags.forbid=true
    assert(m:inventorySummary().excluded==13)
    barrel.flags.forbid=false
    assert(other:claim('item.1') and other:claim('military.item.1'))
    local child=assert(m:itemAvailability(2))
    assert(child.status=='excluded' and #child.reservations==2)
    assert(child.reservations[1].resource=='item.1' and child.reservations[2].resource=='military.item.1')
    assert(other:release('item.1') and other:release('military.item.1'))
    for _,it in ipairs{bar,blocks} do
        it.box,it.general_refs=nil,{}
        it.flags.on_ground,it.flags.in_inventory=true,false
    end
    barrel.flags.container,barrel.general_refs=false,{}
end
local s=assert(m:inventorySummary())
assert(s.available==15 and s.total==15 and s.complete and s.stacks==5 and s.concealed==1 and s.skipped==0)
local a=assert(m:availableItems({type='blocks',material='INORGANIC:IRON',minQuality=2}))
assert(#a.rows==1 and a.rows[1].available==5 and a.rows[1].material=='INORGANIC:IRON')
a.rows[1].pos.x=15
assert(m:itemAvailability(2).pos.x==2)
assert(m:countAvailableItems({type='BAR'}).available==7)
local p=m:inventoryPage(0,2)
assert(#p.rows==2 and p.scanned==2 and not p.done and p.next_offset==2 and p.complete and p.partial)
assert(not m:inventorySummary(nil,{budget=2}).complete)
local q=m:inventoryPage(p.next_offset,4,{filter={type='BAR'}})
assert(q.done and q.partial and q.available==7)
-- A multi-page inventory must not become uncertain merely because the
-- requested window was small or a hidden stack was omitted.
local snapshot=assert(m:createSnapshot{inventory=true,budget=2})
assert(not snapshot.done)
for _=1,6 do
    if snapshot.done then break end
    snapshot=assert(m:continueSnapshot(snapshot.revision,2))
end
assert(snapshot.done and snapshot.complete)
local verified=assert(m:snapshotPage(snapshot.revision,'inventory'))
assert(verified.done and #verified.rows==5 and verified.section.summary.available==15)
-- A slow host or the call tracer can exhaust the time budget before the
-- record limit. Each slice still has to make progress through these six slots.
local selected=assert(m:createSnapshot{inventory=true,budget=12,context={unit_id=7}})
for i=1,6 do
    if selected.done then break end
    selected=assert(m:continueSnapshot(selected.revision))
end
assert(selected.done and selected.sections.inventory.summary.concealed==1)
local function changes(cursor)
    for i=1,6 do
        local r=assert(m:getChanges(cursor))
        if r.done then return r end
        assert(r.cursor==cursor)
    end
    error('inventory delta made no progress')
end
world.frame_counter=world.frame_counter+1
local delta=changes(selected.cursor)
assert(delta.done and not delta.resync and #delta.changes==0)
blocks.qty=6
world.frame_counter=world.frame_counter+1
delta=changes(delta.cursor)
assert(delta.done and not delta.resync and #delta.changes==1 and delta.changes[1].id==blocks.id)
blocks.qty=5
assert(m:itemAvailability(1,{purpose='brewing'}).available==1)
assert(m:itemAvailability(3,{purpose='storage'}).available==1)
assert(has(m:itemAvailability(3,{purpose='brewing'}),'not_container'))
assert(m:itemAvailability(2,{purpose='construction'}).available==5)
assert(has(m:itemAvailability(1,{purpose='construction'}),'not_building_material'))
api.items.checkMandates=function() return false end
assert(has(m:itemAvailability(2,{purpose='trade'}),'embargo'))
assert(m:itemAvailability(2).available==5)
blocks.flags.forbid,blocks.flags.dump,blocks.wear=true,true,3
local r=m:itemAvailability(2)
assert(r.available==0 and r.damaged and r.dump and r.forbidden and has(r,'damaged'))
assert(m:itemBlockers(2).rows[1].code=='forbidden')
blocks.flags.forbid,blocks.flags.dump,blocks.wear=false,false,0
blocks.flags.rotten=true
assert(m:countAvailableItems({rotten=true}).excluded==5)
blocks.flags.rotten=false
blocks.specific_refs={{type=0,data={job={id=1,job_type=0}}}}
r=m:itemAvailability(2)
assert(r.in_job and r.trade_designated and r.jobs[1].id==1 and has(r,'in_job'))
blocks.specific_refs={}
blocks.general_refs={link('BUILDING_HOLDER')}
assert(has(m:itemAvailability(2),'building'))
blocks.general_refs={}
blocks.qty=nil
assert(m:inventorySummary().unknown_stacks==1 and m:itemAvailability(2).status=='unknown')
blocks.qty=5
sword.held=u
sword.flags.in_inventory,sword.flags.on_ground=true,false
u.inventory={{item=sword,mode=0}}
assert(m:itemAvailability(5).hauling and has(m:itemAvailability(5),'in_transit'))
u.inventory[1].mode=1
r=m:itemAvailability(5)
assert(r.military_equipment and r.holder_id==7 and has(r,'held'))
inside(bar,bucket)
inside(bucket,barrel)
r=m:itemAvailability(4)
assert(r.available==7 and r.pos.x==1 and r.containers[2]==1)
assert(has(m:itemAvailability(1,{purpose='brewing'}),'not_empty'))
assert(other:claim('military.item.1'))
for _,purpose in ipairs{'general','trade','storage','construction','brewing'} do
    parity({purpose=purpose,maxWear=0})
end
assert(has(m:itemAvailability(4),'aw_reserved'))
assert(other:release('military.item.1'))
assert(other:claim('item.4'))
assert(m:itemAvailability(4).available==0)
assert(other:release('item.4'))
-- Equal groups (including vertical endpoints) never prove access.
r=m:connectivity(pos(1),pos(8,2))
assert(r.connected and r.complete and r.dz==1 and r.target.closed and not r.reachable)
assert(m:connectivity(pos(1),pos(9)).target.raised)
assert(m:connectivity(pos(1),pos(13)).connected==false)
assert(m:connectivity(pos(1),pos(15)).connected==nil)
assert(m:pathDistance(pos(1),pos(4)).euclidean==3)
assert(m:pathEstimate(7,pos(2)).actual_path=='planned')
assert(m:canReach(7,pos(2)).reachable==nil)
assert(m:canReach(7,{item_id=1}).reachable)
assert(m:canAccessItem(7,5).reachable==false)
assert(m:canAccessBuilding(7,90).reachable)
assert(m:canReach(7,{building_id=90}).reachable)
local old=m.jobInfo
m.jobInfo=function(_,key) if key==81 then return {id=81,pos=pos(2)} end end
assert(m:canReach(7,{job_id=81}).job_id==81)
m.jobInfo=old
assert(m:itemAvailability(2,{unit_id=7}).status=='unknown')
assert(m:itemAvailability(2,{from=pos(1)}).status=='unknown')
assert(m:itemAvailability(4,{unit_id=7}).available==7)
local area={x1=13,y1=3,z1=1,x2=15,y2=3,z2=2}
r=m:regionConnectivity(area)
assert(#r.rows==6 and r.components==1 and r.unknown==4 and r.rows[1].component==r.rows[4].component)
assert(r.rows[1].shape=='STAIR_UP' and not r.rows[2].shape and not r.rows[2].visible)
world.reindex_pathfinding=true
assert(m:connectivity(pos(1),pos(2)).stale and m:connectivity(pos(1),pos(2)).connected==nil)
world.reindex_pathfinding=false
assert(map_reads>0)
local f=api.maps.getWalkableGroup
api.maps.getWalkableGroup=nil
assert(m:connectivity(pos(1),pos(2)).confidence=='unknown')
api.maps.getWalkableGroup=f
fails('not_visible',m:itemAvailability(hidden.id))
fails('missing_item',m:itemAvailability(99))
fails('missing_unit',m:canReach(99,pos(1)))
fails('missing_building',m:canAccessBuilding(7,98))
fails('invalid_target',m:canReach(7,{job_id=0,item_id=0}))
fails('invalid_context',m:itemAvailability(1,{purpose='typo'}))
fails('invalid_context',m:availableItems(nil,{unit_id=7,from=pos(3)}))
fails('invalid_filter',m:inventorySummary({foo=true}))
fails('invalid_offset',m:inventoryPage(#play+1,1))
fails('invalid_budget',m:inventoryPage(0,513))
fails('invalid_position',m:pathDistance(pos(2),pos(16)))
fails('area_too_large',m:regionConnectivity({x1=0,y1=0,z1=0,x2=15,y2=15,z2=1}))
barrel.flags.forbid=true
assert(m:itemAvailability(4).status=='excluded')
barrel.flags.forbid=false
inside(barrel,bar)
parity()
assert(has(m:itemAvailability(4),'container_unknown') and m:itemAvailability(4).status=='unknown')
version='broken'
fails('unsupported_host',m:inventorySummary())
assert(h.writes==writes)
h.leave()
fails('stale_session',m:inventoryPage(0,1))
print('PASS simulation inventory & access: purposes, claims, nesting, blockers, map reindex, routes, pages, visibility and stale clients')
