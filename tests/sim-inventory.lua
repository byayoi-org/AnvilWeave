-- Offline, deterministic API 1 clients. Timers and native events are simulated.
local h=assert(loadfile('tests/upgrade/run.lua','t'))('get_test_host')('mod/anvilweave')
local aw=h.aw
-- Only the two mock inventory modules use this clock. Process scheduling
-- must not decide whether a two-item tail fits into a 2 ms slice. Keep
-- map ticks, frame callbacks and the process-wide os library independent.
local scan_us,step_us=0,10
local scan_os=setmetatable({clock=function()
    scan_us=scan_us+step_us
    return scan_us/1000000
end},{__index=os})
aw.reqscript('internal/anvilweave/sim-access').os=scan_os
aw.reqscript('internal/anvilweave/sim-inventory').os=scan_os
local df,api,world=aw.df,aw.dfhack,aw.df.global.world
function api.getDFHackVersion() return '53.18-r1' end
function api.getDFVersion() return '53.18' end
function api.getOSType() return 'win64' end
local play,raw,blocks={},{},{}
world.items={other={IN_PLAY=play}}
df.item={find=function(k) return raw[k] end}
df.item_type={[0]='BAR',BAR=0}
df.general_ref_type={[0]='CONTAINED_IN_ITEM',[1]='CONTAINS_ITEM'}
local function yes() return true end
local function none() end
api.maps={isValidTilePos=yes,isTileVisible=yes,getTileBlock=function(x,y) return blocks[x//16+y//16*2] end}
api.items={getPosition=function(it) return it.pos.x,it.pos.y,it.pos.z end,
    getHolderUnit=none,getOwner=none,getContainer=function(it) return it.box end,isCasteMaterial=yes}
local flags={on_ground=true,in_inventory=false,container=false,foreign=false}
for name in ('removed garbage_collect already_uncategorized rotten forbid dump melt trader hostile '
    ..'owned in_job in_building construction encased hidden on_fire artifact spider_web dead_dwarf murder'):gmatch('%S+') do
    flags[name]=false
end
local proto={flags2={location_reserved=false,utterly_destroyed=false},specific_refs={},general_refs={},
    getType=function() return 0 end,getWear=function() return 0 end,getQuality=function() return 2 end,
    getStackSize=function(it) return it.qty end}
local fm,im={__index=flags},{__index=proto}
local function add(k)
    local idx=k//256
    local b=blocks[idx] or {items={},pos={x=idx%2*16,y=idx//2*16,z=1}}
    blocks[idx]=b
    b.items[#b.items+1]=k
    local it=setmetatable({id=k,qty=2,flags=setmetatable({},fm),pos=b.pos},im)
    play[#play+1]=it
    raw[k]=it
    return it
end
local function remove(i)
    raw[table.remove(play,i).id]=nil
end
local function fail(why,v,e) assert(not v and e==why,tostring(e)..' expected '..why) end
local function finish(m,p)
    local changes={}
    for _=1,50000 do
        for _,row in ipairs(p.changes) do
            assert(not changes[row.id])
            changes[row.id]=row
        end
        if p.done then return p,changes end
        p=assert(m:inventoryChanges(p.cursor))
    end
    error('no convergence')
end
for _,name in ipairs{'reader_a','reader_b','reader_c'} do aw.register(name,{version='1.0.0'}) end
h.enter({})
local a,b,c=aw.mod('reader_a'),aw.mod('reader_b'),aw.mod('reader_c')
local writes=h.writes
local empty=assert(a:inventoryChanges())
assert(empty.baseline and empty.complete and empty.done and empty.summary.stacks==0)
assert(a:cancelInventoryChanges(empty.cursor))
for k=1,6 do add(k) end
-- A late reader in the same paused tick must not reuse the completed
-- availability from before another client's claim.
do
    local base=finish(a,assert(a:inventoryChanges()))
    assert(base.summary.available==12 and b:claim('item.1'))
    local late,rows=finish(c,assert(c:inventoryChanges()))
    assert(late.summary.available==10 and rows[1].after.reserved)
    assert(c:cancelInventoryChanges(late.cursor))
    assert(b:release('item.1'))
    local free=finish(c,assert(c:inventoryChanges()))
    assert(free.summary.available==12 and c:cancelInventoryChanges(free.cursor))
    assert(a:cancelInventoryChanges(base.cursor))
    local slice=assert(a:inventoryChanges(nil,{budget=1}))
    assert(b:claim('military.item.1'))
    local drift=finish(a,slice)
    assert(drift.stale and not drift.complete)
    local current=finish(a,assert(a:inventoryChanges(drift.cursor)))
    assert(not current.stale and current.summary.available==10)
    assert(b:release('military.item.1') and a:cancelInventoryChanges(current.cursor))
end
-- Both the first nil request and a replay of the previous page must reject
-- a clock regression, even though their original replies are cached.
do
    local opts={budget=1}
    world.frame_counter=10
    local first=assert(a:inventoryChanges(nil,opts))
    world.frame_counter=9
    fail('source_changed',a:inventoryChanges(nil,opts))
    fail('resync_required',a:inventoryChanges(first.cursor))
    local z=assert(a:inventoryChanges(nil,opts))
    local second=assert(a:inventoryChanges(z.cursor))
    assert(a:inventoryChanges(z.cursor).cursor==second.cursor)
    world.frame_counter=8
    fail('source_changed',a:inventoryChanges(z.cursor))
    fail('resync_required',a:inventoryChanges(second.cursor))
    assert(a:scanMetrics().inventory.clients==0)
    world.frame_counter=0
end
-- Summary snapshots also respect reservations, including paused reuse.
do
    local function summary(m)
        local r=assert(m:createSnapshot{inventory=true,summary_only=true})
        while not r.done do r=assert(m:continueSnapshot(r.revision,32)) end
        return r
    end
    local before=summary(a)
    assert(before.sections.inventory.summary.available==12 and not before.stale)
    assert(b:claim('other.resource'))
    assert(summary(c).revision==before.revision)
    assert(b:release('other.resource') and b:claim('item.1'))
    assert(a:snapshotStatus(before.revision).stale)
    local after=summary(c)
    assert(after.revision~=before.revision and after.sections.inventory.summary.available==10)
    assert(b:release('item.1') and c:snapshotStatus(after.revision).stale)
    assert(c:cancelSnapshot(after.revision) and c:cancelSnapshot(before.revision))
    assert(a:cancelSnapshot(before.revision))
end
setmetatable(play,{__len=function() return 131073 end})
fail('inventory_limit',a:inventoryChanges(nil,{budget=1}))
setmetatable(play,nil)
for _,opt in ipairs{{limit=0},{budget=129},{purpose='invalid'},{max_age=false},{maxWear=4},{filter={}}} do
    fail('invalid_options',a:inventoryChanges(nil,opt))
end
local p=assert(a:inventoryChanges(nil,{budget=1,limit=2,max_age=0}))
assert(not p.done and p.scanned==1 and p.baseline and p.phase=='scan')
assert(a:inventoryChanges(nil,{budget=1,limit=2,max_age=0}).cursor==p.cursor)
fail('resync_required',b:inventoryChanges(p.cursor))
world.frame_counter=world.frame_counter+1
local q=assert(b:inventoryChanges(nil,{budget=1,limit=1}))
assert(q.scanned==2 and not q.stale and q.tick==0)
local held=assert(c:inventoryChanges(nil,{purpose='construction',budget=1}))
assert(c:cancelInventoryChanges(held.cursor))
assert(a:scanMetrics().inventory.clients==2)
assert(b:cancelInventoryChanges(q.cursor))
fail('resync_required',b:inventoryChanges(q.cursor))
local prior=p.cursor
p=assert(a:inventoryChanges(prior))
assert(p.stale and p.scanned==3)
assert(a:inventoryChanges(prior).cursor==p.cursor)
fail('inventory_busy',a:inventoryChanges())
local changes
p,changes=finish(a,p)
assert(p.baseline and p.summary.available==12 and p.complete and p.stale)
assert(changes[1].kind=='added' and changes[1].quantity_delta==2)
changes[1].after.pos.x=15
raw[1].qty=5
raw[2].flags.forbid=true
remove(3)
add(7)
assert(b:claim('item.4'))
p,changes=finish(a,assert(a:inventoryChanges(p.cursor)))
assert(not p.baseline and p.complete and p.consistent)
assert(changes[1].kind=='changed' and changes[1].quantity_delta==3 and changes[1].before.pos.x==0)
assert(changes[2].available_delta==-2 and changes[2].after.forbidden)
assert(changes[3].kind=='removed' and changes[3].quantity_delta==-2)
assert(changes[4].after.reserved and changes[4].available_delta==-2)
assert(changes[7].kind=='added' and changes[7].quantity_delta==2 and not changes[5])
assert(p.summary.available==11 and p.summary.total==15)
p,changes=finish(a,assert(a:inventoryChanges(p.cursor)))
assert(not next(changes))
-- Mixed unknown/confirmed rows are retained. Unknown amounts never become a
-- zero change. A move on one tile of a block is not an item disappearance.
raw[5].qty=nil
raw[6].pos={x=1,y=0,z=1}
p,changes=finish(a,assert(a:inventoryChanges(p.cursor)))
assert(not p.complete and p.consistent and p.summary.unknown_stacks==1)
assert(not changes[5].quantity_delta and not changes[5].available_delta)
assert(changes[6].kind=='changed' and changes[6].after.pos.x==1)
raw[5].qty=2
-- While a scan is in flight, remove a sampled record, append a higher ID,
-- then remove an unread record. The ID anchor moves back one position.
p=assert(a:inventoryChanges(p.cursor))
assert(p.scanned==1)
remove(1)
add(8)
p=assert(a:inventoryChanges(p.cursor))
assert(p.scanned==2)
remove(3)
p,changes=finish(a,p)
assert(not p.complete and not p.consistent and not changes[1] and not changes[8])
assert(changes[5].kind=='removed' and not changes[5].quantity_delta)
p,changes=finish(a,assert(a:inventoryChanges(p.cursor)))
assert(p.complete and changes[1].kind=='removed' and changes[8].kind=='added')
-- A previously visible item becomes concealed. Never infer destruction.
raw[2].flags.hidden=true
local code
for i=1,32 do
    p,code=a:inventoryChanges(p.cursor)
    if not p then break end
    assert(#p.changes==0)
end
assert(code=='source_changed')
raw[2].flags.hidden=false
local r=assert(a:inventoryChanges(nil,{budget=1}))
local s=assert(b:inventoryChanges(nil,{budget=1,maxWear=0}))
fail('inventory_busy',c:inventoryChanges(nil,{purpose='storage'}))
assert(b:cancelInventoryChanges())
s=assert(b:inventoryChanges(nil,{budget=1}))
r=finish(a,r)
r=finish(a,assert(a:inventoryChanges(r.cursor)))
fail('resync_required',b:inventoryChanges(s.cursor))
assert(a:cancelInventoryChanges(r.cursor))
assert(a:scanMetrics().inventory.clients==0)
local z=assert(a:inventoryChanges(nil,{budget=1}))
play[2].flags.removed=true
fail('read_failed',a:inventoryChanges(z.cursor))
play[2].flags.removed=false
-- Exceed the generic 2048 detail cap, mutate one stack and emit just one ID.
for k=9,10032 do add(k) end
p=assert(a:inventoryChanges(nil,{limit=128,budget=128}))
for _=1,20000 do
    if p.phase=='changes' then break end
    p=assert(a:inventoryChanges(p.cursor))
end
assert(p.phase=='changes')
local cursor=p.cursor
local page=assert(a:inventoryChanges(cursor))
local unchanged=page.changes[1].after.available
page.changes[1].after.available=-1
assert(a:inventoryChanges(cursor).changes[1].after.available==unchanged)
p=finish(a,page)
assert(p.summary.stacks==#play and p.complete and p.summary.available==(#play-2)*2)
raw[10003].qty=90
p,changes=finish(a,assert(a:inventoryChanges(p.cursor)))
assert(next(changes)==10003 and not next(changes,10003) and changes[10003].available_delta==88)
-- Losing only one item must not require another full pass in verify.
local gone=play[4000].id
remove(4000)
for _=1,20000 do
    p=assert(a:inventoryChanges(p.cursor))
    if p.phase~='scan' then break end
end
assert(p.phase=='verify')
p=assert(a:inventoryChanges(p.cursor))
assert(p.done and p.complete and #p.changes==1 and p.changes[1].id==gone and p.changes[1].kind=='removed')
-- Dispersed holes must not re-read the whole old tail. Two late pages
-- still need their own before images after a new scan has already started.
do
    local opt={budget=64,limit=1,max_age=1200}
    local slow=finish(b,assert(b:inventoryChanges(nil,opt)))
    local first,last=play[3].id,play[#play-2].id
    local mid=play[5000].id
    raw[mid].qty=7
    remove(#play-2)
    remove(3)
    local before=a:scanMetrics().inventory
    repeat p=assert(a:inventoryChanges(p.cursor)) until p.phase~='scan'
    assert(p.phase=='verify')
    p=assert(a:inventoryChanges(p.cursor))
    assert(p.done and #p.changes==3 and p.changes[1].id==mid)
    assert(p.changes[2].id==first and p.changes[3].id==last)
    local after=a:scanMetrics().inventory
    assert(after.verify_steps==before.verify_steps+1 and after.gaps_verified==before.gaps_verified+2)
    assert(after.before_records-before.before_records==3)
    slow=assert(b:inventoryChanges(slow.cursor))
    assert(slow.changes[1].before.quantity==2 and slow.changes[1].after.quantity==7)
    slow.changes[1].before.quantity=99
    local partial=assert(a:inventoryChanges(p.cursor))
    assert(partial.phase=='scan')
    local rows
    slow,rows=finish(b,slow)
    assert(rows[first].before.quantity==2 and rows[last].before.quantity==2)
    assert(b:cancelInventoryChanges(slow.cursor))
    p=finish(a,partial)
    -- A large gap must fall back without losing IDs or publishing guesses.
    local removed={}
    for i=1,136 do removed[play[1].id]=true;remove(1) end
    p,rows=finish(a,assert(a:inventoryChanges(p.cursor)))
    for k in pairs(removed) do assert(rows[k].kind=='removed' and rows[k].before.quantity==2) end
    assert(a:scanMetrics().inventory.gap_fallbacks>before.gap_fallbacks)
end
assert(h.writes==writes and a:scanMetrics().inventory.hits>0)
h.leave()
fail('stale_session',a:inventoryChanges(p.cursor))
h.enter({})
fail('resync_required',aw.mod('reader_a'):inventoryChanges(p.cursor))
print('PASS inventory feed: shared paging, replay, drift, hidden, claims, 10k single update, cancellation and reload')

-- Timers advance independently. A paused map must still process frames and
-- item hints without polling the entire inventory once per render frame.
local previous_plugin=package.loaded['plugins.eventful']
local slots={other=none}
local enabled=0
package.loaded['plugins.eventful']={onItemCreated=slots,eventType={ITEM_CREATED=1},
    enableEvent=function(kind) assert(kind==1);enabled=enabled+1 end}
local timers,serial,frames={},0,0
function api.timeout(n,unit,fn)
    assert(n>0 and (unit=='ticks' or unit=='frames'))
    serial=serial+1
    timers[serial]={fn=fn,unit=unit,due=(unit=='ticks' and world.frame_counter or frames)+n}
    return serial
end
function api.timeout_active(id) timers[id]=nil end
local function advance(ticks)
    frames=frames+1
    world.frame_counter=world.frame_counter+(ticks or 0)
    local due={}
    for id,t in pairs(timers) do
        if t.due<=(t.unit=='frames' and frames or world.frame_counter) then due[#due+1]=id end
    end
    table.sort(due)
    for _,id in ipairs(due) do
        local t=timers[id]
        if t then timers[id]=nil;t.fn() end
    end
    assert(#h.errors==0,table.concat(h.errors,'\n'))
end
local function until_ready(predicate,label)
    for _=1,256 do
        if predicate() then return end
        advance()
    end
    error('monitor stalled: '..label)
end
local function watching()
    a,b,c=aw.mod('reader_a'),aw.mod('reader_b'),aw.mod('reader_c')
    play,raw,blocks={},{},{}
    world.items.other.IN_PLAY=play
    for k=1,40 do add(k) end
    local function metrics() return a:scanMetrics().inventory end
    local opts={interval=30,budget=8}
    for _,bad in ipairs{{interval=29},{interval=12001},{budget=0},{budget=129}} do
        assert(not a:watchInventory('bad',bad,none))
    end
    assert(not next(timers) and not slots.anvilweave)
    local function listener()
        local s={hints={},changes={},rounds=0,pages=0}
        local function receive(event)
            if event.kind=='baseline' then
                assert(not s.base and event.complete and event.generation)
                assert(event.summary.available==80)
                s.base=event.generation
                event.summary.available=-1 -- independent copies for each subscriber
            elseif event.kind=='hint' then
                assert(event.sampled and not event.done)
                for _,row in ipairs(event.rows) do
                    assert(not s.hints[row.id],'duplicate point read')
                    s.hints[row.id]=row.available
                    row.available=-1
                end
            elseif event.kind=='changes' then
                assert(#event.changes<=32)
                s.pages=s.pages+1
                for _,r in ipairs(event.changes) do
                    assert(not s.changes[r.id],'duplicate change')
                    s.changes[r.id]=r.kind
                end
                if event.done then
                    assert(event.complete and event.summary.available==116)
                    s.rounds=s.rounds+1
                end
            else error('unexpected inventory event') end
        end
        return s,receive
    end
    local x,receive_x=listener()
    local y,receive_y=listener()
    local start=metrics().scanned
    assert(a:watchInventory('stock',opts,receive_x))
    assert(b:watchInventory('stock',opts,receive_y))
    assert(metrics().watchers==2 and metrics().native_created and enabled==1)
    until_ready(function() return x.base and y.base end,'baseline')
    assert(x.base==y.base and metrics().scanned-start==40)
    local scanned,targeted=metrics().scanned,metrics().targeted
    local late
    assert(c:watchInventory('late',opts,function(event)
        assert(event.kind=='baseline' and event.generation==x.base and event.summary.available==80)
        late=true
        assert(c:unwatchInventory('late'))
    end))
    until_ready(function() return late end,'late paused subscriber')
    assert(metrics().watchers==2 and metrics().scanned==scanned)
    local claims={'item.1','military.item.1','military.item.2'}
    assert(c:claimMany(claims))
    add(41)
    local created=assert(slots.anvilweave)
    created(41)
    created(41)
    assert(not next(x.hints) and not next(y.hints))
    until_ready(function() return x.hints[41] and y.hints[41] end,'hints')
    advance(29)
    for _,s in ipairs{x,y} do
        assert(s.hints[1]==0 and s.hints[2]==0 and s.hints[41]==2)
        assert(s.pages==0 and s.rounds==0)
    end
    assert(metrics().targeted==targeted+3 and metrics().scanned==scanned)
    -- Unsignalled stack edits must appear at the next regular reconciliation.
    for i=3,40 do raw[i].qty=3 end
    advance(1)
    until_ready(function() return x.rounds==1 and y.rounds==1 end,'changes')
    assert(metrics().scanned-scanned==41)
    for _,s in ipairs{x,y} do
        assert(s.pages>=2 and s.changes[41]=='added')
        for k=1,40 do assert(s.changes[k]=='changed') end
        s.hints,s.changes={},{}
    end
    assert(a:unwatchInventory('stock') and metrics().watchers==1)
    assert(not a:unwatchInventory('stock') and slots.anvilweave)
    advance(30)
    until_ready(function() return y.rounds==2 end,'no changes')
    assert(x.rounds==1 and not next(y.changes))
    assert(c:releaseMany(claims))
    until_ready(function() return y.hints[2] end,'release')
    assert(y.hints[1]==2 and y.hints[2]==2 and not next(x.hints))
    assert(b:unwatchInventory('stock'))
    assert(metrics().watchers==0 and not metrics().native_created)
    assert(not slots.anvilweave and slots.other==none and not next(timers))
    created(41)
    assert(not next(timers))
    -- Unload during an active baseline. A retained native callback must not
    -- revive the old monitor or dispatch an event to the next fortress.
    assert(a:watchInventory('exit',opts,function() error('obsolete monitor') end))
    local late=assert(slots.anvilweave)
    advance()
    h.leave()
    assert(not slots.anvilweave and slots.other==none and not next(timers))
    h.enter({})
    late(41)
    advance(30)
    assert(not next(timers) and h.writes==writes)
    h.leave()
end
watching()
print('PASS inventory monitor: shared slices, deduplicated hints, periodic pages, no-change round, cancellation and unload')

-- A provisional estimate belongs to the monitor, never to the shared
-- inventoryChanges window. Keep a second reader parked on its first page.
local function incremental()
    play,raw,blocks={},{},{}
    world.items.other.IN_PLAY=play
    for k=1,24 do add(k) end
    h.enter({})
    a,b,c=aw.mod('reader_a'),aw.mod('reader_b'),aw.mod('reader_c')
    local function metrics() return a:scanMetrics().inventory end
    local opts={interval=30,budget=8,audit_every=4}
    for _,bad in ipairs{{audit_every=0},{audit_every=9},{audit_every=1.5},
            {audit_every=false},{interval=1501,audit_every=8}} do
        fail('invalid_options',a:watchInventory('bad',bad,none))
    end
    assert(not next(timers) and not slots.anvilweave)
    local baseline,full
    local patches,hints={},{}
    local function receive(e)
        if e.kind=='baseline' then
            assert(not baseline and e.done and e.complete and e.summary.available==48)
            baseline=e
        elseif e.kind=='hint' then
            hints[#hints+1]=e.rows[1]
        elseif e.kind=='patch' then
            assert(e.provisional and e.complete==false and not e.done)
            assert(e.generation==(full or baseline).generation)
            patches[#patches+1]=e
        else
            assert(e.kind=='changes' and e.done and e.complete and not full)
            full=e
        end
    end
    local function patch(n,id,delta,available,total)
        until_ready(function() return #patches>=n end,'patch '..n)
        local e=patches[n]
        local row=e.changes[1]
        assert(#patches==n and #e.changes==1 and row.kind=='changed' and row.id==id)
        assert(row.available_delta==delta and row.before.available+delta==row.after.available)
        assert(e.estimate.available==available and e.estimate.total==total)
        assert(e.estimate.stacks==24 and e.estimate.excluded==total-available)
        -- A callback can freely change its copy without corrupting the next estimate.
        e.estimate.available,row.after.available=-1,-1
        return row
    end
    assert(a:watchInventory('adaptive',opts,receive))
    until_ready(function() return baseline end,'adaptive baseline')
    local start=metrics()
    local paused=world.frame_counter
    local first=assert(c:inventoryChanges(nil,{limit=1}))
    assert(first.generation==baseline.generation and not first.done)
    local normal,military='item.24','military.item.24'
    assert(b:claim(normal) and b:claim(military))
    assert(patch(1,24,-2,46,48).after.reserved)
    local parked,original=finish(c,assert(c:inventoryChanges(first.cursor)))
    assert(parked.stale and parked.summary.available==48)
    assert(not original[24].after.reserved and original[24].after.available==2)
    assert(b:release(normal))
    until_ready(function() return #hints==2 end,'still reserved')
    assert(hints[2].available==0 and #patches==1)
    assert(b:release(military))
    assert(not patch(2,24,2,48,48).after.reserved)
    assert(b:claim(normal))
    assert(patch(3,24,-2,46,48).after.reserved)
    assert(world.frame_counter==paused and metrics().scanned==start.scanned)

    -- One silent edit at the next probe position each interval. The probe
    -- can stop early for time, but must advance without a full traversal.
    local total=48
    for i=1,3 do
        local before=metrics()
        local id=before.probes-start.probes+1
        raw[id].qty=2+i
        total=total+i
        advance(30)
        assert(patch(i+3,id,i,total-2,total).quantity_delta==i)
        local after=metrics()
        assert(after.probes>before.probes and after.probes<=before.probes+8)
        assert(after.avoided==start.avoided+i and after.patches==start.patches+3+i)
        assert(after.scanned==start.scanned and after.rounds==start.rounds and not full)
    end
    -- Revert one previewed edit silently. The complete generation replaces
    -- all estimates, even if the reverted ID is absent from the real diff.
    raw[1].qty=2
    advance(30)
    until_ready(function() return full end,'fourth interval audit')
    assert(full.generation==baseline.generation+1 and full.summary.available==51 and full.summary.total==53)
    assert(metrics().rounds==start.rounds+1 and metrics().scanned==start.scanned+24)
    local audited,diff=finish(c,assert(c:inventoryChanges(parked.cursor)))
    assert(audited.generation==full.generation and audited.summary.available==51)
    assert(not diff[1] and diff[24].available_delta==-2 and diff[24].after.reserved)
    assert(c:cancelInventoryChanges(audited.cursor))
    assert(b:release(normal))
    assert(patch(7,24,2,53,53).before.reserved)
    assert(a:unwatchInventory('adaptive') and not next(timers) and not slots.anvilweave)

    -- An existing subscriber keeps its ordinary cadence and event vocabulary
    -- even when it shares the monitor with an opt-in listener.
    local base,old_hints,rounds=0,0,0
    assert(a:watchInventory('adaptive',opts,none))
    assert(c:watchInventory('legacy',{interval=30,budget=8},function(e)
        if e.kind=='baseline' then base=base+1
        elseif e.kind=='hint' then old_hints=old_hints+1
        else
            assert(e.kind=='changes' and e.done and e.summary.available==51)
            rounds=rounds+1
        end
    end))
    until_ready(function() return base==1 end,'legacy baseline')
    assert(b:claim(normal))
    until_ready(function() return old_hints==1 end,'legacy hint')
    advance(30)
    until_ready(function() return rounds==1 end,'legacy interval')
    assert(c:unwatchInventory('legacy') and a:unwatchInventory('adaptive'))
    assert(b:release(normal) and not next(timers) and not slots.anvilweave)
    -- Visibility is slot-sensitive. A swap even preserves the overall
    -- concealed count, but neither the old nor the newly visible ID belongs
    -- in a provisional change. Unchanged concealment must allow other edits.
    for _,mode in ipairs{'stable','hide','reveal','swap'} do
        play,raw,blocks={},{},{}
        world.items.other.IN_PLAY=play
        for k=1,4 do add(k) end
        raw[mode=='reveal' and 1 or 2].flags.hidden=true
        local base,update
        assert(a:watchInventory('visibility',opts,function(e)
            if e.kind=='baseline' then base=e
            else
                assert(e.kind=='patch' and e.provisional and e.complete==false and not update)
                update=e
            end
        end))
        until_ready(function() return base end,'visibility baseline')
        assert(base.summary.concealed==1 and base.summary.available==6)
        if mode=='stable' then raw[1].qty=5
        elseif mode=='reveal' then raw[1].flags.hidden=false
        else
            raw[1].flags.hidden=true
            if mode=='swap' then raw[2].flags.hidden=false end
        end
        advance(30)
        until_ready(function() return update end,'visibility '..mode)
        if mode=='stable' then
            assert(not update.discard and update.estimate.available==9 and update.estimate.concealed==1)
            assert(#update.changes==1 and update.changes[1].id==1 and update.changes[1].quantity_delta==3)
        else
            assert(update.discard and not next(update.changes) and not update.estimate)
            assert(not update.id and not update.ids and not update.item_id and not update.rows)
            assert(not update.before and not update.after and not update.summary)
        end
        assert(a:unwatchInventory('visibility') and not next(timers) and not slots.anvilweave)
    end
    for _,mode in ipairs{'remove','equal','append','live','overflow'} do
        play,raw,blocks={},{},{}
        world.items.other.IN_PLAY=play
        for k=1,20 do add(k) end
        local base,events=false,{}
        assert(a:watchInventory('shape',opts,function(e)
            if e.kind=='baseline' then base=true
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        until_ready(function() return base end,'shape')
        if mode=='overflow' then
            for i=1,300 do slots.anvilweave(i+20) end
        elseif mode=='append' then
            add(21)
            slots.anvilweave(21)
        else
            if mode=='live' then table.remove(play,13) else remove(13) end
            if mode=='equal' then add(21);slots.anvilweave(21) end
            if mode~='equal' then advance(30) end
        end
        until_ready(function() return #events==1 end,'shape '..mode)
        local e=events[1]
        if mode=='remove' then
            assert(e.estimate.stacks==19 and e.estimate.available==38 and #e.changes==1)
            assert(e.changes[1].id==13 and e.changes[1].kind=='removed')
            -- New loss before the prior one shifts both ranks. The second
            -- probe must not subtract the earlier removal twice.
            remove(1)
            advance(30)
            until_ready(function() return #events==2 end,'two losses')
            assert(events[2].estimate.available==36 and #events[2].changes==1 and events[2].changes[1].id==1)
        elseif mode=='append' then
            assert(e.changes[1].kind=='added' and e.estimate.available==42)
            advance(30);advance()
            assert(#events==1)
        elseif mode=='equal' then
            assert(e.estimate.stacks==20 and e.estimate.available==40 and #e.changes==2)
            assert(e.changes[1].kind=='removed' and e.changes[1].id==13)
            assert(e.changes[2].kind=='added' and e.changes[2].id==21)
        else
            assert(e.discard and not e.estimate and not next(e.changes))
        end
        assert(a:unwatchInventory('shape') and not next(timers) and not slots.anvilweave)
    end
    assert(metrics().clients==0 and metrics().watchers==0 and h.writes==writes)
    h.leave()
end
incremental()
-- Keep an interrupted, stale window factual for ordinary readers, then
-- reconcile a bounded tail and a proven departure for the opt-in preview.
local function drift_recovery()
    h.enter({})
    a,b=aw.mod('reader_a'),aw.mod('reader_b')
    local function metrics() return a:scanMetrics().inventory end
    local function reset(n)
        play,raw,blocks={},{},{}
        world.items.other.IN_PLAY=play
        for k=1,n do add(k) end
    end
    local opts={interval=30,budget=4,audit_every=4}
    local function inside(child,box)
        child.flags.on_ground,child.flags.in_inventory,child.box=false,true,box
        child.general_refs={{getType=function() return 0 end,item_id=box.id}}
        if not box.flags.container then box.general_refs={} end
        box.flags.container=true
        table.insert(box.general_refs,{getType=function() return 1 end,item_id=child.id})
    end
    -- A signal can arrive before the next slice of a different part of
    -- the vector. Check the root and every visible sibling before showing
    -- a new total. A hidden, moved or duplicate sibling must fail closed.
    for _,mode in ipairs{'join','leave','swap','new_root','slow_tail','parent_claim','new_claim','hidden_old','hidden_now',
            'nested','broken','moved','excess','duplicate','untracked','stale'} do
        reset(30)
        local box=raw[19]
        inside(raw[21],box)
        inside(raw[22],box)
        if mode=='nested' then inside(box,raw[17]) end
        if mode=='hidden_old' then raw[22].flags.hidden=true end
        if mode=='excess' then inside(raw[23],box);inside(raw[24],box) end
        if mode=='parent_claim' then assert(b:claim('item.19')) end
        local base,events=false,{}
        assert(a:watchInventory('group',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        local initial=metrics()
        if mode=='stale' then
            until_ready(function() return metrics().scanned>initial.scanned+22 end,'stale first slice')
        else
            until_ready(function() return base end,'container baseline')
        end
        if mode=='leave' or mode=='swap' then
            table.remove(box.general_refs,1)
            remove(21)
        end
        if mode=='new_root' or mode=='slow_tail' then
            local fresh=add(31)
            inside(add(32),fresh)
            if mode=='slow_tail' then step_us=3000 end
        else
            if mode~='leave' then inside(add(31),box) end
            raw[22].qty=4
        end
        if mode=='hidden_now' then raw[22].flags.hidden=true end
        if mode=='duplicate' then table.insert(box.general_refs,box.general_refs[2]) end
        if mode=='broken' then table.remove(box.general_refs,2) end
        if mode=='untracked' then inside(raw[25],box) end
        if mode=='moved' then table.remove(box.general_refs,2);inside(raw[22],raw[18]) end
        if mode=='stale' or mode=='leave' then
            until_ready(function() return base end,'stale group')
            advance(30)
        else slots.anvilweave(31) end
        until_ready(function() return #events==1 end,'group '..mode)
        step_us=10
        local e=events[1]
        local safe=({join=true,leave=true,swap=true,parent_claim=true,new_claim=true,stale=true})[mode]
        if mode=='slow_tail' then
            -- A partial tail must revoke the preview. Once the next probe
            -- can afford both rows, require the same result as new_root.
            assert(e.discard and e.reason=='tail_unverified' and not e.estimate and not next(e.changes))
            assert(metrics().group_repairs==initial.group_repairs)
            advance(30)
            until_ready(function() return #events==2 end,'tail recovery')
            e=events[2]
            assert(metrics().shape_recovered==initial.shape_recovered+1)
        end
        if mode=='new_root' or mode=='slow_tail' then
            assert(e.estimate and e.estimate.available==64 and #e.changes==2)
            assert(e.changes[2].id==32 and e.changes[2].after.container_id==31)
            assert(metrics().group_repairs==initial.group_repairs+1)
        elseif safe then
            local expected=2*#play+2-(mode=='parent_claim' and 10 or 0)
            assert(e.estimate and e.estimate.available==expected,mode..' '..tostring(e.reason))
            local seen={}
            for _,v in ipairs(e.changes) do assert(not seen[v.id]);seen[v.id]=v.kind end
            assert(seen[22]=='changed' and (seen[31]=='added')==(mode~='leave'))
            assert((seen[21]=='removed')==(mode=='leave' or mode=='swap'))
            assert(metrics().group_repairs==initial.group_repairs+1)
            if mode=='new_claim' then
                assert(b:claim('item.19'))
                until_ready(function() return events[#events].estimate.available==expected-10 end,'claim after join')
                assert(b:release('item.19'))
                until_ready(function() return events[#events].estimate.available==expected end,'release after join')
            else
                local prior=metrics().avoided
                advance(30)
                until_ready(function() return metrics().avoided>prior end,'group recheck')
                assert(#events==1)
            end
        else
            assert(e.discard and not e.estimate and not next(e.changes),mode)
            assert(metrics().group_repairs==initial.group_repairs)
        end
        assert(metrics().group_reads-initial.group_reads<=4)
        assert(a:unwatchInventory('group') and not next(timers) and not slots.anvilweave)
        if mode=='parent_claim' then assert(b:release('item.19')) end
    end
    -- Direct moves of existing stacks used to invalidate the entire preview.
    -- Keep the original window fixed through a move, a return and a deposit.
    local function outside(child,box)
        for i,ref in ipairs(box.general_refs) do
            if ref.item_id==child.id then table.remove(box.general_refs,i);break end
        end
        child.general_refs,child.box={},nil
        child.flags.on_ground,child.flags.in_inventory=true,false
    end
    -- A previously empty claimed container can leave after a successful local move.
    for _,mode in ipairs{'visible','hidden','broken','other','drop_both'} do
        reset(28)
        local box,item,peer=raw[15],raw[21],raw[23]
        local base,events=nil,{}
        assert(b:claim('item.15'))
        assert(a:watchInventory('emptyToFull',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        until_ready(function() return base end,'baseline')
        inside(item,box)
        slots.anvilweave(21)
        until_ready(function() return events[1] end,'entry')
        assert(events[1].estimate and events[1].estimate.available==52)
        if mode~='broken' then outside(item,box) end
        if mode=='hidden' then item.flags.hidden=true end
        if mode=='other' then inside(item,peer) end
        if mode=='drop_both' then remove(21) end
        remove(15)
        advance(30)
        until_ready(function() return events[2] end,'departure')
        local e=events[2]
        assert(e.discard and e.reason=='departure_related' and not e.estimate and #e.changes==0)
        assert(a:unwatchInventory('emptyToFull'))
        assert(b:release('item.15'))
    end
    for _,mode in ipairs{'transfer','deposit','take','hidden','broken','unknown_old','unseen','nested'} do
        reset(24)
        local box,other,item=raw[1],raw[13],raw[16]
        if mode~='deposit' and mode~='unseen' then inside(item,other) end
        if mode=='nested' then inside(box,raw[2]) end
        if mode=='unknown_old' then inside(raw[15],other);raw[15].flags.hidden=true end
        if mode=='unseen' then item.flags.hidden=true end
        assert(b:claim('item.1'))
        local base,events,hints=nil,{},{}
        assert(a:watchInventory('links',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e
            elseif e.kind=='hint' then hints[#hints+1]=e end
        end))
        until_ready(function() return base end,'move baseline')
        local initial=metrics()
        if item.box then outside(item,other) end
        if mode~='take' then inside(item,box) end
        if mode=='hidden' then box.flags.hidden=true end
        if mode=='broken' then box.general_refs={} end
        if mode=='unseen' then item.flags.hidden=false end
        if mode=='deposit' or mode=='unseen' then advance(30)
        else slots.anvilweave(16) end
        until_ready(function() return events[1] end,'move '..mode)
        local e=events[1]
        if mode=='transfer' or mode=='deposit' or mode=='take' then
            assert(not e.discard and e.provisional and not e.complete and e.generation==base.generation,mode)
            assert(e.estimate.available==(mode=='take' and 46 or 44) and #e.changes==1)
            local row=e.changes[1]
            assert(row.id==16 and row.kind=='changed' and row.after.reserved==(mode~='take'))
            assert(metrics().group_moves==initial.group_moves+1 and metrics().group_reads-initial.group_reads<=4)
            if mode=='deposit' then
                assert(metrics().group_rescans==initial.group_rescans+1)
            else
                assert(#hints==1 and #hints[1].rows==1 and hints[1].rows[1].id==16)
            end
            if mode=='transfer' then
                outside(item,box);inside(item,other)
                slots.anvilweave(16)
                until_ready(function() return events[2] end,'return')
                assert(events[2].estimate.available==46 and events[2].changes[1].after.container_id==13)
                outside(item,other);inside(item,box)
                slots.anvilweave(16)
                until_ready(function() return events[3] end,'repeat deposit')
                assert(events[3].estimate.available==44 and events[3].changes[1].after.container_id==1)
                assert(metrics().group_moves==initial.group_moves+3)
            end
        else
            assert(e.discard and not e.estimate and not next(e.changes),mode)
            assert(metrics().group_moves==initial.group_moves)
        end
        assert(a:unwatchInventory('links') and not next(timers) and not slots.anvilweave)
        assert(b:release('item.1'))
    end
    -- A scan can encounter the child before its new root or vice versa.
    -- Only a bounded fresh read of the entire current family can bridge
    -- the two samples. A concealed in-window sibling is never inferred.
    for _,mode in ipairs{'tail','take_in','early_root','old_hidden','now_hidden','old_unknown'} do
        reset(32)
        local box,item=raw[19],raw[5]
        if mode=='early_root' then box,item=item,box
        elseif mode~='take_in' then inside(item,box) end
        if mode=='old_hidden' then item.flags.hidden=true end
        if mode=='old_unknown' then box.qty=0 end
        local initial,base,patch=metrics()
        assert(a:watchInventory('slice_gap',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e end
        end))
        until_ready(function() return metrics().scanned>=initial.scanned+8 end,'gap before later slot')
        assert(not base)
        if mode=='take_in' or mode=='early_root' then inside(item,box)
        else inside(add(33),box) end
        advance(1)
        until_ready(function() return base end,'gap baseline')
        if mode=='now_hidden' then item.flags.hidden=true end
        if mode=='old_unknown' then box.qty=2 end
        if mode=='take_in' then slots.anvilweave(item.id)
        elseif mode=='early_root' then inside(add(33),box);slots.anvilweave(33)
        else advance(30) end
        until_ready(function() return patch end,'gap '..mode)
        if mode=='tail' or mode=='take_in' or mode=='early_root' then
            local expected=mode=='take_in' and 64 or 66
            assert(patch.estimate and patch.estimate.available==expected and patch.provisional,mode..' '..tostring(patch.reason))
            assert(metrics().group_drift_repairs==initial.group_drift_repairs+1)
            assert(metrics().group_reads-initial.group_reads+metrics().group_cross_checks-initial.group_cross_checks<=4)
        else
            assert(patch.discard and not patch.estimate and not next(patch.changes),mode)
            assert(metrics().group_drift_repairs==initial.group_drift_repairs)
        end
        assert(a:unwatchInventory('slice_gap') and not next(timers) and not slots.anvilweave)
    end
    -- A directly linked child can follow its root on the same page. Its
    -- row must be visible before the root can serve as independent proof.
    -- Pin only the offline page deadline to make the split deterministic.
    local access=aw.reqscript('internal/anvilweave/sim-access')
    local timer=rawget(access,'os')
    access.os={clock=function() return 0 end}
    for _,mode in ipairs{'sibling','dense','claimed','hidden_first','hidden_now','broken','duplicate',
            'withdraw','lost_child','claim_lost','future_hidden'} do
        reset(32)
        local box,child,early=raw[18],raw[19],raw[8]
        local opt=opts
        if mode=='dense' then
            -- Already complete sibling groups must not exhaust all four checks.
            for i=17,23,2 do inside(raw[i+1],raw[i]) end
            box,child=raw[25],raw[26]
            opt={interval=30,budget=16,audit_every=4}
        end
        local early_move=mode=='withdraw' or mode=='lost_child' or mode=='claim_lost'
        local claimed=mode=='claimed' or mode=='claim_lost'
        inside(child,box)
        if mode=='future_hidden' then inside(raw[24],box);raw[24].flags.hidden=true end
        if mode=='hidden_first' then child.flags.hidden=true end
        if claimed then assert(b:claim('item.18')) end
        local initial,base,patch=metrics()
        assert(a:watchInventory('same_page',opt,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e end
        end))
        until_ready(function() return metrics().scanned>=initial.scanned+12 end,'before root')
        assert(not base)
        if early_move then inside(early,box) end
        inside(add(33),box)
        advance(1)
        until_ready(function() return base end,'same-page baseline')
        if mode=='hidden_first' then child.flags.hidden=false end
        if mode=='hidden_now' then child.flags.hidden=true end
        if mode=='duplicate' then table.insert(box.general_refs,box.general_refs[1]) end
        if mode=='broken' then table.remove(box.general_refs,1) end
        if early_move then
            outside(early,box)
            early.qty=6
            if mode=='lost_child' then early.flags.hidden=true end
        end
        advance(30)
        until_ready(function() return patch end,'same_page '..mode)
        local s=metrics()
        if mode=='sibling' or mode=='dense' or claimed or mode=='withdraw' then
            local expected=66+(early_move and 4 or 0)-(claimed and 6 or 0)
            assert(patch.estimate and patch.estimate.available==expected,mode..' '..tostring(patch.reason))
            assert(not patch.complete and patch.provisional and base.summary.total==64)
            assert(s.group_drift_repairs==initial.group_drift_repairs+1)
        else
            assert(patch.discard and not patch.estimate and not next(patch.changes),mode)
            assert(s.group_drift_repairs==initial.group_drift_repairs)
        end
        assert(s.group_reads-initial.group_reads+s.group_cross_checks-initial.group_cross_checks<=opt.budget)
        assert(a:unwatchInventory('same_page') and not next(timers) and not slots.anvilweave)
        if claimed then assert(b:release('item.18')) end
    end
    -- Read a box early, its child much later, and move the child between
    -- pages. Nothing about an unread child may escape through a hint.
    for _,mode in ipairs{'floor','claimed','peer','peer_claimed','now_hidden','now_broken',
            'then_hidden','then_broken','then_unknown','root_duplicate','same_page',
            'unread','third_party','same_tie','peer_hidden','peer_broken','attached_tail'} do
        reset(40)
        local box,peer,item=raw[2],raw[9],raw[35]
        if mode=='attached_tail' then box=raw[11] end
        if mode=='same_page' then item=raw[3] end
        inside(item,box)
        if mode=='same_page' then
            item.general_refs,item.box={},nil
            item.flags.on_ground,item.flags.in_inventory=true,false
        end
        if mode=='root_duplicate' then table.insert(box.general_refs,box.general_refs[1]) end
        if mode=='third_party' or mode=='same_tie' then
            raw[4].flags.container=true
            raw[4].general_refs={box.general_refs[1]}
        end
        local to_peer=mode=='peer' or mode=='peer_claimed' or mode=='peer_hidden' or mode=='peer_broken'
        local claim=mode=='claimed' and 'item.2' or mode=='peer_claimed' and 'item.9'
        if claim then assert(b:claim(claim)) end
        local initial,base,patch=metrics()
        local opt={interval=30,budget=8,audit_every=4}
        assert(a:watchInventory('future',opt,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e
            elseif e.kind=='hint' then
                for _,r in ipairs(e.rows) do assert(r.id==41) end
            end
        end))
        until_ready(function() return metrics().scanned>=initial.scanned+8 end,'first page')
        if mode=='attached_tail' then
            inside(add(41),box)
            advance(1)
            until_ready(function() return metrics().scanned>=initial.scanned+16 end,'second page')
        else
            outside(item,box)
            if mode=='same_tie' then
                -- Both roots claimed this ID in one page. Even a later
                -- matching count on the second root cannot resolve that.
                box=raw[4]
                box.general_refs={}
                inside(item,box)
            end
            if mode=='root_duplicate' then box.general_refs={} end
            if to_peer then inside(item,peer) end
            if mode=='then_hidden' then item.flags.hidden=true end
            if mode=='then_unknown' then item.qty=0 end
            if mode=='then_broken' then item.box=box end
            if mode=='unread' then remove(35) end
        end
        advance(1)
        until_ready(function() return base end,'future baseline')
        if mode=='then_hidden' then item.flags.hidden=false end
        if mode=='then_broken' then item.box=nil end
        if mode=='now_hidden' then item.flags.hidden=true end
        if mode=='now_broken' then item.box=box end
        if mode=='peer_hidden' then peer.flags.hidden=true end
        if mode=='peer_broken' then peer.general_refs={} end
        item.qty=5
        if mode=='attached_tail' or mode=='unread' then
            if mode=='unread' then inside(add(41),box) end
            advance(30)
        else
            inside(add(41),box)
            slots.anvilweave(41)
        end
        until_ready(function() return patch end,'future '..mode)
        local s=metrics()
        if mode=='floor' or claim or mode=='peer' or mode=='attached_tail' then
            local expected=85-(mode=='claimed' and 4 or mode=='peer_claimed' and 7 or 0)
            assert(patch.estimate and patch.estimate.available==expected,mode..' '..tostring(patch.reason))
            assert(patch.estimate.total==85 and not patch.complete and patch.provisional)
            assert(s.group_drift_repairs==initial.group_drift_repairs+1)
        else
            assert(patch.discard and not patch.estimate and not next(patch.changes),mode)
            assert(s.group_drift_repairs==initial.group_drift_repairs)
        end
        assert(s.group_reads-initial.group_reads+s.group_cross_checks-initial.group_cross_checks<=opt.budget)
        assert(a:unwatchInventory('future') and not next(timers) and not slots.anvilweave)
        if claim then assert(b:release(claim)) end
    end
    -- Keep 32 early roots unresolved until after the target. Its one
    -- forward link fits at 511 pending links and must fall back at 512.
    for _,pending in ipairs{511,512} do
        reset(640)
        for i=0,pending-1 do
            local k=i//16
            inside(raw[81+i],raw[(k//4)*8+k%4+1])
        end
        local box,item=raw[65],raw[617]
        inside(item,box)
        local initial,base,patch=metrics()
        local opt={interval=30,budget=8,audit_every=4}
        assert(a:watchInventory('candidate_limit',opt,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e end
        end))
        until_ready(function() return metrics().scanned>=initial.scanned+72 end,'pending links')
        outside(item,box)
        until_ready(function() return base end,'pending baseline')
        item.qty=5
        inside(add(641),box)
        slots.anvilweave(641)
        until_ready(function() return patch end,'candidate limit')
        if pending==511 then
            assert(patch.estimate and patch.estimate.available==1285 and patch.provisional)
        else
            assert(patch.discard and not patch.estimate and not next(patch.changes))
        end
        assert(a:unwatchInventory('candidate_limit') and not next(timers) and not slots.anvilweave)
    end
    access.os=timer
    for _,mode in ipairs{'large','oversize','low_budget','peer','hidden_peer'} do
        reset(60)
        local root,peer=raw[19],raw[18]
        local cross=mode=='peer' or mode=='hidden_peer'
        local n=cross and 2 or mode=='oversize' and 16 or 15
        for k=1,n do inside(raw[20+k],root) end
        local opt={interval=30,audit_every=4,budget=mode=='low_budget' and 32 or 64}
        local initial,base,patch=metrics()
        assert(a:watchInventory('cross',opt,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e end
        end))
        until_ready(function() return base end,'peer baseline')
        if cross then outside(raw[22],root);inside(raw[22],peer) end
        if mode=='hidden_peer' then peer.flags.hidden=true end
        inside(add(61),root)
        slots.anvilweave(61)
        until_ready(function() return patch end,'peer '..mode)
        local s=metrics()
        if mode=='peer' or mode=='large' then
            assert(patch.estimate and patch.estimate.available==122,mode..' '..tostring(patch.reason))
            if cross then
                assert(s.group_moves==initial.group_moves+1 and s.group_repairs==initial.group_repairs+2)
                assert(s.group_cross_checks==initial.group_cross_checks+1)
            else assert(s.group_reads==initial.group_reads+16) end
        else assert(patch.discard and not patch.estimate and not next(patch.changes),mode) end
        assert(s.group_reads-initial.group_reads+s.group_cross_checks-initial.group_cross_checks<=opt.budget//4)
        assert(a:unwatchInventory('cross') and not next(timers) and not slots.anvilweave)
    end
    do
        reset(24)
        local bad=raw[11]
        bad.general_refs={}
        for i=1,129 do bad.general_refs[i]={} end
        local initial,base,patch=metrics()
        assert(a:watchInventory('unknown_count',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then patch=e end
        end))
        until_ready(function() return base end,'unknown count')
        assert(not base.complete and base.summary.unknown==2)
        slots.anvilweave(11)
        until_ready(function() return metrics().targeted>initial.targeted end,'unchanged unknown')
        assert(not patch)
        raw[5].qty=3
        slots.anvilweave(5)
        until_ready(function() return patch end,'unrelated change')
        assert(patch.estimate and patch.estimate.available==47 and patch.estimate.unknown==2)
        assert(a:unwatchInventory('unknown_count') and not next(timers) and not slots.anvilweave)
    end
    -- Four bags have 130 real forward links each. Two also sit inside
    -- a barrel, one before and one after it in the ID order. Over-budget
    -- rows cannot provide a count or backlink. Neither implies movement.
    do
        reset(527)
        local barrel,bags=raw[265],{1,2,526,527}
        for i,id in ipairs(bags) do
            local bag=raw[id]
            if i==2 or i==3 then
                inside(bag,barrel)
                bag.flags.container=true -- retain the outer link when adding contents
            end
            local start=({4,134,266,396})[i]
            for k=start,start+129 do inside(raw[k],bag) end
        end
        local base,rows=finish(a,assert(a:inventoryChanges(nil,{budget=32})))
        assert(not base.complete and base.consistent,'stationary oversized bags')
        assert(base.summary.available==6 and base.summary.unknown==1048)
        for _,id in ipairs(bags) do
            local r=rows[id].after
            assert(not r.complete and r.status=='unknown' and r.available==0 and not r.container_id)
        end
        for id,parent in pairs{[4]=1,[134]=2,[266]=526,[525]=527} do
            local r=rows[id].after
            assert(not r.complete and r.status=='unknown' and r.available==0 and r.container_id==parent)
        end
        assert(a:cancelInventoryChanges(base.cursor))
        raw[525].flags.hidden=true
        local hidden,visible=finish(a,assert(a:inventoryChanges(nil,{budget=32})))
        assert(not visible[525] and hidden.summary.concealed==1 and not hidden.complete)
        assert(hidden.summary.available==6 and hidden.summary.unknown==1046)
        assert(a:cancelInventoryChanges(hidden.cursor))
        raw[525].flags.hidden=false
        -- Local observers gather additional forward evidence. Recheck the
        -- same stationary layout, then move a different visible item into
        -- a box between pages. The unknown bags must not mask this conflict.
        for _,move in ipairs{false,true} do
            local scanned,result=metrics().scanned
            assert(a:watchInventory('large_bags',{interval=30,budget=32,audit_every=4},function(e)
                if e.kind=='baseline' then result=e end
            end))
            until_ready(function() return metrics().scanned>=scanned+32 end,'first bag page')
            if move then inside(raw[3],raw[264]) end
            advance(1)
            until_ready(function() return result end,'last bag page')
            assert(not result.complete and result.consistent==(not move),'bag observer '..tostring(move))
            assert(result.summary.available==6 and result.summary.unknown==1048)
            assert(a:unwatchInventory('large_bags') and not next(timers) and not slots.anvilweave)
        end
        -- Manual reader, opposite order. Read the child before withdrawal,
        -- then the now empty box. Only the next clean pass is consistent.
        local start=assert(a:inventoryChanges(nil,{budget=32}))
        assert(start.scanned==32)
        outside(raw[3],raw[264])
        advance(1)
        local drift=finish(a,assert(a:inventoryChanges(start.cursor)))
        assert(not drift.complete and not drift.consistent)
        local fresh=finish(a,assert(a:inventoryChanges(drift.cursor)))
        assert(not fresh.complete and fresh.consistent and fresh.summary.unknown==1048)
        assert(a:cancelInventoryChanges(fresh.cursor))
    end
    -- Retry once on the next regular probe, including changed records that
    -- are not in the rotating slice. Never revive stale or concealed data.
    for _,mode in ipairs{'restored','hidden','persistent','claimed','links','gone'} do
        reset(24)
        local base,events=nil,{}
        if mode=='links' then inside(raw[20],raw[14]) end
        assert(a:watchInventory('evidence',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        until_ready(function() return base end,'evidence baseline')
        local initial=metrics()
        raw[18].qty=4
        slots.anvilweave(18)
        until_ready(function() return events[1] end,'quantity edit')
        assert(events[1].estimate.available==50)
        raw[20].qty=0
        if mode=='links' then inside(add(25),raw[14]);slots.anvilweave(25)
        else slots.anvilweave(20) end
        until_ready(function() return events[2] end,'transient failure')
        assert(events[2].discard and not events[2].estimate and not next(events[2].changes),mode)
        if mode=='links' then
            assert(events[2].reason=='group_unverified' and metrics().group_failures.incomplete)
        else assert(events[2].reason=='row_unverified') end
        raw[18].qty=5
        if mode=='hidden' then raw[18].flags.hidden=true end
        if mode=='claimed' then assert(b:claim('item.23')) end
        if mode=='gone' then remove(20)
        elseif mode~='persistent' then raw[20].qty=3 end
        for i=1,2 do
            advance(30)
            until_ready(function() return metrics().avoided==initial.avoided+i end,'evidence retries')
        end
        local s=metrics()
        assert(s.local_retries==initial.local_retries+(mode=='claimed' and 0 or 1))
        local expected=({restored=52,links=54,gone=49})[mode]
        if expected then
            assert(#events==3 and events[3].estimate.available==expected,mode)
            assert(s.local_recovered==initial.local_recovered+1)
        else
            assert(#events==2 and s.local_recovered==initial.local_recovered,mode)
        end
        assert(s.proof_failures==s.invalidations+s.suppressed_discards)
        assert(a:unwatchInventory('evidence') and not next(timers) and not slots.anvilweave)
        if mode=='claimed' then assert(b:release('item.23')) end
    end
    -- When an unverified tail disappears without a known row changing,
    -- explicitly restore the same generation, even with an empty patch.
    reset(24)
    do
        local base,events=false,{}
        assert(a:watchInventory('empty_retry',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        until_ready(function() return base end,'retry empty baseline')
        add(25).flags.hidden=true
        advance(30)
        until_ready(function() return events[1] end,'retry transient tail')
        assert(events[1].discard and events[1].reason=='tail_unverified')
        remove(25)
        advance(30)
        until_ready(function() return events[2] end,'retry empty restore')
        assert(events[2].generation==base.generation and #events[2].changes==0)
        assert(events[2].estimate.available==base.summary.available and not events[2].complete)
        assert(a:unwatchInventory('empty_retry') and not next(timers) and not slots.anvilweave)
    end
    for _,mode in ipairs{'append','both','hidden','missing_live','claim','tail_overflow','hidden_tail'} do
        reset(28)
        local base,events,points,count=nil,{},{},0
        local function receive(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e
            elseif e.kind=='hint' and e.updated_ids then
                assert(not e.summary and not e.estimate)
                for _,id in ipairs(e.updated_ids) do
                    local found=false
                    for _,r in ipairs(e.rows) do if r.id==id then found=true;break end end
                    assert(found)
                    points[id]=(points[id] or 0)+1
                end
                count=count+1
            end
        end
        if mode=='hidden' then raw[8].flags.hidden=true end
        assert(a:watchInventory('moving',opts,receive))
        local initial=metrics()
        until_ready(function() return metrics().scanned>initial.scanned end,'first slice')
        assert(not base)
        if mode=='claim' then assert(b:claim('item.6'))
        else
            if mode=='both' or mode=='hidden' then remove(1)
            elseif mode=='missing_live' then table.remove(play,1) end
            add(29)
            if mode=='tail_overflow' then for i=30,34 do add(i) end end
            if mode=='hidden_tail' then raw[29].flags.hidden=true end
            slots.anvilweave(29)
        end
        until_ready(function() return base end,'drift baseline')
        assert(base.stale and not base.complete and base.summary.stacks==(mode=='hidden' and 27 or 28))
        if mode~='claim' then assert(not base.consistent) end
        raw[2].qty=4
        advance(30)
        until_ready(function() return metrics().avoided>initial.avoided end,'drift probe')
        if mode=='append' or mode=='both' or mode=='hidden' then
            local e=assert(events[1])
            assert(#events==1 and not e.discard and e.generation==base.generation and e.provisional)
            assert(e.estimate.stacks==#play-(mode=='hidden' and 1 or 0))
            assert(e.estimate.available==2*e.estimate.stacks+2)
            local seen={}
            for _,row in ipairs(e.changes) do
                assert(not seen[row.id]);seen[row.id]=row.kind
            end
            assert(seen[29]=='added' and seen[2]=='changed' and not seen[8])
            assert((seen[1]=='removed')==(mode~='append'))
            assert(metrics().rebased==initial.rebased+1 and metrics().tail_reads==initial.tail_reads+1)
            advance(30)
            until_ready(function() return metrics().avoided==initial.avoided+2 end,'second local probe')
            assert(#events==1)
        else
            if mode=='claim' then assert(#events==0)
            else
                local e=assert(events[1])
                assert(e.discard and not e.estimate and not next(e.changes) and e.reason)
                assert(metrics().discard_reasons[e.reason]>0)
            end
            until_ready(function() return points[2] end,'updated fallback point')
            assert(points[2]==1 and metrics().point_updates>initial.point_updates)
            local first=count
            slots.anvilweave(2)
            until_ready(function() return count>first end,'repeat fallback point')
            assert(points[2]==1)
            raw[2].qty=2
            slots.anvilweave(2)
            until_ready(function() return points[2]==2 end,'restore fallback point')
            assert(not points[29])
        end
        assert(a:unwatchInventory('moving') and not next(timers) and not slots.anvilweave)
        if mode=='claim' then assert(b:release('item.6')) end
    end
    -- A gap between visible ranks can cover the midpoint of a search.
    -- It cannot, by itself, prove the departure of any hidden object.
    -- Exercise the item limit independently of the build machine's load.
    access.os={clock=function() return 0 end}
    for _,mode in ipairs{'visible_rank','hidden_rank','burst','overflow','concealed_tail'} do
        reset(80)
        local ranks=mode=='visible_rank' or mode=='hidden_rank'
        if ranks then for i=30,42 do raw[i].flags.hidden=true end end
        local base,event
        assert(a:watchInventory('burst',{interval=30,budget=64,audit_every=4},function(e)
            if e.kind=='baseline' then base=e elseif e.kind=='patch' then event=e end
        end))
        until_ready(function() return base end,'burst baseline')
        if ranks then
            remove(mode=='visible_rank' and 50 or 39)
        else
            for i=81,(mode=='overflow' and 97 or 96) do add(i) end
            if mode=='concealed_tail' then raw[92].flags.hidden=true end
        end
        advance(30)
        until_ready(function() return event end,'burst probe')
        if mode=='visible_rank' then
            assert(not event.discard and #event.changes==1 and event.changes[1].id==50)
            assert(event.estimate.available==base.summary.available-2)
        elseif mode=='burst' then
            assert(not event.discard and #event.changes==16 and event.estimate.available==192)
        else
            assert(event.discard and not next(event.changes) and not event.estimate,mode)
        end
        assert(a:unwatchInventory('burst') and not next(timers) and not slots.anvilweave)
    end
    access.os=timer
    -- A creation hint arrives while an old object outside the vector still
    -- exists. Wait for both absence checks to agree. A hidden addition
    -- never produces a change or an ID. Reattempt at most once per window.
    for _,mode in ipairs{'equal','hidden','claimed','eight','nine','hidden_loss','hidden_hint'} do
        reset(40)
        if mode=='hidden_loss' then raw[13].flags.hidden=true end
        local base,events=false,{}
        assert(a:watchInventory('retry',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e end
        end))
        until_ready(function() return base end,'retry base')
        local initial=metrics()
        if mode=='eight' or mode=='nine' then
            for i=1,(mode=='eight' and 8 or 9) do remove(i*2) end
        else
            table.remove(play,13)
            add(41)
            slots.anvilweave(41)
            until_ready(function() return #events==1 end,'retry discard')
            local reason=mode=='hidden_loss' and 'rank_unknown' or 'size_conflict'
            assert(events[1].discard and events[1].reason==reason and not events[1].estimate,
                mode..' '..tostring(events[1].reason))
            raw[13]=nil
            if mode=='hidden' then raw[41].flags.hidden=true end
            if mode=='hidden_hint' then
                local before=metrics().targeted
                raw[20].flags.hidden=true
                slots.anvilweave(20)
                until_ready(function() return metrics().targeted>before end,'hidden while waiting')
            end
            if mode=='claimed' then assert(b:claim('item.3')) end
        end
        for i=1,3 do
            advance(30)
            until_ready(function() return metrics().avoided==initial.avoided+i end,'retry probe')
        end
        local s=metrics()
        if mode=='equal' then
            assert(s.shape_recovered==initial.shape_recovered+1)
            assert(#events==2 and events[2].estimate.available==80)
            assert(events[2].changes[1].id==13 and events[2].changes[2].id==41)
        elseif mode=='eight' then
            assert(#events==1 and #events[1].changes==8 and events[1].estimate.available==64)
        else
            assert(s.shape_recovered==initial.shape_recovered)
            for _,e in ipairs(events) do assert(e.discard and not next(e.changes) and not e.estimate) end
            if mode=='hidden_hint' then
                assert(#events==1 and s.discard_reasons.point_unverified==(initial.discard_reasons.point_unverified or 0)+1)
                assert(s.invalidations==initial.invalidations+1 and s.suppressed_discards==initial.suppressed_discards+1)
            end
        end
        local retries=(mode=='claimed' or mode=='eight' or mode=='hidden_loss') and 0 or 1
        assert(s.shape_retries-initial.shape_retries==retries)
        assert(a:unwatchInventory('retry') and not next(timers) and not slots.anvilweave)
        if mode=='claimed' then assert(b:release('item.3')) end
    end
    -- A new full generation, or a shape retry, must not revive the old
    -- value for a newer point outside the probe slice. Use the latest
    -- visible observation, or suppress the entire estimate if proof fails.
    for _,mode in ipairs{'outside','again','retry','gone','hidden','too_many'} do
        reset(28)
        local base,events,points=nil,{},{}
        assert(a:watchInventory('fresh',opts,function(e)
            if e.kind=='baseline' then base=e
            elseif e.kind=='patch' then events[#events+1]=e
            elseif e.kind=='hint' and e.updated_ids then
                for _,id in ipairs(e.updated_ids) do points[id]=true end
            end
        end))
        local initial=metrics()
        if mode=='retry' then
            until_ready(function() return base end,'retry current baseline')
            table.remove(play,13)
            add(29)
            slots.anvilweave(29)
            until_ready(function() return #events==1 end,'deferred replacement')
            assert(events[1].discard and events[1].reason=='size_conflict')
            raw[13]=nil
            events={}
        else
            until_ready(function() return metrics().scanned>initial.scanned end,'fresh first slice')
            add(29)
            slots.anvilweave(29)
            until_ready(function() return base end,'fresh drift baseline')
            assert(base.stale and not base.consistent)
        end
        assert(base.summary.available==56)
        local last=mode=='too_many' and 24 or 20
        for id=20,last do raw[id].qty=8;slots.anvilweave(id) end
        until_ready(function() return points[20] and points[last] end,'changed outside probe')
        if mode=='again' then raw[20].qty=9
        elseif mode=='hidden' then raw[20].flags.hidden=true
        elseif mode=='gone' then remove(20) end
        advance(30)
        until_ready(function() return #events>0 end,'fresh recovery')
        local e=events[1]
        assert(#events==1)
        if mode=='hidden' or mode=='too_many' then
            assert(e.discard and e.reason=='point_unverified' and not e.estimate and not next(e.changes))
            assert(metrics().rebased==initial.rebased)
        else
            local expected=({outside=64,again=65,retry=62,gone=56})[mode]
            assert(not e.discard and e.estimate.available==expected)
            local seen={}
            for _,r in ipairs(e.changes) do assert(not seen[r.id]);seen[r.id]=r end
            if mode=='gone' then assert(seen[20].kind=='removed')
            else
                assert(seen[20].after.quantity==raw[20].qty)
                assert(metrics().recheck_reads==initial.recheck_reads+1)
            end
            assert(metrics().rebased==initial.rebased+1)
        end
        assert(a:unwatchInventory('fresh') and not next(timers) and not slots.anvilweave)
    end
    -- Keep changing the native list *during* every audit. Replacements
    -- have the same population, but are an old proven loss and a new tail.
    -- A new official window replaces, rather than accumulates, old previews.
    reset(40)
    local generation,patches,estimates=0,{},{}
    local function rolling(e)
        if e.done then
            assert(not e.consistent and e.stale and not e.complete and e.summary.available==80)
            generation=e.generation
        elseif e.kind=='patch' then
            assert(not e.discard and e.generation==generation and not patches[generation])
            local ids={}
            for _,r in ipairs(e.changes) do ids[r.id]=r.kind end
            patches[generation]=ids
            estimates[generation]=e.estimate.available
            e.estimate.available=-1
        end
    end
    assert(a:watchInventory('rolling',opts,rolling))
    local initial=metrics()
    for i=1,12 do
        local scanned=metrics().scanned
        advance(i==1 and 0 or 30)
        until_ready(function() return metrics().scanned>scanned end,'rolling scan')
        assert(generation==i-1)
        remove(1)
        add(40+i)
        slots.anvilweave(40+i)
        until_ready(function() return generation==i end,'rolling audit')
        for j=1,3 do
            advance(30)
            until_ready(function() return metrics().avoided==initial.avoided+(i-1)*3+j end,'rolling probe')
        end
        assert(estimates[i]==80 and patches[i][i]=='removed' and patches[i][40+i]=='added')
    end
    local last=metrics()
    assert(last.rebased-initial.rebased==12 and last.scanned-initial.scanned==480)
    assert(last.drift_rounds-initial.drift_rounds==12 and last.stale_rounds-initial.stale_rounds==12)
    assert(a:unwatchInventory('rolling') and not next(timers) and not slots.anvilweave)
    -- A known contradiction must not be advertised as a complete baseline.
    -- A later preview may repair the estimate, never the delivered flags.
    for _,mode in ipairs{'regular','preview','other_hint','manual','early','opposite'} do
        reset(8)
        local first,box=raw[2],raw[7]
        if mode=='early' then first,box=box,first end
        local key='item.'..box.id
        assert(b:claim(key))
        if mode=='manual' or mode=='early' or mode=='opposite' then
            local start=assert(a:inventoryChanges(nil,{budget=4}))
            assert(not start.done and start.scanned<=4)
            while start.scanned<4 do start=assert(a:inventoryChanges(start.cursor)) end
            inside(first,box)
            -- An observed child without a sampled root link cannot cancel
            -- the opposite discrepancy in a *different* container.
            if mode=='opposite' then inside(raw[8],raw[1]) end
            advance(1)
            local drift=finish(a,assert(a:inventoryChanges(start.cursor)))
            assert(not drift.consistent and not drift.complete,mode)
            local fresh=finish(a,assert(a:inventoryChanges(drift.cursor)))
            assert(fresh.consistent and fresh.complete and fresh.summary.available==12,mode)
            assert(a:cancelInventoryChanges(fresh.cursor))
        else
            local base,patch
            local scanned=metrics().scanned
            assert(a:watchInventory('mixed',{budget=4,interval=30,audit_every=mode=='regular' and 1 or 4},
                function(e)
                    if e.kind=='baseline' then base=e elseif e.kind=='patch' then patch=e end
                end))
            until_ready(function() return metrics().scanned>=scanned+4 end,'before deposit')
            inside(first,box)
            advance(1)
            until_ready(function() return base end,'deposit')
            assert(not base.complete and not base.consistent and a:inventorySummary().available==12,mode)
            if mode=='other_hint' then
                assert(b:claim('item.8'))
                until_ready(function() return patch end,'unrelated reservation')
                assert(patch.provisional and not patch.discard and not patch.complete)
                assert(patch.estimate.available==10 and a:inventorySummary().available==10)
                assert(b:release('item.8'))
            elseif mode=='preview' then
                advance(30)
                until_ready(function() return patch end,'deposit preview')
                assert(patch.provisional and not patch.complete and patch.estimate.available==12)
                assert(not base.complete and not base.consistent)
            end
            assert(a:unwatchInventory('mixed'))
        end
        assert(b:release(key))
    end
    for _,replace in ipairs{false,true} do
        reset(10)
        local base=finish(a,assert(a:inventoryChanges(nil,{budget=128})))
        remove(8)
        local pending=assert(a:inventoryChanges(base.cursor))
        while pending.phase=='scan' do pending=assert(a:inventoryChanges(pending.cursor)) end
        assert(pending.phase=='verify')
        remove(2)
        if replace then add(11) end
        advance(1)
        local drift=finish(a,assert(a:inventoryChanges(pending.cursor)))
        assert(not drift.complete and not drift.consistent)
        local fresh=finish(a,assert(a:inventoryChanges(drift.cursor)))
        assert(fresh.complete and fresh.consistent and fresh.summary.available==(replace and 18 or 16))
        assert(a:cancelInventoryChanges(fresh.cursor))
    end
    -- A rejected newcomer and a failed replacement leave the old subscriber
    -- intact. One failed wake drops the old generation and restarts scanning.
    for _,persistent in ipairs{false,true} do
        reset(10)
        local events={}
        assert(a:watchInventory('keep',opts,function(e) events[#events+1]=e end))
        until_ready(function() return #events==1 end,'admit')
        for i=1,aw.workload().max_jobs do
            b:task('fill'..i,function() return persistent end)
        end
        local function wrong() error('unadmitted subscriber') end
        fail('queue_full',b:watchInventory('new',opts,wrong))
        fail('queue_full',a:watchInventory('keep',opts,wrong))
        assert(metrics().watchers==1 and metrics().streams==1)
        advance(30)
        assert(#events==2 and events[2].kind=='resync' and events[2].reason=='queue_full')
        assert(metrics().watchers==1 and metrics().streams==0)
        if not persistent then b:clear() end
        advance(30)
        until_ready(function() return #events==3 end,'retry')
        if persistent then
            assert(events[3].kind=='stopped' and events[3].reason=='queue_full')
            assert(metrics().watchers==0)
            fail('queue_full',a:watchInventory('new',opts,wrong))
            b:clear()
        else
            assert(events[3].kind=='baseline' and events[3].summary.available==20)
            assert(a:unwatchInventory('keep'))
        end
        advance(60)
        assert(#events==3 and not next(timers) and not slots.anvilweave)
    end
    -- Control notifications reach both original listeners even if the
    -- first one invalidates its cache in response to the failure.
    reset(8)
    local seen={{},{}}
    for i,reader in ipairs{a,aw.mod('reader_c')} do
        assert(reader:watchInventory('busy',opts,function(e)
            local events=seen[i]
            events[#events+1]=e.kind
            if e.kind=='resync' or e.kind=='stopped' then aw.invalidateCache() end
        end))
    end
    until_ready(function() return #seen[1]==1 and #seen[2]==1 end,'shared queue')
    for i=1,aw.workload().max_jobs do b:task('full'..i,function() return true end) end
    advance(30)
    advance(30)
    for _,events in ipairs(seen) do assert(table.concat(events,',')=='baseline,resync,stopped') end
    b:clear()
    assert(not next(timers) and not slots.anvilweave)
    assert(metrics().clients==0 and metrics().watchers==0 and h.writes==writes)
    h.leave()
end
drift_recovery()
print('PASS inventory consistency: cross-page deposits, verify drift, queue rejection, bounded retry and stop')
package.loaded['plugins.eventful']=previous_plugin
print('PASS incremental inventory: paused claims, isolated estimates, rolling probes, authoritative audit, legacy cadence and visibility')
print('PASS incremental inventory: 12 moving windows, verified additions, removals, one retry, reserved, hidden, overflow and fallback points')
print('PASS incremental inventory: off-slice point recheck on recovery and retry, later edits, proven loss, concealment and limits')
print('PASS incremental inventory: atomic signal replacement, bounded groups, hidden and broken siblings, claims, deduplicated discard and empty recovery')
print('PASS inventory moves: paired roots, deposit and withdrawal, off-slice changes, hidden and broken links, bounded single retry')
print('PASS inventory drift: cross-slice links and peers, bounded 16-way groups, concealed siblings and stable unknown counts')
