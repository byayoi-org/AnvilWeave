--@ module=true
-- Optional format 9 facts. Living units are filtered for visibility by
-- markers before this observer runs. Keep only scalar values between scans.
local function uint(n)
    return type(n)=='number' and n>=0 and math.tointeger(n)~=nil
end
local function flag(v)
    if v==true or v==1 then return true end
    if v==false or v==0 then return false end
end
local function token(v)
    return type(v)=='string' and #v<=128 and v:match('^[A-Z0-9_%-]+$')
end
local function caste(race,id)
    if not uint(race) or not uint(id) then return end
    local all=df.global.world.raws.creatures.all
    if race>=#all then return end
    local c=all[race]
    if id>=#c.caste then return end
    return c.caste[id],c.creature_id
end

-- Duplicate labels (e.g. FINGER1 on both hands) are not unique anchors.
-- Respect the creature's own body graph; no humanoid limb indices.
local function layout(parts,n)
    local ids,parents={},{}
    for i=0,n-1 do
        local b=parts[i]
        local key=token(b.token)
        if key then
            if ids[key]==nil then ids[key]=i else ids[key]=false end
        end
        parents[i]=b.con_part_id
    end
    return {ids=ids,parents=parents}
end
local function skeleton(u,budget,need)
    local body=u.body.body_plan
    local parts=body.body_parts
    local n=#parts
    local status=u.body.components.body_part_status
    if n<1 or n>1024 or n~=#status then return end
    local plan
    if budget then
        -- The caller supplies a fresh budget each frame. Never share a
        -- transformed unit's custom body or anyone's actual missing flags.
        local c=caste(u.race,u.caste)
        if c and c.body_info==body then
            budget._rigs=budget._rigs or {}
            local by_id=budget._rigs[u.race] or {}
            budget._rigs[u.race]=by_id
            plan=by_id[u.caste] or layout(parts,n)
            by_id[u.caste]=plan
        end
    end
    plan=plan or layout(parts,n)
    local seen,out={},{}
    local function connected(i,depth)
        if not uint(i) or i>=n or depth>64 then return end
        if seen[i]~=nil then
            if seen[i]~='visiting' then return seen[i] end
            return
        end
        seen[i]='visiting'
        local m=flag(status[i].missing)
        if m==nil then return end
        local parent=plan.parents[i]
        local link=parent==-1 or connected(parent,depth+1)
        if link==nil then return end
        seen[i]=link and not m
        return seen[i]
    end
    for k in pairs(type(need)=='table' and need or plan.ids) do
        local i=plan.ids[k]
        if i then out[k]=connected(i,1) end
    end
    return out
end

local function shape(x,y,z)
    local id=dfhack.maps.getTileType(x,y,z)
    if not uint(id) then return end
    local info=df.tiletype.attrs[id]
    return info and df.tiletype_shape[info.shape]
end
local function clear(x,y,z)
    local flags=dfhack.maps.getTileFlags(x,y,z)
    return flags and flag(flags.hidden)==false and flags.flow_size==0 and shape(x,y,z)=='EMPTY'
end
local land={FLOOR=true,PEBBLES=true,BOULDER=true,STAIR_UP=true,STAIR_DOWN=true,
    STAIR_UPDOWN=true,RAMP=true,RAMP_TOP=true,BROOK_BED=true,BROOK_TOP=true,
    BRANCH=true,TRUNK_BRANCH=true,TWIG=true,SAPLING=true,SHRUB=true}
local climbing={Jump=true,Climb=true,HoldTerrain=true,ReleaseTerrain=true}
-- No native in-flight bit on this host. Infer only a visible, active move
-- between two adjacent dry air cells. A flying caste at rest is not enough.
local function airborne(u,x,y,z,move)
    if not move or not uint(move.timer) or move.timer==0 or move.z~=z or
        not uint(move.x) or not uint(move.y) or
        math.max(math.abs(move.x-x),math.abs(move.y-y))~=1 then return end
    local s=u.status2
    if not uint(s.limbs_fly_max) or s.limbs_fly_max<1 or s.limbs_fly_count~=s.limbs_fly_max
        or s.liquid_depth~=0 or not uint(u.race) or not uint(u.caste) then return end
    local flier=df.caste_raw_flags.FLIER
    if not uint(flier) or not caste(u.race,u.caste) or
        dfhack.units.casteFlagSet(u.race,u.caste,flier)~=true then return end
    if clear(x,y,z) and clear(move.x,move.y,z) then return 'fly' end
end
local function pose(u)
    local f=u.flags1
    if flag(f.projectile)~=false or flag(u.flags3.ghostly)~=false then return end
    local unconscious=u.counters.unconscious
    if not uint(unconscious) then return end
    if unconscious>0 then
        local job=u.job.current_job
        if job then
            local name=df.job_type[job.job_type]
            if not name then return end
            if name=='Sleep' then return 'sleep' end
        end
        return 'unconscious'
    end
    if flag(f.rider)~=false or flag(f.drowning)~=false or flag(u.flags3.floundering)~=false then return end
    local wet,down=flag(u.flags2.swimming),flag(f.on_ground)
    if wet==nil or down==nil then return end
    if wet then
        local depth=u.status2.liquid_depth
        if not down and uint(depth) and depth>=1 and depth<=7 then return 'swim' end
        return
    end
    if flag(u.flags3.diving)~=false then return end
    if down then return 'prone' end
    local actions=u.actions
    if #actions>128 then return end
    local move
    for _,a in ipairs(actions) do
        local k=df.unit_action_type[a.type]
        if not k or climbing[k] then return end
        if k=='Move' then
            if move then return end
            move=a
        end
    end
    local x,y,z=dfhack.units.getPosition(u)
    if not uint(x) or not uint(y) or not uint(z) then return end
    local kind=shape(x,y,z)
    if land[kind] then return 'stand' end
    if kind=='EMPTY' and move then return airborne(u,x,y,z,move.data.move) end
end

-- A recovery action is an explicit visual cue, not evidence of a hit.
local attacks={Attack='attack',Shoot='shoot',ShootRangedWeapon='shoot',
    Recover='recover',PostShootRecovery='recover'}
-- Read a union arm only for its own action type. A missing host field
-- degrades to an unidentified attack; never guess from the first weapon.
local function field(record,key)
    if record then
        local ok,value=pcall(function()return record[key] end)
        if ok and uint(value) then return value end
    end
end
local function detail(a,k)
    if k=='Attack' then
        local d=a.data.attack
        return field(d,'attack_item_id'),field(d,'timer1')
    elseif k=='ShootRangedWeapon' then
        local d=a.data.shootrangedweapon
        return field(d,'shooter_itid'),field(d,'movewait')
    elseif k=='Recover' then
        return field(a.data.recover,'item_id')
    end
end
local function action(u,enhanced)
    local list=u.actions
    if #list>128 then return end
    local current,record,tag,recovery,recovery_tag
    for _,a in ipairs(list) do
        local k=df.unit_action_type[a.type]
        local v=attacks[k]
        if v then
            if not uint(a.id) then return end
            if v=='recover' then
                if not enhanced then return v,a.id,k=='PostShootRecovery' and 'shoot' or nil end
                if recovery==nil then recovery,recovery_tag=a,k else recovery=false end
            elseif not current then
                current,record,tag=v,a,k
            elseif enhanced then
                -- Multiple plausible owners cannot be resolved by array order.
                return
            end
        end
    end
    if not current and recovery then current,record,tag='recover',recovery,recovery_tag end
    if not current then return end
    local kind=current~='recover' and current or tag=='PostShootRecovery' and 'shoot' or nil
    if not enhanced then return current,record.id,kind end
    local ok,item,timer=pcall(detail,record,tag)
    return current,record.id,kind,ok and item or false,ok and timer or nil
end

function observe(u,budget,need)
    local facts={}
    if not need or need.pose then
        local ok,value=pcall(pose,u)
        if ok then facts.pose=value end
    end
    if not need or need.phase then
        local ok,attack,id,kind,item,timer=pcall(action,u,need and need.enhanced)
        if ok then
            facts.attack,facts.action_id,facts.attack_kind=attack,id,kind
            facts.attack_item,facts.strike_timer=item,timer
        end
    end
    if not need or need.bones then
        local ok,value=pcall(skeleton,u,budget,need and need.bones)
        facts.bones=ok and value or {}
    end
    return facts
end

-- Ground items only; do not enumerate dead units or follow historical IDs.
-- Markers also check the item's block, map visibility and exact coordinates.
local function remains(o)
    if not uint(df.item_type.CORPSE) or o:getType()~=df.item_type.CORPSE then return end
    local f=o.flags
    if flag(f.on_ground)~=true or flag(f.hidden)~=false or flag(f.garbage_collect)~=false
        or flag(f.removed)~=false or flag(f.in_inventory)~=false or flag(f.encased)~=false
        or flag(f.construction)~=false or flag(f.in_building)~=false then return end
    if flag(o.corpse_flags.unbutchered)~=true or not uint(o.unit_id) or o.undead_unit_id~=-1 then return end
    local c,race=caste(o.race,o.caste)
    if not c or not token(race) then return end
    local status=o.body.components.body_part_status
    local n=#status
    if n<1 or n>1024 or n~=#c.body_info.body_parts then return end
    for i=0,n-1 do if flag(status[i].missing)~=false then return end end
    return {race=race,pose='dead'}
end
function corpse(o)
    local ok,facts=pcall(remains,o)
    if ok then return facts end
end
