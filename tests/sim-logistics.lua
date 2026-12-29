-- Real API 1 client and job monitor, detached fixtures and a deterministic clock.
local boot=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')
local h=boot('mod/anvilweave')
local aw=h.aw
local df,api=aw.df,aw.dfhack
local world=df.global.world
local plugin={eventType={JOB_COMPLETED=3,JOB_INITIATED=1},onJobCompleted={},onJobInitiated={},
    enableEvent=function() end}
package.loaded['plugins.eventful']=plugin
local function enum(...)
    local t={}
    for i,k in ipairs{...} do t[i-1],t[k]=k,i-1 end
    return t
end
df.job_type=enum('StoreItemInStockpile','ConstructBed','StoreItemInBarrel')
df.job_type.attrs={[0]={type=0},{type=1},{type=0}}
df.job_type_class=enum('Hauling','Manufacture')
df.job_role_type=enum('Hauled','QueuedContainer','TargetContainer','PushHaulVehicle')
df.unit_action_type=enum('Move','Job','JobRecover')
df.building_type=enum('Workshop','Stockpile')
local function pos(x) return {x=x,y=1,z=0} end
local function pile(id,x1,x2,z)
    return {id=id,x1=x1,x2=x2,y1=1,y2=1,z=z or 0,getType=function() return 1 end}
end
local checks=0
local piles={pile(1,1,5),pile(2,7,9),pile(3,1,9,1),pile(4,2,2)}
world.buildings={other={STOCKPILE=piles},all=piles}
world.jobs={list={}}
api.maps={isValidTilePos=function() return true end}
api.buildings={findAtTile=function() error('not a stockpile index') end,
    containsTile=function(b,x,y)
        checks=checks+1
        assert(b.z==0 and y==1 and x>=b.x1 and x<=b.x2)
        return b.id~=4 -- L-shaped zone with a hole at the origin of the haul
    end}
local items={}
df.item={find=function(id) return items[id] end}
api.items={getContainer=function(o) return o.box end,getHolderUnit=function(o) return o.unit end,
    getPosition=function(o) return o.pos.x,o.pos.y,o.pos.z end}
api.job={getWorker=function(j) return j.worker end,getHolder=function() end}
local pending
api.timeout=function(n,u,fn)
    assert(n==10 and u=='ticks' and not pending)
    pending=fn
    return 1
end
api.timeout_active=function(id) assert(id==1);pending=nil end
local function step(count)
    for _=1,count or 1 do
        local fn=assert(pending)
        pending=nil
        world.frame_counter=world.frame_counter+10
        fn()
        assert(#h.errors==0,h.errors[1])
    end
end
local function item(id,x)
    items[id]={id=id,pos=pos(x),flags={}}
    return items[id]
end
local function ref(o,role) return {item=o,role=df.job_role_type[role or 'Hauled']} end
local function job(id,kind,...)
    local j={id=id,job_type=kind,flags={},completion_timer=-1,pos=pos(8),items={...},reaction_name=''}
    j.worker={id=7,pos=pos(1),job={current_job=j},actions={}}
    world.jobs.list.next={item=j}
    return j
end
local function finish()
    world.jobs.list.next=nil
    step(2)
end
aw.register('logistics',{version='1.0.0'})
h.enter({})
local m=aw.mod('logistics',1)
local a,b,cart=item(21,2),item(22,2),item(23,2)
local j=job(10,0,ref(a),ref(b),ref(cart,'PushHaulVehicle'))
assert(#m:haulHistory().rows==0 and m:logisticsSummary().history_size==0)
local live=assert(m:haulInfo(10))
assert(live.outcome=='active' and #live.cargo==2 and live.worker_id==7 and live.elapsed_observed==0)
assert(live.cargo[1].source_pile_now==1 and live.cargo[1].target_pile_now==2 and checks==3)
assert(not pending and not plugin.onJobInitiated.anvilweave)
local events=0
m:onJob('job.ended','watch',{hauling=true},function() events=events+1 end)
a.unit,b.unit=j.worker,j.worker
step()
a.pos,b.pos=pos(6),pos(5)
step()
live=assert(m:haulInfo(10))
assert(live.in_transit and live.elapsed_observed==20 and live.cargo[1].pickup_tick==10)
assert(live.cargo[1].observed_distance==4 and live.cargo[2].observed_distance==3)
a.unit,b.unit=nil,nil
a.pos,b.pos=pos(8),pos(8)
finish()
local delivered=m:haulHistory().rows[1]
assert(events==1 and delivered.reason=='destination' and delivered.outcome=='completed')
assert(delivered.elapsed_observed==40 and delivered.last_observed==20 and not delivered.finished_tick)
local c=delivered.cargo[1]
assert(c.source.x==2 and c.delivery=='observed' and c.arrival_observed==40)
assert(c.wait_observed==10 and c.transport_observed==30)
c.source.x=99
local movement=m:itemMovementHistory(21).rows[1]
assert(#movement.cargo==1 and movement.cargo[1].source.x==2)
assert(#m:itemMovementHistory(23).rows==0 and not m:haulInfo(10))
local flows=m:stockpileFlows(1)
assert(#flows.rows==2 and flows.observed_transfers==2 and flows.rows[1].direction=='out')
assert(m:stockpileFlows(2).rows[1].direction=='in' and #m:stockpileFlows(3).rows==0)

-- The current layout may differ from the layout at the time of delivery.
piles[5]=pile(5,1,4)
assert(m:haulHistory().rows[1].cargo[1].source_status=='ambiguous')
assert(m:stockpileFlows(2).observed_transfers==0)
piles[5]=nil
world.buildings.other.STOCKPILE=nil
assert(m:stockpileFlows(2).observed_transfers==2) -- fallback through all buildings
world.buildings.other.STOCKPILE=piles
local contains=api.buildings.containsTile
api.buildings.containsTile=nil
assert(m:haulHistory().rows[1].cargo[1].target_status=='unavailable')
api.buildings.containsTile=contains
for i=5,513 do piles[i]=pile(i,1,2,2) end
assert(m:haulHistory().rows[1].cargo[1].source_status=='limit')
for i=5,513 do piles[i]=nil end

-- An item-lost flag is not evidence the item was destroyed. It can support
-- a cancellation inference. First seen in transit means no known origin.
local d=item(24,4)
j=job(11,0,ref(d),ref(a,'PushHaulVehicle'))
j.flags.item_lost=true
d.unit=j.worker
step()
finish()
local lost=m:haulHistory{outcome='cancelled'}.rows[1]
assert(lost.reason=='item_lost' and lost.item_lost and lost.confidence=='inferred')
assert(not lost.source and not lost.cargo[1].source and not lost.cargo[1].pickup_tick)
assert(lost.cargo[1].delivery=='unknown' and not lost.cargo[1].transport_observed)
assert(m:haulHistory{item_id=21,limit=1}.rows[1].id==10) -- newer record used it as cart

-- Disappearance alone, native completion alone, and container delivery.
local e=item(25,3)
job(12,0,ref(e))
step()
finish()
assert(m:haulHistory{limit=1}.rows[1].confidence=='unknown')
j=job(13,0,ref(e))
step()
plugin.onJobCompleted.anvilweave(j)
finish()
local native=m:haulHistory{id=13}.rows[1]
assert(native.reason=='native' and native.finished_tick<native.end_observed)
assert(not native.cargo[1].arrival_observed and native.cargo[1].delivery=='unknown')
local box=item(26,8)
job(14,2,ref(e),ref(box,'TargetContainer'))
step()
e.box=box
finish()
local container=m:haulHistory{job='StoreItemInBarrel'}.rows[1].cargo[1]
assert(container.delivery=='observed' and container.target_status=='container' and not container.target_pile_now)
assert(#m:itemMovementHistory(26).rows==0 and m:stockpileFlows(2).observed_transfers==2)
job(15,1)
step()
assert(select(2,m:haulInfo(15))=='haul_not_found')
finish()
assert(m:haulHistory{worker_id=7,limit=1}.rows[1].id==14 and events==5)
assert(#m:haulHistory{worker_id=42}.rows==0 and #m:haulHistory{outcome='unknown'}.rows==1)
local before=checks
local totals=m:logisticsSummary()
assert(totals.history_size==5 and totals.unknown==1 and totals.completed==3 and totals.delivered==3)
assert(totals.cancelled_inferred==1 and totals.item_lost==1 and totals.observed_distance==7)
assert(totals.wait_ticks==20 and totals.wait_samples==2 and totals.transport_ticks==60 and totals.transport_samples==2)
assert(m:logisticsSummary{item_id=22}.observed_distance==3 and before==checks)
for _,filter in ipairs{false,{limit=0},{hauling=false},{item_id=-1},{outcome='gone'},{something=1}} do
    assert(select(2,m:haulHistory(filter))=='invalid_filter')
end
assert(select(2,m:itemMovementHistory(-1))=='invalid_id' and select(2,m:stockpileFlows('1'))=='invalid_id')
assert(select(2,m:haulInfo(2147483648))=='invalid_id')
for i=1,35 do job(100+i,0,ref(item(100+i,2)));step();finish() end
local recent=m:haulHistory{limit=100}
assert(#recent.rows==32 and not recent.complete and recent.rows[1].id==135 and recent.rows[32].id==104)
m:off('job.ended','watch')
assert(not pending)
h.leave()
h.enter({})
assert(#aw.mod('logistics'):haulHistory().rows==0 and not pending and h.writes==0)
h.leave()
print('sim-logistics: 5 client methods, delivered / inferred / unknown, bounds, no idle polling and unload OK')
