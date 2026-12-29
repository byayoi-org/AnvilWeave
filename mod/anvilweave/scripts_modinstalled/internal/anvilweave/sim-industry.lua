--@ module=true
-- The native scheduler is not a queryable oracle. Keep observed fields,
-- possible explanations, and missing evidence separate in every diagnosis.
local lib='internal/anvilweave/'
local api=reqscript(lib..'host-industry')
local host=reqscript(lib..'hosts')
local time=reqscript(lib..'host-time')
local function id(v) return math.type(v)=='integer' and v>=0 and v<=2147483647 end
local function invoke(fn,...)
    if not host.in_fortress() then return nil,'no_fortress' end
    local version=host.info()
    if not host.accepts('fortress-lua',version,version.dfhack) then return nil,'unsupported_host' end
    local ok,r,e=pcall(fn,...)
    if not ok then return nil,'unsupported_host' end
    if not r then return nil,e or 'unavailable' end
    r.tick=time.tick()
    local gap=(r.unreadable or 0)>0 or r.shifted or r.complete==false and not r.partial
    r.confidence=r.confidence or (gap and 'unknown' or 'confirmed')
    return r
end
local function one(fn,key,...)
    if not id(key) then return nil,'invalid_id' end
    return invoke(fn,key,...)
end
local function page(p,allow_category)
    if p==nil then return 0,64 end
    if type(p)~='table' or getmetatable(p) then return end
    for k,v in pairs(p) do
        if k=='offset' then if not id(v) then return end
        elseif k=='limit' then if not id(v) or v<1 or v>256 then return end
        elseif k=='category' and allow_category then
            if type(v)~='string' or #v>48 or not v:match('^[a-z_]+$') then return end
        else return end
    end
    return p.offset or 0,p.limit or 64
end
local function list(fn,p,...)
    local offset,limit=page(p)
    if not offset then return nil,'invalid_query' end
    return invoke(fn,offset,limit,...)
end
function workOrders(_,p) return list(api.order_page,p) end
function workOrderInfo(_,key) return one(api.order,key) end
function workOrderStatus(m,key)
    local r,e=workOrderInfo(m,key)
    if not r then return nil,e end
    return {id=key,active=r.active,validated=r.validated,frequency=r.frequency,
        remaining=r.remaining,target=r.target,completed=r.completed,tick=r.tick,confidence='confirmed'}
end
local function order_rows(m,key,k)
    local r,e=workOrderInfo(m,key)
    if not r then return nil,e end
    local n=k=='conditions' and r.condition_count or r.dependency_count
    return {id=key,rows=r[k],tick=r.tick,size=n,complete=#r[k]==n,
        satisfaction=n==0 and 'not_applicable' or 'unknown'}
end
function workOrderConditions(m,key) return order_rows(m,key,'conditions') end
function workOrderDependencies(m,key) return order_rows(m,key,'dependencies') end
function workOrderJobs(m,key)
    local r,e=workOrderInfo(m,key)
    if not r then return nil,e end
    return one(api.order_jobs,key)
end

function stockpiles(_,p) return list(api.stockpile_page,p) end
function stockpileInfo(_,key) return one(api.pile,key) end
function stockpileLinks(_,key) return one(api.pile,key,true) end
function stockpileSettings(_,key,p)
    local offset,limit=page(p,true)
    if not offset then return nil,'invalid_query' end
    return one(api.settings,key,p and p.category,offset,limit)
end
function stockpileCapacity(_,key,p)
    local offset,limit=page(p)
    if not offset then return nil,'invalid_query' end
    return one(api.capacity,key,offset,limit)
end
function supplyGraph(_,p)
    local r,e=list(api.graph_page,p)
    if not r then return nil,e end
    local seen,edges={},{}
    local function link(src,dst)
        if not seen[src] then seen[src]={} end
        if not seen[src][dst] then
            seen[src][dst]=true
            edges[#edges+1]={from=src,to=dst,confidence='confirmed',source='native_link'}
        end
    end
    for _,b in ipairs(r.rows) do
        if not b.complete then r.complete=false;r.confidence='unknown' end
        for _,k in ipairs{'take_from_pile','take_from_workshop'} do
            for _,src in ipairs(b[k]) do link(src,b.id) end
        end
        for _,k in ipairs{'give_to_pile','give_to_workshop'} do
            for _,dst in ipairs(b[k]) do link(b.id,dst) end
        end
    end
    r.edges=edges
    return r
end
function workshopInputs(_,key) return one(api.workshop,key,false) end
function workshopOutputs(_,key) return one(api.workshop,key,true) end

-- One inventory slice shared by all slots of the selected queue, not one
-- whole-world scan per reagent. Type matches are candidates, not promises
-- that quality, reactions, fuel rules, access and container rules all pass.
local access
local function inspect(m,links,requirements,p)
    local offset,limit=page(p)
    if not offset then return nil,'invalid_query' end
    access=access or reqscript(lib..'sim-access')
    local inventory,e=access.inventoryPage(m,offset,limit,{})
    if not inventory then return nil,e end
    local by_type={}
    for _,line in ipairs(requirements) do
        if line.type and line.type~='NONE' then
            by_type[line.type]={observed=0,available=0,excluded=0,unknown=0,
                at_linked_source=0,occupied=0}
        end
    end
    for _,item in ipairs(inventory.rows) do
        local tally=by_type[item.type]
        if tally then
            local q=item.quantity
            if type(q)=='number' then
                tally.observed=tally.observed+q
                if item.status=='available' then
                    tally.available=tally.available+item.available
                    if item.pos and links then
                        for _,pid in ipairs(links.take_from_pile) do
                            if api.pile_contains(pid,item.pos) then
                                tally.at_linked_source=tally.at_linked_source+item.available
                                break
                            end
                        end
                    end
                elseif item.status=='excluded' then
                    tally.excluded=tally.excluded+q
                    for _,why in ipairs(item.blockers or {}) do
                        if why.code=='in_job' then tally.occupied=tally.occupied+q;break end
                    end
                else tally.unknown=tally.unknown+q end
            else tally.quantity_unknown=true end
        end
    end
    return {offset=offset,scanned=inventory.scanned,next_offset=inventory.next_offset,done=inventory.done,
        uncertain=inventory.complete==false or (inventory.skipped or 0)>0
            or (inventory.unknown_stacks or 0)>0 or (inventory.concealed or 0)>0,
        type_counts=by_type,complete=false,confidence='inferred',source='type_match'}
end
function workshopSupply(m,key,p)
    local r,e=workshopInputs(m,key)
    if not r then return nil,e end
    local needs={}
    for _,j in ipairs(r.jobs) do
        for _,line in ipairs(j.requirements) do needs[#needs+1]=line end
    end
    local scan,err=inspect(m,r.links,needs,p)
    if not scan then return nil,err end
    r.inventory=scan
    r.complete=false
    r.confidence='inferred'
    r.accepts_only_linked_sources='unknown'
    return r
end

function unitLabors(_,key) return one(api.labors,key) end
function workDetails(_,p) return list(api.details,p) end
function unitWorkDetails(_,key,p)
    if not id(key) then return nil,'invalid_id' end
    return list(api.details,p,key)
end
local function reason(out,code,confidence,detail)
    local row=detail or {}
    row.code,row.confidence=code,confidence
    out[#out+1]=row
end
local function restrict(r,j)
    local blocked={}
    local u=r.id
    local key=j and j.id
    local uncertain=false
    r.unknown={'native_assignment','duty','burrow_access','personal_needs','tool_availability','path'}
    local function missing(field)
        uncertain=true
        r.unknown[#r.unknown+1]=field
    end
    local function check(field,code)
        if r[field]==false then reason(blocked,code,'confirmed')
        elseif r[field]~=true then missing(field) end
    end
    check('alive','not_alive')
    check('active','not_active')
    check('citizen','not_citizen')
    if r.unconscious and r.unconscious>0 then reason(blocked,'unconscious','confirmed') end
    if r.job_id and r.job_id~=key then reason(blocked,'busy','confirmed',{job_id=r.job_id}) end
    check('eligible','outside_worker_pool')
    if r.labor_id then check('labor_enabled','labor_disabled') end
    if j then
        if j.suspended then reason(blocked,'suspended','confirmed') end
        if j.built==false then reason(blocked,'building_incomplete','confirmed') end
        if j.worker_id and j.worker_id~=u then reason(blocked,'assigned_elsewhere','confirmed') end
        local profile=j.profile
        if profile then
            local allowed=#profile.permitted_workers==0
            for _,uid in ipairs(profile.permitted_workers) do if uid==u then allowed=true end end
            if profile.complete and not allowed then reason(blocked,'not_permitted','confirmed') end
            if not profile.complete then missing('permitted_workers') end
            if profile.labor_blocked then reason(blocked,'labor_blocked','confirmed') end
        end
    end
    r.blockers=blocked
    r.screening=#blocked>0 and 'restricted' or uncertain and 'unknown' or 'candidate'
    r.job_target=key
    r.confidence='inferred'
    r.complete=false
    if j and not j.labor_id then r.unknown[#r.unknown+1]='required_labor' end
    if j and j.profile then r.unknown[#r.unknown+1]='skill_threshold' end
    return r
end
function workerRestrictions(_,key)
    local r,e=one(api.worker_info,key)
    if not r then return nil,e end
    return restrict(r)
end
function unitJobEligibility(m,unit_id,key)
    local j,e=one(api.job,key)
    if not j then return nil,e end
    local r,err=one(api.worker_info,unit_id,j.labor_id)
    if not r then return nil,err end
    restrict(r,j)
    if j.pos then
        r.access=m:canReach(unit_id,j.pos)
        if r.access and r.access.within_burrows==false then
            reason(r.blockers,'outside_burrows','inferred')
            r.screening='restricted'
        end
    end
    return r
end
local function candidates(key,p,only)
    local j,e=one(api.job,key)
    if not j then return nil,e end
    local src,err=list(api.workers,p,j.labor_id)
    if not src then return nil,err end
    local rows={}
    for _,u in ipairs(src.rows) do
        local r=restrict(u,j)
        if not only or r.screening=='candidate' then rows[#rows+1]=r end
    end
    src.rows=rows
    src.job_id=key
    src.complete=false
    src.confidence='inferred'
    return src
end
function jobCandidates(_,key,p) return candidates(key,p,false) end
function availableWorkers(_,key,p) return candidates(key,p,true) end

function jobRequirements(_,key) return one(api.job,key) end
local function progress(j)
    local state=j.suspended and 'suspended' or not j.worker_id and 'waiting'
        or j.working and 'working' or 'assigned'
    return {id=j.id,job_id=j.id,job=j.job,worker_id=j.worker_id,state=state,tick=j.tick,
        timer=j.timer,max_duration=j.max_duration,fetching=j.fetching,building_id=j.building_id,
        order_id=j.order_id,confidence='inferred',percent='unknown',complete=false}
end
function jobProgress(m,key)
    local j,e=jobRequirements(m,key)
    if not j then return nil,e end
    return progress(j)
end
function jobDependencies(m,key)
    local j,e=jobRequirements(m,key)
    if not j then return nil,e end
    local r={id=j.id,job_id=j.id,building_id=j.building_id,built=j.built,
        order_id=j.order_id,items=j.attachments,tick=j.tick,complete=false,
        prerequisite_jobs='unknown'}
    if j.order_id then
        r.order_dependencies,r.order_error=workOrderDependencies(m,j.order_id)
    end
    return r
end
local function classify(line)
    if line.fuel_material then return 'fuel_material' end
    if line.empty and (line.food_storage or line.type=='BARREL' or line.type=='BUCKET'
            or line.type=='BOX' or line.type=='FLASK') then return 'empty_container' end
    if line.tool_use or line.type=='TOOL' then return 'tool' end
    return 'material'
end
function jobDiagnosis(m,key,p)
    local j,e=jobRequirements(m,key)
    if not j then return nil,e end
    local r=progress(j)
    r.requirements=j.requirements
    r.blockers={}
    local blocked=r.blockers
    if j.suspended then reason(blocked,'suspended','confirmed') end
    if not j.worker_id then reason(blocked,'unassigned','confirmed') end
    if j.built==false then reason(blocked,'building_incomplete','confirmed') end
    if j.item_lost then reason(blocked,'item_lost','confirmed') end
    if j.profile and j.profile.labor_blocked then reason(blocked,'labor_blocked','confirmed') end
    if j.worker_id then
        local u,err=one(api.worker_info,j.worker_id,j.labor_id)
        if u then
            r.worker=restrict(u,j)
            if u.job_id and u.job_id~=key then reason(blocked,'worker_busy','confirmed') end
            if j.pos then
                r.access=m:canReach(j.worker_id,j.pos)
                if r.access and r.access.within_burrows==false then
                    reason(blocked,'outside_burrows','inferred')
                end
                if r.access and r.access.connected==false and not r.access.stale then
                    reason(blocked,'disconnected_groups','inferred')
                end
            end
        elseif err=='unit_not_found' then reason(blocked,'worker_missing','confirmed') end
    end
    local attached={}
    r.attachments=j.attachments
    for index,a in ipairs(j.attachments) do
        if a.missing then reason(blocked,'missing_attachment','confirmed')
        elseif a.requirement then attached[a.requirement]=true end
        if index<=8 and a.id then
            local item,err=m:itemAvailability(a.id)
            if item then
                -- A job normally claims its own ingredients. Only another
                -- job's explicit reference is evidence of shared use.
                for _,ref in ipairs(item.jobs) do
                    if ref.id~=key and ref.item_id==a.id then
                        reason(blocked,'shared_item_reference','confirmed',{item_id=a.id,other_job=ref.id})
                    end
                end
                if item.forbidden then reason(blocked,'attached_forbidden','confirmed',{item_id=a.id}) end
            else a.availability_error=err end
        end
    end
    if p~=nil then
        local sample,err=inspect(m,j.links,j.requirements,p)
        if not sample then return nil,err end
        r.inventory=sample
    end
    for _,line in ipairs(j.requirements) do
        if j.complete and not attached[line.index] and not j.working and (line.quantity or 0)>0 then
            local detail={index=line.index,required=line.quantity,item_type=line.type}
            local count=r.inventory and r.inventory.type_counts[line.type]
            local code='unassigned_'..classify(line)
            local confidence='inferred'
            if count and count.available==0 then
                if count.occupied>0 then code='sample_contains_occupied_inputs'
                elseif count.unknown>0 or count.quantity_unknown or r.inventory.uncertain then
                    code,confidence='input_availability_unknown','unknown'
                elseif count.observed>0 then code='no_available_input_in_sample' end
            elseif count and count.available>0 and count.at_linked_source==0 and j.links
                    and #j.links.take_from_pile>0 then
                if not j.links.complete or r.inventory.uncertain or count.unknown>0 or count.quantity_unknown then
                    code,confidence='linked_input_unknown','unknown'
                else code='no_linked_input_in_sample' end
            end
            reason(blocked,code,confidence,detail)
        end
    end
    r.unknown={'scheduler','fuel','prerequisite_jobs','exact_material_match','native_path'}
    if not j.complete then r.unknown[#r.unknown+1]='partial_requirements' end
    if #j.attachments>8 then r.unknown[#r.unknown+1]='remaining_item_links' end
    if #blocked==0 then reason(blocked,'cause_unknown','unknown') end
    return r
end
function jobBlockers(m,key,p) return jobDiagnosis(m,key,p) end
