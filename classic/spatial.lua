--@ module=true
-- World-space buckets are independent of the late screen-space HUD mask.
-- One store per owner. No DF references or Lua client tables in any bucket.
local SIZE,BLOCK,MAX=16,128,32768
local fmt='<I4I4I2BB'
local function key(x,y,z)
    return string.pack('<I4I4I4',x,y,z)
end
local function join(list)
    if #list==1 then return list[1] end
    return table.concat(list)
end
local function bounds(v)
    return v.x1//SIZE,v.y1//SIZE,v.x2//SIZE,v.y2//SIZE
end
local function changed(s)
    s.layers,s.output,s.projection=nil,nil,nil
end
local function world_changed(s)
    s.world=nil
    changed(s)
end
local function append(layers,layer,data)
    local list=layers[layer]
    if not list then list={};layers[layer]=list end
    list[#list+1]=data
end
local function finish(s,layers)
    local n=0
    local order={}
    for layer,list in pairs(layers) do
        local data=join(list)
        layers[layer]=data
        n=n+#data//12
        order[#order+1]=layer
    end
    if #order>1 then table.sort(order) end
    s.world,s.order,s.candidates=layers,order,n
    changed(s)
end
local function integer(n,lo,hi)
    return type(n)=='number' and math.tointeger(n) and n>=lo and n<=hi
end

-- A provider supplies one immutable 16x16 world region per request.
function stream(fn,options)
    if type(fn)~='function' then return nil,'callback' end
    if options==nil then options={} end
    if type(options)~='table' or getmetatable(options)~=nil then return nil,'argument' end
    local cfg={prefetch=1,loads_per_frame=4,max_regions=128,seasonal=false}
    for k,n in pairs(options) do
        if cfg[k]==nil and k~='budget_us' and k~='watch' and k~='checks_per_frame' then return nil,'argument' end
        cfg[k]=n
    end
    if not integer(cfg.prefetch,0,2) or not integer(cfg.loads_per_frame,1,64)
        or not integer(cfg.max_regions,1,256) then return nil,'argument' end
    if cfg.budget_us~=nil and not integer(cfg.budget_us,50,20000) then return nil,'argument' end
    if type(cfg.seasonal)~='boolean' then return nil,'argument' end
    if cfg.watch~=nil and cfg.watch~='terrain' and cfg.watch~='terrain4' and cfg.watch~='terrain8'
        and type(cfg.watch)~='function' then return nil,'argument' end
    if cfg.checks_per_frame~=nil and (not cfg.watch or not integer(cfg.checks_per_frame,1,64)) then
        return nil,'argument'
    end
    if cfg.watch then cfg.checks_per_frame=cfg.checks_per_frame or 1 end
    return {provider=fn,cfg=cfg,cache={},count=0,regions=0,loads=0,evictions=0,
        cursor=0,checks=0,updates=0,watch_errors=0,quota=cfg.loads_per_frame,
        frames=0,spent=0,load_us=0,overruns=0,deferred=0,granted=0,
        active={},age=0,pending=0,entered=0,exited=0,projections=0}
end

local function discard(s,k)
    local entry=s.cache[k]
    if not entry then return end
    s.count=s.count-entry.count
    s.cache[k]=nil
    s.regions=s.regions-1
    if s.active[k] then world_changed(s) end
end

function reset(s)
    s.cache,s.count,s.regions,s.pending={},0,0,0
    s.plan,s.problem,s.candidates=nil,nil,0
    s.cursor=0
    world_changed(s)
end

-- Bound the work by the resident set, even for an entire world rectangle.
function drop_area(s,x1,y1,x2,y2,z)
    if not integer(x1,0,2147483647) or not integer(x2,x1,2147483647)
        or not integer(y1,0,2147483647) or not integer(y2,y1,2147483647)
        or not integer(z,0,2147483647) then return nil,'argument' end
    -- An off-map coordinate cannot be a dependency of the last real cell.
    if s.map_w and (x1>=s.map_w or y1>=s.map_h or z>=s.depth) then return 0 end
    local n=0
    for k in pairs(s.cache) do
        local x,y,level=string.unpack('<I4I4I4',k)
        local in_x,in_y=x>=x1//SIZE and x<=x2//SIZE,y>=y1//SIZE and y<=y2//SIZE
        local near_x,near_y=x>=(x1-1)//SIZE and x<=(x2+1)//SIZE,y>=(y1-1)//SIZE and y<=(y2+1)//SIZE
        local border=(s.cfg.watch=='terrain4' and (in_y and near_x or in_x and near_y))
            or (s.cfg.watch=='terrain8' and near_x and near_y)
        if level==z and ((in_x and in_y) or border) then
            discard(s,k);n=n+1
        end
    end
    if n>0 then s.plan=nil end
    return n
end
function drop(s,x,y,z)
    if not integer(x,0,2147483647) or not integer(y,0,2147483647) or
        not integer(z,0,2147483647) then return nil,'argument' end
    if s.map_w and (x>=s.map_w or y>=s.map_h or z>=s.depth) then return true end
    if s.cfg.watch=='terrain4' or s.cfg.watch=='terrain8' then
        local left,top=x-x%SIZE,y-y%SIZE
        drop_area(s,left,top,left+SIZE-1,top+SIZE-1,z)
    else discard(s,key(x//SIZE,y//SIZE,z)) end
    s.plan=nil
    return true
end

local function region(request)
    return {x1=request.x*SIZE,y1=request.y*SIZE,x2=request.right,y2=request.bottom,z=request.z,size=SIZE}
end
local function revision(s,request)
    s.checks=s.checks+1
    local ok,value=pcall(s.reader,region(request))
    local limit=s.cfg.watch=='terrain8' and 1298 or s.cfg.watch=='terrain4' and 1282
        or s.cfg.watch=='terrain' and 1026 or nil
    if ok and (math.type(value)=='integer' or
        (type(value)=='string' and #value<=(limit or 256))) then return value end
    s.watch_errors=s.watch_errors+1
    return nil,limit and 'terrain_unavailable' or 'watch_failed'
end
local function load(s,request,owner,dense,validate)
    local x,y,z=request.x*SIZE,request.y*SIZE,request.z
    local right,bottom=request.right,request.bottom
    local rows=s.provider{x1=x,y1=y,x2=right,y2=bottom,z=z,size=SIZE}
    local n,err=dense(rows)
    if not n then return nil,err end
    if n>1024 then return nil,'region_limit' end
    local layers={}
    for i=1,n do
        local t,why=validate(owner,rows[i],true)
        if not t then return nil,why end
        if t.x<x or t.x>right or t.y<y or t.y>bottom or t.z~=z then return nil,'region_bounds' end
        if t.opacity>0 then
            append(layers,t.layer,string.pack(fmt,t.x,t.y,t.index,owner.atlases[t.atlas].slot,t.opacity))
        end
    end
    for layer,list in pairs(layers) do layers[layer]=join(list) end
    return {count=n,layers=layers}
end

local function plan(s,v,x1,y1,x2,y2)
    local max=s.cfg.max_regions
    if (x2-x1+1)*(y2-y1+1)>max then return nil,'region_capacity' end
    local plan={x1=x1,y1=y1,x2=x2,y2=y2,z=v.z,w=v.map_w,h=v.map_h,
        wanted={},visible={},queue={},next=1}
    local wanted,active=plan.wanted,{}
    local count=0
    local function add(x,y,visible)
        if count>=max or x<0 or y<0 or x*SIZE>=v.map_w or y*SIZE>=v.map_h then return end
        local k=key(x,y,v.z)
        if wanted[k] then return end
        wanted[k]=true;count=count+1
        if visible then
            active[k]=true
            plan.visible[#plan.visible+1]=k
            if not s.active[k] then s.entered=s.entered+1 end
        end
        local cached=s.cache[k]
        if visible and s.reader and cached and not s.active[k] then cached.waiting=true end
        if not cached or (visible and cached.waiting) then
            plan.queue[#plan.queue+1]={k=k,x=x,y=y,z=v.z,
                visible=visible,
                right=math.min(v.map_w-1,x*SIZE+SIZE-1),bottom=math.min(v.map_h-1,y*SIZE+SIZE-1)}
        end
    end
    for y=y1,y2 do for x=x1,x2 do add(x,y,true) end end
    -- Keep the visible set pinned. Only the remaining budget can prefetch.
    for ring=1,s.cfg.prefetch do
        for y=y1-ring,y2+ring do
            for x=x1-ring,x2+ring do add(x,y,false) end
        end
    end
    for k in pairs(s.active) do if not active[k] then s.exited=s.exited+1 end end
    s.active=active
    world_changed(s)
    return plan
end

-- Revalidate prefetched and newly visible buckets before their first draw.
-- A reader that fails never authorizes reuse of a previous projection.
local function refresh(s,req,owner,dense,validate)
    local old=s.cache[req.k]
    local token,why
    if s.reader then
        token,why=revision(s,req)
        if owner.scene~=s then return nil,'closed' end
        if old and old.token==token then
            old.waiting=nil
            world_changed(s)
            return true
        end
        if old then s.updates=s.updates+1 end
    end
    if old then discard(s,req.k) end
    local r
    if not why then
        local ok
        ok,r,why=pcall(load,s,req,owner,dense,validate)
        if owner.scene~=s then return nil,'closed' end
        if not ok then r=nil;why='callback_failed' end
        s.loads=s.loads+1
    end
    if not r then r={count=0,layers={},error=why} end
    r.age,r.token=s.age,token
    if s.reader then r.request=req end
    s.cache[req.k]=r
    s.count=s.count+r.count
    s.regions=s.regions+1
    if s.active[req.k] then world_changed(s) end
    return true
end

-- Scan each cached visible bucket at most once per pass. A different token
-- removes the stale content immediately. Normal loading, including the time
-- budget, governs when a replacement becomes available.
local function inspect(s,p,owner,clock,deadline)
    local dirty=false
    for i=1,math.min(s.cfg.checks_per_frame,#p.visible) do
        if clock and clock()>=deadline then break end
        s.cursor=s.cursor%#p.visible+1
        local k=p.visible[s.cursor]
        local r=s.cache[k]
        if r and not r.waiting then
            local token=revision(s,r.request)
            if owner.scene~=s then return nil,'closed' end
            if token~=r.token then
                discard(s,k)
                dirty=true
                s.updates=s.updates+1
            end
        end
    end
    return dirty
end

-- Optional clock and grant are supplied by the presentation scheduler.
-- Bound work both by the author's hard count and by a measured soft slice.
function prepare(s,v,owner,dense,validate,clock,grant)
    -- Drop old seasonal cells together, including offscreen cache entries.
    -- Rebuild only visible/prefetched regions under the normal loading budget.
    if s.season_reader then
        local season=s.season_reader() or false
        if s.season~=nil and s.season~=season then
            reset(s)
            s.season_changes=(s.season_changes or 0)+1
        end
        s.season=season
    end
    if s.map_w~=v.map_w or s.map_h~=v.map_h or s.depth~=v.depth then
        if s.map_w then reset(s);s.active={} end
        s.map_w,s.map_h,s.depth=v.map_w,v.map_h,v.depth
    end
    s.frames=s.frames+1
    local start,deadline
    if clock then
        start=clock()
        s.granted=grant
        deadline=start+grant
    end
    local checks_before=s.checks
    local x1,y1,x2,y2=bounds(v)
    local p=s.plan
    if not p or p.x1~=x1 or p.y1~=y1 or p.x2~=x2 or p.y2~=y2 or p.z~=v.z then
        local err
        p,err=plan(s,v,x1,y1,x2,y2)
        if not p then s.pending=0;s.plan=nil;return nil,err end
        s.plan=p
    end
    if s.reader then
        local next_req=p.queue[p.next]
        -- Keep checking the overlap on long pans. Reserve three out of
        -- four turns for visible misses, every other turn for prefetch.
        if not next_req or s.frames%(next_req.visible and 4 or 2)==0 then
            local dirty,err=inspect(s,p,owner,clock,deadline)
            if dirty==nil then return nil,err end
            if dirty then
                p=plan(s,v,x1,y1,x2,y2)
                s.plan=p
            end
        end
    end
    if p.next>#p.queue and s.world then
        if clock then
            s.spent=clock()-start
            if s.spent>grant and grant>0 then s.overruns=s.overruns+1 end
        end
        return true
    end
    s.age=s.age+1
    for k in pairs(p.wanted) do
        if s.cache[k] then s.cache[k].age=s.age end
    end
    local limit=s.cfg.loads_per_frame
    if clock then
        if grant==0 then limit=0
        elseif s.load_us>0 then limit=math.min(limit,math.max(1,grant//s.load_us)) end
    end
    s.quota=limit
    local used=0
    for i=1,limit do
        local req=p.queue[p.next]
        if not req then break end
        local since
        if clock then
            since=clock()
            if (since>=deadline and (i>1 or checks_before~=s.checks))
                or (i>1 and since+s.load_us>deadline) then break end
        end
        if not s.cache[req.k] and s.regions>=s.cfg.max_regions then
            local victim,age
            for k,r in pairs(s.cache) do
                if not p.wanted[k] and (not age or r.age<age or (r.age==age and k<victim)) then
                    victim,age=k,r.age
                end
            end
            if not victim then return nil,'region_capacity' end
            discard(s,victim)
            s.evictions=s.evictions+1
        end
        local ok,err=refresh(s,req,owner,dense,validate)
        if not ok then return nil,err end
        if clock then
            local cost=math.max(1,clock()-since)
            s.load_us=s.load_us>0 and (3*s.load_us+cost+2)//4 or cost
        end
        p.next=p.next+1
        used=used+1
    end
    s.pending=#p.queue-p.next+1
    if not s.world then
        s.problem=nil
        local layers={}
        for _,k in ipairs(p.visible) do
            local entry=s.cache[k]
            if entry and not entry.waiting then
                s.problem=s.problem or entry.error
                for layer,data in pairs(entry.layers) do append(layers,layer,data) end
            end
        end
        finish(s,layers)
    end
    if clock then
        s.spent=clock()-start
        if s.spent>grant and grant>0 then s.overruns=s.overruns+1 end
        if s.pending>0 and used<s.cfg.loads_per_frame then s.deferred=s.deferred+1 end
    end
    return true
end

-- Retained API. Ordered 128-row pages index their world runs by region.
-- A page can straddle regions, and runs within a page can be interleaved.
-- Keep page order, same-layer row order, and the original author ordering.
local function rebuild(s,w,idx,owner)
    local page={keys={},runs={}}
    local run
    for pos=(idx-1)*BLOCK+1,math.min(idx*BLOCK,#s.rows) do
        local t=s.rows[pos]
        if t then
            local a=owner.atlases[t.atlas]
            if not a then return nil,'unknown_atlas' end
            if t.index>=a.n then return nil,'tile' end
            if t.opacity>0 then
                local k=key(t.x//SIZE,t.y//SIZE,t.z)
                if not run or run.k~=k or run.layer~=t.layer then
                    run={k=k,layer=t.layer}
                    page.runs[#page.runs+1]=run
                    page.keys[k]=true
                end
                run[#run+1]=string.pack(fmt,t.x,t.y,t.index,a.slot,t.opacity)
            end
        end
    end
    for i,r in ipairs(page.runs) do page.runs[i]={k=r.k,layer=r.layer,data=join(r)} end
    local old=w.pages[idx]
    if old then
        for k in pairs(old.keys) do
            local members=w.grid[k]
            members[idx]=nil
            if not next(members) then w.grid[k]=nil;s.regions=s.regions-1 end
        end
    end
    w.pages[idx]=page
    for k in pairs(page.keys) do
        local members=w.grid[k]
        if not members then members={};w.grid[k]=members;s.regions=s.regions+1 end
        members[idx]=true
    end
    owner.rebuilt=owner.rebuilt+1
    return true
end

local function select_pages(s,v,owner)
    local w=s.spatial
    if not w then
        w={pages={},grid={},active={},dirty={}}
        for i=1,(#s.rows+BLOCK-1)//BLOCK do w.dirty[i]=true end
        s.spatial=w
        s.regions=0
    end
    -- An atlas rebind may invalidate a retained index. The viewport cannot
    -- repair it. Retry only after an accepted edit or a new atlas binding.
    if w.problem and w.failed_rev==owner.rev then return nil,w.problem end
    w.problem=nil
    local affected={}
    for idx in pairs(w.dirty) do
        local ok,why=rebuild(s,w,idx,owner)
        if not ok then
            w.problem,w.failed_rev=why,owner.rev
            return nil,why
        end
        affected[idx]=true
    end
    local x1,y1,x2,y2=bounds(v)
    if not w.x1 or x1~=w.x1 or y1~=w.y1 or x2~=w.x2 or y2~=w.y2 or v.z~=w.z then
        if (x2-x1+1)*(y2-y1+1)>16384 then return nil,'capacity' end
        local next_set={}
        local function touch(k)
            local members=w.grid[k]
            if members then for i in pairs(members) do affected[i]=true end end
        end
        for y=y1,y2 do for x=x1,x2 do
            local k=key(x,y,v.z)
            next_set[k]=true
            if not w.active[k] then touch(k);s.entered=s.entered+1 end
        end end
        for k in pairs(w.active) do
            if not next_set[k] then touch(k);s.exited=s.exited+1 end
        end
        w.active=next_set
        w.x1,w.y1,w.x2,w.y2,w.z=x1,y1,x2,y2,v.z
    end
    if next(affected) or not s.world then
        for i in pairs(affected) do
            local page=w.pages[i]
            local selected={}
            for _,run in ipairs(page.runs) do
                if w.active[run.k] then append(selected,run.layer,run.data) end
            end
            for layer,list in pairs(selected) do selected[layer]=join(list) end
            page.selected=selected
        end
        local layers={}
        for _,page in ipairs(w.pages) do
            for layer,data in pairs(page.selected) do append(layers,layer,data) end
        end
        finish(s,layers)
        w.dirty={}
    end
    return true
end

-- Portable fallback for tests and hosts without the optional binary helper.
local function lua_project(data,v,mask)
    local out,hidden={},0
    for i=1,#data,12 do
        local x,y,index,slot,alpha=string.unpack(fmt,data,i)
        if x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2 and (x~=v.mouse_x or y~=v.mouse_y) then
            if mask[(y-v.top)*v.cols+x-v.left] then hidden=hidden+1
            else
                out[#out+1]=string.pack('<I2I2I2I2I2BB',v.ox+x*v.cell_w,v.oy+y*v.cell_h,
                    v.cell_w,v.cell_h,index,slot,alpha)
            end
        end
    end
    return join(out),hidden
end

function compile(owner,v,mask,signature,project)
    local s=owner.scene
    if not s.provider then
        local ok,err=select_pages(s,v,owner)
        if not ok then return nil,err end
    end
    local meta=string.pack('<i4i4I4I4I4I4I4I4I4I4i4i4',v.left,v.top,
        v.ox+v.left*v.cell_w,v.oy+v.top*v.cell_h,v.cell_w,v.cell_h,
        v.x1,v.y1,v.x2,v.y2,v.mouse_x,v.mouse_y)
    if s.layers and s.projection==meta and s.signature==signature then
        owner.reused=owner.reused+1
        return s,s.problem
    end
    local visible,occluded,layers=0,0,{}
    -- Reuse packed world coordinates for the overlap. Only the origin and
    -- exact edge/UI clip change on a sub-region pan. Never cache screen pixels.
    for _,layer in ipairs(s.order) do
        local data=s.world[layer]
        local parts={}
        local limit=MAX*12
        for first=1,#data,limit do
            local part=#data<=limit and data or data:sub(first,first+limit-1)
            local result,hidden
            if project and #s.order<=64 then
                result,hidden=project(part,meta,signature)
                if not hidden then return nil,result or 'projection' end
            else
                result,hidden=lua_project(part,v,mask)
            end
            visible=visible+#result//12
            if visible>MAX then return nil,'capacity' end
            occluded=occluded+tonumber(hidden)
            parts[#parts+1]=result
        end
        layers[layer]=join(parts)
    end
    s.projection,s.signature,s.layers,s.output=meta,signature,layers,nil
    s.visible,s.occluded=visible,occluded
    s.projections=s.projections+1
    return s,s.problem
end
