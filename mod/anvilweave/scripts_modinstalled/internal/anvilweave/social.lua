-- Read-only snapshots. Only scalar values and copied ID lists survive a poll.
--@ module=true
local host_units=reqscript('internal/anvilweave/host-units')
local host_api=reqscript('internal/anvilweave/hosts')
local host_time=reqscript('internal/anvilweave/host-time')

events={
    ['unit.talk.start']='talk', ['unit.talk.stop']='talk',
    ['unit.social.start']='social', ['unit.social.change']='social', ['unit.social.stop']='social',
    ['unit.stress.change']='stress', ['unit.stress.category']='stress',
    ['unit.emotion.new']='emotion',
}

local function copy_fields(out,fields)
    for key,value in pairs(fields) do
        if type(value)=='table' then
            local ids={}
            for i,id in ipairs(value) do ids[i]=id end
            out[key]=ids
        else out[key]=value end
    end
    return out
end

function enrich(out,fields)
    if fields then copy_fields(out,fields) end
    return out
end

local function copy_list(list)
    local result={}
    for i,entry in ipairs(list) do result[i]=copy_fields({},entry) end
    return result
end

function snapshot(out,s)
    out.talking,out.socializing=s.talks~=nil,s.groups~=nil
    out.stress,out.stress_category=s.stress,s.stress_category
    if s.talks then out.talks=copy_list(s.talks) end
    if s.groups then out.social_groups=copy_list(s.groups) end
    return out
end

local levels={'Miserable','Unhappy','Displeased','Content','Pleased','Happy','Ecstatic'}
function details(s,compact)
    local label=s.stress_category and levels[s.stress_category+1]
    local lines={'Stress      '..(s.stress or '-')..(label and '  '..label or '')}
    for _,t in ipairs(s.talks or {}) do
        lines[#lines+1]='Speaking    '..t.mode..(t.target_id and ' to #'..t.target_id or '')
            ..'  '..(t.choice or '')
    end
    for _,group in ipairs(s.social_groups or {}) do
        local ids=group.participant_ids
        local list=compact and #ids>4 and (#ids..' members') or ('['..table.concat(ids,', ')..']')
        lines[#lines+1]='Socialize   #'..group.activity_id..'  '..list
    end
    return table.concat(lines,'\n')
end

function emotion_line(e)
    return 'Last feeling  '..(e and ((e.emotion or '?')..' / '..(e.thought or '?')) or '-')
end

local function personality(u)
    local soul=host_units.soul(u)
    return soul and soul.personality
end

local function from_figure(id)
    if not id or id<0 then return end
    local hf=host_units.figure(id)
    local u=hf and hf.unit_id>=0 and host_api.find_unit(hf.unit_id)
    if u and host_units.figure_id(u)==id then return u.id end
end

-- A Talk action is a speaking turn, not proof that another dwarf heard it.
-- Resolve against the matching event ID, never an array position or proximity.
function talk(s,action)
    local t=action.data.talk
    local r={action_id=action.id,activity_id=t.activity_id,activity_event_id=t.activity_event_idx,
        choice=df.talk_choice_type[t.choice],mode='unknown'}
    s.talks=s.talks or {}
    s.talks[#s.talks+1]=r
    local activity=t.activity_id>=0 and df.activity_entry.find(t.activity_id)
    if not activity then return end
    for _,e in ipairs(activity.events) do
        if e.event_id==t.activity_event_idx and not e.flags.dismissed and
                e:getType()==df.activity_event_type.Conversation then
            local participants={}
            for _,person in ipairs(e.participants) do participants[person.unit_id]=true end
            if not participants[s.id] then return end
            if e.spec_flag.monologue then r.mode='monologue'; return end
            local target=t.target_unit>=0 and t.target_unit or from_figure(t.target_hf)
            if target and target~=s.id and participants[target] and
                    (t.target_hf<0 or from_figure(t.target_hf)==target) then
                r.mode,r.target_id='direct',target
            else r.mode='conversation' end
            return
        end
    end
end

-- Socialize stores both unit and historical-figure references. A single
-- person listed several ways still counts once. Visitors can be peers.
local function roster(p)
    local ids,seen={},{}
    local function add(id)
        if id and id>=0 and not seen[id] then
            ids[#ids+1]=id
            seen[id]=true
        end
    end
    for _,id in ipairs(p.units) do add(id) end
    for _,id in ipairs(p.free_units) do add(id) end
    for _,id in ipairs(p.histfigs) do add(from_figure(id)) end
    for _,id in ipairs(p.free_histfigs) do add(from_figure(id)) end
    table.sort(ids)
    return ids
end

function collect(rows)
    local activities=df.global.world.activities
    if not activities then return end
    local kind=df.activity_event_type.Socialize
    for _,a in ipairs(activities.all) do
        for _,e in ipairs(a.events) do
            if not e.flags.dismissed and e:getType()==kind then
                local ids=roster(e.participants)
                if #ids>1 then
                    local group={activity_id=a.id,activity_event_id=e.event_id,participant_ids=ids}
                    for _,id in ipairs(ids) do
                        local s=rows[id]
                        if s then
                            s.groups=s.groups or {}
                            s.groups[#s.groups+1]=group
                        end
                    end
                end
            end
        end
    end
end

function stress(s,u,category)
    local p=personality(u)
    if p then s.stress,s.stress_category=p.stress,category(u) end
end

local function match(list,entry)
    if not list then return end
    for _,other in ipairs(list) do
        if entry.activity_id==other.activity_id and entry.activity_event_id==other.activity_event_id
                and entry.action_id==other.action_id then return other end
    end
end

local function same_ids(a,b)
    if #a~=#b then return false end
    for i,id in ipairs(a) do if b[i]~=id then return false end end
    return true
end

local function transitions(old,s,emit,field,prefix)
    local before,after=old[field],s[field]
    if before then
        for _,r in ipairs(before) do
            if not match(after,r) then emit(prefix..'.stop',old,s,r) end
        end
    end
    if after then
        for _,r in ipairs(after) do
            local prior=match(before,r)
            if not prior then emit(prefix..'.start',old,s,r)
            elseif r.participant_ids and not same_ids(prior.participant_ids,r.participant_ids) then
                emit('unit.social.change',old,s,{activity_id=r.activity_id,activity_event_id=r.activity_event_id,
                    participant_ids=r.participant_ids,previous_participant_ids=prior.participant_ids})
            end
        end
    end
end

function changes(old,s,emit)
    if old.talks or s.talks then transitions(old,s,emit,'talks','unit.talk') end
    if old.groups or s.groups then transitions(old,s,emit,'groups','unit.social') end
    if old.stress==nil or s.stress==nil then return end
    local changed=old.stress_category~=s.stress_category
    if old.stress==s.stress and not changed then return end
    local fields={stress=s.stress,previous_stress=old.stress,delta=s.stress-old.stress,
        stress_category=s.stress_category,previous_stress_category=old.stress_category}
    if fields.delta~=0 then emit('unit.stress.change',old,s,fields) end
    if changed then emit('unit.stress.category',old,s,fields) end
end

-- Emotion vectors are not chronological. Only timestamped original records
-- qualify. Changing strength or reordering an old record is not a new emotion.
local year_length=403200
local function date()
    local year,tick=host_time.calendar()
    return year*year_length+tick
end

local function timestamp(e)
    local tick,year=e.year_tick,e.year
    if tick>=0 and tick<year_length and year>=0 then return year*year_length+tick end
end

local function original(e)
    local f=e.flags
    return e.type>=0 and not (f.remembered_shortterm or f.remembered_longterm or f.remembered_reflected_on)
end

local function emotion(e)
    return {year=e.year,year_tick=e.year_tick,emotion=df.emotion_type[e.type],
        thought=df.unit_thought_type[e.thought],subthought=e.subthought,
        strength=e.strength,severity=e.severity}
end

function latest(s)
    if s.latest==nil then
        local p=personality(host_api.find_unit(s.id))
        local now,best,record=date(),-1
        if p then
            for _,e in ipairs(p.emotions) do
                local t=timestamp(e)
                if t and t>best and t<=now and original(e) then best,record=t,e end
            end
        end
        s.latest=record and emotion(record) or false
    end
    if s.latest then return copy_fields({},s.latest) end
end

local function scan(p,cursor,now,old,s,emit)
    local fresh,seen,prior={},{},{}
    local newest=cursor.time
    for _,e in ipairs(p.emotions) do
        local t=timestamp(e)
        if t and t<=now and (t>cursor.time or (t==cursor.time and cursor.counts)) and original(e) then
            local key=table.concat({e.type,e.thought,e.subthought},'/')
            if t>newest then newest,seen=t,{} end
            if t==cursor.time then prior[key]=(prior[key] or 0)+1
            elseif t==newest then seen[key]=(seen[key] or 0)+1 end
            if t>cursor.time or prior[key]>(cursor.counts[key] or 0) then
                local row=emotion(e)
                row.last_scan_tick=cursor.tick
                fresh[#fresh+1]=row
            end
        end
    end
    if newest==cursor.time and cursor.counts then
        seen=prior
        for key,n in pairs(cursor.counts) do seen[key]=math.max(n,seen[key] or 0) end
    end
    if newest>cursor.time or cursor.counts then cursor.counts=seen end
    cursor.time,cursor.tick=newest,s.tick
    table.sort(fresh,function(a,b)
        if a.year~=b.year then return a.year<b.year end
        return a.year_tick<b.year_tick
    end)
    for _,row in ipairs(fresh) do emit('unit.emotion.new',old,s,row) end
end

-- One rotating queue per map. No emotion history is read on subscription.
local batch_size=8
function journal(rows)
    local cursors,order,offset={}, {},1
    local function update(current,now)
        for id,s in pairs(current) do
            if s.stress~=nil and not cursors[id] then cursors[id]={time=now,tick=s.tick} end
        end
        for id in pairs(cursors) do
            if not current[id] or current[id].stress==nil then cursors[id]=nil end
        end
    end
    update(rows,date())
    return function(before,current,emit)
        local now=date()
        update(current,now)
        if offset>#order then
            order,offset={},1
            for id in pairs(cursors) do order[#order+1]=id end
            table.sort(order)
        end
        local find=host_api.find_unit
        for i=offset,math.min(#order,offset+batch_size-1) do
            local id=order[i]
            local cursor=cursors[id]
            if cursor and before[id] then
                local p=personality(find(id))
                if p then scan(p,cursor,now,before[id],current[id],emit) end
            end
        end
        offset=offset+batch_size
    end
end
