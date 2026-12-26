--@ module=true
-- Format 8. Call only for visible actors. Never follow an ID outside the
-- supplied cell, and never retain unit or raw pointers between frames.
local function uint(n)
    return type(n)=='number' and n>=0 and math.tointeger(n)~=nil
end
local function at(list,i)
    if list and uint(i) and i<#list then return list[i] end
end
local function token(s)
    return type(s)=='string' and #s<=128 and s:match('^[A-Z0-9_%-]+$') or nil
end
local function flag(v)
    if v==true or v==1 then return true end
    if v==false or v==0 then return false end
end

-- Color modifier part names are free text ("hair", "wool", "belly", ...).
-- Resolve the actual outer torso layer, so a mane or a cat's contrasting
-- tail cannot recolor the whole animal, nor can the skin under a coat.
local coats={HAIR=true,FEATHER=true,FUR=true,WOOL=true}
local skins={SKIN=true,SCALE=true,CHITIN=true}
local kinds={MONOTONE=true,STRIPES=true,SPOTS=true,MOTTLED=true}
local function scan(mods,parts)
    local plan={}
    local remaining=1024
    for i=0,#mods-1 do
        local m=mods[i]
        if m.start_date==0 and m.end_date==0 then
            local bps,layers=m.body_part_id,m.tissue_layer_id
            remaining=remaining-#bps
            if remaining<0 or #bps~=#layers then return end
            for j=0,#bps-1 do
                if layers[j]==0 then
                    local bp=at(parts,bps[j])
                    if not bp then return end
                    if flag(bp.flags.UPPERBODY) or flag(bp.flags.LOWERBODY) then
                        local layer=at(bp.layers,0)
                        local name=layer and layer.layer_name
                        if not (coats[name] or skins[name]) then return end
                        if plan.tissue and name~=plan.tissue then return end
                        plan.tissue=name
                        plan[#plan+1]=i
                        break
                    end
                end
            end
        end
    end
    return plan
end

local function surface(u,budget)
    local raws=df.global.world.raws
    local race=at(raws.creatures.all,u.race)
    local caste=race and at(race.caste,u.caste)
    if not caste then return end
    local mods,choices=caste.color_modifiers,u.appearance.colors
    if #mods>128 or #mods~=#choices then return end
    -- Only share the layer lookup for actors using their caste's body
    -- plan. The caller creates a fresh budget per scan. No color choice,
    -- descriptor pointer or individual actor is shared or cached.
    local body=u.body.body_plan
    local cache
    if budget and body and body==caste.body_info then
        budget._surfaces=budget._surfaces or {}
        cache=budget._surfaces[u.race] or {}
        budget._surfaces[u.race]=cache
    end
    local plan=cache and cache[u.caste]
    if not plan then
        plan=scan(mods,body.body_parts)
        if not plan then return end
        if cache then cache[u.caste]=plan end
    end
    local index
    for _,i in ipairs(plan) do
        local n=at(mods[i].pattern_index,choices[i])
        -- No single torso pattern if different surfaces disagree.
        if not uint(n) or (index and n~=index) then return end
        index=n
    end
    if not index then return end
    local d=raws.descriptors
    local p=at(d.patterns,index)
    local kind=p and df.pattern_type[p.pattern]
    local id=p and token(p.id)
    if not id or not kinds[kind] or #p.colors<1 or #p.colors>64 then return end
    if (kind=='MONOTONE')~=(#p.colors==1) then return end
    local first
    for i=0,#p.colors-1 do
        local color=at(d.colors,p.colors[i])
        local name=color and token(color.id)
        if not name then return end
        first=first or name
    end
    return {coat=coats[plan.tissue] and first or nil,pattern=kind,marking=id}
end

function appearance(u,budget)
    local ok,f=pcall(surface,u,budget)
    return ok and f or {}
end

local function colocated(a,b)
    local x,y,z=dfhack.units.getPosition(a)
    local bx,by,bz=dfhack.units.getPosition(b)
    return uint(x) and uint(y) and uint(z) and x==bx and y==by and z==bz
end

-- DF uses RiderMount for both mounted units and carried babies. Parentage,
-- drag links or standing on the same tile alone are never evidence of either.
local function resolve(visible)
    local claims,result={},{}
    local count=0
    for id,u in pairs(visible) do
        count=count+1
        if count>64 or not uint(id) or id~=u.id then return end
        local peer=u.relationship_ids.RiderMount
        if peer~=-1 then
            if not uint(peer) then return end
            if visible[peer] then claims[peer]=(claims[peer] or 0)+1 end
        end
    end
    for id,u in pairs(visible) do
        local peer=u.relationship_ids.RiderMount
        local parent=visible[peer]
        if parent and claims[peer]==1 and not claims[id]
            and parent.relationship_ids.RiderMount==-1 and flag(parent.flags1.rider)==false
            and flag(u.flags1.rider) and flag(u.flags1.ridden)==false
            and flag(u.flags4.carrying_somebody)==false then
            local carrying=flag(parent.flags4.carrying_somebody)
            local ridden=flag(parent.flags1.ridden)
            if carrying~=nil and ridden~=nil and carrying~=ridden and colocated(u,parent) then
                result[peer]={role=carrying and 'carrier' or 'mount',partner=id}
                result[id]={role=carrying and 'passenger' or 'rider',partner=peer}
            end
        end
    end
    return result
end

function links(visible)
    local ok,f=pcall(resolve,visible)
    return ok and f or {}
end
