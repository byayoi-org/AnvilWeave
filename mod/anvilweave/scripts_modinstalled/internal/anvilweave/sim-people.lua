--@ module=true
-- On-demand public observations. Only a bounded per-reader sample of numerical
-- stress and need readings survives a call. No save writes or pollers.
local host=reqscript('internal/anvilweave/host-people')
local hosts=reqscript('internal/anvilweave/hosts')
local clock=reqscript('internal/anvilweave/host-time')
local function id(v) return math.type(v)=='integer' and v>=0 and v<=2147483647 end
local function plain(v) return type(v)=='table' and not getmetatable(v) end
local function position(pos)
    return plain(pos) and id(pos.x) and id(pos.y) and id(pos.z)
        and pos.x<=32767 and pos.y<=32767 and pos.z<=32767
end
local function options(filter,allowed)
    if filter==nil then return {offset=0,limit=64,scan_budget=256} end
    if not plain(filter) then return end
    local f={offset=0,limit=64,scan_budget=256}
    for k,v in pairs(filter) do
        if k=='offset' then
            if not id(v) then return end
        elseif k=='limit' then
            if not id(v) or v<1 or v>128 then return end
        elseif k=='scan_budget' then
            if not id(v) or v<1 or v>256 then return end
        elseif not allowed or not allowed[k] then return
        elseif k=='after_id' or k=='patient_id' or k=='location_id' then
            if not id(v) then return end
        elseif type(v)~='string' or #v<1 or #v>80 then return end
        f[k]=v
    end
    return f
end

-- Offsets count inspected input slots, even when a predicate rejects one.
-- A gap or malformed entry cannot turn into a definitive empty result.
local function page(total,f,reader,boundary)
    local p={total=total,size=total,rows={},offset=f.offset,scanned=0,unreadable=0,shifted=f.offset>total}
    local n=f.offset
    if boundary and n>0 and n<=total then p.previous=boundary(n-1) end
    while n<total and p.scanned<f.scan_budget and #p.rows<f.limit do
        local row=reader(n)
        if row then
            row.confidence=row.confidence or 'confirmed'
            p.rows[#p.rows+1]=row
            if row.parts_truncated or row.text_truncated or row.assignments_truncated
                    or row.references_truncated or row.complete==false then p.partial=true end
        elseif row==nil then p.unreadable=p.unreadable+1 end
        p.scanned,n=p.scanned+1,n+1
    end
    p.done=n>=total
    if boundary and p.scanned>0 then p.last=boundary(n-1) end
    p.skipped,p.truncated=p.unreadable,p.partial==true
    p.complete=p.unreadable==0 and not p.truncated and not p.shifted
    p.full=p.complete and p.done and f.offset==0
    if not p.done then p.next_offset=n end
    return p
end

local function read(fn,...)
    local h=hosts.info()
    if not hosts.accepts('fortress-lua',h,h.dfhack) then return nil,'unsupported_host' end
    if not hosts.in_fortress() then return nil,'unavailable' end
    local ok,a,b=pcall(fn,...)
    if not ok then return nil,'unsupported_host' end
    if not a then return nil,b or 'unknown_record' end
    a.confidence=a.confidence or (a.unreadable and a.unreadable>0 and 'unknown' or 'confirmed')
    return a
end
local function for_unit(client,n,fn,...)
    if not id(n) then return nil,'invalid_unit_id' end
    local unit=host.unit(n)
    if not unit then return nil,'unit_unavailable' end
    return fn(client,unit,...)
end
local function mental(u)
    local p=host.personality(u)
    if not p then return nil,'no_personality' end
    return p
end
local function mark_emotion(row)
    if not row then return row end
    local f=row.flags
    if f.remembered_shortterm~=nil and f.remembered_longterm~=nil and f.remembered_reflected_on~=nil then
        row.recalled=f.remembered_shortterm or f.remembered_longterm or f.remembered_reflected_on
    end
    if row.divider and row.divider~=0 then
        row.valence=row.divider<0 and 'positive' or 'negative'
        row.valence_confidence='inferred'
    end
    -- The raw integer is polymorphic. Do not resolve an arbitrary subthought
    -- as a person or event by looking for a matching number.
    if id(row.subthought) then
        if row.thought=='Death' then row.related_histfig_id=row.subthought
        elseif row.thought=='WitnessDeath' then row.incident_id=row.subthought end
    end
    if row.related_histfig_id or row.incident_id then row.link_confidence='inferred' end
    return row
end
local function emotions(_,u,filter,thoughts)
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local p,why=mental(u)
    if not p then return nil,why end
    local vec=p.emotions
    local out=page(#vec,f,function(i)
        local index=#vec-1-i
        local row=mark_emotion(host.emotion(vec[index],'emotions',index))
        if row and thoughts then
            if row.recalled==nil then return nil end
            if row.recalled then return false end
        end
        return row
    end)
    out.unit_id=u.id
    return out
end
function unitEmotions(client,n,f) return read(for_unit,client,n,emotions,f,false) end
function unitThoughts(client,n,f) return read(for_unit,client,n,emotions,f,true) end

local function memories(_,u,filter)
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local p,why=mental(u)
    if not p then return nil,why end
    local bank=p.memories
    -- Newly embarked citizens may have a soul but no native memory bank.
    -- This says nothing about their experiences or the host version.
    if not bank then return nil,'memory_unavailable' end
    local keys={'core_memories','longterm','shortterm'}
    local total=0
    for _,key in ipairs(keys) do
        if not bank[key] then return nil,'memory_unavailable' end
        total=total+#bank[key]
    end
    local out=page(total,f,function(i)
        for _,key in ipairs(keys) do
            local v=bank[key]
            if i<#v then return mark_emotion(host.emotion(v[i],key,i)) end
            i=i-#v
        end
    end)
    out.unit_id=u.id
    out.source='native_memory'
    return out
end
function unitMemories(client,n,f) return read(for_unit,client,n,memories,f) end

local observed={}
function reset() observed={} end
function release(client) observed[client]=nil end
local function observation(client,u,tick)
    local hf,y,t=host.identity(u)
    if not hf or not y or not t then return {} end
    local reader=observed[client]
    if not reader or reader.tick>tick then
        reader={tick=tick,entries={},ring={},next=1}
        observed[client]=reader
    end
    reader.tick=tick
    local old=reader.entries[u.id]
    if not old then
        local idx=reader.next
        local evicted=reader.ring[idx]
        if evicted then reader.entries[evicted]=nil end
        reader.ring[idx]=u.id
        reader.next=idx%128+1
    end
    if not old or old.hf~=hf or old.year~=y or old.tick~=t then
        old={hf=hf,year=y,tick=t}
        reader.entries[u.id]=old
    end
    return old
end
local function stress(client,u,filter)
    local p,why=mental(u)
    if not p then return nil,why end
    local out,err=emotions(client,u,filter,false)
    if not out then return nil,err end
    local facts=host.stress(u,p)
    for k,v in pairs(facts) do out[k]=v end
    out.tick=clock.tick()
    out.causality='unknown'
    local prev=observation(client,u,out.tick)
    if prev.sample_tick and out.tick>prev.sample_tick then
        prev.previous_tick=prev.sample_tick
        prev.previous_stress=prev.stress
    end
    if prev.previous_tick then
        out.previous_tick=prev.previous_tick
        out.delta=out.stress-prev.previous_stress
    end
    prev.sample_tick,prev.stress=out.tick,out.stress
    return out
end
function unitStressFactors(client,n,f) return read(for_unit,client,n,stress,f) end
local function needs(client,u)
    local p,why=mental(u)
    if not p then return nil,why end
    local tick=clock.tick()
    local out=host.need_status(u,p,tick)
    if not out or not out.entries then return nil,'needs_unavailable' end
    local prev=observation(client,u,tick)
    local next_needs={}
    local function key(e) return tostring(e.id)..'/'..tostring(e.deity_id) end
    local seen={}
    for _,e in ipairs(out.entries) do
        local k=key(e)
        seen[k]=(seen[k] or 0)+1
    end
    for _,e in ipairs(out.entries) do
        e.duration_confidence='unknown'
        if e.need_level>0 then
            e.deficit=math.max(0,-e.focus_level)
            local k=key(e)
            if e.deficit>0 and seen[k]==1 then
                local first=(prev.needs and prev.needs[k]) or tick
                next_needs[k]=first
                e.first_observed_tick=first
                e.observed_span=tick-first
            end
        end
    end
    prev.needs=next_needs
    out.complete=true
    return out
end
function unitNeedStatus(client,n) return read(for_unit,client,n,needs) end

local category={CANCEL_JOB='job_cancelled',CITIZEN_DEATH='death',PET_DEATH='death',
    ADV_CREATURE_DEATH='death',UNABLE_TO_COMPLETE_BUILDING='construction_issue',
    JOBS_REMOVED_FROM_UNPOWERED_BUILDING='production_issue',CONSTRUCTION_SUSPENDED='construction_issue',
    CANNOT_CONSTRUCT='construction_issue',MASTERPIECE_CONSTRUCTION='masterpiece_construction',
    UNDEAD_ATTACK='attack',BEAST_AMBUSH='ambush',NIGHT_ATTACK_STARTS='attack'}
local function reports(filter,notices,combat)
    local f=options(filter,{type=true,category=true,after_id=true})
    if not f or combat and f.category and f.category~='combat' then return nil,'invalid_query' end
    local v=host.reports(notices)
    local function key(i)
        local r=v[#v-i-1]
        return r and r.id
    end
    local out=page(#v,f,function(i)
        local r=host.report(v[#v-i-1])
        if not r then return nil end
        local kind=r.type or ''
        r.category=category[kind] or (kind:match('^COMBAT_') and 'combat')
            or (kind:match('^AMBUSH_') and 'ambush') or 'other'
        if (f.after_id and r.id<=f.after_id) or (f.type and f.type~=kind)
                or (f.category and f.category~=r.category) or combat and r.category~='combat' then
            return false
        end
        return r
    end,key)
    out.source=notices and 'native_announcements' or 'native_reports'
    return out
end
function announcements(_,f) return read(reports,f,true,false) end
function gameReports(_,f) return read(reports,f,false,false) end
function combatReports(_,f) return read(reports,f,false,true) end

local function traffic(p)
    if not position(p) then return nil,'invalid_position' end
    local pos=host.visible_pos(p)
    if not pos then return nil,'hidden_tile' end
    return host.traffic(pos)
end
function trafficInfo(_,p) return read(traffic,p) end

local function burrow_info(n,p)
    if not id(n) then return nil,'invalid_burrow_id' end
    if p~=nil and not position(p) then return nil,'invalid_position' end
    if p and not host.visible_pos(p) then return nil,'hidden_tile' end
    local b=host.burrow_by_id(n)
    if not b or b.id~=n then return nil,'burrow_unavailable' end
    local row=host.burrow(b,p,true)
    row.complete=not row.units_truncated and row.active~=nil and (not p or row.contains~=nil)
    return row
end
function burrowInfo(_,n,p) return read(burrow_info,n,p) end
local function burrow_list(filter)
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local v=host.burrow_list()
    return page(#v,f,function(i) return host.burrow(v[i]) end,
        function(i) return v[i] and v[i].id end)
end
function burrows(_,f) return read(burrow_list,f) end
local function restrictions(_,u,pos,filter)
    if pos~=nil and not position(pos) then return nil,'invalid_position' end
    if pos and not host.visible_pos(pos) then return nil,'hidden_tile' end
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local v,inactive=host.assigned_burrows(u)
    local active,inside,unknown=false,false,false
    local out=page(#v+#inactive,f,function(i)
        local on=i<#v
        local n
        if on then n=v[i] else n=inactive[i-#v] end
        if not id(n) then return nil end
        local b=host.burrow_by_id(n)
        if not b or b.id~=n then return nil end
        local r=host.burrow(b,pos)
        r.assigned_active=on
        if r.active~=on then unknown=true end
        if on then
            active=true
            if r.contains then inside=true
            elseif pos and r.contains==nil then unknown=true end
        end
        return r
    end)
    out.unit_id=u.id
    out.full=out.full and not unknown
    out.complete=out.full
    if out.full then
        out.has_active_burrow=active
        if active and pos then out.within=inside end
    end
    return out
end
function unitBurrows(client,n,f) return read(for_unit,client,n,restrictions,nil,f) end
function unitRestrictions(client,n,pos,f) return read(for_unit,client,n,restrictions,pos,f) end

local rooms={Bedroom=true,Office=true,DiningHall=true,Dormitory=true,Barracks=true,
    MeetingHall=true,Tomb=true,Dungeon=true,Shrine=true,Temple=true,Library=true}
local function find_location(n)
    local v=host.locations()
    if not v then return nil,'locations_unavailable' end
    for i=0,math.min(#v,256)-1 do
        if v[i].id==n then return host.location(v[i],true) end
    end
    if #v>256 then return nil,'scan_limit' end
    return nil,'location_unavailable'
end
local function zone(b)
    local r=host.zone(b,false)
    if r then r.room=not not rooms[r.type] end
    return r
end
local function zone_info(n,room)
    if not id(n) then return nil,'invalid_zone_id' end
    local b=host.zone_by_id(n)
    if not b or b.id~=n then return nil,'zone_unavailable' end
    local r=host.zone(b,true)
    r.room=not not rooms[r.type]
    if room and not r.room then return nil,'not_room' end
    r.complete=not r.assignments_truncated
    if r.location_id then
        r.location=find_location(r.location_id)
        if not r.location then r.complete=false end
    end
    return r
end
function zoneInfo(_,n) return read(zone_info,n,false) end
function roomInfo(_,n) return read(zone_info,n,true) end
local function places(filter,activity)
    local f=options(filter,activity and {location_id=true,type=true} or {type=true})
    if not f then return nil,'invalid_query' end
    local v
    if activity then v=host.zones() else v=host.locations() end
    if not v then return nil,'locations_unavailable' end
    return page(#v,f,function(i)
        local row
        if activity then row=zone(v[i]) else row=host.location(v[i],false) end
        if row and (f.type and f.type~=row.type or f.location_id and f.location_id~=row.location_id) then
            return false
        end
        return row
    end,function(i) return v[i] and v[i].id end)
end
function locations(_,f) return read(places,f,false) end
function zones(_,f) return read(places,f,true) end
local function hospital(n)
    if not id(n) then return nil,'invalid_location_id' end
    local r,err=find_location(n)
    if not r then return nil,err end
    if r.type~='HOSPITAL' then return nil,'not_hospital' end
    r.complete=not r.buildings_truncated and r.resources~=nil
    for _,v in pairs(r.resources or {}) do
        if v.count==nil or v.desired==nil or v.need_more==nil then r.complete=false end
    end
    return r
end
function hospitalStatus(_,n) return read(hospital,n) end

local function parts(_,u,filter)
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local v,status=host.body_parts(u)
    local out=page(#v,f,function(i)
        if i>=#status then return nil end
        return host.body_part(v[i],status[i],i)
    end)
    out.unit_id=u.id
    return out
end
local function wounds(_,u,filter)
    local f=options(filter)
    if not f then return nil,'invalid_query' end
    local v=host.wounds(u)
    local out=page(#v,f,function(i) return host.wound(v[i]) end)
    out.unit_id=u.id
    return out
end
local function health(_,u) return host.health(u) end
local function medical(_,u) return host.medical_needs(u) end
function unitHealth(client,n) return read(for_unit,client,n,health) end
function unitWounds(client,n,f) return read(for_unit,client,n,wounds,f) end
function unitBodyParts(client,n,f) return read(for_unit,client,n,parts,f) end
function unitMedicalNeeds(client,n) return read(for_unit,client,n,medical) end

local treatment={ApplyCast=true,BringCrutch=true,CleanPatient=true,DiagnosePatient=true,
    DressWound=true,ImmobilizeBreak=true,PlaceInTraction=true,RecoverWounded=true,
    SetBone=true,Surgery=true,Suture=true}
local function medical_jobs(filter)
    local f=options(filter,{type=true,patient_id=true})
    if not f or f.offset>2048 then return nil,'invalid_query' end
    -- Native jobs are a linked list. Resume by ordinal, with an explicit
    -- traversal ceiling. No pointer or iterator survives a single page.
    local next_job=host.job_iterator()
    for _=1,f.offset do if not next_job() then return nil,'stale_offset' end end
    local p={rows={},scanned=0,offset=f.offset,done=false}
    while p.scanned<f.scan_budget and #p.rows<f.limit do
        local j=next_job()
        if not j then p.done=true; break end
        p.scanned=p.scanned+1
        local kind=host.job_type(j)
        if treatment[kind] and (not f.type or f.type==kind) then
            local row=host.medical_job(j,kind)
            if row.references_truncated then p.partial=true end
            if not f.patient_id or f.patient_id==row.patient_id then p.rows[#p.rows+1]=row end
        end
    end
    if not p.done and not next_job() then p.done=true end
    if not p.done then
        if f.offset+p.scanned<=2048 then p.next_offset=f.offset+p.scanned else p.reason='scan_limit' end
    end
    p.complete=p.done and f.offset==0 and not p.partial
    return p
end
function medicalJobs(_,f) return read(medical_jobs,f) end
