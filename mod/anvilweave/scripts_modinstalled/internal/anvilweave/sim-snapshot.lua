--@ module=true
-- Observation windows, not transactions. Only detached values are retained.
local lib='internal/anvilweave/'
local copy,clock,hosts
local industry
local registry={'identity','time','population','citizens','animals','units','buildings','jobs','workshops',
    'hauls','military','mood','zones','burrows','locations','stockpiles','orders','inventory','reports',
    'announcements','performance','map'}
local lists={zones='zones',burrows='burrows',locations='locations',stockpiles='stockpiles',
    orders='workOrders',reports='gameReports',announcements='announcements'}
local scalar={identity=true,time=true,population=true,performance=true}
local config={area=true,view=true,context=true,filter=true,budget=true,max_age=true,
    production=true,consumption=true,deaths=true,summary_only=true,
    interval=true,capacity=true,report_filter=true,limit=true,refresh=true}
local sections={}
for _,k in ipairs(registry) do sections[k]=true end
local function number(n,min,max) return math.type(n)=='integer' and n>=min and n<=max end
local function signature(v,depth,b)
    b.n=b.n+1
    if b.n>128 or depth>6 then error('option limit') end
    local t=type(v)
    if t=='string' and #v<=128 then return string.format('%q',v) end
    if t=='number' and v==v and math.abs(v)<1e14 or t=='boolean' then return tostring(v) end
    assert(t=='table' and not getmetatable(v))
    local parts={}
    for k,x in pairs(v) do
        assert(type(k)=='string' or number(k,1,64))
        parts[#parts+1]=signature(k,depth+1,b)..'='..signature(x,depth+1,b)
    end
    table.sort(parts)
    return '{'..table.concat(parts,',')..'}'
end
function options(o)
    if o==nil then o={identity=true,time=true,population=true} end
    if type(o)~='table' or not pcall(signature,o,0,{n=0}) then return nil,'invalid_options' end
    for k,v in pairs(o) do
        if sections[k] then
            if type(v)~='boolean' then return nil,'invalid_options' end
        elseif not config[k] then return nil,'unknown_section' end
    end
    local keys={}
    for _,k in ipairs(registry) do if o[k] then keys[#keys+1]=k end end
    if #keys==0 and (o.production or o.consumption or o.deaths) then keys[1]='time' end
    if #keys==0 or o.map and type(o.area)~='table' then return nil,'missing_section' end
    for _,k in ipairs{'production','consumption','deaths','refresh','summary_only'} do
        if o[k]~=nil and type(o[k])~='boolean' then return nil,'invalid_options' end
    end
    if o.budget~=nil and not number(o.budget,1,128) or o.max_age~=nil and not number(o.max_age,0,1200)
        or o.interval~=nil and not number(o.interval,5,403200) or o.capacity~=nil and not number(o.capacity,1,64)
        or o.limit~=nil and not number(o.limit,1,2048) then return nil,'invalid_budget' end
    for _,k in ipairs{'filter','context','report_filter','view','area'} do
        if o[k]~=nil and type(o[k])~='table' then return nil,'invalid_options' end
    end
    local canonical=copy(o)
    canonical.refresh,canonical.max_age,canonical.interval,canonical.capacity,canonical.budget=nil,nil,nil,nil,nil
    return {keys=keys,opt=copy(o),key=signature(canonical,0,{n=0})}
end
function capabilities()
    return {sections=copy(registry),schema=1,max_revisions=8,max_rows=2048,max_nodes=65536,
        max_changes=256,max_budget=128,max_map_blocks=16,subscriptions=8,history_samples=64,
        page_size=128,sampled=true,native_path=false,native_subsystem_timings=false}
end
local function cost(v,remaining)
    if type(v)=='string' then return 1+#v//16 end
    if type(v)~='table' then return 1 end
    local n=1
    for _,x in pairs(v) do
        n=n+cost(x,remaining-n)
        if n>remaining then break end
    end
    return n
end
local function same(a,b,level)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do
        if k~='tick' or level>0 then
            if not same(v,b[k],level+1) then return false end
        end
    end
    for k in pairs(b) do if a[k]==nil and not (level==0 and k=='tick') then return false end end
    return true
end
local function fields(x,y)
    local out={}
    for k,v in pairs(x) do if k~='tick' and not same(v,y[k],1) then out[#out+1]=k end end
    for k in pairs(y) do if k~='tick' and x[k]==nil then out[#out+1]=k end end
    table.sort(out)
    return out
end
local function integrate(s,d,page)
    d.scanned=d.scanned+(page.scanned or #page.rows)
    local size=page.size or page.total_count
    if page.shifted or d.size and size~=d.size or d.last and page.previous~=d.last then
        d.consistent=false
        d.reason='source_changed'
    end
    d.size=size
    d.last=page.last
    if page.truncated or (page.skipped or 0)>0 or (page.unreadable or 0)>0 then
        d.consistent=false;d.reason=d.reason or 'partial_read'
    end
    if page.complete==false and not ((d.name=='orders' or d.name=='stockpiles') and page.partial) then d.unknown=true end
    if page.total and d.name=='inventory' then
        d.summary=d.summary or {}
        for _,v in ipairs{'total','available','unknown','unknown_stacks','excluded','stacks','concealed','skipped'} do
            d.summary[v]=(d.summary[v] or 0)+(page[v] or 0)
        end
        if not page.complete or (page.unknown or 0)>0 or (page.unknown_stacks or 0)>0 then d.unknown=true end
        if page.stale then d.stale=true;s.stale=true;d.unknown=true end
    end
    for _,row in ipairs(page.rows) do
        local id=row.id
        if id==nil or d.index[id] then d.consistent=false;d.reason='source_changed'
        else
            local size=cost(row,65536-s.nodes)
            if s.nodes+size>65536 or s.count>=(s.plan.opt.limit or 1024)
                or d.name=='map' and #d.rows>=16 then
                d.reason='row_limit';d.consistent=false;d.done=true
                break
            end
            if row.complete==false and d.name~='buildings' and d.name~='workshops' then d.unknown=true end
            d.index[id]=row
            d.rows[#d.rows+1]=row
            d.tags[id]=page.tags and page.tags[id]
            s.count=s.count+1
            s.nodes=s.nodes+size
        end
    end
    if not page.done and (not page.next_offset or page.next_offset<=d.offset or
        (d.name=='jobs' or d.name=='hauls') and page.next_offset>=4096) then
        d.reason='scan_limit';d.consistent=false;d.done=true
    end
    d.offset=page.next_offset or d.offset+(page.scanned or 0)
    d.done=d.done or page.done==true
end
local function summary(d)
    return {scanned=d.scanned,offset=d.offset,count=#d.rows,done=d.done,reason=d.reason,
        complete=d.done and d.consistent and not d.unknown,consistent=d.consistent,
        summary=copy(d.summary),tick=d.tick,stale=d.stale==true}
end
local function reservations_changed(s)
    return s.marker~=nil and s.marker.n~=s.stamp
end
local function expired(s,age,options)
    return s.stale==true or reservations_changed(s) or age<0 or age>(options.max_age or 0)
end
local function status(s,options)
    local age=clock.tick()-s.start
    local r={schema=1,revision=s.id,session=s.session,cursor=s.done and s.id or nil,
        tick=s.start,last_tick=s.last,collected_ms=s.collected_ms,age_ticks=age,
        stale=expired(s,age,options),done=s.done,complete=s.done,
        sampled=true,atomic=false,count=s.count,sections={}}
    for _,k in ipairs(s.plan.keys) do
        local d=s.data[k]
        r.sections[k]=d and summary(d) or {done=false,complete=false,count=0,scanned=0}
        if not r.sections[k].complete then r.complete=false end
    end
    return r
end
local function fetch(m,k,o,offset,budget,env)
    local row,err
    if k=='identity' then row,err=env.identity()
    elseif k=='time' then row=env.native().state()
    elseif k=='population' then row=env.native().counts()
    elseif k=='performance' then row=m:simulationMetrics()
    elseif k=='military' then return env.native().military()
    elseif k=='orders' or k=='stockpiles' then
        local h=hosts.info()
        if not hosts.accepts('fortress-lua',h,h.dfhack) then return nil,'unsupported_host' end
        industry=industry or reqscript(lib..'host-industry')
        return (k=='orders' and industry.order_page or industry.stockpile_page)(offset,budget,true)
    elseif lists[k] then
        local f=(k=='reports' or k=='announcements') and copy(o.report_filter or {}) or {}
        f.offset,f.limit,f.scan_budget=offset,budget,budget
        return m[lists[k]](m,f)
    elseif k=='map' then
        return m:mapBlocks(o.area,{view=o.view,offset=offset,limit=1})
    elseif k=='inventory' then
        local access=env.access()
        if o.summary_only then budget=math.min(budget,262144-offset) end
        local p,e=access.snapshot_page(m,offset,budget,{filter=o.filter,context=o.context},o.summary_only)
        if not p then return nil,e end
        if o.summary_only then
            p.rows={}
            if not p.done and p.next_offset>=262144 then p.done=true;p.truncated=true end
            return p
        end
        p.tags={}
        local host=env.native()
        for _,r in ipairs(p.rows) do p.tags[r.id]=host.item_tag(r.id) end
        return p
    else return env.native().page(m,k,offset,budget) end
    if not row then return nil,err end
    row.id=row.id or 0
    return {rows={row},done=true}
end
local function diff(a,b,options)
    local changes,uncertain={},{}
    local overflow=false
    local function add(section,kind,id,fields)
        if #changes>=256 then overflow=true;return end
        changes[#changes+1]={section=section,kind=kind,id=id,fields=fields}
    end
    for _,k in ipairs(b.plan.keys) do
        local old,new=a.data[k],b.data[k]
        if not old.consistent or not new.consistent then uncertain[#uncertain+1]=k end
        if k=='inventory' and b.plan.opt.summary_only and not same(old.summary,new.summary,0) then
            add(k,'summary_changed','summary')
        end
        for _,r in ipairs(new.rows) do
            local prior=old.index[r.id]
            if not prior then
                if old.consistent and new.consistent then add(k,'added',r.id) end
            elseif old.tags[r.id] and new.tags[r.id] and old.tags[r.id]~=new.tags[r.id]
                or prior.histfig_id~=r.histfig_id or prior.race~=r.race or prior.type~=r.type or prior.job~=r.job then
                add(k,'replaced',r.id)
            elseif not same(prior,r,0) then add(k,'changed',r.id,fields(prior,r)) end
        end
        if old.consistent and new.consistent then
            for _,r in ipairs(old.rows) do
                if not new.index[r.id] then add(k,'removed',r.id) end
            end
        end
    end
    local next_status=status(b,options)
    return {revision=b.id,cursor=b.id,previous=a.id,done=true,changes=overflow and {} or changes,
        resync=overflow or #uncertain>0,incomplete=uncertain,reason=overflow and 'change_limit' or
            #uncertain>0 and 'partial_scan' or nil,from_tick=a.start,to_tick=b.last,sampled=true,
        age_ticks=next_status.age_ticks,stale=next_status.stale,
        may_have_missed=true,complete=next_status.complete and not overflow and #uncertain==0}
end
local function stamp()
    local ok,n=pcall(clock.milliseconds)
    if ok then return n end
end
function new(env,session,meter)
    copy,clock,hosts=env.copy,env.clock,env.hosts
    local seq=0
    local records,queue,pending={},{},{}
    local service={}
    local function find(m,key)
        local r=records[key]
        if r and r.access[m] and clock.tick()>=r.last then return r end
    end
    local function detach(id)
        records[id]=nil
        for _,p in pairs(pending) do
            for k,v in pairs(p) do if k==id or v==id then p[k]=nil end end
        end
    end
    function service.release(m)
        pending[m]=nil
        for i=#queue,1,-1 do
            local r=records[queue[i]]
            r.access[m]=nil
            if not next(r.access) then detach(table.remove(queue,i)) end
        end
    end
    function service.invalidate()
        records,queue,pending={},{},{}
    end
    function service.size() return #queue end
    -- A pause toggle may change without advancing the world clock. Keep the
    -- previous revision readable but never reuse its old time as current.
    local function matches_pause(r)
        local d=r.data.time
        if not d then return true end
        local ok,state=pcall(env.native().state)
        return ok and state and d.rows[1] and state.paused==d.rows[1].paused
    end
    local function acquire(r,m,o,scan)
        local reader=r.access[m] or {tasks=0}
        reader.budget,reader.max_age=o.budget or 32,o.max_age or 0
        if scan then reader.tasks=reader.tasks+1 else reader.direct=true end
        r.access[m]=reader
    end
    local function start(m,plan,previous,scan)
        local t=clock.tick()
        local ttl=previous and 0 or plan.opt.max_age or 0
        if not plan.opt.refresh then
            for i=#queue,1,-1 do
                local r=records[queue[i]]
                if r.plan.key==plan.key and t>=r.last and t-r.start<=ttl and not r.stale
                    and (r.done or r.start==t) and (not previous or r.start>=previous.start)
                    and not reservations_changed(r) and matches_pause(r) then
                    meter.hits=meter.hits+1
                    acquire(r,m,plan.opt,scan)
                    return r,true
                end
            end
        end
        meter.misses=meter.misses+1
        seq=seq+1
        local id=session..'.'..seq
        local s={id=id,session=session,plan=plan,start=t,last=t,collected_ms=stamp(),
            data={},index=1,count=0,nodes=0,done=false,access={}}
        if plan.opt.inventory and env.item_marker then
            s.marker=env.item_marker()
            s.stamp=s.marker.n
        end
        acquire(s,m,plan.opt,scan)
        if #queue>=8 then detach(table.remove(queue,1));meter.evictions=meter.evictions+1 end
        records[id]=s
        queue[#queue+1]=id
        return s,false
    end
    local function step(m,s,budget)
        local t0=os.clock()
        local left=budget
        while left>0 and not s.done do
            local k=s.plan.keys[s.index]
            local d=s.data[k] or {name=k,index={},rows={},tags={},consistent=true,scanned=0,offset=0,done=false}
            s.data[k]=d
            local work=meter.sections[k] or {calls=0,scanned=0,ms=0,max_ms=0,skipped_links=0,
                histogram_ms={0,0,0,0,0,0}}
            meter.sections[k]=work
            if k=='jobs' or k=='hauls' then work.skipped_links=work.skipped_links+d.offset end
            local start=os.clock()
            -- A summary has neither detail rows nor tags. Keep its cost history
            -- local to this scan so a previous expensive detail query, or a
            -- client requesting one row, never throttles the next reader.
            local summary=k=='inventory' and s.plan.opt.summary_only
            local quota=math.min(left,summary and (d.quota or 16)
                or work.next_budget or (k=='inventory' and 16 or 128))
            local ok,page,reason=pcall(fetch,m,k,s.plan.opt,d.offset,quota,env)
            local n0=d.scanned
            if not ok or not page then
                d.reason=ok and reason or 'unsupported_host'
                d.consistent=false;d.done=true
            else
                integrate(s,d,page)
                if k=='map' then
                    local liquids=0
                    for _,block in ipairs(page.rows) do for _,tile in ipairs(block.tiles) do
                        if tile.visible and tile.depth>0 then liquids=liquids+1 end
                    end end
                    d.liquid=(d.liquid or 0)+liquids
                    meter.liquid=d.liquid
                    meter.observed_tick=clock.tick()
                elseif d.done and d.consistent and (k=='jobs' or k=='animals') then
                    meter[k]=#d.rows
                    meter.observed_tick=clock.tick()
                end
            end
            d.tick=clock.tick();s.last=d.tick
            local elapsed=(os.clock()-start)*1000
            local n=d.scanned-n0
            work.calls=work.calls+1
            work.scanned=work.scanned+n
            work.ms=work.ms+elapsed
            work.max_ms=math.max(work.max_ms,elapsed)
            -- Millisecond-resolution clocks can return 1.0000000002 for 1 ms.
            local t=elapsed-1e-6
            local bin=t<=1 and 1 or t<=2 and 2 or t<=4 and 3 or t<=8 and 4 or t<=16 and 5 or 6
            work.histogram_ms[bin]=work.histogram_ms[bin]+1
            if not d.done and summary then
                if t>2 then
                    d.quota=math.max(1,math.floor(quota*2/elapsed))
                elseif t<=1 and quota==(d.quota or 16) then
                    d.quota=math.min(128,quota+math.max(4,quota//2))
                end
            elseif not d.done and k~='map' then
                if elapsed>3 then work.next_budget=math.max(1,math.floor(quota*2/elapsed))
                elseif elapsed<=1 and quota==work.next_budget then work.next_budget=math.min(128,quota+4)
                elseif not work.next_budget and k=='inventory' then work.next_budget=16 end
            end
            if d.done then s.index=s.index+1 end
            s.done=s.index>#s.plan.keys
            meter.scanned=meter.scanned+n
            left=left-math.max(1,n)
            if not d.done or (os.clock()-t0)*1000>=3 then break end
        end
        meter.steps=meter.steps+1
    end
    local function result(s,cached,reader)
        local r=status(s,reader)
        r.cached=cached
        r.modules={}
        for _,k in ipairs(s.plan.keys) do
            local d=s.data[k]
            if d then
                if scalar[k] then r.modules[k]=copy(d.rows[1])
                else
                    local data=summary(d)
                    data.rows={}
                    for i=1,math.min(#d.rows,64) do data.rows[i]=copy(d.rows[i]) end
                    data.more=#d.rows>#data.rows
                    r.modules[k]=data
                end
            end
        end
        return r
    end
    function service.createSnapshot(m,o)
        local plan,err=options(o)
        if not plan then return nil,err end
        local s,cached=start(m,plan)
        if not cached then step(m,s,plan.opt.budget or 32) end
        return result(s,cached,s.access[m])
    end
    service.fortressSnapshot=service.createSnapshot
    function service.snapshotStatus(m,key)
        local s=find(m,key)
        if not s then return nil,'resync_required' end
        return status(s,s.access[m])
    end
    function service.snapshotPage(m,key,k,offset,limit)
        local s=find(m,key)
        if not s then return nil,'resync_required' end
        if offset==nil then offset=0 end
        if limit==nil then limit=64 end
        local d=s.data[k]
        if not d then return nil,'section_unavailable' end
        if not number(offset,0,#d.rows) or not number(limit,1,128) then return nil,'invalid_page' end
        local rows={}
        for i=offset+1,math.min(#d.rows,offset+limit) do rows[#rows+1]=copy(d.rows[i]) end
        return {revision=key,rows=rows,next_offset=offset+#rows,done=d.done and offset+#rows==#d.rows,
            section=summary(d),stale=expired(s,clock.tick()-s.start,s.access[m])}
    end
    function service.continueSnapshot(m,key,budget)
        local s=find(m,key)
        if not s then return nil,'resync_required' end
        if budget==nil then budget=s.access[m].budget end
        if not number(budget,1,128) then return nil,'invalid_budget' end
        if not s.done then step(m,s,budget) end
        return status(s,s.access[m])
    end
    function service.cancelSnapshot(m,key)
        local s=find(m,key)
        if not s then return false end
        s.access[m]=nil
        if pending[m] then pending[m][key]=nil end
        if not next(s.access) then
            for i,id in ipairs(queue) do if id==key then table.remove(queue,i);break end end
            detach(key)
        end
        return true
    end
    -- Task ownership survives same-key replacement in the scheduler. A
    -- cancelled task relinquishes only its own claim on a shared scan.
    function service.beginScan(m,plan)
        local s,cached=start(m,plan,nil,true)
        if not cached then step(m,s,plan.opt.budget or 32) end
        return s.id,s.access[m]
    end
    function service.advanceScan(m,key,reader,options)
        local s=find(m,key)
        if not s or s.access[m]~=reader then return nil,'resync_required' end
        if not s.done then step(m,s,options.budget or 32) end
        if not s.done then return false end
        return status(s,options)
    end
    function service.finishScan(m,key,reader,completed)
        local s=find(m,key)
        if not s or s.access[m]~=reader then return end
        reader.tasks=reader.tasks-1
        if completed then reader.direct=true end
        if reader.tasks==0 and not reader.direct then service.cancelSnapshot(m,key) end
    end
    function service.getChanges(m,key,opt)
        local a=find(m,key)
        if not a then return nil,'resync_required' end
        if not a.done then return nil,'snapshot_pending' end
        if opt==nil then opt={} end
        if type(opt)~='table' or getmetatable(opt) or opt.budget~=nil and not number(opt.budget,1,128) then
            return nil,'invalid_budget'
        end
        if opt.refresh~=nil and type(opt.refresh)~='boolean' then return nil,'invalid_options' end
        local reader=a.access[m]
        local p=pending[m] or {}
        pending[m]=p
        local b=find(m,p[key])
        if not b then
            local plan=copy(a.plan)
            plan.opt.refresh=opt.refresh==true
            plan.opt.budget,plan.opt.max_age=reader.budget,reader.max_age
            local cached
            b,cached=start(m,plan,a)
            if not find(m,key) then
                if not cached then service.cancelSnapshot(m,b.id) end
                return nil,'resync_required'
            end
            p[key]=b.id
        end
        if not b.done then step(m,b,opt.budget or reader.budget) end
        if b.done then
            p[key]=nil
            local r=diff(a,b,reader)
            meter.changes=meter.changes+#r.changes
            return r
        end
        return {done=false,cursor=key,revision=b.id,previous=key}
    end
    return service
end
