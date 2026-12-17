-- Read-only military evidence. Nothing here creates a claim, order, item or receipt.
--@ module=true
local digest=reqscript('internal/anvilweave/sha256').digest
local errors={
    invalid_argument='Expected a local squad number and comparison token, or 1-8 such selections for a batch.',
    unsupported='This host does not support military observations.',
    no_fortress='Load a fortress before requesting its squads.',
    not_registered='Register a compatible mod before querying squads.',
    no_squad='This squad does not belong to the current fortress.',
    stale_revision='The local evidence changed. Refresh the roster.',
    stale_session='Open a new client and refresh the roster in this fortress.',
    unavailable='Cannot verify the local fortress and squad records.',
}
local function fail(code)
    if not errors[code] then code='unavailable' end
    return nil,code,errors[code]
end
local function uint(n) return math.type(n)=='integer' and n>=0 end
local function list(t)
    assert(type(t)=='table')
    local n=0
    for k in pairs(t) do assert(uint(k) and k>0 and k<=#t);n=n+1 end
    assert(n==#t)
    return t
end
local function reasons(t)
    for _,v in ipairs(list(t)) do assert(type(v)=='string' and #v>0) end
end
local function add(t,s)
    for _,v in ipairs(t) do if s==v then return end end
    t[#t+1]=s
end
-- Never publish host objects, private evidence or mutable comparison state.
local function copy(v,public,depth)
    if type(v)~='table' then
        assert(type(v)=='string' or type(v)=='boolean' or
            (type(v)=='number' and math.abs(v)<math.huge))
        return v
    end
    assert(depth<20 and not getmetatable(v))
    local out={}
    for k,x in pairs(v) do
        assert(type(k)=='string' or math.type(k)=='integer')
        if not public or k~='_evidence' then out[k]=copy(x,public,depth+1) end
    end
    return out
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local valid_status={present=true,dead=true,absent=true,expedition=true,unknown=true}
local function conflict(s,m)
    m.status='unknown'
    add(m.reasons,'identity_conflict')
    add(s.reasons,'identity_conflict')
end
local function occupied(resources,markers,entry,kind,id)
    local key='military.'..kind..'.'..id
    local owner=resources:holder(nil,key)
    local marker=resources:change_marker(key)
    markers[#markers+1]=marker
    entry._evidence=entry._evidence or {}
    -- A member can have several items. Never let the last item mask a
    -- claim/release on an earlier one, even when both are now unoccupied.
    entry._evidence['claim_'..kind..'.'..id]=marker.n
    if owner then
        entry.occupied=true
        entry._claims=entry._claims or {}
        entry._claims[kind]=owner
        add(entry.reasons,'occupied')
    end
end
-- The flat index normally repeats uniform IDs. Reusing an item for two
-- separate requirements or two soldiers is ambiguous, even if both wear it.
local function check_kit(m,items,resources,markers)
    if m.status~='present' then return end
    local kit=m.equipment
    if not kit then add(m.reasons,'equipment_unknown');return end
    if kit.unknown~=false then add(m.reasons,'equipment_unknown') end
    local used,tracked={},{}
    local function conflict_item(member)
        member.equipment.unknown=true
        add(member.reasons,'equipment_conflict')
    end
    local function track(n)
        assert(uint(n))
        if tracked[n] then return end
        tracked[n]=true
        occupied(resources,markers,m,'item',n)
        local prior=items[n]
        if prior and prior~=m then conflict_item(prior);conflict_item(m) end
        items[n]=m
    end
    -- An incomplete uniform still provides positive evidence of items
    -- assigned to this soldier. It can invalidate a different squad.
    for _,entry in ipairs(list(kit.requirements or {})) do
        if #entry.assigned==0 then add(m.reasons,'equipment_missing') end
        for _,n in ipairs(list(entry.assigned)) do
            if used[n] or (entry.item_id~=nil and entry.item_id~=n) then conflict_item(m) end
            used[n]=true
            track(n)
        end
    end
    for _,n in ipairs(list(kit.assigned or {})) do track(n) end
    for _,n in ipairs(list(kit.worn or {})) do track(n) end
    for _,n in ipairs(list(kit.carried or {})) do track(n) end
    local ammo=m._evidence and m._evidence.ammunition
    for _,stack in ipairs(ammo and ammo.stacks or {}) do track(stack.id) end
    if kit.unknown~=false then return end
    assert(kit.requirements and kit.assigned and kit.worn)
    if #kit.missing>0 or kit.unfilled>0 then add(m.reasons,'equipment_missing') end
end
local function normalize(raw,resources)
    local data=copy(raw,false,0)
    assert(uint(data.group_id) and uint(data.skipped))
    local ids,people,units,items,markers={},{},{},{},{}
    local out={squads={},assigned=0,present=0,eligible=0,skipped=data.skipped}
    for _,s in ipairs(list(data.squads)) do
        assert(uint(s.id) and type(s.name)=='string' and uint(s.skipped))
        reasons(s.reasons)
        local slots,kept={},{}
        if ids[s.id] then
            add(ids[s.id].reasons,'duplicate_squad')
            ids[s.id].skipped=ids[s.id].skipped+1
            out.skipped=out.skipped+1
        else
            ids[s.id]=s
            out.squads[#out.squads+1]=s
        end
        occupied(resources,markers,s,'squad',s.id)
        for _,m in ipairs(list(s.members)) do
            assert(uint(m.hf_id) and uint(m.slot) and valid_status[m.status])
            assert(m.unit_id==nil or uint(m.unit_id))
            reasons(m.reasons)
            local prior=people[m.hf_id]
            local same=slots[m.slot]
            local link=m.unit_id or (m._evidence and m._evidence.link)
            local other=uint(link) and units[link]
            if prior then conflict(prior.s,prior.m);conflict(s,m) end
            if same then conflict(s,same);conflict(s,m) end
            if other and other.m.hf_id~=m.hf_id then
                conflict(other.s,other.m);conflict(s,m)
            end
            if not prior then people[m.hf_id]={s=s,m=m} end
            if not same then slots[m.slot]=m end
            if uint(link) and not other then units[link]={s=s,m=m} end
            if prior or same then
                s.skipped=s.skipped+1
            else
                if m.status=='present' and not uint(m.unit_id) then conflict(s,m) end
                check_kit(m,items,resources,markers)
                occupied(resources,markers,m,'hf',m.hf_id)
                if m.unit_id then occupied(resources,markers,m,'unit',m.unit_id) end
                kept[#kept+1]=m
            end
        end
        s.members=kept
        out.skipped=out.skipped+s.skipped
    end
    if #out.squads==0 and out.skipped>0 then error('unreadable roster') end
    for _,s in ipairs(out.squads) do
        s.assigned,s.present,s.eligible=#s.members,0,0
        if s.assigned==0 then add(s.reasons,'empty_squad') end
        if s.skipped>0 then add(s.reasons,'skipped_entries') end
        if data.skipped>0 then add(s.reasons,'incomplete_roster') end
        for _,m in ipairs(s.members) do
            if m.status=='present' then s.present=s.present+1
            elseif #m.reasons==0 then add(m.reasons,m.status=='unknown' and 'identity_unknown' or m.status) end
            for _,code in ipairs(s.reasons) do add(m.reasons,code) end
            m.eligible=m.status=='present' and #m.reasons==0
            if m.eligible then s.eligible=s.eligible+1 end
        end
        if s.eligible~=s.assigned then
            add(s.reasons,'members_ineligible')
            for _,m in ipairs(s.members) do
                for _,code in ipairs(m.reasons) do add(s.reasons,code) end
            end
        end
        out.assigned=out.assigned+s.assigned
        out.present=out.present+s.present
        out.eligible=out.eligible+s.eligible
    end
    return out,data.group_id,markers
end
local function public(v)
    local r=copy(v,true,0)
    for _,s in ipairs(r.squads) do
        s._claims=nil
        for _,m in ipairs(s.members) do m._claims=nil end
    end
    return r
end
local function adapter() return reqscript('internal/anvilweave/host-military') end
local function checked(self,client)
    local code=self.guard(client)
    if code then return code end
    if not adapter().supported() then return 'unsupported' end
end

-- Revisions are local comparison tokens, never durable identities or credentials.
-- Keep only the latest evidence for each squad. A -> B -> A cannot revive A.
local function read(self,client)
    local code=checked(self,client)
    if code then return fail(code) end
    local who=self.identity()
    if not who or type(who.id)~='string' or who.id=='' then return fail('unavailable') end
    local raw,err=adapter().read()
    if not raw then return fail(err) end
    local current,group,markers=normalize(raw,self.resources)
    local session=self.sessions[client]
    if not session or session.id~=who.id or session.group~=group then
        self.serial=self.serial+1
        local seed=table.concat({'aw.military/1',who.id,group,client.id,self.serial,
            tostring(self),tostring(client),os.time(),os.clock()},'/')
        session={id=who.id,group=group,prefix=digest(seed):sub(1,32)..'.',sequence=0,rows={},observations={}}
        self.sessions[client]=session
    end
    local result,rows=public(current),{}
    for i,s in ipairs(current.squads) do
        local old=session.rows[s.id]
        if not old or not equal(s,old.value) then
            session.sequence=session.sequence+1
            old={value=s,revision=session.prefix..session.sequence}
        end
        result.squads[i].revision=old.revision
        rows[s.id]=old
    end
    for id in pairs(session.observations) do
        if not rows[id] then session.observations[id]=nil end
    end
    session.rows,session.markers=rows,markers
    return result,session
end
local function snapshot(self,client)
    local ok,r,s,why=pcall(read,self,client)
    if not ok then return fail('unavailable') end
    return r,s,why
end
local methods={}
function methods:reset()
    self.sessions=setmetatable({},{__mode='k'})
end
function methods:capabilities(client)
    local ok,code=pcall(checked,self,client)
    if not ok then return fail('unavailable') end
    if code then return fail(code) end
    return {roster=true,planning=true,batch_planning=true,item_claims=true,
        observe=true,ammunition=true,depart=false,recall=false,
        exclusive=false,return_verified=false,
        reasons={depart='native_departure_unverified',recall='native_recall_unverified',
            exclusive='native_exclusivity_unverified',return_verified='native_return_unverified'}}
end
function methods:roster(client)
    local r,code,why=snapshot(self,client)
    if not r then return nil,code,why end
    return r
end
local function selection(id,rev)
    return uint(id) and type(rev)=='string' and #rev<=128 and rev:find('%S')
end
local function plan(s)
    return {ok=s.assigned>0 and s.skipped==0 and s.eligible==s.assigned and #s.reasons==0,
        squad_id=s.id,revision=s.revision,assigned=s.assigned,present=s.present,eligible=s.eligible,
        skipped=s.skipped,reasons=s.reasons}
end
function methods:plan(client,id,rev)
    if not selection(id,rev) then return fail('invalid_argument') end
    local r,session,why=snapshot(self,client)
    if not r then return nil,session,why end
    if rev:sub(1,#session.prefix)~=session.prefix then return fail('stale_session') end
    for _,s in ipairs(r.squads) do
        if s.id==id then
            if rev~=s.revision then return fail('stale_revision') end
            return plan(s)
        end
    end
    return fail('no_squad')
end
-- Copy only plain selection records before entering the host. In particular,
-- do not let a caller intercept iteration or substitute revisions mid-read.
local function selections(input)
    if type(input)~='table' or getmetatable(input)~=nil then return end
    local count,rows,seen=0,{},{}
    for k,v in next,input do
        if not uint(k) or k<1 or k>8 or type(v)~='table' or getmetatable(v)~=nil then return end
        local id,rev=v.squad_id,v.revision
        if not selection(id,rev) then return end
        count=count+1
        rows[k]={id=id,revision=rev}
        seen[id]=(seen[id] or 0)+1
    end
    if count==0 then return end
    for i=1,count do if not rows[i] then return end end
    return rows,seen
end
function methods:batch(client,input)
    local rows,seen=selections(input)
    if not rows then return fail('invalid_argument') end
    -- A single fresh normalization also catches shared people and equipment
    -- outside the selection. Never serve a batch from a previous frame.
    local r,session,why=snapshot(self,client)
    if not r then return nil,session,why end
    local by_id={}
    for _,s in ipairs(r.squads) do by_id[s.id]=s end
    local result={ok=true,plans={},reasons={}}
    for i,row in ipairs(rows) do
        local id,rev=row.id,row.revision
        if rev:sub(1,#session.prefix)~=session.prefix then return fail('stale_session') end
        local s=by_id[id]
        local p=s and plan(s) or {squad_id=id,ok=false,reasons={'no_squad'}}
        if s and (s.revision~=rev or seen[id]>1) then
            -- No implicit renewal. A refused selection has no reusable token.
            p.ok,p.revision=false,nil
            p.reasons={table.unpack(s.reasons)}
            if s.revision~=rev then add(p.reasons,'stale_revision') end
        end
        if seen[id]>1 then add(p.reasons,'duplicate_squad') end
        result.plans[i]=p
        if not p.ok then
            result.ok=false
            for _,reason in ipairs(p.reasons) do add(result.reasons,reason) end
        end
    end
    return result
end
-- Keep one immutable, pointer-free observation per squad. Compare equipment
-- only for the same person and unit. A missing inventory is not a lost item.
local function evidence(s)
    local e=s._evidence or {}
    local facts={slots={},orders={controller=e.controller,routine=e.routine,month=e.month,
        schedule=e.schedule,orders=e.orders,assignments=e.assignments,uniform=e.uniform_mode,positions={}},
        equipment={},supplies=e.supplies,uncertain=s.skipped>0}
    for _,reason in ipairs(s.reasons) do
        if reason=='ammunition_unknown' or reason=='equipment_unknown' or reason=='equipment_conflict'
            or reason=='incomplete_roster' then facts.uncertain=true end
    end
    for _,m in ipairs(s.members) do
        local p=m._evidence or {}
        facts.slots[m.slot]={m.hf_id,m.unit_id}
        facts.orders.positions[m.slot]={orders=p.orders,patrol=p.patrol,activities=p.activities,
            events=p.events,participating=p.participating}
        if m.status=='present' and m.equipment and m.equipment.unknown==false then
            facts.equipment[m.hf_id]={unit=m.unit_id,kit=p.kit,items=m.equipment,ammo=p.ammunition}
        else
            facts.uncertain=true
        end
    end
    return facts
end
local function equipment_changed(before,after)
    if before.supplies and after.supplies and not equal(before.supplies,after.supplies) then return true end
    for hf,entry in pairs(before.equipment) do
        local other=after.equipment[hf]
        if other and other.unit==entry.unit and not equal(entry,other) then return true end
    end
    return false
end
local function observe(self,client,id,token)
    local r,session,why=snapshot(self,client)
    if not r then return nil,session,why end
    local prior=session.observations[id]
    if token then
        if token:sub(1,#session.prefix)~=session.prefix then return fail('stale_session') end
        if not prior or token~=prior.token then return fail('stale_revision') end
    end
    local row=session.rows[id]
    if not row then return fail('no_squad') end
    local current=evidence(row.value)
    local first=prior or {facts=current,token=session.prefix..'o'..session.sequence}
    local before=first.facts
    local changed=not equal(before.slots,current.slots)
    local s
    for _,squad in ipairs(r.squads) do if squad.id==id then s=squad;break end end
    local out={squad_id=id,revision=s.revision,baseline=first.token,compared=prior~=nil,
        assigned=s.assigned,present=s.present,linked=0,absent=0,dead=0,unknown=0,skipped=s.skipped,
        members=s.members,reasons=s.reasons,duty=s.duty,ammunition=s.ammunition,roster_changed=changed,
        equipment_changed=equipment_changed(before,current),
        equipment_unknown=changed or before.uncertain or current.uncertain,
        orders_changed=not equal(before.orders,current.orders),
        departed_verified=false,return_verified=false,exclusive_verified=false}
    local controller=current.orders.controller
    if controller and controller>=-1 then out.mission_assigned=controller>=0 end
    for _,m in ipairs(s.members) do
        if m.status~='present' then
            local k=m.status=='expedition' and 'linked' or m.status
            out[k]=out[k]+1
        end
    end
    if s.skipped>0 or out.unknown>0 or r.skipped>s.skipped then out.state='unresolved'
    elseif s.assigned==0 then out.state='empty'
    elseif s.present==s.assigned then out.state='local_present'
    elseif out.linked==s.assigned then out.state='army_linked'
    elseif s.present>0 or out.linked>0 then out.state='partial'
    else out.state='unresolved' end
    if not prior then
        session.sequence=session.sequence+1
        session.observations[id]=first
    end
    return out
end
function methods:observe(client,id,token)
    if not uint(id) or (token~=nil and (type(token)~='string' or not token:find('%S') or #token>128)) then
        return fail('invalid_argument')
    end
    local ok,result,code,why=pcall(observe,self,client,id,token)
    if not ok then return fail('unavailable') end
    return result,code,why
end
function new(guard,identity,resources)
    local api=setmetatable({guard=guard,identity=identity,resources=resources,serial=0},{__index=methods})
    api:reset()
    return api
end
