-- Read-only crop and vegetation observations. Only plain values survive a read.
--@ module=true
local host_items=reqscript('internal/anvilweave/host-items')
local host_buildings=reqscript('internal/anvilweave/host-buildings')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')
local copy=reqscript('internal/anvilweave/queries').copySnapshot
local terrain=reqscript('internal/anvilweave/terrain')
local period=25
local seasons={'spring','summer','autumn','winter'}
events={['crop.sown']=true,['crop.growth']=true,['crop.mature']=true,
    ['crop.harvested']=true,['crop.removed']=true,['farm.changed']=true}
local function tick() return host_time.tick() end
local function pos(p) return {x=p.x,y=p.y,z=p.z} end
local function key(p) return (p.z*32768+p.y)*32768+p.x end
local function raw(index)
    local all=df.global.world.raws.plants.all
    if index>=0 and index<#all then return all[index] end
end
local function season() return seasons[df.global.cur_season+1] end
local function species_name(s)
    assert(type(s)=='string' and s:find('%S'),'expected a plant raw ID')
end
local function id(n)
    assert(math.type(n)=='integer' and n>=0 and n<=2147483647,'expected a nonnegative ID')
end

-- A planted seed becomes a new PLANT item at maturity. Incoming seeds
-- can already be listed in contained_items while still being carried.
local function crop(b,item)
    if not host_items.live(item) or not item.flags.in_building then return end
    local kind=host_items.kind(item)
    local seed=kind==df.item_type.SEEDS
    if not seed and kind~=df.item_type.PLANT then return end
    local r=raw(item.mat_index)
    if not r then return end
    local n,d=seed and item.grow_counter or r.growdur,r.growdur
    local stage=n>=d and 'mature' or n>0 and 'growing' or 'sown'
    return {id=item.id,seed_id=seed and item.id or nil,form=seed and 'seed' or 'plant',
        plot_id=b.id,species=r.id,pos=pos(item.pos),counter=n,
        duration=d,stage=stage,progress=d>0 and math.min(1,math.max(0,n/d)) or 1}
end

local function plot(b)
    local s={id=b.id,pos={x=b.centerx,y=b.centery,z=b.z},crops={},counts={},
        complete=host_buildings.complete(b),fertilization=b.current_fertilization,
        max_fertilization=b.max_fertilization,plan={},mature=0}
    for i,name in ipairs(seasons) do
        local r=raw(b.plant_id[i-1])
        if r then s.plan[name]=r.id end
    end
    s.selected=s.plan[season()]
    local seen={}
    for _,ref in ipairs(b.contained_items) do
        local c=crop(b,ref.item)
        if c and not seen[c.id] then
            seen[c.id]=true
            s.crops[#s.crops+1]=c
            s.counts[c.species]=(s.counts[c.species] or 0)+1
            if c.stage=='mature' then s.mature=s.mature+1 end
        end
    end
    table.sort(s.crops,function(a,b) return a.id<b.id end)
    return s
end
local function plan_changed(a,b)
    if a.complete~=b.complete or a.selected~=b.selected or a.fertilization~=b.fertilization
            or a.max_fertilization~=b.max_fertilization then return true end
    for _,name in ipairs(seasons) do if a.plan[name]~=b.plan[name] then return true end end
    return false
end
-- A tile can hold multiple seeds. Only carry a seed ID across a unique
-- one-to-one replacement of the same species in the same plot and tile.
local function link_seeds(old,now)
    local matches,used={},{}
    local function unique(set,c)
        local k=c.plot_id..'/'..key(c.pos)..'/'..c.species
        if set[k]==nil then set[k]=c else set[k]=false end
    end
    for i,c in pairs(old.crops) do
        if c.form=='seed' and not now.crops[i] then unique(matches,c) end
    end
    for i,c in pairs(now.crops) do
        if c.form=='plant' then
            if old.crops[i] then c.seed_id=old.crops[i].seed_id else unique(used,c) end
        end
    end
    for k,c in pairs(used) do
        if c and matches[k] then
            c.seed_id=matches[k].id
            now.converted[c.seed_id]=true
        end
    end
end
local function index(old)
    local result={tick=tick(),season=season(),farms={},plots={},crops={},total=0,mature=0}
    for _,b in ipairs(host_buildings.farms()) do
        local s=plot(b)
        result.farms[#result.farms+1]=s
        result.plots[s.id]=s
        result.mature=result.mature+s.mature
        result.total=result.total+#s.crops
        for _,c in ipairs(s.crops) do result.crops[c.id]=c end
    end
    result.converted={}
    if old then link_seeds(old,result) end
    table.sort(result.farms,function(a,b) return a.id<b.id end)
    return result
end

local function options(opts)
    if opts==nil then return {} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected a filter table')
    return opts
end
local function crop_filter(spec,plot_only)
    local f={}
    for k,v in pairs(options(spec)) do
        if k=='plot_id' or not plot_only and (k=='id' or k=='seed_id') then id(v)
        elseif not plot_only and k=='species' then species_name(v)
        elseif not plot_only and k=='stage' then
            assert(v=='sown' or v=='growing' or v=='mature','invalid crop stage')
        else error('unknown farm filter '..tostring(k)) end
        f[k]=v
    end
    return function(c)
        return (not f.plot_id or f.plot_id==(plot_only and c.id or c.plot_id))
            and (not f.id or f.id==c.id) and (not f.species or f.species==c.species)
            and (not f.seed_id or f.seed_id==c.seed_id)
            and (not f.stage or f.stage==c.stage)
    end
end
function filter(event,spec)
    assert(events[event],'expected a crop or farm event')
    local match=crop_filter(spec,event=='farm.changed')
    return function(e) return match(e.current or e.previous) end
end

local function muddy(p)
    local b=host_api.tile_block(p.x,p.y,p.z)
    if not b then return false end
    for _,e in ipairs(b.block_events) do
        if e:getType()==df.block_square_event_type.material_spatter
                and e.mat_type==df.builtin_mats.MUD and e.mat_state==df.matter_state.Solid
                and e.amount[p.x%16][p.y%16]>0 then return true end
    end
    return false
end
local dirt={SOIL=true,GRASS_LIGHT=true,GRASS_DARK=true,GRASS_DEAD=true,GRASS_DRY=true}
local function wild(x,y,z)
    local p=host_api.plant_at(x,y,z)
    -- The same tree can be returned for branches on nearby tiles.
    if not p or p.pos.x~=x or p.pos.y~=y or p.pos.z~=z then return false end
    local r=raw(p.material)
    if not r then return nil end
    local tree=r.flags.TREE
    local dead=p.damage_flags.dead
    local body=tree and p.tree_info
    return {pos=pos(p.pos),tick=tick(),species=r.id,name=r.name,kind=tree and 'tree' or 'shrub',
        stage=dead and 'dead' or tree and (body and 'tree' or 'sapling') or 'shrub',
        counter=p.grow_counter,height=body and body.body_height or 0,dead=dead}
end
local plant_changes={appeared=true,removed=true,grown=true,matured=true,died=true,felled=true}
local function wild_filter(spec,watch)
    local f={}
    for k,v in pairs(options(spec)) do
        if k=='species' then species_name(v)
        elseif k=='kind' then assert(v=='tree' or v=='shrub','invalid plant kind')
        elseif k=='changes' and watch then
            assert(type(v)=='table' and not getmetatable(v) and #v>0,'expected plant changes')
            local n=0
            f.changes={}
            for i,name in pairs(v) do
                assert(math.type(i)=='integer' and i>=1 and i<=#v and plant_changes[name],
                    'invalid plant change')
                f.changes[name]=true
                n=n+1
            end
            assert(n==#v,'expected a dense list of plant changes')
        else error('unknown plant filter '..tostring(k)) end
        if k~='changes' then f[k]=v end
    end
    return function(p,changes)
        if f.kind and p.kind~=f.kind or f.species and p.species~=f.species then return false end
        if not f.changes then return true end
        for name in pairs(changes) do if f.changes[name] then return true end end
        return false
    end
end

function new(ready,batch_for,dispatch,invoke,land)
    local monitor={}
    local view,prior,ticket,passes,by_species
    local cuts,harvests,pending
    local function read()
        if not view or view.tick~=tick() then view=index(prior) end
        return view
    end
    function monitor:invalidate() view=nil end
    function monitor:farms() return copy(read().farms) end
    function monitor:farm(target)
        local b=reqscript('internal/anvilweave/buildings').building(target)
        if b and host_buildings.kind(b)==df.building_type.FarmPlot then return copy(read().plots[b.id]) end
    end
    function monitor:crops(filter)
        local match=crop_filter(filter)
        local rows={}
        for _,s in ipairs(read().farms) do
            for _,c in ipairs(s.crops) do if match(c) then rows[#rows+1]=copy(c) end end
        end
        return rows
    end
    function monitor:species(name)
        species_name(name)
        if not by_species then
            by_species={}
            for i,r in ipairs(df.global.world.raws.plants.all) do by_species[r.id]=i end
        end
        local index=by_species[name]
        if not index then return nil end
        local r=raw(index)
        local s={species=r.id,name=r.name,tree=r.flags.TREE,seed=r.flags.SEED,duration=r.growdur,
            underground_min=r.underground_depth_min,underground_max=r.underground_depth_max,
            season=season(),seasons={}}
        for _,k in ipairs(seasons) do s.seasons[k]=r.flags[k:upper()] end
        -- Match DFHack autofarm's units for the season clock and growdur.
        local remaining=df.global.cur_season_tick+s.duration*10
        local offset=df.global.cur_season
        s.season_ok=s.seed and not s.tree and s.seasons[s.season]
        s.window_ok=s.season_ok
        while s.window_ok and remaining>=10080 do
            offset=(offset+1)%4
            s.window_ok=s.seasons[seasons[offset+1]]
            remaining=remaining-10080
        end
        return s
    end
    function monitor:planting(p,name)
        local info=assert(self:species(name),'unknown plant raw ID')
        local t=land:tile(p)
        if not t or not t.visible then return nil end
        local soil,mud=not not dirt[t.material],muddy(t.pos)
        local depth_ok=t.subterranean and info.underground_max>0
            or not t.subterranean and info.underground_min==0
        local floor=t.shape=='FLOOR' or t.shape=='BOULDER' or t.shape=='PEBBLES'
        return {tile=t,plant=info,soil=soil,mud=mud,depth_ok=depth_ok,
            candidate=info.window_ok and depth_ok and floor and (soil or mud) and t.depth==0}
    end
    function monitor:at(p)
        local t=land:tile(p)
        if t and t.visible then return wild(t.pos.x,t.pos.y,t.pos.z) or nil end
    end
    function monitor:plants(area,spec)
        local match=wild_filter(spec)
        local result={}
        for _,t in ipairs(land:tiles(area,{visible=true})) do
            local p=wild(t.pos.x,t.pos.y,t.pos.z)
            if p and match(p) then result[#result+1]=p end
        end
        return result
    end
    function monitor:watch(area,opts)
        local w=terrain.watch(area)
        w.id,w.plants,w.match='plant/'..w.id,self,wild_filter(opts,true)
        w.water_at=nil
        return w
    end
    function monitor.counts()
        return {trees=0,saplings=0,shrubs=0,dead=0,hidden=0,unavailable=0,species={}}
    end
    function monitor:sample(c,raw,x,y,z)
        if not raw then c.unavailable=c.unavailable+1;return nil end
        if raw=='' then c.hidden=c.hidden+1;return nil end
        local p=wild(x,y,z)
        if p then
            local field=p.dead and 'dead' or p.stage..'s'
            c[field]=c[field]+1
            c.species[p.species]=(c.species[p.species] or 0)+1
        end
        return p
    end
    -- Only copied scalar evidence from the native completion, never item references.
    function monitor:completed(j)
        if not j or not j.job_type then return end
        local kind=df.job_type[j.job_type]
        if kind=='HarvestPlants' and prior then
            harvests[key(j.pos)]={id=j.id,tick=tick()}
        elseif kind=='FellTree' and #batch_for('plant.change')>0 then
            cuts[#cuts+1]={id=j.id,tick=tick(),key=key(j.pos)}
            if #cuts>512 then table.remove(cuts,1) end
        end
    end
    function monitor:clearCuts() cuts={} end
    local function plant_event(g,a,b,changes,out)
        local p=b or a
        local receipt
        if changes.removed and a.stage=='tree' then
            local k=key(a.pos)
            for i=#cuts,1,-1 do
                local r=cuts[i]
                if r.tick<a.tick then break end
                if r.key==k then receipt=r;changes.felled=true;break end
            end
        end
        for _,entry in ipairs(g.entries) do
            local w=entry.selection
            if g.reads-w.since>g.total and w.match(p,changes) then
                w.events=w.events+1
                w.last={tick=tick(),pos=p.pos,species=p.species,changes=changes,
                    job_id=receipt and receipt.id}
                out[#out+1]={entry,{event='plant.change',tick=tick(),pos=p.pos,species=p.species,
                    previous=a or nil,current=b or nil,changes=changes,job_id=receipt and receipt.id}}
            end
        end
    end
    function monitor:compare(g,a,b,out)
        -- nil means hidden/unavailable, false means observed empty.
        if a==nil or b==nil or not (a or b) then return end
        if a and b and a.species==b.species then
            local changed={}
            if not a.dead and b.dead then changed.died=true end
            if a.stage=='sapling' and b.stage=='tree' then changed.matured=true end
            if not b.dead and b.height>a.height then changed.grown=true end
            if next(changed) then plant_event(g,a,b,changed,out) end
        else
            if a then plant_event(g,a,nil,{removed=true},out) end
            if b then plant_event(g,nil,b,{appeared=true},out) end
        end
    end

    local function poll()
        local now,old=read(),prior
        local out,batches={},{}
        for name in pairs(events) do batches[name]=batch_for(name) end
        local function emit(name,a,b,receipt,stamp)
            local s=b or a
            local e={event=name,tick=now.tick,id=s.id,plot_id=s.plot_id or s.id,species=s.species,
                seed_id=s.seed_id,previous=a,current=b,job_id=receipt and receipt.id,
                finished_tick=receipt and receipt.tick}
            local batch={}
            for _,entry in ipairs(batches[name]) do
                if entry.farm_since<=(stamp or old.tick) then batch[#batch+1]=entry end
            end
            if #batch>0 then out[#out+1]={name,e,batch} end
        end
        for _,b in ipairs(now.farms) do
            local a=old.plots[b.id]
            if not a or plan_changed(a,b) then emit('farm.changed',a,b) end
            for _,c in ipairs(b.crops) do
                local prev=old.crops[c.id] or old.crops[c.seed_id]
                if not prev then
                    emit(c.form=='seed' and 'crop.sown' or 'crop.mature',nil,c)
                elseif c.counter>prev.counter then
                    emit('crop.growth',prev,c)
                    if prev.stage~='mature' and c.stage=='mature' then emit('crop.mature',prev,c) end
                end
            end
        end
        -- Hold removals one period so a notification arriving after the
        -- sample on the same tick can still confirm the harvest.
        local next_pending,removed_at={},{}
        for _,a in ipairs(old.farms) do
            if not now.plots[a.id] then emit('farm.changed',a,nil) end
            for _,c in ipairs(a.crops) do
                if not now.crops[c.id] and not now.converted[c.id] then
                    local p={row=c,from=old.tick,until_tick=now.tick}
                    next_pending[#next_pending+1]=p
                    if c.stage=='mature' then
                        -- The native receipt has a tile but no reliable crop ID.
                        -- Never pick a winner among simultaneous removals.
                        local k=key(c.pos)
                        if removed_at[k] then
                            removed_at[k].ambiguous=true
                            p.ambiguous=true
                        end
                        removed_at[k]=p
                    end
                end
            end
        end
        for _,p in ipairs(pending) do
            local c=p.row
            if not now.crops[c.id] then
                local k=key(c.pos)
                local r=harvests[k]
                if r and not p.ambiguous and r.tick>=p.from and r.tick<=p.until_tick and c.stage=='mature' then
                    emit('crop.harvested',c,nil,r,p.from)
                    harvests[k]=nil
                else r=nil end
                emit('crop.removed',c,nil,r,p.from)
            end
        end
        for k,r in pairs(harvests) do if r.tick<old.tick then harvests[k]=nil end end
        prior,pending,passes=now,next_pending,passes+1
        for _,row in ipairs(out) do dispatch(table.unpack(row)) end
    end
    local task={owner={id='anvilweave'},label='farms.sample',fn=poll,retry=true}
    local function stop()
        local old=ticket
        prior,ticket,passes,harvests,pending=nil,nil,0,{},{}
        if old then host_time.cancel(old.id) end
    end
    function monitor:shutdown()
        stop()
        view,by_species,cuts=nil,nil,{}
    end
    monitor:shutdown()
    local function arm()
        local token={}
        token.id=assert(host_time.after(period,'ticks',function()
            if token~=ticket then return end
            ticket=nil
            if not ready() then return monitor:shutdown() end
            invoke(task)
            if prior and not ticket then arm() end
        end),'AnvilWeave: unable to observe farms')
        ticket=token
    end
    function monitor:sync(listeners)
        local wanted=false
        for name in pairs(events) do if next(listeners[name]) then wanted=true;break end end
        if not wanted or not ready() then return stop() end
        if prior then return end
        self:invalidate()
        local base=read()
        arm()
        prior=base
    end
    function monitor:status()
        local v=read()
        local result={tick=v.tick,season=v.season,farms=copy(v.farms),total=v.total,mature=v.mature,
            observing=prior~=nil,interval=period,scans=passes,watches={}}
        for _,entry in ipairs(batch_for('plant.change')) do
            result.watches[#result.watches+1]=land:info(entry)
        end
        return result
    end
    return monitor
end

local function species_list(counts)
    local names={}
    for name,count in pairs(counts) do names[#names+1]=name..'  '..count end
    table.sort(names)
    return table.concat(names,'\n')
end
function content(s,id)
    local heading=('%d farm plots   %d crops   %d mature'):format(#s.farms,s.total,s.mature)
    local rows={}
    if not id then
        rows[1]={id='summary',title='Farms and plants',sub=s.season,detail=table.concat({
            heading,'Season  '..s.season,'Farm observer  '..(s.observing and 'on' or 'off'),
            'Farm samples  '..s.scans,'Plant watches  '..#s.watches},'\n')}
    end
    for _,p in ipairs(s.farms) do
        if not id or p.id==id then
            local title='Farm #'..p.id
            local lines={title..'   '..(p.complete and 'built' or 'under construction'),
                ('Standing crops  %d   Mature  %d'):format(#p.crops,p.mature),
                ('Fertilization  %d / %d'):format(p.fertilization,p.max_fertilization)}
            for _,k in ipairs(seasons) do
                lines[#lines+1]=(s.season==k and '> ' or '  ')..k..'  '..(p.plan[k] or '-')
            end
            lines[#lines+1]=species_list(p.counts)
            for _,c in ipairs(p.crops) do
                lines[#lines+1]=('#%d  %s  %d/%d  %s'):format(c.id,c.species,c.counter,c.duration,c.stage)
            end
            rows[#rows+1]={id='farm/'..p.id,title=title,sub=p.selected or 'No crop selected',
                detail=table.concat(lines,'\n')}
        end
    end
    if id then return rows,heading end
    for _,w in ipairs(s.watches) do
        local lines={w.id,('Scans  %d   Progress  %d / %d'):format(w.passes,w.index,w.total),
            'Events  '..w.events}
        local c=w.counts
        if c then
            lines[#lines+1]=('Trees  %d   Saplings  %d   Shrubs  %d   Dead  %d'):format(
                c.trees,c.saplings,c.shrubs,c.dead)
            lines[#lines+1]=species_list(c.species)
        end
        if w.last then
            local names={}
            for name in pairs(w.last.changes) do names[#names+1]=name end
            table.sort(names)
            lines[#lines+1]='Last  '..w.last.species..'  '..table.concat(names,', ')
        end
        rows[#rows+1]={id='plants/'..w.id,title=w.id,sub=w.total..' tiles',detail=table.concat(lines,'\n')}
    end
    return rows,heading
end
