-- Public item events and threshold accounting with a mutable inventory.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,timers,errors,output,by_id,play,citizens={},{},{},{},{},{},{}
local ms=0
os.clock=function() return ms/1000 end
local loaded,serial,fail,lookups=false,0,false,0
local function ready() return loaded end
local function noop() end
local plugin={onJobCompleted={other=noop},onItemCreated={other=noop},
    eventType={JOB_COMPLETED=1,ITEM_CREATED=2},enableEvent=noop}
package.loaded['plugins.eventful']=plugin
local world={frame_counter=0,items={other={IN_PLAY=play}}}
df={global={world=world},item={find=function(id) return by_id[id] end},
    item_type={[0]='DRINK',DRINK=0,[1]='FOOD',FOOD=1},job_role_type={Other=2},
    job_type={Eat=0,[0]='Eat',DrinkItem=1,[1]='DrinkItem'}}
local token='PLANT:OAK:WOOD'
local mat={type=0,index=0,getToken=function() return token end}
dfhack={isMapLoaded=ready,isSiteLoaded=ready,onStateChange={},world={isFortressMode=ready},
    persistent={getSiteData=function(_,d) return d end},
    items={isCasteMaterial=function() return false end,
        getPosition=function(o) if o.x then return o.x,1,2 end end,
        getContainer=function(o) if o.box then return {id=o.box} end end},
    matinfo={find=function(t) if t==token then return mat end end,
        decode=function() lookups=lookups+1;return mat end},
    units={getCitizens=function() return citizens end},
    printerr=function(s) errors[#errors+1]=s end,
    timeout=function(delay,unit,fn)
        if fail then return end
        assert(unit=='ticks' and delay>=1)
        serial=serial+1
        timers[serial]={fn=fn,delay=delay}
        return serial
    end,
    timeout_active=function(id) assert(timers[id]);timers[id]=nil end}
local function add(id,kind,n)
    local o={id=id,kind=kind,flags={},stack=n,x=1,quality=2,wear=0,
        getType=function(self) return self.kind end,
        getStackSize=function(self) return self.stack end,
        getQuality=function(self) return self.quality end,
        getActualMaterial=function() return 0 end,
        getActualMaterialIndex=function() return 0 end,
        getWear=function(self) return self.wear end}
    play[#play+1],by_id[id]=o,o
    return o
end
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) output[#output+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local function reject(...) assert(not pcall(...),'expected rejection') end
local function map(on)
    loaded=on
    dfhack.onStateChange.anvilweave(on and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function step()
    local id,t=next(timers)
    assert(id and not next(timers,id),'expected one timer')
    timers[id]=nil
    world.frame_counter=world.frame_counter+t.delay
    t.fn()
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
assert(aw.INVENTORY_API==1 and catalog.pages()[21].id=='inventory')
assert(#catalog.content({id='inventory'})==0)
reject(aw.inventory)
reject(script,'anvilweave','inventory')
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
local drink,food,second=add(0,0,4),add(2,1,2),add(3,0,1)
local f={type='drink',material=token,minQuality=2,maxQuality=4}
local function check()
    local state=aw.inventory()
    return state.subscriptions,state
end
assert(a:countItems(f)==5 and a:countItems{maxQuality=1}==0)
assert(a:itemInfo(0).wear==0 and not a:itemInfo(0).rotten)
assert(#check()==0 and not next(timers))
for _,bad in ipairs{{minQuality=3,maxQuality=2},{maxQuality=7},{rotten=1},{type='bad'},
        {material='x'},{limit=2}} do reject(a.watchStock,a,'bad',bad,1,noop) end
for _,n in ipairs{0,-1,false,1.5,2147483648} do reject(a.watchStock,a,'bad',{},n,noop) end
reject(a.onItem,a,'time.hour','bad',{},noop)
reject(a.onItem,a,'item.rotten','bad',{rotten=false},noop)
reject(a.on,a,'stock.threshold','bad',noop)
fail=true
reject(a.watchStock,a,'bad',f,1,noop)
reject(a.on,a,'item.consumed','fail',noop)
assert(not a:isListening('stock.threshold','bad') and not plugin.onJobCompleted.anvilweave)
fail=false
local raw,created=0,0
a:on('item.created','raw',function(id) raw=raw+1;assert(type(id)=='number');drink.x=5 end)
b:onItem('item.created','new',f,function(e)
    assert(e.id==0 and e.item.pos.x==1 and not e.previous)
    created=created+1
end)
plugin.onItemCreated.anvilweave(0)
plugin.onItemCreated.anvilweave(2)
plugin.onItemCreated.anvilweave(9999)
assert(raw==3 and created==1 and not next(timers))
a:clear()
assert(plugin.onItemCreated.anvilweave)
b:clear()
assert(not plugin.onItemCreated.anvilweave and plugin.onItemCreated.other==noop)

local recorded={}
local function record(e) recorded[#recorded+1]=e end
local function expect(names)
    local actual={}
    for _,e in ipairs(recorded) do actual[#actual+1]=e.direction or e.event end
    assert(table.concat(actual,' ')==names,table.concat(actual,' ')..' vs '..names)
    recorded={}
end
for _,event in ipairs{'item.stack','item.moved','item.wear','item.container','item.rotten','item.destroyed'} do
    a:onItem(event,'lifecycle',f,record)
end
b:onItem('item.moved','other',f,function(e)
    assert(e.previous.pos.x==5 and e.item.pos.x==8)
    e.item.pos.x=99
    b:off('item.moved','other')
end)
a:watchStock('low',f,5,function(e) record(e);e.units=999 end)
b:watchStock('low',f,5,record)
f.type='FOOD'
lookups=0
step()
local _,state=check()
assert(state.filters==1 and state.visited==3 and lookups==1)
expect('')
drink.x,drink.wear,drink.stack,drink.box,drink.flags.rotten=8,1,3,0,true
step()
assert(recorded[1].delta==-1 and recorded[1].previous.stack==4)
assert(recorded[2].item.container_id==0 and recorded[3].item.pos.x==8)
assert(recorded[7].previous==5 and recorded[7].units==4 and recorded[7].objects==2)
expect('item.stack item.container item.moved item.wear item.rotten below below')
assert(a:cachedCountItems{rotten=false}==3 and a:cachedCountItems{rotten=true}==3)
step()
expect('')
drink.stack=4
step()
expect('item.stack recovered recovered')
local rows=catalog.content({id='inventory'})
assert(#rows==9)
script('anvilweave','inventory')
assert(output[#output]:find('5 units'))
assert(b:offStock('low') and a:offStock('low') and not a:offStock('low'))
-- A filter exit, an inactive item, and a live item outside the vector are
-- not destructions. Re-entry establishes a new baseline.
drink.quality=1
second.flags.removed=true
step()
drink.quality=3
second.flags.removed=false
step()
table.remove(play,3)
step()
expect('')
play[3]=second
step()
table.remove(play,3)
by_id[3]=nil
drink.flags.garbage_collect=true
step()
assert(recorded[1].id~=recorded[2].id and recorded[1].reason~=recorded[2].reason)
expect('item.destroyed item.destroyed')
step()
expect('')
a:clear()
assert(not next(timers))
drink.flags.garbage_collect=nil

-- Correlate live meal inputs with completed job copies. A positive timer
-- still permits evidence for a meal but never reaches the legacy job hook.
local function job(id,t,obj)
    return {id=id,job_type=t,items={{item=obj,role=2}},completion_timer=20}
end
local j=job(14,1,drink)
citizens[1]={id=10,job={current_job=j}}
a:on('job.completed','ordinary',function() error('cancelled job leaked') end)
a:onItem('item.consumed','meal',{type='DRINK'},record)
b:on('item.consumed','meal',record)
assert(aw.inventory().meals and not aw.inventory().scanning)
local get_citizens=dfhack.units.getCitizens
dfhack.units.getCitizens=function() error('temporarily unavailable') end
reject(a.onItem,a,'item.consumed','meal',{type='DRINK'},noop)
dfhack.units.getCitizens=get_citizens
assert(plugin.onJobCompleted.anvilweave and a:isListening('item.consumed','meal'))
drink.stack=3
plugin.onJobCompleted.anvilweave(j)
plugin.onJobCompleted.anvilweave(j)
assert(recorded[1].previous.stack==4 and recorded[1].item.stack==3 and recorded[1].worker_id==10)
expect('item.consumed item.consumed')
j=job(15,0,food)
citizens[1].job.current_job=j
step()
plugin.onJobCompleted.anvilweave(j)
expect('')
food.stack=1
j=job(16,0,food)
citizens[1].job.current_job=j
step()
food.stack,food.flags.garbage_collect=0,true
plugin.onJobCompleted.anvilweave(j)
assert(#recorded==1 and not recorded[1].item and recorded[1].job=='Eat')
expect('item.consumed')
b:clear()
a:off('item.consumed','meal')
assert(not next(timers) and plugin.onJobCompleted.anvilweave)
a:clear()
assert(not plugin.onJobCompleted.anvilweave and plugin.onJobCompleted.other==noop)
assert(#errors==0,errors[1])

-- Bound work across ticks. Deletion behind the cursor and new items above
-- the high-water mark cannot double-count or skip the remaining original IDs.
play={}
world.items.other.IN_PLAY=play
for id=1,1025 do add(id,0,1) end
a:watchStock('units',{type='DRINK'},1026,record)
b:watchStock('units',{type='drink'},1026,record)
lookups=0
step()
assert(aw.inventory().progress==512)
table.remove(play,1)
add(1026,0,1)
add(1027,0,1)
step()
step()
local subscriptions,counts=check()
assert(subscriptions[1].units==1025 and counts.filters==1 and lookups==0)
expect('')
step()
step()
step()
assert(recorded[1].units==1026 and recorded[1].previous==1025)
expect('recovered recovered')
-- Simulate the read budget expiring every 32 items.
os.clock=function() ms=ms+3;return ms/1000 end
step()
assert(aw.inventory().progress==32)
os.clock=function() return ms/1000 end
local _,timer=next(timers)
map(false)
assert(not next(timers))
map(true)
timer.fn()
reject(a.offStock,a,'units')
assert(not next(timers) and not aw.inventory().scanning)
-- A callback error only disables its owner. Sibling callbacks can cancel
-- another listener or install replacements without affecting this batch.
world.items.other.IN_PLAY={drink}
a,b=aw.mod('alpha'),aw.mod('beta')
a:on('item.stack','bad',function() error('intentional') end)
a:on('item.stack','remove',function(e)
    b:off('item.stack','skip')
    b:onItem('item.stack','later',record)
    a:off('item.stack','remove')
    record(e)
end)
b:on('item.stack','skip',record)
step()
drink.stack=2
step()
expect('item.stack')
assert(#errors==1 and errors[1]:find('intentional') and not a:isListening('item.stack','bad'))
step()
drink.stack=1
step()
expect('item.stack')
b:clear()
assert(not next(timers))
map(false)
print('AnvilWeave inventory, threshold, consumption and shared item lifecycle tests passed')
