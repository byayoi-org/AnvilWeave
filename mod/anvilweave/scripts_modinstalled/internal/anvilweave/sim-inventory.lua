--@ module=true
-- Shared map-local inventory windows. Retain compact facts, never host
-- references. Compare while reading, then verify disappearances in slices.
local capacity=131072
local purposes={general=true,trade=true,storage=true,construction=true,brewing=true}
local defaults={purpose='general',maxWear=2,budget=32,limit=64,max_age=1200}
local function bounded(n,lo,hi)
    return math.type(n)=='integer' and n>=lo and n<=hi
end
local function options(o)
    if o==nil then o={} end
    if type(o)~='table' or getmetatable(o)~=nil then return end
    for k in pairs(o) do if defaults[k]==nil then return end end
    local r={}
    for k,v in pairs(defaults) do r[k]=v;if o[k]~=nil then r[k]=o[k] end end
    if not purposes[r.purpose] or not bounded(r.maxWear,0,3) or not bounded(r.budget,1,128)
        or not bounded(r.limit,1,128) or not bounded(r.max_age,0,1200000) then return end
    return r
end

-- A packed record is also an exact comparison key. Skip volatile sample ticks.
local bits={'complete','forbidden','rotten','dump','in_job','in_building','trade_designated',
    'military_equipment','reserved'}
local fmt='<I2i4i4i4i4i4i4i2i2i2s1s1s2'
local parent_offset=1+string.packsize('<I2i4i4i4i4i4')
local function parent_of(data)
    if data then
        local id=string.unpack('<i4',data,parent_offset)
        if id>=0 then return id end
    end
end
local function encode(r)
    local mask,p=0,r.pos
    for i,k in ipairs(bits) do if r[k] then mask=mask|(1<<(i-1)) end end
    if r.reservations and #r.reservations>0 then mask=mask|256 end
    return string.pack(fmt,mask,r.quantity or -1,r.available,r.wear or -1,r.quality or -1,
        r.holder_id or -1,r.container_id or -1,p and p.x or -1,p and p.y or -1,p and p.z or -1,
        r.status,r.type or '',r.material or '')
end
local function decode(s)
    if not s then return end
    local mask,n,a,w,q,h,c,x,y,z,status,kind,mat=string.unpack(fmt,s)
    local r={status=status,type=kind~='' and kind or nil,material=mat~='' and mat or nil,
        quantity=n>=0 and n or nil,available=a,wear=w>=0 and w or nil,quality=q>=0 and q or nil,
        holder_id=h>=0 and h or nil,container_id=c>=0 and c or nil,pos=x>=0 and {x=x,y=y,z=z} or nil}
    for i,k in ipairs(bits) do r[k]=(mask&(1<<(i-1)))~=0 end
    return r
end
local function delta(a,b,key)
    if a and (not a.complete or not a[key]) or b and (not b.complete or not b[key]) then return end
    return (b and b[key] or 0)-(a and a[key] or 0)
end
-- Chunk both dense sequences and sparse ID maps. No O(N) resize/sort on
-- the final tick. Unchanged packed records are shared between generations.
local function put(t,k,v)
    local b=k%512
    local bucket=t[b]
    if not bucket then bucket={};t[b]=bucket end
    bucket[k//512+1]=v
end
local function get(t,k)
    local bucket=t[k%512]
    if bucket then return bucket[k//512+1] end
end
local function fact(w,k)
    if w then return get(w.rows,k) end
end
local function append(w,k)
    w.count=w.count+1
    put(w.ids,w.count,k)
end
local function change(w,k,before)
    w.changed=w.changed+1
    put(w.diff,w.changed,k)
    -- Only changed and removed rows need a before image for slow readers.
    if before then
        put(w.before,w.changed,before)
        w.saved=w.saved+1
    end
end
local columns={'stacks','total','available','excluded','unknown','concealed','unknown_stacks','skipped'}
local function window(generation,tick)
    return {gen=generation,tick=tick,phase='scan',offset=0,scanned=0,rows={},ids={},diff={},changed=0,
        count=0,matched=0,checked=0,absent=0,before={},saved=0,summary={},consistent=true,complete=true}
end
-- Keep at most one local repair budget of candidate IDs. Temporary
-- count differences disappear as later pages arrive, but a directly
-- observed disagreement must survive even if the counts balance again.
local function remember_root(w,id,displaced)
    if not w.slots then return end
    w.disputes=w.disputes or {}
    if w.disputes[id]==nil then
        if (w.tracked or 0)>=8 then
            if displaced then w.untracked=true end
            return
        end
        w.tracked=(w.tracked or 0)+1
    end
    w.disputes[id]=displaced or w.disputes[id] or false
end
-- A container and its children may be sampled on different ticks, in
-- either order. Balance the two counts per root for *all* readers. Do
-- not let two moves in opposite directions cancel across different boxes.
-- The scan-only index contains no host objects and needs no final walk.
local function balance(w,id,delta)
    w.links=w.links or {}
    local old=get(w.links,id) or 0
    local value=old+delta
    if old==0 then
        w.unmatched=(w.unmatched or 0)+1
        remember_root(w,id,false)
    elseif value==0 then
        w.unmatched=w.unmatched-1
        if w.disputes and w.disputes[id]==false then
            w.disputes[id]=nil
            w.tracked=w.tracked-1
        end
    end
    put(w.links,id,value)
end
-- A reference-limit failure means neither direction of that row was
-- observed. It already prevents a complete result. Do not compare unread
-- links against zero or discard unrelated, verifiable local edits.
local function account_links(w,row)
    local id=row.id
    local expected=w.expected and get(w.expected,id)
    if expected then put(w.expected,id,nil) end
    if row.contents==nil and not row.complete then
        w.unread=w.unread or {}
        put(w.unread,id,true)
        local n=w.links and get(w.links,id)
        if n and n~=0 then balance(w,id,-n) end
        if expected then balance(w,expected,-1) end
        return
    end
    if row.container_id and not (w.unread and get(w.unread,row.container_id)) then
        balance(w,row.container_id,-1)
    end
    if not row.contents or row.contents==0 then return end
    local count=row.contents
    if row.members then
        for _,key in ipairs(row.members) do
            if key<id then
                if w.unread and get(w.unread,key) then count=count-1 end
            elseif (w.expected_count or 0)<capacity then
                w.expected=w.expected or {}
                put(w.expected,key,id)
                w.expected_count=(w.expected_count or 0)+1
            end
        end
    end
    if count>0 then balance(w,id,count) end
end
-- Use the same ID ordering as host-items.in_play_find. A scan never chases
-- new items indefinitely. Its upper ID is pinned by the very first slice.
local function boundary(items,vector,i)
    local k=items.in_play_at(i,vector).id
    assert(bounded(k,0,2147483647))
    return k
end
local function upper(items,v,k)
    local lo,hi=0,#v
    while lo<hi do
        local mid=(lo+hi+1)//2
        if boundary(items,v,mid)<=k then lo=mid else hi=mid-1 end
    end
    return lo
end
-- Siblings can precede or follow their root. Count references beyond the
-- window and retain visible disagreements across pages. A missing, hidden
-- or contradictory in-window link supplies no proof, even at equal counts.
local function forward_count(items,w,slot,row,remaining,last)
    local obj=items.in_play_at(slot)
    if not obj or obj.id~=row.id then return end
    local refs=items.reference_lists(obj)
    if #refs>remaining then return end
    local seen,count,tail,later,displaced={},0,0,0
    for _,ref in ipairs(refs) do
        local kind,id=items.general_link(ref)
        if kind=='CONTAINS_ITEM' then
            if not bounded(id,0,2147483647) or seen[id] or id==row.id then return false end
            if id>w.ceiling then tail=tail+1
            elseif id>last then
                -- A move can expose two different roots across two pages.
                -- Same-page conflicts and a third claim prove neither.
                local prior=w.waiting and w.waiting[id]
                if prior~=nil and (not prior or not prior.root or not w.last or prior.root>w.last) then
                    w.waiting[id]=false
                    return false
                end
                later=later+1
            else
                local child=fact(w,id)
                if not child or w.unread and get(w.unread,id) then return false end
                if parent_of(child)~=row.id then
                    w.link_drift=true
                    remember_root(w,row.id,true)
                    -- A contradictory backlink in this very page is not drift.
                    if not w.last or id>w.last then return false end
                    displaced=displaced or {}
                    displaced[#displaced+1]=id
                end
            end
            count,seen[id]=count+1,true
        end
    end
    if row.contents~=count then return false end
    if later>0 then
        -- Private, scan-only index. Never look up a hinted ID in the host.
        -- A later *visible* row must resolve every candidate before use.
        if (w.waiting_count or 0)+later>512 then return end
        w.waiting_count=(w.waiting_count or 0)+later
        w.waiting=w.waiting or {}
        displaced=displaced or {}
        displaced.need,displaced.root=later,row.id
        for id in pairs(seen) do
            if id>last and id<=w.ceiling then
                local first=w.waiting[id]
                w.waiting[id]=first and {first,displaced} or displaced
            end
        end
    end
    if displaced then displaced.tail=tail;return displaced end
    return tail
end
local function resolve_forward(w,row,proof)
    -- An unusable link stays charged to the window's unresolved budget.
    if not row.complete or not row.quantity or row.contents~=0 then return end
    w.waiting_count=w.waiting_count-1
    if row.container_id~=proof.root then
        w.link_drift=true
        remember_root(w,proof.root,true)
        proof[#proof+1]=row.id
    end
    proof.need=proof.need-1
    if proof.need==0 then
        -- Keep only previously visible displaced IDs or the numeric count.
        if #proof==0 then w.forward[proof.root]=proof.tail end
        proof.need,proof.root=nil,nil
    end
end
local function scan(env,f,w,m,budget)
    local items,old=env.items,f.latest
    local remaining=budget
    if w.size then
        local vector=items.in_play()
        local size=#vector
        if size>capacity then return 'inventory_limit' end
        if size~=w.size or size==0 or boundary(items,vector,size)~=w.ceiling then w.consistent=false end
        if w.offset>size or boundary(items,vector,w.offset)~=w.last then
            w.consistent=false
            w.offset=upper(items,vector,w.last)
        end
        local stop=w.consistent and size or upper(items,vector,w.ceiling)
        remaining=math.min(budget,stop-w.offset)
        if remaining<=0 then w.phase='verify';return end
    end
    remaining=math.min(remaining,capacity-w.scanned)
    if remaining<=0 then return 'inventory_limit' end
    local p,e=env.access().snapshot_page(m,w.offset,remaining,f.query,false,true)
    if not p then return e or 'read_failed' end
    if p.size>capacity then return 'inventory_limit' end
    if p.skipped>0 or #p.rows+p.concealed~=p.scanned or p.scanned==0 and not p.done then return 'read_failed' end
    if not w.size then
        w.size=p.size
        if p.size>0 then w.ceiling=boundary(items,items.in_play(),p.size) end
    end
    if w.last and (not p.last or p.last<=w.last or p.previous and p.previous>w.last) then return 'source_changed' end
    if p.last and p.last>w.ceiling then return 'source_changed' end
    if p.concealed_at then
        w.hidden=w.hidden or {}
        for i in pairs(p.concealed_at) do put(w.hidden,w.scanned+(i-w.offset),true) end
    end
    local prev,slot=w.last,w.offset
    local roots
    for _,row in ipairs(p.rows) do
        local id=row.id
        if prev and id<=prev or id>p.last then return 'source_changed' end
        prev=id
        local data,prior=encode(row),fact(old,id)
        if prior then
            -- Merge sorted IDs while they are hot. Save only gaps, never
            -- infer a removal here. Large gaps fall back to the old walk.
            if not w.walk then
                local k=get(old.ids,w.checked+1)
                if k~=id then
                    w.gaps=w.gaps or {}
                    while k and k<id and #w.gaps<128 do
                        w.gaps[#w.gaps+1]=k
                        w.checked=w.checked+1
                        k=get(old.ids,w.checked+1)
                    end
                end
                if k==id then w.checked=w.checked+1 else w.walk=true end
            end
            w.matched=w.matched+1
        end
        if data==prior then data=prior elseif old then change(w,id,prior) end
        put(w.rows,id,data)
        account_links(w,row)
        if w.slots then
            repeat slot=slot+1 until not (p.concealed_at and p.concealed_at[slot])
            -- The live cursor may have moved back after a removal. Keep
            -- sample ranks contiguous, including concealed placeholders.
            put(w.slots,w.scanned+(slot-w.offset),id)
            -- Remember whether the visible reverse index covers every link.
            -- A hidden sibling must never be mistaken for an empty container.
            if row.contents~=0 then w.contents[id]=row.contents or -1 end
            local wait=w.waiting and w.waiting[id]
            if wait then
                w.waiting[id]=nil
                if wait.root then resolve_forward(w,row,wait)
                else resolve_forward(w,row,wait[1]);resolve_forward(w,row,wait[2]) end
            end
            if row.complete and row.contents and row.contents>0 and row.contents<=16
                    and not row.container_id and (not w.consistent or p.tick~=w.tick or p.last<w.ceiling) then
                roots=roots or {}
                roots[#roots+1],roots[#roots+2]=slot,row
            end
        end
        -- Reverse edges are needed only by the opt-in local observer. Keep
        -- IDs, never a container pointer. Reject incomplete edges on refresh.
        if w.children and row.container_id then
            local bucket=w.children[row.container_id]
            if not bucket then bucket={};w.children[row.container_id]=bucket end
            if #bucket<=128 then bucket[#bucket+1]=id end
        end
        append(w,id)
    end
    -- A sibling can follow its root on this page. Finish the reverse index
    -- first, then spend the same bounded checks on unresolved groups only.
    if roots then
        local remaining_checks=math.min(4,budget)
        for i=1,#roots,2 do
            local row=roots[i+1]
            local children=w.children[row.id]
            if not children or #children~=row.contents then
                local ok,evidence=pcall(forward_count,items,w,roots[i],row,32,p.last)
                if ok and evidence~=nil then
                    w.forward=w.forward or {}
                    w.forward[row.id]=evidence
                end
                remaining_checks=remaining_checks-1
                if remaining_checks==0 then break end
            end
        end
    end
    for _,k in ipairs(columns) do w.summary[k]=(w.summary[k] or 0)+p[k] end
    w.complete=w.complete and p.complete
    w.scanned=w.scanned+p.scanned
    w.offset,w.last=p.next_offset,p.last
    if p.done or p.last==w.ceiling then w.phase='verify' end
end
local function verify(items,old,w,budget)
    local t=os.clock()+0.002
    -- A missed ID that is still live may have moved, become concealed, or
    -- crossed a shifted page boundary. Do not deliver a guessed removal.
    for _=1,budget do
        local id
        if w.gaps and (w.gap_read or 0)<#w.gaps then
            w.gap_read=(w.gap_read or 0)+1
            id=w.gaps[w.gap_read]
        elseif w.checked<old.count then
            w.checked=w.checked+1
            id=get(old.ids,w.checked)
        else
            return 'source_changed'
        end
        if not fact(w,id) then
            if items.in_play_find(id) or items.live(items.find(id)) then return 'source_changed' end
            change(w,id,fact(old,id))
            w.absent=w.absent+1
            if w.absent+w.matched==old.count then break end
        end
        if os.clock()>=t then break end
    end
end
local function advance(env,f,w,m,budget)
    if w.phase=='scan' then
        local err=scan(env,f,w,m,budget)
        if w.phase~='scan' or err then
            if (w.unmatched or 0)>0 then w.link_drift=true end
            if w.link_drift and w.slots then
                local count=0
                for id in pairs(w.disputes) do
                    if get(w.links,id)~=0 then count=count+1 end
                end
                if count~=w.unmatched then w.untracked=true end
            end
            w.waiting,w.waiting_count,w.links=nil,nil,nil
            w.expected,w.unread=nil,nil
        end
        if err then return err end
    else
        local err=verify(env.items,f.latest,w,budget)
        if err then return err end
        -- More rows may leave after the scan while we check older gaps.
        -- Do not publish an otherwise clean diff over a shifted vector.
        if w.consistent then
            local vector=env.items.in_play()
            local n=#vector
            if n>capacity then return 'inventory_limit' end
            if n~=w.size or n>0 and boundary(env.items,vector,n)~=w.ceiling then w.consistent=false end
        end
    end
    w.last_tick=env.clock.tick()
    if w.phase=='verify' and (not f.latest or w.matched+w.absent==f.latest.count) then
        w.phase='changes'
        w.gaps=nil
        f.latest,f.work=w,nil
    end
end
local function page(env,r,w,t)
    local age=t-w.tick
    local p={phase=w.phase,scanned=w.scanned,size=w.size,tick=w.tick,last_tick=w.last_tick,
        age_ticks=age,stale=age<0 or age>r.options.max_age,consistent=w.consistent and not w.link_drift,
        changes={},baseline=r.baseline,complete=false,done=false,sampled=true,may_have_missed=true}
    if w.phase~='changes' then return p end
    p.summary=env.copy(w.summary)
    local n=r.baseline and (r.summary_baseline and 0 or w.count) or w.changed
    p.generation=w.gen
    local ids=r.baseline and w.ids or w.diff
    for i=r.offset+1,math.min(n,r.offset+r.options.limit) do
        local id=get(ids,i)
        local a,b
        if not r.baseline then a=decode(get(w.before,i)) end
        b=decode(fact(w,id))
        p.changes[#p.changes+1]={id=id,kind=not a and 'added' or not b and 'removed' or 'changed',
            before=a,after=b,available_delta=delta(a,b,'available'),quantity_delta=delta(a,b,'quantity')}
        r.offset=i
    end
    if r.offset==n then
        p.done=true
        p.complete=p.consistent and w.complete
        r.offset,r.gen,r.baseline=0,w.gen+1,false
    end
    return p
end

function new(env,session)
    local cursors,feeds={},{}
    local serial=0
    local stats={clients=0,streams=0,hits=0,changes=0,steps=0,scanned=0,watchers=0,
        signals=0,coalesced=0,targeted=0,overflow=0,native_created=false,rounds=0,
        patches=0,probes=0,avoided=0,invalidations=0,point_only=0,
        drift_rounds=0,stale_rounds=0,rebased=0,tail_reads=0,point_updates=0,discard_reasons={},
        shape_retries=0,shape_recovered=0,recheck_reads=0,group_reads=0,group_repairs=0,
        group_failures={},group_moves=0,group_rescans=0,local_retries=0,local_recovered=0,
        group_drift_repairs=0,group_cross_checks=0,
        proof_failures=0,suppressed_discards=0,signal_replacements=0,
        verify_steps=0,gaps_verified=0,gap_fallbacks=0,before_records=0,
        stale_claims=0,stale_creations=0,stale_age=0}
    local api={}
    local revision,monitor,claims=0,nil,0
    local function signal(id,created)
        revision=revision+1
        if not created then claims=claims+1 end
        if monitor then monitor.signal(id) end
    end
    local function listen()
        if env.set_item_signal then env.set_item_signal((stats.clients>0 or monitor) and signal or nil) end
    end
    function api.metrics() return env.copy(stats) end
    local function release(m)
        local r=cursors[m]
        if not r then return false end
        local f=r.feed
        f.clients=f.clients-1
        if f.clients==0 then feeds[f.key]=nil;stats.streams=stats.streams-1 end
        stats.clients=stats.clients-1
        cursors[m]=nil
        listen()
        return true
    end
    function api.invalidate()
        cursors,feeds={},{}
        stats.clients,stats.streams=0,0
        listen()
        if monitor then monitor.restart() end
    end
    function api.cancelInventoryChanges(m,cursor)
        local r=cursors[m]
        if not r or cursor~=nil and cursor~=r.cursor then return nil,'resync_required' end
        return release(m)
    end
    local function discard(f)
        for m,r in pairs(cursors) do if r.feed==f then release(m) end end
    end
    local function rolled_back(f,t)
        return f.latest and t<f.latest.last_tick or f.work and t<f.work.last_tick
    end
    local function start(m,o,t)
        if stats.clients>=16 then return nil,'inventory_busy' end
        local key=o.purpose..'/'..o.maxWear
        local f=feeds[key]
        if not f then
            if stats.streams>=2 then return nil,'inventory_busy' end
            f={key=key,query={context={purpose=o.purpose,maxWear=o.maxWear}},clients=0}
            feeds[key]=f
            stats.streams=stats.streams+1
        end
        local gen=f.latest and f.latest.gen+1 or 1
        if rolled_back(f,t) then discard(f);return nil,'source_changed' end
        if f.latest and not f.work and f.latest.tick==t and f.latest.revision==revision then gen=f.latest.gen end
        local r={gen=gen,baseline=true,offset=0,feed=f,options=o,summary_baseline=m==monitor}
        cursors[m]=r
        stats.clients=stats.clients+1
        f.clients=f.clients+1
        listen()
        return r
    end
    function api.inventoryChanges(m,cursor,opt)
        local r,t=cursors[m],env.clock.tick()
        if r and (t<r.replied_at or rolled_back(r.feed,t)) then discard(r.feed);return nil,'source_changed' end
        if cursor==nil then
            local o=options(opt)
            if not o then return nil,'invalid_options' end
            if r then
                if r.input~=nil then return nil,'inventory_busy' end
                for k,v in pairs(o) do if v~=r.options[k] then return nil,'inventory_busy' end end
                return env.copy(r.reply)
            end
            local err
            r,err=start(m,o,t)
            if not r then return nil,err end
        else
            if opt~=nil then return nil,'invalid_options' end
            if not r then return nil,'resync_required' end
            if cursor==r.input then return env.copy(r.reply) end
            if cursor~=r.cursor then return nil,'resync_required' end
        end
        local f=r.feed
        local w=f.latest
        if w and r.gen<w.gen then release(m);return nil,'resync_required' end
        if r.seen~=r.gen then
            if f.work or w and w.gen==r.gen then stats.hits=stats.hits+1 end
            r.seen=r.gen
        end
        if not w or w.gen~=r.gen then
            w=f.work or window(r.gen,t)
            if monitor and monitor.local_reads and not w.size and f.key=='general/2' then
                w.children,w.slots,w.contents={},{},{}
            end
            w.revision=w.revision or revision
            w.claims=w.claims or claims
            w.created=w.created or revision-claims
            f.work=w
            local before=w.scanned
            if w.phase=='verify' then stats.verify_steps=stats.verify_steps+1 end
            local ok,err=pcall(advance,env,f,w,m,r.options.budget)
            stats.steps=stats.steps+1
            if not ok or err then discard(f);return nil,ok and err or 'read_failed' end
            stats.scanned=stats.scanned+w.scanned-before
            if w.phase=='changes' then
                stats.changes=stats.changes+w.changed
                stats.before_records=stats.before_records+w.saved
                stats.gaps_verified=stats.gaps_verified+(w.gap_read or 0)
                if w.walk then stats.gap_fallbacks=stats.gap_fallbacks+1 end
            end
        end
        local p=page(env,r,w,env.clock.tick())
        if w.revision~=revision then p.stale,p.complete=true,false end
        serial=serial+1
        p.cursor=session..'.inv.'..serial
        r.input,r.cursor,r.reply,r.replied_at=cursor,p.cursor,p,t
        return env.copy(p)
    end
    -- The watcher is one reader on the normal feed. Item signals never edit
    -- that feed: container claims and consumed stacks can affect unseen rows.
    local function create_monitor()
        local g={id='@inventory',subs={},dirty={},queued=0,scan=true,cycles=0,offset=0}
        local task='reconcile'
        local wake,step
        local function cancel_timer()
            if g.timer then env.clock.cancel(g.timer);g.timer=nil end
        end
        local function stop()
            if g~=monitor then return end
            monitor=nil
            cancel_timer()
            env.scheduler:cancel(g,task)
            if g.detach then g.detach() end
            stats.native_created=false
            stats.watchers=0
            release(g)
            listen()
        end
        g.stop=stop
        local function emit(event,first_only)
            -- Snapshot the small subscriber set. Unsubscribe and re-entry
            -- inside a callback must not leak an old page to a new listener.
            local list={epoch=g.epoch,revision=revision}
            for _,s in pairs(g.subs) do
                if (not first_only or s.first) and (event.kind~='patch' or s.every>1 and not s.first) then
                    list[#list+1]=s
                end
            end
            -- Invalidating the cache revokes data, not a notification
            -- that the shared job is unavailable or has stopped.
            local control=event.kind=='resync' or event.kind=='stopped'
            for _,s in ipairs(list) do
                if monitor~=g or not control and g.epoch~=list.epoch then return end
                if g.subs[s.id]==s and (not s.first or event.kind~='changes' or event.done) then
                    local value=env.copy(event)
                    if s.every==1 or s.first then value.updated_ids=nil end
                    if value.done and revision~=list.revision then value.stale,value.complete=true,false end
                    if s.first and value.done then
                        value.kind,value.changes='baseline',{}
                        s.first=false
                    end
                    local ok=env.invoke(s,value)
                    if not ok and monitor==g and g.subs[s.id]==s then api.unwatchInventory(s.owner,s.key) end
                end
            end
        end
        local function failed(reason)
            if monitor~=g or g.closing then return end
            g.closing=true
            emit{kind='stopped',reason=reason,sampled=true}
            stop()
        end
        g.failed=failed
        local function arm()
            cancel_timer()
            local ok,handle=pcall(env.clock.after,g.interval,'ticks',function()
                if monitor~=g then return end
                g.timer=nil
                g.cycles=g.cycles+1
                if g.cycles>=g.every or not g.generation or g.force then g.scan=true
                else g.probe=true end
                if not wake() then
                    if g.retry_wake then return failed('queue_full') end
                    -- One retry at the normal interval, with no extra job.
                    -- Revoke the displayed generation while we cannot run.
                    g.retry_wake=true
                    release(g)
                    g.restart(true)
                end
            end)
            if ok and handle then g.timer,g.previous_interval=handle,g.interval;return true end
        end
        -- Speculative changes are relative to the last completed window.
        -- A reconciliation always *replaces* this overlay, including when
        -- its diff is empty (A -> B -> A between two complete windows).
        local function overlay(summary,recovering)
            return {overlay={},n=0,added=0,removed={},gone={},recovering=recovering,
                estimate=env.copy(summary)}
        end
        local function clear_points()
            g.points,g.point_count,g.point_lost=nil,0,false
            g.retry_ids,g.retry_roots=nil,nil
        end
        -- A transient link or row failure still invalidates immediately.
        -- To rebuild from the committed window, retain only the IDs to prove
        -- again, never the failed values. No new timer or extra scan.
        local function retry_rows(w,c,rows)
            if g.retry~=nil or w.claims~=claims or g.force or g.point_lost or
                    c.n>c.added+math.min(8,g.budget) then return end
            local ids,n={},0
            local function remember(id)
                if not ids[id] and fact(w,id) then
                    ids[id],n=true,n+1
                end
            end
            for id in pairs(c.overlay) do remember(id) end
            for id in pairs(c.gone) do remember(id) end
            if c.pending then for id in pairs(c.pending) do remember(id) end end
            for _,row in ipairs(rows) do
                local base=fact(w,row.id)
                if base then
                    local ok,data=pcall(encode,row)
                    if not ok then return end
                    if data~=base or (row.contents or -1)~=(w.contents[row.id] or 0) then
                        remember(row.id)
                        local parent=parent_of(base)
                        if parent then remember(parent) end
                        if row.container_id then remember(row.container_id) end
                    end
                elseif row.container_id then remember(row.container_id) end
            end
            if n<=math.min(8,g.budget) then
                g.retry,g.retry_ids=true,ids
                if c.pending then
                    g.retry_roots={}
                    for id in pairs(c.pending) do
                        if ids[id] then g.retry_roots[id]=true end
                    end
                end
            end
        end
        local function invalidate_preview(reason)
            local c=g.cache
            -- A signal can race a removal or a short-lived tail. Only a
            -- preview with no edits to surviving old rows can be rebuilt
            -- from the same base, and only once at a later scheduled probe.
            if g.retry==nil and c and c.n==c.added and
                    (reason=='size_conflict' or reason=='tail_unverified' or
                     reason=='tail_replaced' or reason=='rank_drift') then
                g.retry=true
            end
            if g.urgent then return end
            g.cache,g.urgent=nil,true
            reason=reason or 'source_changed'
            stats.proof_failures=stats.proof_failures+1
            stats.discard_reasons[reason]=(stats.discard_reasons[reason] or 0)+1
            if g.discarded then
                stats.suppressed_discards=stats.suppressed_discards+1
                return
            end
            g.discarded=true
            stats.invalidations=stats.invalidations+1
            emit{kind='patch',discard=true,reason=reason,provisional=true,complete=false,changes={},sampled=true}
        end
        local function enqueue(id)
            if g.dirty[id] then stats.coalesced=stats.coalesced+1;return end
            if g.queued>=256 then
                stats.overflow=stats.overflow+1
                g.overflow=true
                return
            end
            g.dirty[id]=true
            g.queued=g.queued+1
        end
        local function committed()
            local r=cursors[g]
            local w=r and r.feed.latest
            if w and g.generation==w.gen and not r.feed.work and env.clock.tick()>=w.last_tick then
                return w
            end
        end
        local function adjust(s,r,sign)
            if not r then return end
            s.stacks=s.stacks+sign
            s.total=s.total+sign*r.quantity
            s[r.status]=s[r.status]+sign*r.quantity
        end
        -- Find a small number of departures by rank in the ordered vector.
        -- A mismatch is only a candidate. Require both host checks to prove
        -- absence and abandon the preview if any boundary is ambiguous.
        local function reconcile_shape(w,c,changes,rows)
            local items=env.items
            local v=items.in_play()
            local n=#v
            if n>capacity then return false,'inventory_limit' end
            local old=n==0 and 0 or w.ceiling and upper(items,v,w.ceiling) or 0
            -- Ranks refer to actual observations, not the starting length.
            -- Recover only small tails. New native IDs are beyond the pinned
            -- ceiling, including items signalled while the scan was running.
            local missing=w.scanned-old
            if missing<0 or missing>8 or missing<#c.removed then return false,'rank_drift' end
            local appended=n-old
            -- Let a large requested slice absorb a short burst of creations.
            -- Never read a partial tail or spend more than sixteen extra slots.
            local tail_limit=math.min(g.budget,math.max(8,math.min(16,g.budget//4)))
            if appended<c.added or appended>tail_limit then return false,'tail_limit' end
            if appended>0 then
                local p=env.access().snapshot_page(g,old,appended,cursors[g].feed.query,false,true)
                if not p or not p.done or p.skipped>0 or p.concealed>0 or #p.rows~=appended then
                    return false,'tail_unverified'
                end
                stats.tail_reads=stats.tail_reads+appended
                local matches,last=0,w.ceiling
                for _,row in ipairs(p.rows) do
                    if last and row.id<=last then return false,'tail_unverified' end
                    if c.overlay[row.id] then matches=matches+1 end
                    rows[#rows+1],last=row,row.id
                end
                if matches~=c.added then return false,'tail_replaced' end
            end
            if missing==0 then return true end
            if not w.slots then return false end
            local ranks={}
            for skipped=0,missing-1 do
                local lo,hi=(ranks[skipped] or 0)+1,w.scanned
                while lo<hi do
                    local mid=(lo+hi)//2
                    local id=get(w.slots,mid)
                    if not id then
                        -- A hidden run can sit between two visible ranks.
                        -- Seek a stored pivot on either side without inspecting
                        -- concealed host items. hi itself cannot advance lo.
                        for distance=1,32 do
                            local left,right=mid-distance,mid+distance
                            if left<lo and right>=hi then break end
                            if left>=lo then id=get(w.slots,left) end
                            if id then mid=left;break end
                            if right<hi then id=get(w.slots,right) end
                            if id then mid=right;break end
                        end
                        if not id then return false,'rank_unknown' end
                    end
                    if mid-skipped<=old and boundary(items,v,mid-skipped)==id then lo=mid+1
                    else hi=mid end
                end
                local id=get(w.slots,lo)
                if not id then return false,'rank_unknown' end
                if items.in_play_find(id,v) or items.live(items.find(id)) then
                    return false,'departure_unverified'
                end
                ranks[#ranks+1]=lo
                if not c.gone[id] then
                    local a=decode(c.overlay[id] or fact(w,id))
                    -- An initially empty container may have gained children in a prior patch.
                    local members=c.groups and c.groups[id]
                    if not a or not a.complete or not a.quantity or w.children[id] or w.contents[id]
                        or (members and #members>0) then
                        return false,'departure_related'
                    end
                    if a.container_id then
                        c.pending=c.pending or {}
                        c.pending[a.container_id]=true
                    end
                    c.gone[id]=true
                    adjust(c.estimate,a,-1)
                    changes[#changes+1]={id=id,kind='removed',before=a,
                        quantity_delta=-a.quantity,available_delta=-a.available}
                end
            end
            for _,rank in ipairs(c.removed) do
                local found=false
                for _,i in ipairs(ranks) do if i==rank then found=true;break end end
                if not found then return false end
            end
            c.removed=ranks
            return true
        end
        -- Never restore an estimate over a newer point observation. Re-read
        -- off-slice IDs in this step, including signals awaiting a lookup.
        -- Current slice/tail reads and independently proven losses suffice.
        local function recheck_points(w,c,rows)
            if g.point_lost then return false end
            if g.point_count==0 and g.queued==0 and not g.retry_ids then return true end
            local limit=math.min(8,g.budget)
            if g.point_count>limit or g.queued>limit then return false end
            local seen={}
            for _,row in ipairs(rows) do seen[row.id]=true end
            local function verify_set(ids)
                for id in pairs(ids) do
                    if not (seen[id] or c.gone[id]) then
                        if limit==0 or not fact(w,id) then return false end
                        limit=limit-1
                        stats.recheck_reads=stats.recheck_reads+1
                        local ok,row=pcall(env.access().itemAvailability,g,id)
                        if not ok or not row or row.id~=id then return false end
                        rows[#rows+1]=row
                        seen[id]=true
                    end
                end
                return true
            end
            return (not g.retry_ids or verify_set(g.retry_ids)) and
                (not g.points or verify_set(g.points)) and verify_set(g.dirty)
        end
        -- A direct move must reconcile both roots in one step. An observed
        -- root may also lead us to an off-slice leaf. Never follow links
        -- recursively or use a reference as proof of presence or visibility.
        local function verify_groups(w,c,rows)
            local pending=c.pending
            -- A hint about an unrelated item cannot certify the baseline.
            -- Recheck its disputed roots before emitting the first estimate
            -- from this overlay (including a retry after a discard).
            if w.link_drift and not c.groups then
                if w.untracked then return nil,'root_limit' end
                pending=pending or {}
                for id in pairs(w.disputes) do pending[id]=true end
            end
            for _,r in ipairs(rows) do
                local prior=c.overlay[r.id] or fact(w,r.id)
                local prev=parent_of(prior)
                local prior_group=c.groups and c.groups[r.id]
                local expected=prior_group and #prior_group or w.contents[r.id] or 0
                local changed=(r.contents or -1)~=expected
                if prev~=r.container_id or changed then
                    pending=pending or {}
                    if prev then pending[prev]=true end
                    if r.container_id then pending[r.container_id]=true end
                    if changed then pending[r.id]=true end
                end
            end
            if not pending then return 0,0,nil,0 end
            c.pending=pending
            local seen,groups,observed={},{},{}
            for _,r in ipairs(rows) do seen[r.id]=r;observed[r.id]=true end
            local cap=math.max(8,math.min(16,g.budget//4))
            local limit=math.min(cap,g.budget)
            local function inspect(id)
                if c.gone[id] then return nil,'gone' end
                local r=seen[id]
                if not r then
                    if limit==0 then return nil,'budget' end
                    if not (c.overlay[id] or fact(w,id)) then return nil,'unindexed' end
                    limit=limit-1
                    stats.group_reads=stats.group_reads+1
                    r=env.access().itemAvailability(g,id)
                    if not r or r.id~=id then return nil,'unavailable' end
                    seen[id]=r
                    rows[#rows+1]=r
                end
                if not r.complete or not r.quantity or not r.contents then return nil,'incomplete' end
                return r
            end
            local roots,count,drift={},0,0
            for id in pairs(pending) do
                if #roots>=8 then return nil,'root_limit' end
                roots[#roots+1]=id
            end
            -- Bounded flat queue. A leaf observed while checking one box can
            -- lead to another top-level box. No host references are retained.
            local function include(id)
                if not id or pending[id] then return true end
                if #roots>=8 then return false end
                roots[#roots+1]=id
                pending[id]=true
                return true
            end
            while count<#roots do
                local id=roots[count+1]
                local before=decode(c.overlay[id] or fact(w,id))
                local repaired=c.groups and c.groups[id]
                local old=repaired or w.children[id] or {}
                if before then
                    if not before.complete then return nil,'old_incomplete' end
                    if before.container_id then return nil,'old_nested' end
                elseif not seen[id] or w.ceiling and id<=w.ceiling then return nil,'unknown_root' end
                local prior_count=w.contents[id] or 0
                local evidence=w.forward and w.forward[id]
                if not repaired and evidence==false then return nil,'old_links_missing' end
                local mismatch=not repaired and (#old~=prior_count or type(evidence)=='table')
                local tail,displaced=0
                if mismatch then
                    if prior_count~=0 then
                        if type(evidence)=='table' and evidence.need then return nil,'old_links_missing' end
                        if not evidence then return nil,#old<prior_count and 'old_links_missing' or 'old_links_extra' end
                        if type(evidence)=='table' then tail,displaced=evidence.tail,evidence
                        else tail=evidence end
                    end
                    drift=drift+1
                end
                local root,why=inspect(id)
                if not root then return nil,why end
                if root.container_id then return nil,'nested' end
                if #old>cap or root.contents>cap or prior_count>cap then return nil,'size' end
                -- A leaf sampled before the root might have moved away
                -- again. Its original value cannot be reused without proof.
                if displaced then
                    for _,child in ipairs(displaced) do
                        local row,err=inspect(child)
                        if not row then return nil,err end
                        if row.contents~=0 then return nil,'nested' end
                        if not include(parent_of(c.overlay[child] or fact(w,child))) or
                                not include(row.container_id) then return nil,'root_limit' end
                    end
                end
                local live={}
                local cross=false
                for _,child in ipairs(old) do
                    if not c.gone[child] then
                        local row,err=inspect(child)
                        if not row then return nil,err end
                        if row.contents~=0 then return nil,'nested' end
                        if row.container_id~=id then
                            if not include(row.container_id) then return nil,'root_limit' end
                            if not observed[child] and not observed[id] then cross=true end
                        end
                    end
                end
                -- If the sampled root gained an existing item outside this
                -- slice, account for every forward link. Reject unknown IDs.
                if cross or mismatch or observed[id] and root.contents>0 and root.contents~=#old then
                    if not observed[id] then
                        if limit==0 then return nil,'budget' end
                        limit=limit-1
                        stats.group_cross_checks=stats.group_cross_checks+1
                    end
                    stats.group_rescans=stats.group_rescans+1
                    local items=env.items
                    local obj=items.in_play_find(id)
                    if not obj or items.find(id)~=obj then return nil,'root_lost' end
                    local refs=items.reference_lists(obj)
                    if #refs>64 then return nil,'reference_limit' end
                    local links,n={},0
                    for _,ref in ipairs(refs) do
                        local kind,key=items.general_link(ref)
                        if kind=='CONTAINS_ITEM' then
                            if not bounded(key,0,2147483647) or links[key] then return nil,'duplicate' end
                            links[key],n=true,n+1
                            local row,err=inspect(key)
                            if not row then return nil,err end
                            if row.container_id~=id then return nil,'reverse_link' end
                            if not include(parent_of(c.overlay[key] or fact(w,key))) then return nil,'root_limit' end
                        end
                    end
                    if n~=root.contents then return nil,'link_count' end
                end
                -- Tail and slice can refer to the same item. Each confirmed
                -- child proves exactly one backlink through itemAvailability.
                for _,r in ipairs(rows) do
                    if r.container_id==id and seen[r.id]==r then
                        if not r.complete or not r.quantity or r.contents~=0 then return nil,'leaf' end
                        live[#live+1]=r.id
                        if w.ceiling and r.id>w.ceiling then tail=tail-1 end
                    end
                end
                if tail>0 then return nil,'old_tail' end
                if #live~=root.contents then return nil,'link_count' end
                groups[id]=live
                count=count+1
            end
            local moves,moved=0,{}
            for id,row in pairs(seen) do
                local prior=c.overlay[id] or fact(w,id)
                local prev=parent_of(prior)
                if prior and prev~=row.container_id then
                    if prev and not groups[prev] or row.container_id and not groups[row.container_id] then
                        return nil,'unconfirmed_move'
                    end
                    local old=c.groups and c.groups[id] or w.children[id]
                    if row.contents~=0 or old and #old>0 or w.contents[id] then return nil,'nested' end
                    moves=moves+1
                    moved[id]=true
                end
            end
            c.groups=c.groups or {}
            for id,live in pairs(groups) do c.groups[id]=live end
            c.pending=nil
            return count,moves,moved,drift
        end
        local function apply_rows(rows,from_signal,changes)
            if not g.local_reads or g.scan or not g.cache then return end
            local w=committed()
            if not w then return invalidate_preview() end
            local c=g.cache
            if c.recovering and w.claims~=claims then return invalidate_preview('reservation_changed') end
            if c.recovering and from_signal then return end
            changes=changes or {}
            -- Creation hints can coincide with losses elsewhere. Prove a
            -- complete bounded tail and its departures in this step. Do not
            -- append these extra samples to the original public hint.
            if from_signal then
                rows={table.unpack(rows)}
                for _,r in ipairs(rows) do
                    if not fact(w,r.id) and not c.overlay[r.id] then
                        local checked,valid,reason=pcall(reconcile_shape,w,c,changes,rows)
                        if not checked or not valid then
                            if reason=='departure_unverified' then reason='size_conflict' end
                            return invalidate_preview(reason or 'shape_unverified')
                        end
                        break
                    end
                end
            end
            local checked,repairs,moves,moved,drift=pcall(verify_groups,w,c,rows)
            if not checked or not repairs then
                local why=checked and moves or 'read_failed'
                stats.group_failures[why]=(stats.group_failures[why] or 0)+1
                if why=='incomplete' or why=='leaf' or
                        why=='link_count' or why=='unconfirmed_move' or why=='budget' then
                    retry_rows(w,c,rows)
                end
                return invalidate_preview('group_unverified')
            end
            for _,row in ipairs(rows) do
                local id=row.id
                if c.gone[id] then return invalidate_preview() end
                local base=fact(w,id)
                local prior=c.overlay[id] or base
                local ok,data=pcall(encode,row)
                if not ok then return invalidate_preview() end
                local repaired=c.groups and c.groups[id]
                local children=repaired or w.children[id]
                local expected=repaired and #repaired or w.contents[id] or 0
                if (row.contents or -1)~=expected or
                        data~=prior and expected~=(children and #children or 0) then
                    return invalidate_preview('children_changed')
                end
                if data~=prior then
                    local a,b=decode(prior),decode(data)
                    if not a then
                        -- A new ID in an equal-sized vector may have replaced
                        -- an item elsewhere. Do not double-count the old row.
                        if w.ceiling and id<=w.ceiling then
                            return invalidate_preview('unverified_addition')
                        end
                        local read,size=pcall(function() return #env.items.in_play() end)
                        if not read or size<=w.scanned+c.added-#c.removed or size>capacity then
                            return invalidate_preview('size_conflict')
                        end
                        c.added=c.added+1
                    end
                    if not b.complete or not b.quantity or a and
                        (not a.complete or not a.quantity or a.container_id~=b.container_id and
                            not (moved and moved[id])) then
                        if not a or a.complete and a.quantity then retry_rows(w,c,rows) end
                        return invalidate_preview('row_unverified')
                    end
                    if children then
                        if #children>128 then return invalidate_preview() end
                        for _,child in ipairs(children) do enqueue(child) end
                    end
                    if not c.overlay[id] then c.n=c.n+1 end
                    if data==base then c.overlay[id]=nil;c.n=c.n-1 else c.overlay[id]=data end
                    if c.n>2048 or g.overflow then return invalidate_preview() end
                    adjust(c.estimate,a,-1)
                    adjust(c.estimate,b,1)
                    changes[#changes+1]={id=id,kind=a and 'changed' or 'added',before=a,after=b,
                        available_delta=delta(a,b,'available'),quantity_delta=delta(a,b,'quantity')}
                end
            end
            stats.group_repairs=stats.group_repairs+repairs
            stats.group_moves=stats.group_moves+moves
            stats.group_drift_repairs=stats.group_drift_repairs+drift
            if from_signal and changes[1] and changes[1].kind=='removed' then
                stats.signal_replacements=stats.signal_replacements+1
            end
            if c.recovering then
                stats.rebased=stats.rebased+1
                if g.retry_ids then stats.local_recovered=stats.local_recovered+1
                elseif g.retry==false then stats.shape_recovered=stats.shape_recovered+1 end
                clear_points()
                c.recovering=false
            end
            if #changes>0 or g.discarded then
                g.discarded=false
                stats.patches=stats.patches+#changes
                emit{kind='patch',generation=w.gen,tick=env.clock.tick(),changes=changes,
                    estimate=c.estimate,provisional=true,complete=false,sampled=true,may_have_missed=true}
            end
        end
        local function probe()
            g.probe=false
            local w=committed()
            if not w then g.scan=true;return end
            local ok,p=pcall(env.access().snapshot_page,g,g.offset,math.min(g.budget,64),
                cursors[g].feed.query,false,true)
            if not ok or not p or p.skipped>0 or p.scanned~=#p.rows+p.concealed or
                p.size>capacity or math.abs(p.size-w.size)>64 then
                g.scan=true
                invalidate_preview()
                return
            end
            local start=g.offset
            g.offset=p.done and 0 or p.next_offset
            stats.probes=stats.probes+p.scanned
            stats.avoided=stats.avoided+1
            -- Loss of aggregate evidence does not invalidate a fresh point
            -- read. Keep sampling bounded slices until the hard audit, but
            -- do not publish a total or a guessed removal in the meantime.
            local function points_only()
                stats.point_only=stats.point_only+1
                for _,row in ipairs(p.rows) do
                    local prior=g.points and g.points[row.id] or fact(w,row.id)
                    if prior or not w.ceiling or row.id>w.ceiling then
                        local success,value=pcall(encode,row)
                        if success and value~=prior then enqueue(row.id) end
                    end
                end
            end
            if g.retry and not g.force and w.claims==claims and env.clock.tick()-w.tick<=defaults.max_age then
                g.cache,g.retry,g.urgent=overlay(w.summary,true),false,false
                g.cache.pending=g.retry_roots
                if g.retry_ids then stats.local_retries=stats.local_retries+1
                else stats.shape_retries=stats.shape_retries+1 end
            end
            if not g.cache then return points_only() end
            local changes,rows={},{}
            local checked,valid,reason=pcall(reconcile_shape,w,g.cache,changes,rows)
            if not checked or not valid then
                points_only()
                invalidate_preview(reason or 'shape_unverified')
                return
            end
            -- Never convert a visibility change into an addition or removal.
            -- A concealed slot has a visibility flag but no stored identity.
            for i=start+1,p.next_offset do
                local original=i
                for _,rank in ipairs(g.cache.removed) do if rank<=original then original=original+1 end end
                if (p.concealed_at and p.concealed_at[i])~=(w.hidden and get(w.hidden,original)) then
                    invalidate_preview('visibility_changed')
                    return
                end
            end
            for _,row in ipairs(p.rows) do rows[#rows+1]=row end
            if g.cache.recovering and not recheck_points(w,g.cache,rows) then
                points_only()
                invalidate_preview('point_unverified')
                return
            end
            apply_rows(rows,false,changes)
        end
        -- Keep point reads useful even if aggregate evidence is unavailable.
        -- A point replaces one visible row; it can never prove a removal or
        -- a change in the total. Do not retain host objects, or unbounded keys.
        local function point_updates(rows)
            if not g.local_reads or g.scan or g.cache and not g.cache.recovering then return end
            local w=committed()
            if not w then return end
            local changed={}
            g.points=g.points or {}
            for _,row in ipairs(rows) do
                local id=row.id
                local base,old=fact(w,id),g.points[id]
                local ok,value=pcall(encode,row)
                if not ok or not base and w.ceiling and id<=w.ceiling then
                    g.point_lost=true
                elseif value~=(old or base) then
                    if old or g.point_count<2048 then
                        if not old then g.point_count=g.point_count+1 end
                        if value==base then g.points[id]=nil;g.point_count=g.point_count-1
                        else g.points[id]=value end
                        changed[#changed+1]=id
                    else g.point_lost=true end
                end
            end
            stats.point_updates=stats.point_updates+#changed
            return changed
        end
        local function hints()
            local rows={}
            local lost=false
            for _=1,math.min(8,g.budget) do
                local id=next(g.dirty)
                if not id then break end
                g.dirty[id]=nil
                g.queued=g.queued-1
                stats.targeted=stats.targeted+1
                local ok,row=pcall(env.access().itemAvailability,g,id)
                if ok and row then rows[#rows+1]=row
                elseif g.cache and (g.cache.overlay[id] or fact(committed(),id)) then lost=true
                elseif g.retry and fact(committed(),id) then g.point_lost=true end
            end
            if lost then invalidate_preview() else apply_rows(rows,true) end
            if g~=monitor then return end
            if #rows>0 then
                emit{kind='hint',sampled=true,may_have_missed=true,tick=env.clock.tick(),rows=rows,
                    updated_ids=point_updates(rows)}
            end
        end
        step=function()
            if g~=monitor then return false end
            -- Alternate point reads and scan slices during a creation burst.
            if g.overflow then
                g.overflow=false
                g.force=true
                invalidate_preview()
                if g~=monitor then return false end
            end
            if g.welcome and not g.scan then
                g.welcome=nil
                local r=cursors[g]
                local t=env.clock.tick()
                if r and r.reply.done and r.reply.tick==t and r.feed.latest.gen==r.reply.generation
                        and r.feed.latest.revision==revision and not r.reply.stale then
                    local cached=env.copy(r.reply)
                    cached.cursor,cached.baseline=nil,true
                    emit(cached,true)
                    if g==monitor and g.timer and g.interval<g.previous_interval then cancel_timer() end
                else
                    cancel_timer()
                    g.scan=true
                end
            elseif g.probe and not g.scan then
                probe()
            elseif g.queued>0 and (not g.scan or not g.hinted) then
                g.hinted=true
                hints()
            elseif g.scan then
                g.hinted,g.welcome,g.probe=false,nil,false
                local r=cursors[g]
                if r then r.options.budget=g.budget end
                local p,why=api.inventoryChanges(g,g.cursor,not g.cursor and {budget=g.budget,limit=32} or nil)
                if not p then
                    release(g)
                    g.cursor,g.scan,g.cache,g.generation=nil,false,nil,nil
                    for _,s in pairs(g.subs) do s.first=true end
                    emit{kind='resync',reason=why,sampled=true}
                else
                    g.cursor=p.cursor
                    if p.phase=='changes' then
                        p.kind=p.baseline and 'baseline' or 'changes'
                        p.cursor=nil
                        if p.done then
                            stats.rounds=stats.rounds+1
                            g.scan,g.cycles,g.urgent,g.cache=false,0,false,nil
                            g.generation,g.force=p.generation,false
                            clear_points()
                            g.retry,g.discarded=nil,nil
                            if not p.consistent then stats.drift_rounds=stats.drift_rounds+1 end
                            local w=committed()
                            if p.stale then
                                stats.stale_rounds=stats.stale_rounds+1
                                if w and w.claims~=claims then stats.stale_claims=stats.stale_claims+1 end
                                if w and w.created~=revision-claims then stats.stale_creations=stats.stale_creations+1 end
                                if p.age_ticks>defaults.max_age then stats.stale_age=stats.stale_age+1 end
                            end
                            if g.local_reads and w and w.slots and p.age_ticks<=defaults.max_age and w.claims==claims then
                                -- Group checks can resolve a link discrepancy
                                -- on a hint. Vector drift still needs a probe.
                                g.cache=overlay(p.summary,not w.consistent or p.stale)
                            end
                            if g.offset>=p.size then g.offset=0 end
                        end
                        emit(p)
                    end
                end
            end
            if g~=monitor then return false end
            if not g.scan and not g.probe and not g.timer and not arm() then
                failed('timer_unavailable')
                return false
            end
            g.running=g.scan or g.queued>0 or g.welcome==true or g.probe==true
            return g.running
        end
        wake=function()
            if g.running then return true end
            g.running=pcall(env.scheduler.add,env.scheduler,g,task,step)
            if g.running then g.retry_wake=nil end
            return g.running
        end
        g.wake=wake
        function g.signal(id)
            if not bounded(id,0,2147483647) then return end
            stats.signals=stats.signals+1
            enqueue(id)
            wake()
        end
        function g.restart(defer)
            if g.closing then return end
            cancel_timer()
            g.epoch=(g.epoch or 0)+1
            g.dirty,g.queued,g.cache,g.overflow={},0,nil,false
            g.hinted,g.welcome,g.probe,g.urgent=false,nil,false,false
            g.force,g.generation=false,nil
            clear_points()
            g.retry,g.discarded=nil,nil
            g.cycles,g.offset=0,0
            g.cursor,g.scan=nil,true
            for _,s in pairs(g.subs) do s.first=true end
            if defer then
                if not arm() then return failed('timer_unavailable') end
                emit{kind='resync',reason='queue_full',sampled=true}
            elseif not wake() and not arm() then failed('timer_unavailable') end
        end
        function g.configure()
            local budget,interval,every,local_reads=128,12000,8,false
            for _,s in pairs(g.subs) do
                budget,interval=math.min(budget,s.budget),math.min(interval,s.interval)
                every=math.min(every,s.every)
                local_reads=local_reads or s.every>1
            end
            g.every,g.local_reads=every,local_reads
            if not local_reads then g.cache,g.retry=nil,nil;clear_points() end
            g.budget,g.interval=budget,interval
            if g.scan or g.welcome then return wake() end
            if not g.timer or not g.previous_interval or g.interval<g.previous_interval then
                if not arm() then return false end
            end
            return true
        end
        return g
    end
    function api.watchInventory(m,key,opt,fn)
        if type(opt)=='function' and fn==nil then fn,opt=opt,nil end
        if type(fn)~='function' or type(key)~='string' or #key>64 or not key:match('^[%w_.%-]+$') then
            return nil,'invalid_subscription'
        end
        if opt==nil then opt={} end
        if type(opt)~='table' or getmetatable(opt)~=nil then return nil,'invalid_options' end
        for k in pairs(opt) do
            if k~='interval' and k~='budget' and k~='audit_every' then return nil,'invalid_options' end
        end
        local every=opt.audit_every
        if every==nil then every=1 end
        local interval,budget=opt.interval,opt.budget
        if interval==nil then interval=600 end
        if budget==nil then budget=32 end
        if not bounded(interval,30,12000) or not bounded(budget,1,128)
            or not bounded(every,1,8) or interval*every>12000 then return nil,'invalid_options' end
        local id=m.id..'/'..key
        if not monitor then
            monitor=create_monitor()
            listen()
            local g=monitor
            local ok,detach=pcall(env.created_signal,g,function(k) if g==monitor then signal(k,true) end end)
            if ok and type(detach)=='function' then g.detach=detach;stats.native_created=true end
        end
        local g=monitor
        if g.closing then return nil,'queue_full' end
        if not g.subs[id] and stats.watchers>=16 then return nil,'inventory_busy' end
        -- Secure the shared job before replacing an existing subscription
        -- or changing cadence. A rejected caller must not disturb its peers.
        if not g.wake() then
            if stats.watchers==0 then g.stop() end
            return nil,'queue_full'
        end
        if not g.subs[id] then
            stats.watchers=stats.watchers+1
        end
        g.subs[id]={id=id,key=key,owner=m,label='inventory/'..key,fn=fn,budget=budget,interval=interval,
            every=every,first=true}
        if not g.scan then g.welcome=true end
        g.configure()
        return true
    end
    function api.unwatchInventory(m,key)
        local g=monitor
        if not g or type(key)~='string' then return false end
        local id=m.id..'/'..key
        if not g.subs[id] or g.subs[id].owner~=m then return false end
        g.subs[id]=nil
        stats.watchers=stats.watchers-1
        if stats.watchers==0 then g.stop()
        elseif not g.closing and not g.configure() and not g.timer then g.failed('timer_unavailable') end
        return true
    end
    function api.release(m)
        local g=monitor
        if g then
            for _,s in pairs(g.subs) do
                if s.owner==m then api.unwatchInventory(m,s.key) end
            end
        end
        return release(m)
    end
    function api.shutdown()
        if monitor then monitor.stop() end
    end
    return api
end
