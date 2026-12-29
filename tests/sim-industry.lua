-- Native order IDs, queues and jobs are distinct. All data below is synthetic.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local lib='internal/anvilweave/'
local function enum(...)
    local e={_last_item=select('#',...)-1}
    for i,name in ipairs({...}) do e[i-1],e[name]=name,i-1 end
    return e
end
local function yes() return true end
local function noop() end
local loaded=true
local function ready() return loaded end
local function pos(x) return {x=x,y=0,z=0} end
local function links()
    return {take_from_pile={},give_to_pile={},take_from_workshop={},give_to_workshop={}}
end
local function b(id,token)
    return {id=id,x1=1,y1=0,z=0,x2=3,y2=0,name='shop',getType=function() return token end,
        getBuildStage=function() return 2 end,getMaxBuildStage=function() return 2 end,jobs={}}
end
local pile,shop=b(0,0),b(20,1)
pile.storage={max_barrels=12,max_bins=4,max_wheelbarrows=1}
pile.links=links()
pile.links.give_to_workshop={shop}
pile.stockpile_flag={use_links_only=true}
pile.settings={flags={armor=true,stone=false},armor={quality_core={false,true,false,true,false,true,false},
    quality_total={true,false,false,false,false,false,true},mats={false,true}},
    misc={allow_inorganic=true,allow_organic=false}}
shop.profile={links=links(),permitted_workers={0},flags={block_general_orders=true},blocked_labors={[0]=false}}
shop.profile.links.take_from_pile={pile}
local input={item_type=0,item_subtype=-1,mat_type=-1,mat_index=-1,flags1={empty=true},
    flags2={},flags3={food_storage=true},quantity=1,has_tool_use=-1}
local j={id=7,job_type=0,flags={suspend=false,working=false},job_items={elements={input}},items={},
    order_id=13,holder=shop,completion_timer=5,pos=pos(1)}
local other={id=13,job_type=0,order_id=15,holder=shop}
shop.jobs={j}
shop.contained_items={{item={id=900,flags={},getType=function() return 0 end},use_mode=0}}
local function order(id)
    return {id=id,job_type=0,amount_left=4,amount_total=10,workshop_id=20,max_workshops=1,
        frequency=0,status={active=true,validated=true},item_conditions={},order_conditions={}}
end
local one,two=order(15),order(13)
two.item_conditions={{item_type=0,compare_type=0,compare_val=5,flags1={empty=true}}}
two.order_conditions={{order_id=15,condition=0}}
local units={{id=0,status={labors={[0]=true,[1]=false}},burrows={},job={}},
    {id=1,status={labors={[0]=false,[1]=true}},burrows={9},job={current_job=other},military={squad_id=55}}}
local details={{name='Home',icon=1,flags={mode=2},assigned_units={0},allowed_labors={[0]=true,[1]=false}}}
local w={frame_counter=12,buildings={other={STOCKPILE={pile}},all={pile,shop}},
    jobs={list={next={item=j,next={item=other}}}},units={active=units},manager_orders={all={one,two}}}
local block={designation={},occupancy={}}
for x=1,3 do
    block.designation[x]={[0]={hidden=false}}
    block.occupancy[x]={[0]={item=x==3}}
end
df={global={world=w,plotinfo={labor_info={work_details=details}}},building_type=enum('Stockpile','Workshop'),
    unit={find=function(id) return units[id+1] end},
    building={find=function(id) if id==0 then return pile elseif id==20 then return shop end end},
    job_type=enum('MakeBarrel'),unit_labor=enum('CARPENTER','MINE'),job_skill=enum('CARPENTRY'),
    item_type=enum('BARREL'),job_role_type=enum('Reagent'),workquota_frequency_type=enum('Daily'),
    logic_condition_type=enum('LessThan'),workquota_order_condition_type=enum('Completed')}
df.job_type.attrs={[0]={labor=0,skill=0}}
dfhack={isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},onStateChange={},
    persistent={getSiteData=function(_,d) return d end},timeout=function() error('unexpected sampling') end,
    job={getHolder=function(t)return t.holder end,getWorker=function(t)return t.worker end},
    buildings={getName=function(t) return t.name end,containsTile=function(_,x) return x~=2 end},
    maps={getTileBlock=function() return block end,isValidTilePos=yes,isTileVisible=yes},
    units={isCitizen=yes,isAdult=yes,isAlive=yes,isSane=yes,isActive=yes,isValidLabor=yes},printerr=error,
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() return '53.18-r1' end,
    getOSType=function() return 'windows' end}
local modules={}
local seen=0
modules[lib..'sim-access']={inventoryPage=function(_,offset,limit)
    seen=seen+1
    assert(offset==0 and limit==64)
    return {rows={{id=7,type='BARREL',quantity=3,available=3,status='available',pos=pos(3)}},
        scanned=1,next_offset=1,done=true}
end,canReach=function() return {connected=true,confidence='unknown'} end,
itemAvailability=function(_,item_id)
    return {jobs={{item_id=item_id,id=7},{item_id=item_id,id=31}}}
end}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true},qerror=error},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local m=aw.mod('test_industry',1)
local function reason(r,key,confidence)
    for _,v in ipairs(r.blockers) do if v.code==key and v.confidence==confidence then return true end end
    return false
end
local r=assert(m:workOrders{offset=1,limit=1})
assert(r.done and #r.rows==1 and r.rows[1].id==13 and r.rows[1].completed==6)
assert(r.previous==15 and r.last==13 and not r.tags and not r.complete and r.unreadable==0)
assert(assert(m:workOrderStatus(13)).active)
assert(assert(m:workOrderConditions(13)).rows[1].satisfaction=='unknown')
assert(assert(m:workOrderDependencies(13)).rows[1].order_id==15)
assert(assert(m:workOrderInfo(13)).frequency=='Daily')
local matches=assert(m:workOrderJobs(13))
assert(#matches.rows==1 and matches.rows[1].id==7)
local links=assert(m:stockpileLinks(0))
links.give_to_workshop[1]=-1
assert(assert(m:stockpileInfo(0)).links.give_to_workshop[1]==20 and links.use_links_only)
assert(assert(m:stockpiles()).rows[1].id==0)
local s=assert(m:stockpileSettings(0,{category='armor',limit=2}))
assert(not s.complete and s.filters.armor.quality_core.rows[1]==false and s.filters.armor.mats.rows[2])
do
    local armor=pile.settings.armor
    local function check() return assert(m:stockpileSettings(0,{category='armor'})) end
    local valid=check()
    assert(valid.complete and valid.filters.armor.quality_known)
    assert(valid.filters.armor.quality_total.rows[7] and valid.filters.armor.quality_core.rows[7]==false)
    armor.quality_core[2]={}
    local bad=check()
    local vec=bad.filters.armor.quality_core
    assert(not bad.complete and bad.confidence=='unknown' and not bad.filters.armor.quality_known)
    assert(not vec.complete and vec.unreadable==1 and vec.unknown_indices[1]==1)
    assert(vec.rows[1]==false and vec.rows[2]==nil and vec.rows[3]==false)
    armor.quality_core[2]=true
    for _,k in ipairs{'quality_core','quality_total'} do
        local old=armor[k]
        armor[k]=nil
        assert(not check().complete)
        armor[k]=old
    end
    pile.stockpile_flag.use_links_only=nil
    local pile_info=assert(m:stockpileInfo(0))
    assert(not pile_info.complete and not pile_info.links.complete and pile_info.confidence=='unknown')
    pile.stockpile_flag.use_links_only=false
    assert(assert(m:stockpileLinks(0)).complete)
    pile.stockpile_flag.use_links_only=true
end
local cap=assert(m:stockpileCapacity(0))
assert(cap.tiles==2 and cap.occupied_tiles==1 and cap.unoccupied_tiles==1 and cap.complete)
block.designation[3][0].hidden=true
local partial=assert(m:stockpileCapacity(0))
assert(not partial.complete and partial.unknown_tiles==1 and partial.occupied_tiles==0)
assert(assert(m:workshopInputs(20)).jobs[1].id==7)
assert(assert(m:workshopOutputs(20)).backlog=='unknown')
shop.contained_items[1].item.flags.removed=true
local gone=assert(m:workshopOutputs(20))
assert(#gone.contents==0 and not gone.complete and gone.confidence=='unknown')
shop.contained_items[1].item.flags.removed=nil
assert(assert(m:workshopSupply(20)).inventory.type_counts.BARREL.at_linked_source==3 and seen==1)
local graph=assert(m:supplyGraph())
assert(#graph.edges==1 and graph.edges[1].from==0 and graph.edges[1].to==20)
assert(assert(m:unitLabors(0)).disabled[1]=='MINE')
assert(assert(m:workDetails()).rows[1].assigned_units[1]==0)
local filtered=assert(m:unitWorkDetails(1))
assert(#filtered.rows==0 and filtered.complete and filtered.unreadable==0)
assert(assert(m:workerRestrictions(1)).job_id==13)
local denied=assert(m:unitJobEligibility(1,7))
assert(reason(denied,'busy','confirmed') and reason(denied,'labor_disabled','confirmed'))
assert(reason(denied,'not_permitted','confirmed'))
assert(#assert(m:jobCandidates(7)).rows==2 and #assert(m:availableWorkers(7)).rows==1)
do
    local api=dfhack.units
    local function unavailable() return nil end
    api.isActive=unavailable
    local unknown=assert(m:unitJobEligibility(0,7))
    assert(unknown.screening=='unknown' and not reason(unknown,'not_active','confirmed'))
    assert(not reason(unknown,'outside_worker_pool','confirmed') and #assert(m:availableWorkers(7)).rows==0)
    api.isActive=yes
    shop.profile.permitted_workers={-1,1}
    local incomplete=assert(m:unitJobEligibility(0,7))
    assert(incomplete.screening=='unknown' and not reason(incomplete,'not_permitted','confirmed'))
    shop.profile.permitted_workers={0}
    api.isCitizen=function(u) return u.id==0 end
    local citizens=assert(m:jobCandidates(7))
    assert(#citizens.rows==1 and citizens.unreadable==0 and citizens.rows[1].screening=='candidate')
    api.isCitizen=yes
end
assert(assert(m:jobRequirements(7)).requirements[1].type=='BARREL')
assert(assert(m:jobProgress(7)).state=='waiting')
assert(assert(m:jobDependencies(7)).order_dependencies.rows[1].order_id==15)
local d=assert(m:jobDiagnosis(7))
assert(not d.complete and reason(d,'unassigned','confirmed') and reason(d,'unassigned_empty_container','inferred'))
assert(seen==1,'implicit inventory scan')
do
    local access=modules[lib..'sim-access']
    local saved=access.inventoryPage
    local sample={rows={{type='BARREL',quantity=3,status='unknown'}},scanned=1,next_offset=1,done=true}
    access.inventoryPage=function() return sample end
    local uncertain=assert(m:jobDiagnosis(7,{}))
    assert(reason(uncertain,'input_availability_unknown','unknown'))
    assert(not reason(uncertain,'no_available_input_in_sample','inferred'))
    sample.rows[1].status='excluded'
    assert(reason(assert(m:jobDiagnosis(7,{})),'no_available_input_in_sample','inferred'))
    sample.skipped=1
    assert(reason(assert(m:jobDiagnosis(7,{})),'input_availability_unknown','unknown'))
    sample.rows[1].status='available'
    sample.rows[1].available=3
    assert(reason(assert(m:jobDiagnosis(7,{})),'linked_input_unknown','unknown'))
    access.inventoryPage=saved
end
j.flags.suspend=true
w.frame_counter=w.frame_counter+1
assert(reason(assert(m:jobBlockers(7,{})),'suspended','confirmed') and seen==2)
j.items={{role=0,item={id=123,flags={}},job_item_idx=0}}
w.frame_counter=w.frame_counter+1
local active=assert(m:jobDiagnosis(7))
assert(reason(active,'shared_item_reference','confirmed'))
assert(not reason(active,'unassigned_empty_container','inferred'))
for _,why in ipairs(active.blockers) do
    if why.code=='shared_item_reference' then assert(why.other_job==31) end
end
assert(not m:workOrders{offset=-1} and not m:workOrders{limit=0})
assert(not m:stockpileInfo(20) and not m:workOrderJobs(-1) and not m:unitLabors(520))
-- A manager can reorder the list without changing its length. Pagination
-- across that shift must not certify a nonexistent deletion.
local start=assert(m:createSnapshot{orders=true,budget=1,refresh=true})
assert(not start.done)
w.manager_orders.all={two,one}
w.frame_counter=w.frame_counter+1
local drift=assert(m:continueSnapshot(start.revision,1))
assert(drift.done and not drift.complete and not drift.sections.orders.consistent)
assert(drift.sections.orders.reason=='source_changed')
assert(m:cancelSnapshot(start.revision))
local snap=assert(m:createSnapshot{stockpiles=true,orders=true,budget=8,refresh=true})
local stable=snap
while not stable.done do stable=assert(m:continueSnapshot(snap.revision,8)) end
assert(stable.complete and stable.sections.orders.count==2 and stable.sections.stockpiles.count==1)
local records=assert(m:snapshotPage(snap.revision,'orders',0,2))
assert(#records.rows==2 and not records.tags)
records.rows[1].target=999
assert(assert(m:snapshotPage(snap.revision,'orders',0,2)).rows[1].target==10)
assert(m:cancelSnapshot(snap.revision))
w.jobs.list.next=nil
w.frame_counter=w.frame_counter+1
assert(not m:jobRequirements(7))
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not m:workOrders())
print('PASS simulation industry: 27 readers, exact order joins, sparse piles, hidden occupancy, labor and uncertain causes')
