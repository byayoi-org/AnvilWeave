--@ module=true
-- Optional format 10 combat tracks. All participants must be independently
-- visible anchors on this map layer. Never call unit.find for a target.
local function uint(n)
    return type(n)=='number' and n>=0 and math.tointeger(n)~=nil
end

local function direction(from,to)
    local x,y=to.x-from.x,to.y-from.y
    return (y>0 and 's' or y<0 and 'n' or '')..(x>0 and 'e' or x<0 and 'w' or '')
end

local function put(s,key,cue)
    if not s.cues then s.cues={} end
    s.cues[key]=cue
end

local function start(s,old,key,id,other,kind)
    local last=old and old.cues and old.cues[key]
    local same=last and last.id==id and last.other==other and last.kind==kind
    local since=same and last.since or s.tick
    return {id=id,other=other,kind=kind,since=since,age=s.tick-since},same and last
end

-- A wound cursor is cheap to read. Only inspect the vector if it advanced
-- between adjacent ticks, or while confirming the four-tick flash. A cursor
-- jump without a corresponding live entry is not a hit.
local function wound(u,s,old,budget)
    local body=u.body
    local cursor=body.wound_next_id
    if not uint(cursor) then return end
    s.wounds=cursor
    if not old or not old.wounds or cursor<old.wounds then return end
    local prior=old.cues and old.cues.wound
    local keep=prior and s.tick-prior.since<4
    local changed=cursor>old.wounds and s.tick==old.tick+1
    if not changed and not keep then return end
    local list=body.wounds
    local n=#list
    if n>256 or n>budget.wounds then return end
    budget.wounds=budget.wounds-n
    local newest
    for _,w in ipairs(list) do
        local id=w.id
        if uint(id) and id<cursor and (changed and id>=old.wounds or keep and id==prior.id)
                and (not newest or id>newest) then newest=id end
    end
    if newest then put(s,'wound',start(s,old,'wound',newest)) end
end

local defence={Block='block',Parry='parry',Dodge='dodge'}
local function actions(u,s,old,want)
    local list=u.actions
    if #list>128 then return end
    local record,kind
    for _,a in ipairs(list) do
        local token=df.unit_action_type[a.type]
        local guard=defence[token]
        if guard and want[guard] then
            if not uint(a.id) or s.cues and s.cues[guard]~=nil then
                put(s,guard,false) -- ambiguous timing for this defence only
            else put(s,guard,start(s,old,guard,a.id)) end
        elseif want.duel and (token=='Attack' or token=='ShootRangedWeapon' or token=='Shoot') then
            if record==nil then record,kind=a,token else record=false end
        end
    end
    if not record or not uint(record.id) then return end
    -- Access each discriminated union only through its active arm. An
    -- unsupported host without a direct target cannot supply a pair.
    if kind=='Attack' then
        local d=record.data.attack
        return d.target_unit_id,record.id,'attack',d.timer1
    elseif kind=='ShootRangedWeapon' then
        local d=record.data.shootrangedweapon
        return d.target_unid,record.id,'shoot',d.movewait
    end
end

local function connect(id,s,old,other,dst,action,kind,timer)
    local cue,last=start(s,old,'attack',action,other,kind)
    cue.facing=direction(s,dst)
    if uint(timer) then
        cue.phase=timer>1 and 'windup' or timer==1 and 'strike' or 'recover'
        cue.phase_age=last and last.phase==cue.phase and last.phase_age+s.tick-old.tick or 0
    end
    put(s,'attack',cue)
    local target=dst.cues and dst.cues.target
    local facing=direction(dst,s)
    if not target then
        -- The target follows the attacker's clock, including a long windup.
        put(dst,'target',{id=action,other=id,kind=kind,age=cue.age,since=cue.since,
            phase=cue.phase,phase_age=cue.phase_age,facing=facing})
    else
        -- All visible attackers count equally. Never let array order decide
        -- the victim's turn or imply one particular attacker's strike.
        if target.facing~=facing then target.facing=nil end
        target.id,target.other,target.kind,target.phase,target.phase_age=nil,nil,nil,nil,nil
        target.since=math.max(target.since,cue.since)
        target.age=dst.tick-target.since
        put(dst,'crowded',target)
    end
end

-- Each live owner contributes at most one outgoing edge. No quadratic
-- neighbour search. Only scalar cue snapshots survive in marker history.
function observe(owners,observed,previous,want,consecutive)
    local visible=want.duel and {}
    local budget={wounds=65536}
    if visible then
        for _,c in pairs(owners) do
            if c.rank>=3 then visible[c.id]=observed[c.id] end
        end
    end
    for _,c in pairs(owners) do
        local s=c.rank>=3 and observed[c.id]
        if s then
            local old=consecutive(previous and previous[c.id],s)
            local u=c.index.unit
            if want.wound then pcall(wound,u,s,old,budget) end
            if want.actions then
                local ok,other,id,kind,timer=pcall(actions,u,s,old,want)
                local dst=ok and visible and uint(other) and other~=c.id and visible[other]
                if dst then connect(c.id,s,old,other,dst,id,kind,timer) end
            end
        end
    end
    if visible then
        for id,s in pairs(visible) do
            local out=s.cues and s.cues.attack
            if out then
                local peer=visible[out.other].cues.attack
                if peer and peer.other==id then put(s,'mutual',out) end
            end
        end
    end
end
