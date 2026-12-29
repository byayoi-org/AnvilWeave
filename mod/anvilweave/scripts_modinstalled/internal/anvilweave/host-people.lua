--@ module=true
-- Synchronous projections only. The read service never retains a native
-- object, vector, map block, or job iterator across a call.
local hosts=reqscript('internal/anvilweave/hosts')
local site=reqscript('internal/anvilweave/host-site')
local units=reqscript('internal/anvilweave/host-units')
local jobs=reqscript('internal/anvilweave/host-jobs')
local buildings=reqscript('internal/anvilweave/host-buildings')
local labels=reqscript('internal/anvilweave/host-ui')
local needs=reqscript('internal/anvilweave/needs')

local function get(t,k) return t[k] end
local function optional(t,k)
    if t~=nil then
        local ok,v=pcall(get,t,k)
        if ok then return v end
    end
    return nil
end
local function id(n)
    if math.type(n)=='integer' and n>=0 and n<=2147483647 then return n end
end
local function flags(src,keys)
    local result={}
    for _,name in ipairs(keys) do
        local b=optional(src,name)
        if type(b)=='boolean' then result[name]=b end
    end
    return result
end
local function ids(v,max)
    if v==nil then return nil end
    local r={}
    for i=0,math.min(#v,max)-1 do
        local n=id(v[i])
        if n then r[#r+1]=n end
    end
    return r
end
local function visible(p)
    if p and id(p.x) and id(p.y) and id(p.z) and hosts.valid_tile(p.x,p.y,p.z)
            and hosts.tile_visible(p.x,p.y,p.z) then return {x=p.x,y=p.y,z=p.z} end
end
function unit(n)
    local u=hosts.find_unit(n)
    if u and u.id==n and (hosts.is_citizen(u)==true or hosts.sim_visible(u)==true) then return u end
end
function identity(u)
    return id(units.figure_id(u)),units.birth_year(u),units.birth_time(u)
end
function personality(u)
    local soul=units.soul(u)
    return soul and soul.personality
end
function stress(u,p)
    local ok,category=pcall(hosts.stress_category,u)
    return {unit_id=u.id,stress=p.stress,longterm_stress=optional(p,'longterm_stress'),
        stress_category=ok and category or nil,time_without_distress=optional(p,'time_without_distress'),
        time_without_eustress=optional(p,'time_without_eustress')}
end
function need_status(u,p,t)
    return needs.snapshot{id=u.id,hf=units.figure_id(u),tick=t,stress=p.stress}
end
local emotion_flags={'remembered_shortterm','remembered_longterm','remembered_reflected_on',
    'facet_change','value_change','failed_to_overcome'}
function emotion(e,source,i)
    if not e then return nil end
    local core=source=='core_memories' and e
    if core then e=core.memory end
    if not e or not id(e.type) then return false end -- unused memory slot
    local kind=df.emotion_type[e.type]
    local attrs=optional(df.emotion_type.attrs,e.type)
    local row={source=source,index=i,year=e.year,tick=e.year_tick,emotion=kind,emotion_id=e.type,
        thought=df.unit_thought_type[e.thought],thought_id=e.thought,subthought=e.subthought,
        strength=e.strength,severity=e.severity,relative_strength=e.relative_strength,
        divider=optional(attrs,'divider'),flags=flags(e.flags,emotion_flags)}
    if source~='emotions' then
        row.created_year,row.created_tick=e.created_year,e.created_tick
    end
    if core then
        row.changed_facet=id(core.changed_facet)
        row.changed_value=id(core.changed_value)
        row.facet_old,row.facet_new=core.facet_old,core.facet_new
        row.value_old,row.value_new=core.value_old,core.value_new
    end
    return row
end

function reports(announcements)
    local s=df.global.world.status
    if announcements then return s.announcements end
    return s.reports
end
function report(r)
    if not r or not id(r.id) or type(r.text)~='string' then return nil end
    local row={id=r.id,type_id=r.type,type=df.announcement_type[r.type],
        year=r.year,tick=r.time,flags=flags(r.flags,{'announcement','continuation','unconscious'}),
        repeat_count=r.repeat_count,speaker_id=id(r.speaker_id),
        activity_id=id(r.activity_id),activity_event_id=id(r.activity_event_id),
        pos=visible(r.pos),pos2=visible(r.pos2)}
    row.text_truncated=#r.text>2048
    row.text=labels.utf_label(r.text:sub(1,2048))
    return row
end

function visible_pos(p) return visible(p) end
function traffic(p)
    local b=hosts.tile_block(p.x,p.y,p.z)
    if not b then return nil,'unknown_tile' end
    local d=b.designation[p.x%16][p.y%16]
    if d.hidden~=false then return nil,'hidden_tile' end
    local weight=df.tile_traffic[d.traffic]
    if not weight then return nil,'unknown_tile' end
    return {pos=p,traffic=weight,traffic_id=d.traffic,restricted=weight=='Restricted',
        complete=true,passability='unknown'}
end
function burrow_list() return df.global.plotinfo.burrows.list end
function burrow_by_id(n) return df.burrow.find(n) end
function burrow(b,pos,detail)
    if not b then return nil end
    local f=flags(b.flags,{'suspended','limit_workshops'})
    local r={id=b.id,name=labels.utf_label(b.name),limit_workshops=f.limit_workshops,
        suspended=f.suspended,block_count=#b.block_x,unit_count=#b.units}
    if f.suspended~=nil then r.active=not f.suspended end
    if pos then
        local ok,hit=pcall(dfhack.burrows.isAssignedTile,b,pos)
        if ok and type(hit)=='boolean' then r.contains=hit end
    end
    if detail then
        r.unit_ids=ids(b.units,128)
        r.units_truncated=r.unit_count>128
    end
    return r
end
function assigned_burrows(u)
    return u.burrows,u.inactive_burrows
end

-- Only called by the separately authorized, paused player action. Members
-- appear on both the unit and the burrow. Refuse to repair conflicting data.
function assignment_supported()
    local api=dfhack.burrows
    return api and type(api.isAssignedUnit)=='function' and type(api.setAssignedUnit)=='function'
        and type(df.burrow.find)=='function' and hosts.supports_instance_stamp()
end
local function occurrences(vec,value)
    if #vec>4096 then return nil end
    local count=0
    for _,v in ipairs(vec) do if v==value then count=count+1 end end
    return count
end
function assignment(uid,bid,grant)
    if df.global.pause_state~=true then return nil,'pause_required' end
    if not labels.input_allowed() then return nil,'ui_busy' end
    local u,b=hosts.find_unit(uid),burrow_by_id(bid)
    if not u or not b or u.id~=uid or b.id~=bid then return nil,'missing_target' end
    if hosts.is_alive(u)~=true or hosts.is_active(u)~=true or hosts.is_citizen(u)~=true
            or hosts.sim_visible(u)~=true then return nil,'ineligible_unit' end
    if b.flags.suspended~=false or #b.block_x==0 then return nil,'inactive_burrow' end
    local assigned=dfhack.burrows.isAssignedUnit(b,u)
    local n=assigned and 1 or 0
    if type(assigned)~='boolean' or occurrences(u.burrows,bid)~=n or occurrences(b.units,uid)~=n
            or occurrences(u.inactive_burrows,bid)~=0 then return nil,'membership_unknown' end
    local us,bs=hosts.instance_stamp(u),hosts.instance_stamp(b)
    local hf=id(units.figure_id(u))
    if not us or not bs or not hf then return nil,'identity_unknown' end
    if not grant then return {unit=us,burrow=bs,hf=hf,assigned=assigned} end
    if grant.unit~=us or grant.burrow~=bs or grant.hf~=hf then return nil,'target_changed' end
    if assigned~=grant.assigned then return nil,'state_changed' end
    dfhack.burrows.setAssignedUnit(b,u,not assigned)
    local after=assignment(uid,bid)
    if after and after.unit==us and after.burrow==bs and after.hf==hf
            and after.assigned==not assigned then return true end
    return nil,'unconfirmed'
end

function zones()
    -- Use the dedicated host vector, never search every building per page.
    return buildings.activity_zones()
end
function zone_by_id(n)
    local b=buildings.find(n)
    if b and buildings.kind(b)==df.building_type.Civzone then return b end
end
function zone(b,detail)
    if not b then return nil end
    local row={id=b.id,type=df.civzone_type[b.type],type_id=b.type,
        active=b.spec_sub_flag.active,owner_unit_id=id(b.assigned_unit_id),
        bounds={x1=b.x1,x2=b.x2,y1=b.y1,y2=b.y2,z=b.z}}
    if b.site_id==site.id() then row.location_id=id(b.location_id) end
    if detail then
        row.assigned_unit_ids=ids(b.assigned_units,128)
        row.assignments_truncated=#b.assigned_units>128
    end
    return row
end
function locations()
    local s=site.current()
    if s and s.id==site.id() then return s.buildings end
end
local location_flags={'VISITORS_ALLOWED','NON_CITIZENS_ALLOWED','MEMBERS_ONLY','DOES_NOT_EXIST'}
local resources={'splints','thread','cloth','crutches','powder','buckets','soap'}
function location(b,detail)
    if not b then return nil end
    local typ=df.abstract_building_type[b:getType()]
    local row={id=b.id,type=typ,flags=flags(b.flags,location_flags)}
    local c=optional(b,'contents')
    if c then
        local linked=optional(c,'building_ids')
        row.value=optional(c,'location_value')
        row.tier=optional(c,'location_tier')
        row.building_count=linked and #linked or nil
        if detail and linked then
            row.building_ids=ids(linked,128)
            row.buildings_truncated=#linked>128
        end
        if detail and typ=='HOSPITAL' then
            row.resources={}
            for _,key in ipairs(resources) do
                row.resources[key]={count=optional(c,'count_'..key),
                    desired=optional(c,'desired_'..key),need_more=optional(optional(c,'need_more'),key)}
            end
            row.update_timer=optional(c,'update_timer')
        end
    end
    return row
end

local medical_flags={'needs_healthcare','should_not_move','rq_cleaning','rq_crutch','rq_diagnosis',
    'rq_dressing','rq_immobilize','rq_setting','rq_surgery','rq_suture','rq_traction'}
local vision_flags={'vision_good','vision_damaged','vision_missing','breathing_good','breathing_problem'}
local tissue_flags={'missing','on_fire','organ_loss','organ_damage','muscle_loss','muscle_damage',
    'bone_loss','bone_damage','skin_damage','motor_nerve_severed','sensory_nerve_severed','severed_or_jammed'}
local wound_flags={'severed_part','stuck_weapon','diagnosed','sutured','infection'}
function health(u)
    local c,b,s=u.counters,u.body,u.status2
    local syndromes=u.syndromes.active
    local out={unit_id=u.id,blood_count=b.blood_count,blood_max=b.blood_max,
        wound_count=#b.wounds,infection_level=b.infection_level,fever=u.counters2.fever,
        pain=c.pain,unconscious=c.unconscious,paralysis=u.counters2.paralysis,
        vision_and_breathing=flags(u.flags2,vision_flags),
        limbs_stand_count=s.limbs_stand_count,limbs_stand_max=s.limbs_stand_max,
        limbs_grasp_count=s.limbs_grasp_count,limbs_grasp_max=s.limbs_grasp_max,
        syndrome_count=#syndromes,syndromes={},complete=#syndromes<=32}
    for i=0,math.min(32,#syndromes)-1 do
        local r=syndromes[i]
        out.syndromes[i+1]={type_id=r.type,year=r.year,tick=r.year_time,ticks=r.ticks}
    end
    return out
end
function body_parts(u)
    return u.body.body_plan.body_parts,u.body.components.body_part_status
end
function body_part(p,status,i)
    if not p or not status then return nil end
    return {index=i,token=p.token,category=p.category,parent_index=id(p.con_part_id),flags=flags(status,tissue_flags)}
end
function wounds(u) return u.body.wounds end
function wound(w)
    local r={id=w.id,age=w.age,pain=w.pain,flags=flags(w.flags,wound_flags),
        attacker_unit_id=id(w.attacker_unit_id),attacker_histfig_id=id(w.attacker_hist_figure_id),
        syndrome_id=id(w.syndrome_id),parts={},parts_truncated=#w.parts>32}
    for i=0,math.min(#w.parts,32)-1 do
        local part=w.parts[i]
        r.parts[i+1]={body_part_id=part.body_part_id,layer_idx=part.layer_idx,
            bleeding=part.bleeding,pain=part.pain,swelling=part.swelling,impaired=part.impaired}
    end
    return r
end
function medical_needs(u)
    local h=u.health
    if not h then return nil,'no_medical_record' end
    local out={unit_id=u.id,flags=flags(h.flags,medical_flags),history={},complete=#h.op_history<=32}
    for j=1,math.min(32,#h.op_history) do
        local r=h.op_history[#h.op_history-j]
        out.history[j]={type=df.job_type[r.job_type],year=r.year,tick=r.year_time,doctor_id=id(r.doctor_id)}
    end
    return out
end
function job_iterator() return jobs.each() end
function job_type(j) return df.job_type[jobs.kind(j)] end
function medical_job(j,kind)
    local r={id=j.id,type=kind,suspended=j.flags.suspend,pos=visible(j.pos)}
    local w=jobs.worker(j)
    if w then r.worker_id=id(w.id) end
    for i=0,math.min(#j.general_refs,32)-1 do
        local ref=j.general_refs[i]
        if ref:getType()==df.general_ref_type.UNIT_PATIENT then r.patient_id=id(ref.unit_id) end
    end
    r.references_truncated=#j.general_refs>32
    return r
end
