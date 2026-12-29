--@ module=true
-- DF records are borrowed only during the current call. No pointer, vector,
-- iterator or host callback survives a return to a mod.
local lib='internal/anvilweave/'
local host=reqscript(lib..'hosts')
local items=reqscript(lib..'host-items')
local buildings=reqscript(lib..'host-buildings')
local jobs=reqscript(lib..'host-jobs')
local units=reqscript(lib..'host-units')
local skills=reqscript(lib..'skills')
local function sub(o,k) return o[k] end
local function get(o,k)
    if o~=nil and k~=nil then
        local ok,value=pcall(sub,o,k)
        if ok then return value end
    end
    return nil
end
local function primitive(v)
    if type(v)=='string' or type(v)=='number' or type(v)=='boolean' then return v end
    return nil
end
local function valid(v) return math.type(v)=='integer' and v>=0 and v<=2147483647 end
local function id(v) if valid(v) then return v end end
local function enum(e,n)
    local token=get(e,n)
    if type(token)=='string' then return token end
end
-- A nil result from a predicate is a legitimate filtered row. In a vector,
-- however, a failed conversion means a source slot was not accounted for.
local function slice(src,offset,limit,read,indexed,private_tags,mode)
    if not src then return nil,'unsupported_host' end
    local n=#src
    local base=type(src)=='table' and src[0]==nil and 1 or 0
    local last=math.min(offset+limit,n)
    local result={rows={},offset=offset,next_offset=last,done=last==n,
        complete=last==n and offset==0,unreadable=0,scanned=math.max(0,last-offset),size=n}
    if indexed then
        if offset>n then result.shifted=true;result.complete=false
        elseif offset>0 then result.previous=id(get(src[base+offset-1],'id')) end
        if private_tags then result.tags={} end
    end
    for i=offset,last-1 do
        local value=src[base+i]
        local row
        if value~=nil then
            if indexed then result.last=value.id end
            row=read(value,i)
            if row~=nil then
                local slot=mode=='filter' and i-offset+1 or #result.rows+1
                result.rows[slot]=row
                if result.tags then
                    local ok,tag=pcall(host.instance_stamp,value)
                    if ok then result.tags[row.id]=tag end
                end
            end
        end
        if value==nil or mode and row==nil then
            result.unreadable=result.unreadable+1
            result.complete=false
            if mode=='filter' then
                result.unknown_indices=result.unknown_indices or {}
                result.unknown_indices[#result.unknown_indices+1]=i
            end
        end
    end
    result.partial=offset~=0 or last<n
    return result
end
local function vector(source,cap,read)
    local page=slice(source,0,cap,read,false,false,'vector')
    if page then return page.rows,page.complete end
    return {},false
end
local function bits(src)
    local out={}
    if type(src)=='userdata' or type(src)=='table' then
        for k,v in pairs(src) do
            if type(k)=='string' and (v==true or v==1) then out[#out+1]=k end
        end
    end
    table.sort(out)
    return out
end
local function criteria(r,i)
    local flags={}
    for n=1,5 do
        for _,v in ipairs(bits(get(r,'flags'..n))) do flags[#flags+1]=v end
    end
    return {index=i,type=enum(df.item_type,r.item_type),type_id=r.item_type,subtype=r.item_subtype,
        mat_type=r.mat_type,mat_index=r.mat_index,flags=flags,
        reaction_class=primitive(get(r,'reaction_class')),ore=id(get(r,'metal_ore')),
        tool_use=id(get(r,'has_tool_use')),min_dimension=primitive(get(r,'min_dimension'))}
end
local function condition(r,i)
    local c=criteria(r,i)
    c.comparison=enum(df.logic_condition_type,r.compare_type)
    c.comparison_id=r.compare_type
    c.value=r.compare_val
    c.satisfaction='unknown'
    return c
end
local function relation(r)
    return {order_id=id(r.order_id),condition_id=r.condition,
        condition=enum(df.workquota_order_condition_type,r.condition),satisfaction='unknown'}
end
local function summary(o)
    local n,left=o.amount_total,o.amount_left
    return {id=o.id,source='manager_order',job=enum(df.job_type,o.job_type),job_type=o.job_type,
        reaction=o.reaction_name~='' and o.reaction_name or nil,item_type=enum(df.item_type,o.item_type),
        item_type_id=o.item_type,item_subtype=o.item_subtype,mat_type=o.mat_type,mat_index=o.mat_index,
        target=n,remaining=left,completed=valid(n) and n>0 and valid(left) and n>=left and n-left or nil,
        frequency=enum(df.workquota_frequency_type,o.frequency),frequency_id=o.frequency,
        active=o.status.active,validated=o.status.validated,workshop_id=id(o.workshop_id),
        max_workshops=o.max_workshops,condition_count=#o.item_conditions,
        dependency_count=#o.order_conditions,confidence='confirmed'}
end
local function orders() return get(get(df.global.world,'manager_orders'),'all') end

-- Narrow edit surfaces. Capture plain evidence only, and resolve the native
-- target afresh for authorization, execution and readback. No native reference
-- or address is returned to a client.
local control_ui
function directive_supported(kind)
    if kind=='order_amount' then kind='order' end
    return jobs.directive_supported(kind) and (kind=='priority' or kind=='order' and orders()~=nil)
end
local function posted(key)
    local j,err=jobs.directive_target('priority',key)
    if not j then return nil,err end
    local f,p=j.flags,j.pos
    if f.special~=false or f.suspend~=false or f.working~=false or f.fetching~=false
            or f.item_lost~=false or type(f.do_now)~='boolean' then return nil,'job_unavailable' end
    if not p or not valid(p.x) or not valid(p.y) or not valid(p.z)
            or not host.valid_tile(p.x,p.y,p.z) or not host.tile_visible(p.x,p.y,p.z) then
        return nil,'hidden_target'
    end
    local tag=host.instance_stamp(j)
    if not tag or not valid(j.job_type) then return nil,'identity_unknown' end
    return {stamp=tag,id=key,job=j.job_type,order_id=j.order_id,posting=j.posting_index,
        x=p.x,y=p.y,z=p.z,reaction=j.reaction_name,value=f.do_now},j
end
-- Detach the order and its conditions before authorizing a quantity change.
-- Do not chase arbitrary native objects or retain pointers in a ticket.
local order_records={status=true,specflag=true,specdata=true,encrust_flags=true,
    construct_building_flags=true,clean_patient_flags=true,clean_self_flags=true,
    place_track_vehicle_flags=true,gather_flags=true,drink_item_flags=true,
    interrogation_flags=true,weave_cloth_flags=true,link_building_to_trigger_flags=true,
    carve_track_flags=true,job_details_flags=true,job_details_item_flags2=true,
    material_category=true,art_spec=true,items=true,elements=true,item_conditions=true,
    order_conditions=true,flags1=true,flags2=true,flags3=true,flags4=true,flags5=true,contains=true}
function order_evidence(o)
    local budget=8192
    local function detach(src,depth)
        if depth>5 then return nil end
        local out={}
        for k,v in pairs(src) do
            budget=budget-1
            if budget<0 or (type(k)~='string' and math.type(k)~='integer') then return nil end
            -- Both mutable fields are checked separately before every write.
            if depth~=0 or (k~='amount_total' and k~='amount_left') then
                if v==nil then
                    -- Absent optional fields compare as absent.
                elseif primitive(v)~=nil then
                    if type(v)=='string' and #v>4096 then return nil end
                    out[k]=v
                elseif (type(v)=='userdata' or type(v)=='table') and (order_records[k] or valid(k)) then
                    out[k]=detach(v,depth+1)
                    if not out[k] then return nil end
                else return nil end
            end
        end
        return out
    end
    local snapshot=detach(o,0)
    if not snapshot or not snapshot.item_conditions or not snapshot.order_conditions then return nil end
    return snapshot
end
local function same_evidence(a,b)
    if type(a)~='table' or type(b)~='table' then return a==b end
    for k,v in pairs(a) do if not same_evidence(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function idle_order(key,amount,intermediate)
    local list=orders()
    if #list>4096 then return nil,'scan_limit' end
    local base=type(list)=='table' and list[0]==nil and 1 or 0
    local o
    for i=base,base+#list-1 do
        local row=list[i]
        if not row or not valid(row.id) then return nil,'identity_unknown' end
        if row.id==key then
            if o then return nil,'ambiguous_target' end
            o=row
        end
    end
    if not o then return nil,'missing_target' end
    if o.status.active~=false or o.status.validated~=true or o.workshop_id~=-1
        or not valid(o.amount_total) or o.amount_total==0 or not valid(o.amount_left) or o.amount_left==0
        or (not intermediate and o.amount_total~=o.amount_left) then
        return nil,'order_unavailable'
    end
    if not valid(o.max_workshops) or o.max_workshops>16 then return nil,'unsupported_limit' end
    local idle,why=jobs.directive_target('order',key)
    if not idle then return nil,why end
    local tag=host.instance_stamp(o)
    if not tag or not valid(o.job_type) then return nil,'identity_unknown' end
    if amount then
        if o.amount_total>9999 or o.amount_left>9999 or o.finished_year~=-1 or o.finished_year_tick~=-1 then
            return nil,'order_unavailable'
        end
        if #o.item_conditions>128 or #o.order_conditions>128 then return nil,'scan_limit' end
        local evidence=order_evidence(o)
        if not evidence then return nil,'identity_unknown' end
        return {id=key,stamp=tag,evidence=evidence,value=o.amount_total},o
    end
    return {stamp=tag,id=key,job=o.job_type,reaction=o.reaction_name,
        item=o.item_type,subtype=o.item_subtype,mat_type=o.mat_type,mat_index=o.mat_index,
        amount=o.amount_total,frequency=o.frequency,conditions=#o.item_conditions,
        dependencies=#o.order_conditions,value=o.max_workshops},o
end
local function read_directive(kind,key)
    if kind=='priority' then return posted(key) end
    if kind=='order' then return idle_order(key) end
    if kind=='order_amount' then return idle_order(key,true) end
    return nil,'unsupported_action'
end
function same_directive(a,b)
    for key,value in pairs(a) do if key~='value' and not same_evidence(value,b[key]) then return false end end
    for key in pairs(b) do if a[key]==nil then return false end end
    return true
end
-- Maintain 0 < left <= total even between the two setters. Reacquire the
-- object after each mutation and compare the entire non-quantity witness.
-- Only the exact one-field intermediate state may be compensated.
local function change_amount(before,obj,desired)
    local old=before.value
    local first,second='amount_total','amount_left'
    if desired<old then first,second=second,first end
    local function reacquire()
        if not control_ui.input_allowed() or control_ui.pause_state()~=true then return end
        local state,row=idle_order(before.id,true,true)
        if state and same_directive(before,state) then return row end
    end
    local function set(row,key,value) row[key]=value end
    local ok=pcall(set,obj,first,desired)
    local current=reacquire()
    if not current then return nil,'unconfirmed' end
    if current[first]==old and current[second]==old then return nil,'write_not_applied' end
    if current[first]~=desired or current[second]~=old then return nil,'unconfirmed' end
    if ok then
        pcall(set,current,second,desired)
        current=reacquire()
        if not current then return nil,'unconfirmed' end
        if current[first]==desired and current[second]==desired then return true end
        if current[first]~=desired or current[second]~=old then return nil,'unconfirmed' end
    end
    pcall(set,current,first,old)
    current=reacquire()
    if current and current[first]==old and current[second]==old then return nil,'rolled_back' end
    return nil,'unconfirmed'
end
function directive(kind,key,grant,desired)
    control_ui=control_ui or reqscript(lib..'host-ui')
    if not control_ui.input_allowed() then return nil,'ui_busy' end
    if control_ui.pause_state()~=true then return nil,'pause_required' end
    local before,obj=read_directive(kind,key)
    if not before then return nil,obj end
    if not grant then return before end
    if not same_directive(grant,before) then return nil,'target_changed' end
    if before.value~=grant.value or desired==before.value then return nil,'state_changed' end
    if kind=='priority' and type(desired)=='boolean' then
        obj.flags.do_now=desired
    elseif kind=='order' and valid(desired) and desired<=16 then
        obj.max_workshops=desired
    elseif kind=='order_amount' and valid(desired) and desired>0 and desired<=9999 then
        return change_amount(before,obj,desired)
    else return nil,'invalid_request' end
    local after=read_directive(kind,key)
    if after and same_directive(before,after) and after.value==desired then return true end
    return nil,'unconfirmed'
end

function order_page(offset,limit,private_tags)
    return slice(orders(),offset,limit,summary,true,private_tags)
end
local function describe_order(o)
    local row=summary(o)
    local a,b
    row.conditions,a=vector(o.item_conditions,128,condition)
    row.dependencies,b=vector(o.order_conditions,128,relation)
    row.complete=a and b
    row.material_flags=bits(get(o,'material_category'))
    return row
end
function order(key)
    local v=orders()
    if not v then return nil,'unsupported_host' end
    local n=0
    -- Reordering by players means this vector is not sorted by id.
    for _,o in ipairs(v) do
        n=n+1
        if n>4096 then return nil,'scan_limit' end
        if o.id==key then return describe_order(o) end
    end
    return nil,'order_not_found'
end
-- Read-only planning. Do not call directive(), a console script, native
-- allocation, or manager validation. Public summaries are not clone payloads.
-- Extra checks are opt-in. Retain only plain process-local evidence for the
-- review, never the manager, native condition or queue. No ID is reserved.
local function review_queue(key,o,state)
    control_ui=control_ui or reqscript(lib..'host-ui')
    if not control_ui.input_allowed() then return nil,'ui_busy' end
    if control_ui.pause_state()~=true then return nil,'pause_required' end
    local manager=df.global.world.manager_orders
    local list,next_id=manager.all,manager.manager_order_next_id
    if not valid(next_id) or next_id>=2147483647 then return nil,'allocator_unknown' end
    local count=#list
    if count>4096 then return nil,'scan_limit' end
    local base=type(list)=='table' and list[0]==nil and 1 or 0
    local seen,ids,budget={},{},8192
    for i=base,base+count-1 do
        local row=list[i]
        if not row or not valid(row.id) then return nil,'identity_unknown' end
        if seen[row.id] then return nil,'ambiguous_target' end
        if row.id>=next_id then return nil,'allocator_conflict' end
        seen[row.id],ids[#ids+1]=true,row.id
        local links=row.order_conditions
        if not links then return nil,'identity_unknown' end
        budget=budget-#links
        if #links>128 or budget<0 then return nil,'scan_limit' end
        local first=type(links)=='table' and links[0]==nil and 1 or 0
        for j=first,first+#links-1 do
            local link=links[j]
            if not link or not valid(link.order_id) then return nil,'identity_unknown' end
            if link.order_id==key then return nil,'linked_order' end
            if link.order_id==next_id then return nil,'allocator_conflict' end
        end
    end
    if not seen[key] then return nil,'missing_target' end
    local conditions=o.item_conditions
    local first=type(conditions)=='table' and conditions[0]==nil and 1 or 0
    local stamps={}
    for j=first,first+#conditions-1 do
        local condition=conditions[j]
        if not valid(condition.compare_type) or not enum(df.logic_condition_type,condition.compare_type)
            or not valid(condition.compare_val) or condition.compare_val>9999
            or #condition.contains~=0 then return nil,'unsupported_condition' end
        local stamp=host.instance_stamp(condition)
        if not stamp then return nil,'identity_unknown' end
        stamps[#stamps+1]=stamp
    end
    state.queue,state.next_id,state.conditions=ids,next_id,stamps
    return state
end
function order_plan(key,index,review)
    local evidence,o=idle_order(key,true)
    if not evidence then return nil,o end
    if #o.order_conditions~=0 then return nil,'linked_order' end
    local row=describe_order(o)
    if not row.complete then return nil,'partial_read' end
    if not row.job or not row.frequency then return nil,'unsupported_template' end
    if index~=nil then
        if index>=row.condition_count then return nil,'condition_not_found' end
        local c=row.conditions[index+1]
        if not c or c.index~=index then return nil,'partial_read' end
        local v=o.item_conditions
        local base=type(v)=='table' and v[0]==nil and 1 or 0
        local native=v[index+base]
        if not c.comparison or not valid(c.comparison_id) or not valid(c.value) or c.value>9999
            or native.compare_val~=c.value or native.compare_type~=c.comparison_id
            or #native.contains~=0 then return nil,'unsupported_condition' end
    end
    if review then
        local state,why=review_queue(key,o,evidence)
        if not state then return nil,why end
        return row,nil,state
    end
    return row
end
function order_jobs(key)
    local out={rows={},complete=true,order_id=key,source='job.order_id',scanned=0}
    for j in jobs.each() do
        if out.scanned>=4096 or #out.rows==256 then out.complete=false;break end
        out.scanned=out.scanned+1
        local oid=get(j,'order_id')
        if oid==nil then out.complete=false end
        if oid==key then
            local b=jobs.holder(j)
            out.rows[#out.rows+1]={id=j.id,job=enum(df.job_type,j.job_type),
                building_id=b and b.id,confidence='confirmed'}
        end
    end
    return out
end
local function kind(b) return enum(df.building_type,buildings.kind(b)) end
local function is_shop(k) return k=='Workshop' or k=='Furnace' end
local function node(b,k)
    return {id=b.id,type=k,x1=b.x1,x2=b.x2,y1=b.y1,y2=b.y2,z=b.z,
        name=buildings.name(b),stockpile_number=primitive(get(b,'stockpile_number'))}
end
local function find_building(key,pile)
    local b=buildings.find(key)
    if not b then return nil,'building_not_found' end
    local k=kind(b)
    if (pile and k=='Stockpile') or (not pile and is_shop(k)) then return b end
    return nil,'wrong_building_type'
end
function stockpile_page(offset,limit,private_tags)
    local v=buildings.stockpiles()
    if v then
        return slice(v,offset,limit,function(b) return node(b,'Stockpile') end,true,private_tags)
    end
    return slice(buildings.all(),offset,limit,function(b)
        if kind(b)=='Stockpile' then return node(b,'Stockpile') end
    end,true,private_tags)
end
local function read_links(b,k)
    local v=is_shop(k) and get(get(b,'profile'),'links') or get(b,'links')
    local r={id=b.id,type=k,complete=true}
    for _,key in ipairs{'take_from_pile','give_to_pile','take_from_workshop','give_to_workshop'} do
        local rows,done=vector(get(v,key),128,function(other) return other.id end)
        r[key]=rows
        r.complete=r.complete and done
    end
    if k=='Stockpile' then
        r.use_links_only=get(get(b,'stockpile_flag'),'use_links_only')
        if type(r.use_links_only)~='boolean' then r.use_links_only=nil;r.complete=false end
    end
    return r
end
function graph_page(offset,limit)
    return slice(buildings.all(),offset,limit,function(b)
        local k=kind(b)
        if is_shop(k) or k=='Stockpile' then return read_links(b,k) end
    end)
end
function pile(key,links_only)
    local b,err=find_building(key,true)
    if not b then return nil,err end
    if links_only then return read_links(b,'Stockpile') end
    local r=node(b,'Stockpile')
    r.links=read_links(b,'Stockpile')
    local st=get(b,'storage')
    for _,k in ipairs{'max_barrels','max_bins','max_wheelbarrows'} do r[k]=get(st,k) end
    r.complete=r.links.complete and r.max_bins~=nil and r.max_wheelbarrows~=nil and r.max_barrels~=nil
    return r
end
local quality_groups={ammo=true,armor=true,furniture=true,weapons=true,finished_goods=true,finished=true}
local function quality_vector(p)
    return type(p)=='table' and p.size==7 and p.complete
end
local function quality_flag(v)
    if v==true or v==false or v==0 or v==1 then return v end
end
function settings(key,category,offset,limit)
    local b,err=find_building(key,true)
    if not b then return nil,err end
    local s=get(b,'settings')
    if not s or not get(s,'flags') then return nil,'unsupported_host' end
    local r={id=key,enabled_categories=bits(s.flags),filters={},complete=true}
    -- Category vectors are indexed in the world's raw order. Retain the
    -- zero-based offset to distinguish a disabled filter from a missing one.
    for group,fields in pairs(s) do
        if type(group)=='string' and group~='flags' and (not category or group==category) then
            local record={enabled=get(s.flags,group)}
            r.filters[group]=record
            for name,value in pairs(fields) do
                if type(name)=='string' then
                    if primitive(value)~=nil then record[name]=value
                    elseif value~=nil then
                        local quality=name=='quality_core' or name=='quality_total'
                        local p=slice(value,offset,limit,quality and quality_flag or primitive,false,false,'filter')
                        record[name]=p
                        if not p or not p.complete then r.complete=false end
                    end
                end
            end
            -- DF 53.18 has two independent seven-entry quality filters.
            -- A missing vector cannot be interpreted as all qualities off.
            if quality_groups[group] or record.quality_core or record.quality_total then
                record.quality_known=quality_vector(record.quality_core) and quality_vector(record.quality_total)
                if not record.quality_known or type(record.enabled)~='boolean' then r.complete=false end
            end
        end
    end
    if category and not r.filters[category] then return nil,'invalid_query' end
    return r
end
function capacity(key,offset,limit)
    local b,err=find_building(key,true)
    if not b then return nil,err end
    local width,height=b.x2-b.x1+1,b.y2-b.y1+1
    if width<=0 or height<=0 then return nil,'unsupported_host' end
    local n=width*height
    local r={id=key,offset=offset,next_offset=math.min(n,offset+limit),size=n,
        tiles=0,occupied_tiles=0,unknown_tiles=0,unit='map_tile'}
    for i=offset,r.next_offset-1 do
        local x,y=b.x1+i%width,b.y1+i//width
        if buildings.contains(b,x,y) then
            r.tiles=r.tiles+1
            local block=host.tile_block(x,y,b.z)
            local a,c=x%16,y%16
            if not block or block.designation[a][c].hidden or block.occupancy[a][c].item==nil then
                r.unknown_tiles=r.unknown_tiles+1
            elseif block.occupancy[a][c].item then r.occupied_tiles=r.occupied_tiles+1 end
        end
    end
    r.done=r.next_offset==n
    r.complete=r.done and offset==0 and r.unknown_tiles==0
    r.unoccupied_tiles=r.tiles-r.occupied_tiles-r.unknown_tiles
    return r
end
local function labor_for(j,job)
    local attrs=get(get(df.job_type,'attrs'),j.job_type)
    local labor=id(get(attrs,'labor'))
    local ok,key=pcall(skills.job_skill,job)
    if not ok then key=nil end
    if not labor and key then
        labor=id(get(get(get(df.job_skill,'attrs'),get(df.job_skill,key)),'labor'))
    end
    return labor,key
end
local function profile(b,labor)
    local p=get(b,'profile')
    if not p then return nil end
    local list,complete=vector(get(p,'permitted_workers'),256,id)
    local r={permitted_workers=list,complete=complete,min_level=p.min_level,max_level=p.max_level,
        max_general_orders=p.max_general_orders,block_general_orders=get(get(p,'flags'),'block_general_orders')}
    if labor then r.labor_blocked=get(get(p,'blocked_labors'),labor) end
    return r
end
local function requirement(obj,i)
    local r=criteria(obj,i)
    r.quantity=obj.quantity
    r.empty=get(get(obj,'flags1'),'empty')
    r.food_storage=get(get(obj,'flags3'),'food_storage')
    local coal=get(df.builtin_mats,'COAL')
    if coal~=nil and r.type=='BAR' and r.mat_type==coal then r.fuel_material=true end
    return r
end
local function attachment(r)
    local obj=items.live(r.item)
    return {id=obj and obj.id,role=enum(df.job_role_type,r.role),requirement=id(r.job_item_idx),missing=not obj}
end
local function raw_job(j)
    local worker,b=jobs.worker(j),jobs.holder(j)
    local pos=j.pos
    local name=enum(df.job_type,j.job_type)
    local labor,skill=labor_for(j,name)
    local flags=j.flags
    local r={id=j.id,job=name,order_id=id(get(j,'order_id')),worker_id=worker and worker.id,
        building_id=b and b.id,reaction=j.reaction_name,timer=j.completion_timer,max_duration=get(j,'maxdur'),
        suspended=flags.suspend,working=flags.working,fetching=flags.fetching,item_lost=flags.item_lost,
        do_now=get(flags,'do_now'),
        labor_id=labor,labor=enum(df.unit_labor,labor),skill=skill}
    if pos and valid(pos.x) and valid(pos.y) and valid(pos.z) and host.valid_tile(pos.x,pos.y,pos.z)
            and host.tile_visible(pos.x,pos.y,pos.z) then
        r.pos={x=pos.x,y=pos.y,z=pos.z}
    end
    local a,c
    r.requirements,a=vector(get(get(j,'job_items'),'elements'),64,requirement)
    r.attachments,c=vector(j.items,128,attachment)
    r.complete=a and c
    if b then
        r.built=buildings.complete(b)
        if is_shop(kind(b)) then
            r.profile=profile(b,labor)
            r.links=read_links(b,kind(b))
        end
    end
    return r
end
function job(key)
    local n=0
    for j in jobs.each() do
        n=n+1
        if n>8192 then return nil,'scan_limit' end
        if j.id==key then return raw_job(j) end
    end
    return nil,'job_not_found'
end
function workshop(key,outputs)
    local b,err=find_building(key,false)
    if not b then return nil,err end
    local k=kind(b)
    local r={id=b.id,type=k,links=read_links(b,k),built=buildings.complete(b),profile=profile(b)}
    local done
    if outputs then
        r.contents,done=vector(get(b,'contained_items'),128,function(ref)
            local item=items.live(ref.item)
            if item then return {id=item.id,type=enum(df.item_type,items.kind(item)),use_mode=ref.use_mode} end
        end)
        r.backlog='unknown'
    else
        r.jobs,done=vector(b.jobs,16,raw_job)
        for _,j in ipairs(r.jobs) do if not j.complete then done=false end end
    end
    r.complete=done and r.links.complete
    return r
end
function pile_contains(key,pos)
    local b=find_building(key,true)
    return b and pos.z==b.z and pos.x>=b.x1 and pos.x<=b.x2
        and pos.y>=b.y1 and pos.y<=b.y2 and buildings.contains(b,pos.x,pos.y) or false
end
local function labor_list(values)
    if not values or not df.unit_labor then return nil end
    local r={enabled={},disabled={},unknown={}}
    local n=df.unit_labor._last_item
    if not valid(n) or n>1024 then return nil end
    for i=0,n do
        local name=enum(df.unit_labor,i)
        if name then
            local v=get(values,i)
            local list=v==true and r.enabled or v==false and r.disabled or r.unknown
            list[#list+1]=name
        end
    end
    r.complete=#r.unknown==0
    return r
end
function labors(key)
    local u=host.find_unit(key)
    if not u then return nil,'unit_not_found' end
    local r=labor_list(get(u.status,'labors'))
    if not r then return nil,'unsupported_host' end
    r.id=u.id
    return r
end
function details(offset,limit,key)
    if key and not host.find_unit(key) then return nil,'unit_not_found' end
    local li=get(get(df.global,'plotinfo'),'labor_info')
    local page=slice(get(li,'work_details'),offset,limit,function(d,i)
        local assigned,complete=vector(d.assigned_units,512,id)
        local found=not key
        for _,uid in ipairs(assigned) do if uid==key then found=true end end
        if not found and complete then return end
        local r={id=i,name=d.name,mode=d.flags.mode,icon=d.icon,
            complete=complete,explicit_assignment=key and found or nil}
        if not key then r.assigned_units=assigned end
        local labor=labor_list(d.allowed_labors)
        r.labors=labor and labor.enabled
        r.complete=r.complete and labor~=nil and labor.complete
        return r
    end)
    if not page then return nil,'unsupported_host' end
    for _,r in ipairs(page.rows) do if not r.complete then page.complete=false end end
    return page
end
local function worker(u,labor)
    local assigned=units.current_job(u)
    local r={id=u.id,job_id=assigned and assigned.id,citizen=host.is_citizen(u),
        active=host.is_active(u),alive=host.is_alive(u),eligible=host.eligible_worker(u,labor),
        squad_id=id(get(get(u,'military'),'squad_id')),labor_id=labor,
        pain=get(get(u,'counters'),'pain'),unconscious=get(get(u,'counters'),'unconscious')}
    if labor then r.labor_enabled=get(get(u.status,'labors'),labor) end
    r.burrow_ids,r.burrows_complete=vector(get(u,'burrows'),64,id)
    return r
end
function worker_info(key,labor)
    local u=host.find_unit(key)
    if not u then return nil,'unit_not_found' end
    return worker(u,labor)
end
function workers(offset,limit,labor)
    local list=get(get(df.global.world,'units'),'active')
    return slice(list,offset,limit,function(u)
        if host.is_citizen(u) then return worker(u,labor) end
    end)
end
