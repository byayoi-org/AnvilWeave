--@ module=true
-- Disposable inventory facts and route evidence. Never issue path requests,
-- reserve a stack, or return a native object or a walkable group ID.
local host,items,buildings,stock,clock,item_claims
function bind(env)
    host,items,buildings,clock=env.hosts,env.items,env.buildings,env.clock
    item_claims=env.item_claims
end

local pcall,number_type=pcall,math.type
local function plain(x) return type(x)=='table' and getmetatable(x)==nil end
local function id(n) return number_type(n)=='integer' and n>=0 and n<=2147483647 end
local function read(fn,...)
    local ok,a,b,c=pcall(fn,...)
    if ok then return a,b,c end
end
local function coord(x,y,z)
    if id(x) and id(y) and id(z) and x<=32767 and y<=32767 and z<=32767 then
        return {x=x,y=y,z=z}
    end
end
local function valid(p)
    return plain(p) and coord(p.x,p.y,p.z) and read(host.valid_tile,p.x,p.y,p.z)==true
end
local function visible(p)
    return valid(p) and read(host.tile_visible,p.x,p.y,p.z)==true
end
local function supported()
    -- Standalone readers (e.g. industry) can run before the snapshot service.
    if not host then
        local lib='internal/anvilweave/'
        bind{hosts=reqscript(lib..'hosts'),items=reqscript(lib..'host-items'),clock=reqscript(lib..'host-time')}
    end
    local h=host.info()
    if not host.accepts('fortress-lua',h,h.dfhack) then return 'unsupported_host' end
    if not host.in_fortress() then return 'unavailable' end
end
local function distances(a,b)
    local dx,dy,dz=math.abs(a.x-b.x),math.abs(a.y-b.y),math.abs(a.z-b.z)
    return {dx=dx,dy=dy,dz=dz,manhattan=dx+dy+dz,euclidean=math.sqrt(dx*dx+dy*dy+dz*dz),
        estimate=math.max(dx,dy)+dz,estimate_method='diagonal_xy_plus_z',estimate_confidence='inferred',
        actual_path='unknown',tick=read(clock.tick)}
end
function pathDistance(client,a,b)
    local err=supported()
    if err then return nil,err end
    if not valid(a) or not valid(b) then return nil,'invalid_position' end
    local out=distances(a,b)
    out.complete,out.confidence=true,'confirmed' -- geometry only
    return out
end
local function tile(p)
    if not visible(p) then return {visible=false} end
    local name,closed=read(host.passage_building,p)
    local t={visible=true,shape=read(host.passage_shape,p),building=name,closed=closed}
    if name=='Bridge' then t.raised=closed;t.closed=nil end
    local group=read(host.walkable_group,p)
    if id(group) and group>0 then return t,group end
    return t
end
local function compare(a,b)
    local r=distances(a,b)
    local first,ga=tile(a)
    local last,gb=tile(b)
    local pending=read(host.route_pending)
    r.origin,r.target=first,last
    r.complete,r.confidence=false,'unknown'
    if not first.visible or not last.visible then r.reason='not_visible'
    elseif pending==true then r.confidence,r.reason,r.stale='stale','map_reindex',true
    elseif pending~=false or not ga or not gb then r.reason='group_unknown'
    else
        r.connected,r.complete,r.confidence=ga==gb,true,'confirmed'
        if not r.connected then r.reason='different_groups' end
    end
    return r
end
function connectivity(client,a,b)
    local err=supported()
    if err then return nil,err end
    if not valid(a) or not valid(b) then return nil,'invalid_position' end
    return compare(a,b)
end
function regionConnectivity(client,a)
    local err=supported()
    if err then return nil,err end
    if not plain(a) or not valid(coord(a.x1,a.y1,a.z1)) or not valid(coord(a.x2,a.y2,a.z2))
       or a.x1>a.x2 or a.y1>a.y2 or a.z1>a.z2 then return nil,'invalid_area' end
    if (a.x2-a.x1+1)*(a.y2-a.y1+1)*(a.z2-a.z1+1)>256 then return nil,'area_too_large' end
    local groups={}
    local pending=read(host.route_pending)
    local out={rows={},components=0,unknown=0,tick=read(clock.tick),stale=pending==true}
    for z=a.z1,a.z2 do for y=a.y1,a.y2 do for x=a.x1,a.x2 do
        local p=coord(x,y,z)
        local t,g=tile(p)
        t.pos=p
        if pending==false and g then
            if not groups[g] then out.components=out.components+1; groups[g]=out.components end
            t.component=groups[g]
        else out.unknown=out.unknown+1 end
        out.rows[#out.rows+1]=t
    end end end
    out.complete=out.unknown==0
    out.confidence=out.complete and 'confirmed' or out.stale and 'stale' or 'unknown'
    return out
end

local function actor(k)
    if not id(k) then return nil,'invalid_unit_id' end
    local u=read(host.find_unit,k)
    if not u or u.id~=k then return nil,'missing_unit' end
    local pos=coord(read(host.unit_position,u))
    if not visible(pos) then return nil,'unit_position_unknown' end
    return {unit=u,id=k,pos=pos,alive=read(host.is_alive,u),active=read(host.is_active,u)}
end
local function route(client,who,p,comparison)
    local r=comparison or compare(who.pos,p)
    r.unit_id,r.connectivity_confidence=who.id,r.confidence
    r.complete,r.confidence=false,r.stale and 'stale' or 'unknown'
    if not r.target.visible then return r end
    r.pos=coord(p.x,p.y,p.z)
    local restrictions=read(client.unitRestrictions,client,who.id,p)
    if restrictions then
        r.within_burrows=restrictions.within
        if restrictions.within==false then r.restriction='outside_burrows' end
    end
    if who.alive==false then
        r.reachable,r.reason,r.complete,r.confidence=false,'dead',true,'confirmed'
    elseif who.alive~=true or who.active~=true then r.reason='unit_state_unknown'
    elseif r.manhattan==0 then
        r.reachable,r.actual_path,r.complete,r.confidence,r.reason=true,'at_target',true,'confirmed',nil
    else
        local n=read(host.existing_route,who.unit,p)
        if n then r.actual_path,r.path_nodes='planned',n end
        r.reason=r.reason or r.restriction or 'passage_unproven'
    end
    return r
end
function canAccessBuilding(client,k,bid)
    local err=supported()
    if err then return nil,err end
    if not id(bid) then return nil,'invalid_building_id' end
    local who,why=actor(k)
    if not who then return nil,why end
    buildings=buildings or reqscript('internal/anvilweave/host-buildings')
    local b=read(buildings.find,bid)
    if not b or b.id~=bid then return nil,'missing_building' end
    -- Inspect real occupied tiles and immediate neighbours; avoid filling
    -- gaps in rooms with irregular extents. A bounded sample can be partial.
    if not valid(coord(b.x1,b.y1,b.z)) or not valid(coord(b.x2,b.y2,b.z))
        or b.x1>b.x2 or b.y1>b.y2 then return nil,'invalid_area' end
    local seen,best,at,score={},nil,nil,nil
    local scanned,truncated=0,false
    for y=b.y1,b.y2 do
        for x=b.x1,b.x2 do
            if scanned>=128 then truncated=true;break end
            scanned=scanned+1
            if read(buildings.contains,b,x,y) and visible(coord(x,y,b.z)) then
                for j=y-1,y+1 do for i=x-1,x+1 do
                    local point=coord(i,j,b.z)
                    local key=j*65536+i
                    if not seen[key] and visible(point) then
                        seen[key]=true
                        local r=compare(who.pos,point)
                        local weight=r.manhattan==0 and 0 or r.connected==true and 1
                            or r.connected==nil and 2 or 3
                        if not best or weight<score or weight==score and r.estimate<best.estimate then
                            best,at,score=r,point,weight
                        end
                    end
                end end
            end
        end
        if truncated then break end
    end
    if not best then return nil,truncated and 'approach_unknown' or 'not_visible' end
    local result=route(client,who,at,best)
    result.building_id,result.approach_partial=bid,truncated
    return result
end

-- Distinguish current item policy from transport. Unknown fields never make
-- an item available; a confirmed veto still excludes it if another read failed.
local purposes={general=true,brewing=true,storage=true,construction=true,trade=true}
local function context(client,c)
    if c==nil then c={} end
    if not plain(c) or (c.purpose~=nil and not purposes[c.purpose])
        or (c.maxWear~=nil and (not id(c.maxWear) or c.maxWear>3))
        or (c.offset~=nil and not id(c.offset)) or (c.budget~=nil and not id(c.budget))
        or (c.unit_id~=nil and c.from~=nil) then return nil,'invalid_context' end
    for key in pairs(c) do
        if key~='purpose' and key~='maxWear' and key~='unit_id' and key~='from'
            and key~='offset' and key~='budget' then return nil,'invalid_context' end
    end
    local out={client=client,purpose=c.purpose or 'general',maxWear=c.maxWear or 2}
    if c.unit_id~=nil then
        local u,why=actor(c.unit_id)
        if not u then return nil,why end
        out.who=u
    elseif c.from~=nil then
        if not valid(c.from) then return nil,'invalid_position' end
        out.from=c.from
    end
    return out
end
local veto={
    'removed','garbage_collect','already_uncategorized','forbid','rotten','dump','melt',
    'trader','hostile','owned','in_job','in_building','construction','encased',
    'on_fire','artifact','spider_web','dead_dwarf','murder',
}
local veto_code={garbage_collect='removed',already_uncategorized='removed',
    forbid='forbidden',in_building='building',construction='building'}
local denied={
    UNIT_ITEMOWNER='owned',ENTITY_ITEMOWNER='owned',UNIT_HOLDER='held',
    UNIT_TRADEBRINGER='trader',ENTITY_OFFERED='trader',ENTITY_STOLEN='owned',
    UNIT_FOODRECEIVER='in_job',PROJECTILE='in_transit',BUILDING_DESTINATION='in_transit',
    BUILDING_HOLDER='building',BUILDING_DISPLAY_FURNITURE='building',
    LOCATION='location_reserved',IS_ARTIFACT='artifact',
}
local function block(row,code,item,confidence)
    confidence=confidence or 'confirmed'
    if confidence=='confirmed' then row.status='excluded'
    elseif row.status~='excluded' then row.status='unknown' end
    if confidence~='confirmed' then row.complete=false end
    if row.summary or row.delta then return end
    local k=code..'/'..item
    if row.seen[k] then return end
    row.seen[k]=true
    row.blockers[#row.blockers+1]={code=code,item_id=item,confidence=confidence}
end
local function unknown(row,code,k) block(row,code,k,'unknown') end
local claim_keys={'item.','military.item.'}
local function reserved(row,k,base,owner)
    block(row,'aw_reserved',k)
    if row.delta then row.reserved=true
    elseif not row.summary then
        row.reservations[#row.reservations+1]={resource=base..k,owner=owner}
    end
end
local function claims(client,row,k)
    if item_claims then
        local ok,general,military=pcall(item_claims,k)
        if ok then
            if general then reserved(row,k,claim_keys[1],general) end
            if military then reserved(row,k,claim_keys[2],military) end
            return
        end
        unknown(row,'reservation_unknown',k)
    end
    for _,base in ipairs(claim_keys) do
        local key=base..k
        local ok,owner=pcall(client.holder,client,key)
        if not ok then unknown(row,'reservation_unknown',k)
        elseif owner then reserved(row,k,base,owner) end
    end
end
local function vetoes(ctx,row,k,f)
    local word,found
    if ctx.vector and type(f)=='userdata' then
        word=read(items.flag_word,f)
        local known=word and ctx.words and ctx.words[word]
        if known then
            if known~=true then
                for i=1,#known do block(row,known[i],k) end
            end
            return
        end
    end
    for i=1,#veto do
        local name=veto[i]
        local bit=f[name]
        if bit~=false then
            if bit==true then
                local code=veto_code[name] or name
                block(row,code,k)
                if word then found=found or {};found[#found+1]=code end
            else
                word=nil
                unknown(row,'flags_unknown',k)
            end
        end
    end
    if word then
        ctx.words=ctx.words or {}
        ctx.words[word]=found or true
    end
end
local function inspect(row,obj,child,ctx,k,flags)
    local f,s=items.item_flags(obj,flags)
    local hidden=f.hidden
    if hidden==true then row.concealed=true;return end
    if hidden~=false then unknown(row,'flags_unknown',k) end
    vetoes(ctx,row,k,f)
    local location=s.location_reserved
    if location then block(row,'location_reserved',k)
    elseif location~=false then unknown(row,'flags_unknown',k) end
    local destroyed=s.utterly_destroyed
    if destroyed then block(row,'removed',k)
    elseif destroyed~=false then unknown(row,'flags_unknown',k) end
    local wear=items.wear(obj)
    if not child and not row.summary then
        row.wear=wear
        row.rotten,row.forbidden,row.dump=f.rotten,f.forbid,f.dump
        row.in_job,row.in_building=f.in_job,f.in_building
        if id(wear) then row.damaged=wear>0 end
    end
    if not id(wear) then unknown(row,'wear_unknown',k)
    elseif wear>ctx.maxWear then block(row,'damaged',k) end
    claims(ctx.client,row,k)
    local general,specific=items.reference_lists(obj)
    local ng,ns=#general,#specific
    if ng>128 or ns>32 then unknown(row,'reference_limit',k);return end
    local count=0
    if ns>0 or type(specific)=='table' and getmetatable(specific) then
        for _,ref in ipairs(specific) do
            count=count+1
            if items.specific_link(ref)=='JOB' then
                row.in_job=true
                block(row,'in_job',k)
                local jid,name=read(items.job_link,ref)
                if id(jid) then
                    if row.jobs then row.jobs[#row.jobs+1]={id=jid,type=name,item_id=k} end
                    if name=='BringItemToDepot' then
                        row.trade_designated=true
                        block(row,'trade_designated',k)
                    end
                else unknown(row,'job_unknown',k) end
            else unknown(row,'reference_unknown',k) end
        end
        if count~=ns then unknown(row,'reference_unknown',k);return end
    end
    local parent,links,contents=nil,0,0
    count=0
    local cached=child and ctx.children and ctx.children[k]
    if cached and cached.obj==obj and cached.n==ng then
        links=cached.ids[child] or 0
        if cached.ground and links==1 and f.container and f.on_ground==true and f.in_inventory==false then
            -- Only a verified visible root in this synchronous internal
            -- slice. Each sibling still checks flags, claims and both links.
            row.pos=cached.ground
            return
        end
    elseif ng>0 or type(general)=='table' and getmetatable(general) then
        -- Only index pure CONTAINS_ITEM lists. Any veto, outer link, unknown
        -- reference or inconsistent length must be evaluated on every visit.
        local ids=ctx.vector and ng>1 and (child or (ctx.summary or ctx.delta) and f.container)
            and (ctx.indexed_links or 0)+ng<=4096 and {}
        for _,ref in ipairs(general) do
            count=count+1
            local name,key=items.general_link(ref)
            if name=='CONTAINED_IN_ITEM' then
                if parent or not id(key) or key==k then unknown(row,'container_unknown',k);return end
                parent=key
            elseif name=='CONTAINS_ITEM' then
                if not id(key) or key==k then unknown(row,'container_unknown',k);return end
                if key==child then links=links+1 end
                contents=contents+1
                -- Private delta slice only. Correlate unreadable rows without
                -- dereferencing child IDs or publishing a container listing.
                if ctx.delta and not child then
                    row.members=row.members or {}
                    row.members[contents]=key
                end
                if ids then ids[key]=(ids[key] or 0)+1 end
            elseif denied[name] then block(row,denied[name],k)
            else unknown(row,'reference_unknown',k) end
        end
        if count~=ng then unknown(row,'reference_unknown',k);return end
        if ids and contents==ng then
            ctx.indexed_links=(ctx.indexed_links or 0)+ng
            ctx.children=ctx.children or {}
            cached={obj=obj,n=ng,ids=ids}
            ctx.children[k]=cached
        else
            cached=nil
        end
    end
    if child and (links~=1 or not f.container) then unknown(row,'container_unknown',k);return end
    if not child then row.contents,row.empty=contents,contents==0 end
    if items.owner(obj) then block(row,'owned',k) end
    local holder=items.holder(obj)
    if holder then
        block(row,'held',k)
    end
    -- Inventory totals still inspect the parent chain, visibility, claims
    -- and every exclusion. An already-held stack needs no equipment label.
    if holder and not row.summary then
        row.holder_id=holder.id
        local mode,hauling,equipped=read(items.wearing,holder,obj)
        row.holder_mode,row.hauling=mode,hauling
        if hauling then block(row,'in_transit',k) end
        if equipped then
            row.military_equipment=read(items.military_equipment,holder,k)
            if row.military_equipment then block(row,'military_equipment',k) end
        end
    end
    local box=items.container(obj)
    if parent then
        if not box or box.id~=parent or f.on_ground~=false or f.in_inventory~=true then
            unknown(row,'container_unknown',k);return
        end
        -- Siblings share the find + sorted-vector membership check. Still
        -- inspect every child's forward and reverse references separately.
        if not ctx.boxes or ctx.boxes[parent]~=box then
            if items.find(parent)~=box or items.in_play_find(parent,ctx.vector)~=box then
                unknown(row,'container_unknown',k);return
            end
            ctx.boxes=ctx.boxes or {}
            ctx.boxes[parent]=box
        end
        return box
    end
    if box then unknown(row,'container_unknown',k);return end
    if f.on_ground~=true or f.in_inventory~=false then
        if row.status~='excluded' then unknown(row,'position_unknown',k) end
        return
    end
    -- Never invoke a native recursive position reader on a nested/cyclic chain.
    local x,y,z=items.position(obj)
    local raw=items.item_pos(obj)
    if number_type(x)~='integer' or number_type(y)~='integer' or number_type(z)~='integer'
        or x<0 or y<0 or z<0 or x>32767 or y>32767 or z>32767
        or raw.x~=x or raw.y~=y or raw.z~=z then
        unknown(row,'position_unknown',k);return
    end
    local tile=(z<<30)|(y<<15)|x
    local shown=ctx.visible and ctx.visible[tile]
    if shown==nil then
        if read(host.valid_tile,x,y,z)~=true then unknown(row,'position_unknown',k);return end
        shown=read(host.tile_visible,x,y,z)
        if ctx.vector and type(shown)=='boolean' then
            ctx.visible=ctx.visible or {}
            ctx.visible[tile]=shown
        end
    end
    if shown==false then row.concealed=true;return end
    if shown~=true then unknown(row,'visibility_unknown',k);return end
    if not ctx.blocks then ctx.blocks={} end
    local key=(z<<24)|((y//16)<<12)|(x//16)
    local counts=ctx.blocks[key]
    if not counts then
        local list=host.tile_block(x,y,z).items
        if #list>2048 then unknown(row,'position_unknown',k);return end
        -- Bound temporary storage even if the input touches hundreds of
        -- distinct, crowded blocks. No block list survives the current page.
        if (ctx.indexed or 0)+#list>4096 then ctx.blocks,ctx.indexed={},0 end
        ctx.indexed=(ctx.indexed or 0)+#list
        counts={}
        local n=0
        for _,value in ipairs(list) do
            n=n+1
            counts[value]=(counts[value] or 0)+1
        end
        if n~=#list then unknown(row,'position_unknown',k);return end
        ctx.blocks[key]=counts
    end
    if counts[k]~=1 then unknown(row,'position_unknown',k);return end
    if row.summary and not ctx.who and not ctx.from then
        row.pos=true
        if cached and row.status=='available' and row.complete then cached.ground=true end
    else
        row.pos={x=x,y=y,z=z}
        -- Delta rows are consumed internally and packed before callbacks.
        -- Do not share mutable positions in public item pages.
        if ctx.delta and cached and row.status=='available' and row.complete
                and not ctx.who and not ctx.from then cached.ground=row.pos end
    end
end
local vessels={BARREL=true,BIN=true,BUCKET=true,BOX=true,FLASK=true,QUIVER=true,GOBLET=true}
local function purpose(row,obj,use)
    local k=row.id
    if use=='storage' or use=='brewing' then
        local suitable
        if use=='storage' and vessels[row.type] then suitable=true
        elseif row.type=='TOOL' or row.type=='BARREL' then suitable=read(items.food_storage,obj)
        else suitable=false end
        if suitable==false then block(row,'not_container',k)
        elseif suitable~=true then unknown(row,'container_unknown',k) end
        if row.contents==nil then unknown(row,'contents_unknown',k)
        elseif row.contents>0 then block(row,'not_empty',k) end
    elseif use=='construction' then
        local ok=read(items.building_material,obj)
        if ok==false then block(row,'not_building_material',k)
        elseif ok~=true then unknown(row,'construction_unknown',k) end
    elseif use=='trade' then
        local ok=read(items.export_allowed,obj)
        if ok==false then block(row,'embargo',k)
        elseif ok~=true then unknown(row,'mandate_unknown',k) end
        local can=read(items.can_trade,obj)
        if can==false then block(row,'not_tradeable',k)
        elseif can~=true then unknown(row,'trade_unknown',k) end
    end
end

local function observe(ctx,obj)
    local k=obj.id
    if not id(k) or items.find(k)~=obj then return nil,'missing_item' end
    local flags=items.live_flags(obj)
    if not flags then return nil,'missing_item' end
    local name,kind=items.type_name(obj)
    local row
    if ctx.summary then
        -- The counter consumes this record synchronously and never publishes
        -- it. Reset all observation fields, including after a failed read.
        row=ctx.scratch or {summary=true}
        ctx.scratch=row
        row.id,row.type,row.available,row.status,row.complete=k,name,0,'available',true
        row.pos,row.concealed,row.quantity,row.contents,row.access=nil,nil,nil,nil,nil
        row.in_job,row.trade_designated,row.empty=nil,nil,nil
    else
        row={id=k,type=name,delta=ctx.delta,available=0,status='available',complete=true}
    end
    if not ctx.summary and not ctx.delta then
        row.purpose,row.tick=ctx.purpose,ctx.tick or read(clock.tick)
        row.seen,row.blockers,row.containers,row.reservations,row.jobs={},{},{},{},{}
    end
    local qty=read(items.quantity,obj)
    if id(qty) and qty>0 then row.quantity=qty else unknown(row,'quantity_unknown',k) end
    if not row.type then unknown(row,'type_unknown',k) end
    if not ctx.summary then
        row.quality=read(items.quality,obj)
        local caste=ctx.castes and ctx.castes[kind]
        if caste==nil then
            caste=read(items.caste_material,kind)
            if ctx.vector and kind~=nil and type(caste)=='boolean' then
                ctx.castes=ctx.castes or {}
                ctx.castes[kind]=caste
            end
        end
        if caste==false then row.material=read(items.simulation_material,obj) end
    end
    local seen,child,current,depth=nil,nil,obj,0
    while current do
        local key=child and current.id or k
        if child then
            if key==k or depth>=8 or seen and seen[key] then unknown(row,'container_unknown',key);break end
            if depth>0 then
                seen=seen or {[child]=true}
                seen[key]=true
            end
            depth=depth+1
            if row.containers then row.containers[depth]=key
            elseif ctx.delta and depth==1 then row.container_id=key end
        end
        local ok,box=pcall(inspect,row,current,child,ctx,key,flags)
        if row.concealed then return nil,'not_visible' end
        if not ok then unknown(row,'read_failed',key);break end
        child,current,flags=key,box,nil
    end
    if row.containers then row.container_id=row.containers[1] end
    if row.status~='excluded' and not row.pos then unknown(row,'position_unknown',k) end
    purpose(row,obj,ctx.purpose)
    if row.pos and (ctx.who or ctx.from) then
        local access
        if ctx.who then access=route(ctx.client,ctx.who,row.pos)
        else access=compare(ctx.from,row.pos) end
        -- The row already carries a tick. Do not generate a nested timestamp
        -- change for an otherwise identical observation in the next slice.
        access.tick=nil
        row.access=access
        if ctx.from and access.manhattan==0 then access.reachable,access.actual_path=true,'at_target' end
        if access.reachable==false then block(row,'cannot_reach',k)
        elseif access.reachable~=true then
            block(row,access.reason or 'passage_unproven',k,access.stale and 'stale' or 'unknown')
        end
    end
    if row.status=='available' then row.available=qty end
    row.confidence=row.status=='unknown' and (row.access and row.access.stale and 'stale' or 'unknown') or 'confirmed'
    row.seen=nil
    return row
end

function itemAvailability(client,k,c)
    local err=supported()
    if err then return nil,err end
    if not id(k) then return nil,'invalid_item_id' end
    local ctx,why=context(client,c)
    if not ctx then return nil,why end
    local ok,obj=pcall(items.in_play_find,k)
    if not ok then return nil,'unavailable' end
    if not obj then return nil,'missing_item' end
    local success,row,code=pcall(observe,ctx,obj)
    if not success then return nil,'read_failed' end
    return row,code
end
function itemBlockers(client,k,c)
    local row,err=itemAvailability(client,k,c)
    if not row then return nil,err end
    return {id=k,rows=row.blockers,status=row.status,complete=row.complete,
        confidence=row.confidence,quantity=row.quantity,available=row.available,tick=row.tick}
end
local function report(out,row)
    out.stacks=out.stacks+1
    if row.quantity then
        out.total=out.total+row.quantity
        out[row.status]=out[row.status]+row.quantity
    else out.unknown_stacks=out.unknown_stacks+1 end
    if row.status=='unknown' or not row.complete or not row.quantity then out.complete=false end
    if row.confidence=='stale' then out.stale=true end
end
local function slot(ctx,i,match)
    local obj=ctx.vector[ctx.base+i]
    if not obj then return nil,'missing_item' end
    if match then
        local ok=match(obj)
        if ok==false then return nil,'filtered' end
        if not ok then return nil,'missing_item' end
    end
    return observe(ctx,obj)
end
local function page(client,offset,budget,opts,mode,deadline)
    local err=supported()
    if err then return nil,err end
    if opts==nil then opts={} end
    if not plain(opts) then return nil,'invalid_query' end
    for name in pairs(opts) do
        if name~='filter' and name~='context' then return nil,'invalid_query' end
    end
    if not id(offset) then return nil,'invalid_offset' end
    if not id(budget) or budget<1 or budget>512 then return nil,'invalid_budget' end
    local ctx,reason=context(client,opts.context)
    if not ctx then return nil,reason end
    if opts.filter~=nil and not plain(opts.filter) then return nil,'invalid_filter' end
    local matches
    if opts.filter~=nil then
        stock=stock or reqscript('internal/anvilweave/stock')
        local ok,_,match=pcall(stock.prepareCount,opts.filter)
        if not ok then return nil,'invalid_filter' end
        matches=match
    end
    -- Hold the host vector only within this synchronous call.
    local vector=read(items.in_play)
    local size=vector and #vector
    if not id(size) then return nil,'unavailable' end
    if offset>size then return nil,'invalid_offset' end
    local last=math.min(size,offset+budget)
    local out={offset=offset,next_offset=last,size=size,done=last==size,scanned=last-offset,skipped=0,concealed=0,
        total=0,stacks=0,available=0,excluded=0,unknown=0,unknown_stacks=0,complete=true,tick=read(clock.tick)}
    ctx.vector,ctx.tick,ctx.base=vector,out.tick,items.in_play_base(vector)
    if mode=='summary' then ctx.summary=true else out.rows={} end
    if mode=='delta' then ctx.delta=true end
    local seen={}
    for i=offset+1,last do
        -- Only scheduled snapshot slices may yield early. The public page
        -- reader retains deterministic pagination for direct callers.
        if deadline and i>offset+1 and os.clock()>=deadline then
            last=i-1
            out.done,out.next_offset,out.scanned=false,last,last-offset
            break
        end
        local success,row,why=pcall(slot,ctx,i,matches)
        if success and row then
            if seen[row.id] then return nil,'duplicate_item' end
            seen[row.id]=true
            report(out,row)
            if mode=='all' or mode=='delta' or mode=='available' and row.status=='available' then
                out.rows[#out.rows+1]=row
            end
        elseif why=='not_visible' then
            out.concealed=out.concealed+1
            if mode=='delta' then
                out.concealed_at=out.concealed_at or {}
                out.concealed_at[i]=true
            end
        elseif why~='filtered' then
            out.unknown_stacks=out.unknown_stacks+1;out.skipped=out.skipped+1;out.complete=false
        end
    end
    out.partial=last<size or offset~=0
    if deadline then
        local prior=offset>0 and items.in_play_at(offset,vector)
        local tail=items.in_play_at(last,vector)
        out.previous=prior and prior.id or nil
        out.last=tail and tail.id
    end
    out.confidence=out.complete and 'confirmed' or out.stale and 'stale' or 'unknown'
    -- A paged reader needs evidence quality per slice, independent of
    -- pagination. A standalone count must also disclose incomplete coverage.
    if mode~='all' and not deadline and out.partial then out.complete=false end
    return out
end
function inventoryPage(client,offset,budget,options)
    return page(client,offset,budget,options,'all')
end
function snapshot_page(client,offset,budget,options,summary_only,delta)
    return page(client,offset,budget,options,summary_only and 'summary' or delta and 'delta' or 'all',os.clock()+0.002)
end
local function filtered(client,filter,c,mode)
    if c~=nil and not plain(c) then return nil,'invalid_context' end
    return page(client,c and c.offset or 0,c and c.budget or 128,{filter=filter,context=c},mode)
end
function availableItems(client,filter,c) return filtered(client,filter,c,'available') end
function countAvailableItems(client,filter,c) return filtered(client,filter,c,'summary') end
function inventorySummary(client,filter,c) return filtered(client,filter,c,'summary') end
function canAccessItem(client,k,item)
    if not id(k) then return nil,'invalid_unit_id' end
    local row,err=itemAvailability(client,item,{unit_id=k})
    if not row then return nil,err end
    local r=row.access or {unit_id=k,actual_path='unknown',tick=row.tick,confidence='unknown',complete=false}
    r.tick=row.tick
    r.item_id,r.item_status,r.blockers=item,row.status,row.blockers
    if row.status=='excluded' then
        r.reachable,r.complete,r.confidence,r.reason=false,true,'confirmed','item_blocked'
    elseif row.status=='unknown' then r.reachable,r.complete,r.confidence=nil,false,row.confidence end
    return r
end
function canReach(client,k,target)
    local err=supported()
    if err then return nil,err end
    if not plain(target) then return nil,'invalid_target' end
    local n=0
    for _,field in ipairs{'item_id','building_id','job_id','x'} do if target[field]~=nil then n=n+1 end end
    if n~=1 then return nil,'invalid_target' end
    if target.item_id~=nil then return canAccessItem(client,k,target.item_id) end
    if target.building_id~=nil then return canAccessBuilding(client,k,target.building_id) end
    local p=target
    local job=target.job_id
    if job~=nil then
        if not id(job) then return nil,'invalid_job_id' end
        local info=read(client.jobInfo,client,job)
        if not info then return nil,'missing_job' end
        p=info.pos
        if valid(p) and not visible(p) then return nil,'not_visible' end
    end
    if not valid(p) then return nil,'invalid_position' end
    local who,why=actor(k)
    if not who then return nil,why end
    local r=route(client,who,p)
    r.job_id=job
    return r
end
function pathEstimate(client,k,target) return canReach(client,k,target) end
