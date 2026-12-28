--@ module=true
-- Format 7 observations. Call only for visible units and eligible equipped
-- items. No DF object, ID or appearance snapshot survives an observation.
local function read(fn,...)
    local ok,value=pcall(fn,...)
    if ok then return value end
end

local function uint(x)
    return type(x)=='number' and x>=0 and math.tointeger(x)~=nil
end
local function code(v)
    return type(v)=='string' and #v<=128 and v:match('^[A-Z0-9_%-]+$') or nil
end
local function at(list,i)
    if list and uint(i) and i<#list then return list[i] end
end
local function flag(v)
    if v==true or v==1 then return true end
    if v==false or v==0 then return false end
end

local function sex(u)
    local token=df.pronoun_type[u.sex]
    if token=='he' then return 'male' end
    if token=='she' then return 'female' end
end

local function age(u)
    -- Species use different thresholds and may skip a life stage entirely.
    -- Do not apply a human age cutoff or infer adult from a failed lookup.
    local units=dfhack.units
    if units.isBaby(u)==true then return 'baby' end
    if units.isChild(u)==true then return 'child' end
    if units.isAdult(u)==true then return 'adult' end
end

local function size(u)
    local n=u.body.size_info.size_cur
    if not uint(n) or n==0 then return end
    if n<100 then return 'tiny' end
    if n<1000 then return 'small' end
    if n<10000 then return 'medium' end
    if n<100000 then return 'large' end
    return 'huge'
end

local combat_actions={Attack='attack',Shoot='shoot',ShootRangedWeapon='shoot',Block='block',Parry='parry',Dodge='dodge'}
local function combat(u,prefer_attack)
    local actions=u.actions
    if #actions>128 then return end
    local guard
    for _,a in ipairs(actions) do
        local token=combat_actions[df.unit_action_type[a.type]]
        if token then
            if not prefer_attack or token=='attack' or token=='shoot' then return token end
            guard=guard or token
        end
    end
    return guard
end

local function damage(p)
    -- DF retains systemic records without layers and old scars. Use the
    -- current penetration and symptoms, never historic max penetration.
    if not uint(p.bleeding) then return end
    if p.bleeding>0 then return 'bleeding' end
    local f=p.flags1
    if flag(f.cut) or flag(f.smashed) or flag(f.broken) or flag(f.compound_fracture) then
        return 'wounded'
    end
    if not (uint(p.pain) and uint(p.swelling) and uint(p.impaired)
        and uint(p.cur_penetration_perc)) then return end
    if p.pain>0 or p.swelling>0 or p.impaired>0 or p.cur_penetration_perc>0 then return 'wounded' end
    return 'healthy'
end

local function injury(u)
    local n=u.counters.unconscious
    if not uint(n) then return end
    if n>0 then
        -- Sleep also raises this counter. A resting unit is not knocked out.
        local job=u.job.current_job
        if not job then return 'unconscious' end
        local kind=df.job_type[job.job_type]
        if not kind then return end
        if kind~='Sleep' then return 'unconscious' end
    end
    local wounds=u.body.wounds
    if #wounds>128 then return end
    local remaining,active,unknown=512,false,false
    for _,w in ipairs(wounds) do
        local layers=w.parts
        remaining=remaining-#layers
        if remaining<0 then return end
        for _,p in ipairs(layers) do
            local state=read(damage,p)
            if state=='bleeding' then return state end
            if state=='wounded' then active=true elseif not state then unknown=true end
        end
    end
    if not unknown then return active and 'wounded' or 'healthy' end
end

local function caste_raw(u)
    local race=at(df.global.world.raws.creatures.all,u.race)
    return at(race.caste,u.caste)
end
local function appearance_of(u) return u.appearance end

-- tissue_styles and tissue_style are not parallel vectors. Match the
-- raw token, follow list_idx into the body and verify the same style ID.
local function style(caste,appearance,token)
    local styles=caste.tissue_styles
    if #styles>64 then return end
    local chosen
    for _,row in ipairs(styles) do
        if row.token==token then
            local ids=row.list_idx
            if chosen or not uint(row.id) or #ids<1 or #ids>64 then return end
            local name,length
            for _,index in ipairs(ids) do
                if at(appearance.tissue_style_type,index)~=row.id then return end
                local raw=at(appearance.tissue_style,index)
                local current=uint(raw) and code(df.tissue_style_type[raw])
                local n=at(appearance.tissue_length,index)
                if not current or not uint(n) or (name and name~=current) then return end
                name=current
                length=math.max(length or 0,n)
            end
            chosen={raw=row,name=name,visible=name~='CLEAN_SHAVEN' and length>0}
        end
    end
    return chosen
end

local function applies(m,style_row,budget)
    local bps,layers=m.body_part_id,m.tissue_layer_id
    local bp,layer=style_row.part_idx,style_row.layer_idx
    budget.left=budget.left-#bps*#bp
    if budget.left<0 or #bps>128 or #bps~=#layers or #bp>64 or #bp~=#layer then return end
    for i,b in ipairs(bp) do
        for j,c in ipairs(bps) do
            if uint(b) and b==c and uint(layer[i]) and layer[i]==layers[j] then return true end
        end
    end
    return false
end

local function color(caste,appearance,part,look)
    -- Resolve a base pattern, not a guess at a partially grey timed blend.
    -- Dwarven beards normally share a hair modifier. Confirm actual tissue
    -- coverage before using it, never infer a beard from sex or a hair ID.
    if part~='skin' and not (look and look.visible) then return end
    local mods=caste.color_modifiers
    if #mods>128 then return end
    local candidate
    local budget={left=8192}
    for i,m in ipairs(mods) do
        if m.start_date==0 and m.end_date==0 and
            (m.part==part or (part=='beard' and m.part=='hair')) then
            local applies_here=part=='skin' or applies(m,look.raw,budget)
            if applies_here==nil then return end
            if applies_here then
                local idx=at(m.pattern_index,at(appearance.colors,i))
                local pattern=at(df.global.world.raws.descriptors.patterns,idx)
                local id=pattern and code(pattern.id)
                if not id or (candidate and id~=candidate) then return end
                candidate=id
            end
        end
    end
    return candidate
end

function person(u,need)
    local f={}
    if need.sex then f.sex=read(sex,u) end
    if need.age then f.age=read(age,u) end
    if need.size then f.size=read(size,u) end
    if need.injury then f.injury=read(injury,u) end
    if need.combat then f.combat=read(combat,u,need.prefer_attack) end
    if need.hair or need.beard or need.skin or need.hairstyle or need.beardstyle then
        local caste=read(caste_raw,u)
        local a=read(appearance_of,u)
        if not caste or not a then return f end
        if need.skin then f.skin=read(color,caste,a,'skin') end
        if need.hair or need.hairstyle then
            local h=read(style,caste,a,'HAIR')
            if need.hairstyle and h then f.hairstyle=h.name end
            if need.hair then f.hair=read(color,caste,a,'hair',h) end
        end
        if need.beard or need.beardstyle then
            local b=read(style,caste,a,'BEARD')
            if need.beardstyle and b then f.beardstyle=b.name end
            if need.beard then f.beard=read(color,caste,a,'beard',b) end
        end
    end
    return f
end

local function hand(u,entry)
    local role=df.inv_item_role_type
    if entry.mode~=role.Weapon and entry.mode~=role.Strapped then return end
    local part=at(u.body.body_plan.body_parts,entry.body_part_id)
    if not part then return end
    local f=part.flags
    local left,right=flag(f.LEFT),flag(f.RIGHT)
    if left==nil or right==nil or left==right or not flag(f.GRASP) then return end
    return left and 'left' or 'right'
end

local function wear(obj)
    local n=obj:getWear()
    if uint(n) and n<=3 then return tostring(math.tointeger(n)) end
end

local function dye(obj)
    local improvements=obj.improvements
    if #improvements>64 then return end
    local primary,thread
    for _,imp in ipairs(improvements) do
        local k=df.improvement_type[imp:getType()]
        if k=='COLORATION' or k=='THREAD' then
            local n=imp.dye_profile.color_index
            -- The profile exists even on undyed clothes. Mixed profiles
            -- already expose their resulting color; do not guess from
            -- individual dye ingredients or the item's base material.
            if n~=-1 then
                if not uint(n) then return end
                if k=='COLORATION' then
                    if primary and primary~=n then return end
                    primary=n
                elseif thread and thread~=n then thread=-1
                else thread=n end
            end
        end
    end
    local index=primary or thread
    if uint(index) then
        local c=at(df.global.world.raws.descriptors.colors,index)
        if c then return code(c.id) end
    end
end

function piece(u,entry,obj,need)
    local f={}
    if need.hand then f.hand=read(hand,u,entry) end
    if need.wear then f.wear=read(wear,obj) end
    if need.dye then f.dye=read(dye,obj) end
    return f
end
