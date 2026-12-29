--@ module=true
-- One reader per map. Callbacks never receive raw host objects or the shared cache.
local lib='internal/anvilweave/'
-- Reuse the runtime's existing adapter bindings. No game objects are held.
local clock,site,hosts,copy
local snapshots
local modules={
    inventoryChanges='inventory',cancelInventoryChanges='inventory',
    watchInventory='inventory',unwatchInventory='inventory',
    itemAvailability='access',availableItems='access',countAvailableItems='access',itemBlockers='access',
    inventorySummary='access',inventoryPage='access',connectivity='access',canReach='access',
    canAccessItem='access',canAccessBuilding='access',pathDistance='access',pathEstimate='access',
    regionConnectivity='access',
    jobRequirements='industry',jobBlockers='industry',jobDependencies='industry',jobCandidates='industry',
    jobProgress='industry',jobDiagnosis='industry',stockpiles='industry',stockpileInfo='industry',
    stockpileSettings='industry',stockpileLinks='industry',stockpileCapacity='industry',workshopInputs='industry',
    workshopOutputs='industry',workshopSupply='industry',supplyGraph='industry',workOrders='industry',
    workOrderInfo='industry',workOrderConditions='industry',workOrderDependencies='industry',workOrderJobs='industry',
    workOrderStatus='industry',unitLabors='industry',workDetails='industry',unitWorkDetails='industry',
    unitJobEligibility='industry',availableWorkers='industry',workerRestrictions='industry',
    unitEmotions='people',unitThoughts='people',unitMemories='people',unitStressFactors='people',
    unitNeedStatus='people',burrows='people',burrowInfo='people',unitBurrows='people',
    unitRestrictions='people',zones='people',zoneInfo='people',roomInfo='people',
    locations='people',trafficInfo='people',announcements='people',gameReports='people',
    combatReports='people',unitHealth='people',unitWounds='people',unitBodyParts='people',
    unitMedicalNeeds='people',medicalJobs='people',hospitalStatus='people',
    mapBlock='map',mapBlocks='map',mapLayers='map',
    haulInfo='logistics',haulHistory='logistics',itemMovementHistory='logistics',stockpileFlows='logistics',
    logisticsSummary='logistics',
    actionCapabilities='control',enableActions='control',previewAction='control',validateAction='control',
    executeAction='control',actionStatus='control',planWorkOrder='control',workOrderReceipt='control',
}
local function safe(fn,...)
    local ok,r=pcall(fn,...)
    if ok then return r end
end
local function token(k)
    return type(k)=='string' and #k<=64 and k:match('^[%w_.%-]+$')
end
local function get_session()
    session_counter=(rawget(_ENV,'session_counter') or 0)+1
    return ('sim1.%s.%s.%s.%s'):format(safe(site.id) or 'map',safe(os.time) or 0,
        safe(clock.milliseconds) or 0,session_counter)
end
local function initial()
    return {steps=0,hits=0,misses=0,evictions=0,scanned=0,changes=0,subscriptions=0,calls={},sections={},callbacks=0}
end
function new(env)
    clock,site,hosts,copy=env.clock,env.site,env.hosts,env.copy
    local resolve=env.inventory_module or reqscript
    local source
    local function native(frame)
        if not source then
            local reader=resolve(lib..'host-simulation',frame)
            if not reader then return reader end
            if reader.bind then reader.bind(env) end
            source=reader
        end
        return source
    end
    env.native=native
    local service={}
    local meter=initial()
    local session=get_session()
    local store
    local function windows(frame,start)
        if not store then
            snapshots=snapshots or resolve(lib..'sim-snapshot',frame,start)
            if not snapshots then return snapshots end
            store=assert(snapshots.new(env,session,meter))
        end
        return store
    end
    local readers,subscriptions={},{}
    local controllers
    local function data(name,frame,start)
        if name=='control' then
            controllers=controllers or reqscript(lib..'sim-control').new()
            return controllers
        end
        if not readers[name] then
            local reader=resolve(lib..'sim-'..name,frame,start)
            if not reader then return reader end
            if name=='inventory' then reader=assert(reader.new(env,session,meter))
            elseif (name=='access' or name=='map') and reader.bind then reader.bind(env) end
            readers[name]=reader
        end
        return readers[name]
    end
    env.access=function() return data('access') end
    function service.prepareInventory(mode,stage,frame,start)
        if stage==2 then
            if mode=='changes' then return data('inventory',frame,start) end
            return windows(frame,start)
        end
        if stage==3 then return data('access',frame) end
        return native(frame)
    end
    local function measure(name,fn,...)
        local before=os.clock()
        local ok,r,err,progress=pcall(fn,...)
        local elapsed=(os.clock()-before)*1000
        local row=meter.calls[name] or {count=0,ms=0,max_ms=0,errors=0}
        row.count=row.count+1
        row.ms=row.ms+elapsed
        row.max_ms=math.max(row.max_ms,elapsed)
        local checking=ok and name=='workOrderReceipt' and err=='journal_checking'
        if not ok or (r==nil and not checking) then row.errors=row.errors+1 end
        meter.calls[name]=row
        if not ok then return nil,'unsupported_host' end
        if checking then return nil,err,progress end
        return r,err
    end
    local api={}
    function api.fortressCapabilities()
        windows()
        local r=snapshots.capabilities()
        r.inventory_changes=true
        r.inventory_watch=true
        r.inventory_local_updates=true
        r.session=session
        r.api=1
        r.host=hosts.info()
        r.client_transport=false
        local h=r.host
        r.native_readers=hosts.accepts('fortress-lua',h,h.dfhack)==true
        r.local_only=true
        r.native_writes=false
        r.metrics={simulation=not not safe(native().rates),performance=true,scans=true,cache=true}
        return r
    end
    function api.observerCapabilities()
        return {schema=1,enabled=false,mode='local_pull_adapter',network=false,read_only=true,
            action_access=false,arbitrary_code=false,snapshot=true,delta=true,session=session}
    end
    function api.fortressSummary()
        local r=safe(native().counts) or {}
        r.identity=safe(env.identity)
        r.session=session
        r.time=safe(source.state)
        r.complete=r.identity~=nil and r.time~=nil and r.active_units~=nil
        return r
    end
    function api.simulationMetrics()
        local r=safe(native().rates) or {source='unknown'}
        r.tick=clock.tick()
        r.lua_kib=collectgarbage('count')
        r.native_module_timing='unavailable'
        return r
    end
    function api.worldLoadMetrics()
        local r=api.fortressSummary()
        r.liquid_tiles_observed=meter.liquid
        r.jobs_observed=meter.jobs
        r.animals_observed=meter.animals
        r.observation_tick=meter.observed_tick
        return r
    end
    function api.cacheMetrics()
        local n=meter.hits+meter.misses
        return {hits=meter.hits,misses=meter.misses,hit_rate=n>0 and meter.hits/n or nil,
            evictions=meter.evictions,revisions=store and store.size() or 0,capacity=8}
    end
    function api.scanMetrics()
        return {inventory=readers.inventory and copy(readers.inventory.metrics()) or nil,
            session=session,calls=copy(meter.calls),by_section=copy(meter.sections),scanned=meter.scanned,steps=meter.steps,
            changes=meter.changes,subscriptions=meter.subscriptions,callbacks=meter.callbacks,
            clock='os.clock',inclusive=true}
    end
    function api.performanceSnapshot()
        return {simulation=api.simulationMetrics(),load=api.worldLoadMetrics(),cache=api.cacheMetrics(),
            scans=api.scanMetrics(),aw=safe(env.performance,'*'),dispatch=safe(env.dispatch),
            scheduler=safe(env.workload)}
    end
    function api.mapChanges(m,cursor,o)
        local status,err=windows().snapshotStatus(m,cursor)
        if not status then return nil,err end
        if not status.sections.map then return nil,'wrong_cursor' end
        return store.getChanges(m,cursor,o)
    end
    function api.scanSnapshot(m,key,o,callback)
        if not token(key) or not key:match('^[%w_]') or type(callback)~='function' then
            return nil,'invalid_subscription'
        end
        windows()
        local plan,err=snapshots.options(o)
        if not plan then return nil,err end
        local revision,reader=store.beginScan(m,plan)
        local finished=false
        local function finish(completed)
            if finished then return end
            finished=true
            store.finishScan(m,revision,reader,completed)
        end
        local function step()
            local state,e=store.advanceScan(m,revision,reader,plan.opt)
            if state==false then return true end
            finish(state~=nil)
            callback(state,e)
            return false
        end
        local ok=pcall(env.scheduler.add,env.scheduler,m,key,step,finish)
        if not ok then finish();return nil,'queue_full' end
        return revision
    end
    local function stop(m,key,expected)
        local owner=subscriptions[m]
        local sub=owner and owner[key]
        if not sub or expected and expected~=sub then return false end
        owner[key]=nil
        if not next(owner) then subscriptions[m]=nil end
        meter.subscriptions=meter.subscriptions-1
        if sub.handle then clock.cancel(sub.handle) end
        for event in pairs(sub.bound or {}) do pcall(m.off,m,event,sub.listener) end
        env.scheduler:cancel(m,'@sim/'..key)
        return true
    end
    local function deliver(sub,value)
        meter.callbacks=meter.callbacks+1
        return env.invoke(sub,value)
    end
    local function report(m,s)
        local r,err=m[s.kind](m,s.options.report_filter)
        if not r then return nil,err end
        local rows,seen={},{}
        local overlap=false
        for _,row in ipairs(r.rows) do
            local count=row.repeat_count or 0
            local signature=table.concat({row.year or -1,row.tick or -1,row.type or '?',row.text or ''},'/')
            local prior=s.seen and s.seen[row.id]
            if prior~=nil then overlap=true end
            seen[row.id]={count=count,signature=signature}
            if s.seen and (not prior or prior.count~=count or prior.signature~=signature) then
                row.repeated=prior~=nil and prior.count~=count
                row.replaced=prior~=nil and prior.signature~=signature
                rows[#rows+1]=row
            end
        end
        local gap=not overlap and s.seen and next(s.seen)~=nil
        s.seen=seen
        local matched=#rows
        for i=matched,1,-1 do
            if not subscriptions[m] or subscriptions[m][s.key]~=s then return true end
            local event=rows[i]
            event.may_have_missed=not r.done or gap or not r.complete
            if not deliver(s,event) then return nil,'callback_failed' end
        end
        return true
    end
    local function history(m,s,r)
        local row={session=session,revision=r.revision,tick=r.tick,complete=r.complete,sections=r.sections,
            age_ticks=r.age_ticks,stale=r.stale}
        for k,section in pairs(row.sections) do
            if section.count>0 and (k=='performance' or k=='population' or k=='time') then
                local p=store.snapshotPage(m,r.revision,k,0,1)
                if p then section.value=p.rows[1] end
            end
        end
        row.events,row.dropped_events=s.events,s.lost
        s.events,s.lost={},0
        for _,k in ipairs{'reports','announcements','mood','jobs'} do
            if r.sections[k] then
                local page=store.snapshotPage(m,r.revision,k,0,16)
                if page then
                    if not page.done then row.events_truncated=true end
                    for _,v in ipairs(page.rows) do
                        if #row.events<32 then
                            row.events[#row.events+1]={source=k,id=v.id,category=v.category,
                                type=v.type or v.job,year=v.year,tick=v.tick,repeat_count=v.repeat_count,
                                state=v.state,stress=type(v.stress)=='number' and v.stress or nil}
                        else row.events_truncated=true end
                    end
                end
            end
        end
        if s.options.hauls then row.logistics=safe(m.logisticsSummary,m) end
        if #s.rows==s.capacity then table.remove(s.rows,1);s.dropped=s.dropped+1 end
        s.rows[#s.rows+1]=row
    end
    local function subscribe(m,key,opt,fn,kind)
        if not token(key) or type(fn)~='function' then return nil,'invalid_subscription' end
        windows()
        local plan,err=snapshots.options(opt)
        if not plan then return nil,err end
        local name=kind..'/'..key
        local owner=subscriptions[m] or {}
        if owner[name] then return nil,'duplicate_subscription' end
        local count=0
        for _ in pairs(owner) do count=count+1 end
        if count>=8 or meter.subscriptions>=32 then return nil,'subscription_limit' end
        local s={owner=m,fn=fn,label='simulation/'..name,key=name,kind=kind,options=plan.opt,
            rows={},dropped=0,capacity=plan.opt.capacity or 16,events={},lost=0,bound={}}
        local interval=plan.opt.interval or 100
        local function active() return subscriptions[m] and subscriptions[m][name]==s end
        local arm
        local function collect()
            if not active() then return false end
            if kind=='announcements' or kind=='gameReports' then
                if not report(m,s) then stop(m,name,s);return false end
            elseif not s.cursor or kind=='history' then
                local r,e
                if s.pending then r,e=store.continueSnapshot(m,s.pending)
                else r,e=store.createSnapshot(m,s.options) end
                if r and not r.done then s.pending=r.revision;return true end
                s.pending=nil
                if kind=='history' then
                    if r then history(m,s,r) else s.dropped=s.dropped+1 end
                else
                    if r then
                        s.cursor,s.sent,s.sent_tick=r.revision,r.revision,r.tick
                        s.complete,s.stale=r.complete,r.stale
                    end
                    if not deliver(s,{baseline=true,resync=true,reason=e or 'initial',cursor=s.cursor,
                        revision=s.cursor,age_ticks=r and r.age_ticks,stale=r and r.stale,
                        complete=r and r.complete or false}) then stop(m,name,s);return false end
                end
            else
                local r,e=store.getChanges(m,s.cursor,{budget=s.options.budget})
                if r and not r.done then return true end
                s.cursor=r and r.cursor
                if not r or r.resync or #r.changes>0 or r.complete~=s.complete or r.stale~=s.stale then
                    -- Quiet samples advance the private comparison window,
                    -- never the cursor last delivered to this subscriber.
                    if r then
                        r.previous,r.from_tick=s.sent,s.sent_tick
                        s.sent,s.sent_tick,s.complete,s.stale=r.cursor,clock.tick()-r.age_ticks,r.complete,r.stale
                    end
                    if not deliver(s,r or {previous=s.sent,resync=true,reason=e}) then stop(m,name,s);return false end
                end
            end
            if active() then arm() end
            return false
        end
        local function run()
            if not active() then return end
            s.handle=nil
            local ok=pcall(env.scheduler.add,env.scheduler,m,'@sim/'..name,function()
                local good,more=pcall(collect)
                if not good then stop(m,name,s);error(more,0) end
                return more
            end)
            if not ok then stop(m,name) end
        end
        arm=function()
            local ok,h=pcall(clock.after,interval,'ticks',run)
            if ok and h then s.handle=h else stop(m,name) end
        end
        owner[name]=s;subscriptions[m]=owner
        meter.subscriptions=meter.subscriptions+1
        if kind=='history' then
            s.listener='aw_history_'..key
            local function attach(event)
                assert(not m:isListening(event,s.listener))
                local function capture(v)
                    if not active() then return end
                    if #s.events>=16 then s.lost=s.lost+1;return end
                    local e={source=event,tick=clock.tick()}
                    if type(v)=='number' then e.id=v
                    elseif type(v)=='table' then
                        for _,k in ipairs{'id','unit_id','item_id','building_id','job_id','amount','outcome'} do
                            if type(v[k])=='number' or type(v[k])=='string' then e[k]=v[k] end
                        end
                    end
                    s.events[#s.events+1]=e
                end
                if event=='job.ended' then m:onJob(event,s.listener,{hauling=true},capture)
                elseif event=='production.completed' then m:onProduction(s.listener,{},capture)
                elseif event=='item.consumed' then m:onItem(event,s.listener,{},capture)
                else m:on(event,s.listener,capture) end
                s.bound[event]=true
            end
            for field,event in pairs{hauls='job.ended',production='production.completed',
                    consumption='item.consumed',deaths='unit.death'} do
                if s.options[field] and not pcall(attach,event) then
                    stop(m,name);return nil,'event_unavailable'
                end
            end
        end
        if kind=='announcements' or kind=='gameReports' then
            local ok,e=report(m,s)
            if not ok then stop(m,name);return nil,e end
            arm()
        else run() end
        if not active() then return nil,'queue_full' end
        return true
    end
    function api.subscribeChanges(m,key,o,fn) return subscribe(m,key,o,fn,'changes') end
    function api.unsubscribeChanges(m,key) return token(key) and stop(m,'changes/'..key) or false end
    function api.watchMapBlocks(m,key,area,fn) return subscribe(m,key,{map=true,area=area},fn,'map') end
    function api.unwatchMapBlocks(m,key) return token(key) and stop(m,'map/'..key) or false end
    for method,kind in pairs{Announcement='announcements',GameReport='gameReports'} do
        api['on'..method]=function(m,key,f,fn)
            if type(f)=='function' and fn==nil then f,fn=nil,f end
            return subscribe(m,key,{[kind=='gameReports' and 'reports' or kind]=true,report_filter=f},fn,kind)
        end
        api['off'..method]=function(m,key) return token(key) and stop(m,kind..'/'..key) or false end
    end
    function api.subscribeHistory(m,key,o)
        return subscribe(m,key,o,function()end,'history')
    end
    function api.unsubscribeHistory(m,key) return token(key) and stop(m,'history/'..key) or false end
    function api.exportHistory(m,key,offset,limit)
        local s=token(key) and subscriptions[m] and subscriptions[m]['history/'..key]
        if not s then return nil,'history_not_found' end
        offset,limit=offset or 0,limit or 16
        if math.type(offset)~='integer' or offset<0 or offset>#s.rows or math.type(limit)~='integer'
            or limit<1 or limit>64 then return nil,'invalid_page' end
        local r={session=session,rows={},dropped=s.dropped,capacity=s.capacity}
        for i=offset+1,math.min(#s.rows,offset+limit) do r.rows[#r.rows+1]=copy(s.rows[i]) end
        r.next_offset=offset+#r.rows
        r.done=r.next_offset==#s.rows
        return r
    end
    function service:call(m,k,...)
        local mod=modules[k]
        if mod then
            local reader=data(mod)
            return measure(k,reader[k],m,...)
        end
        return measure(k,api[k] or windows()[k],m,...)
    end
    function service:release(m)
        while subscriptions[m] do stop(m,next(subscriptions[m])) end
        if store then store.release(m) end
        if readers.inventory then readers.inventory.release(m) end
        if controllers then controllers.release(m) end
        if readers.people then readers.people.release(m) end
    end
    function service:invalidate()
        if store then store.invalidate() end
        if readers.inventory then readers.inventory.invalidate() end
    end
    function service:reset()
        if readers.inventory then readers.inventory.shutdown() end
        while next(subscriptions) do self:release(next(subscriptions)) end
        if readers.people then readers.people.reset() end
        self:invalidate()
    end
    return service
end
