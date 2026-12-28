--@ module=true
-- Dynamic selectors for data-only ASCII packs. Only scalar snapshots survive
-- a frame. The renderer applies HUD and mouse masks after projection.
local root='internal/anvilweave/'
local host=reqscript(root..'hosts')
local items=reqscript(root..'host-items')
local LIMIT=32768

local function inside(v,x,y,z)
    return z==v.z and x and y and x>=v.x1 and x<=v.x2 and y>=v.y1 and y<=v.y2
end

local function revealed(block,x,y)
    if not block then return false end
    local hidden=block.designation[x%16][y%16].hidden
    return hidden==false or hidden==0
end

-- Claim all layers together. A resident sharing a tile with a visitor or pet
-- must never inherit that other unit's equipment. Lowest unit ID breaks ties.
local function claim(cells,x,y,id,rank,index)
    local key=x*65536+y
    local old=cells[key]
    if not old or rank>old.rank or (rank==old.rank and id<old.id) then
        cells[key]={x=x,y=y,id=id,rank=rank,index=index}
    end
end

-- A render pass may be repeated within one game tick. Only two consecutive
-- simulation samples can establish a direction, never camera displacement.
local function movement(old,tick,x,y,z)
    if not old or old.z~=z then return end
    local dx,dy=x-old.x,y-old.y
    if old.tick==tick then
        if dx==0 and dy==0 then return old.move end
    elseif tick-old.tick==1 then
        if dx==0 then
            if dy==0 then return 'idle' end
            if dy==-1 then return 'n' end
            if dy==1 then return 's' end
        elseif dy==0 then
            if dx==-1 then return 'w' end
            if dx==1 then return 'e' end
        elseif math.abs(dx)==1 and math.abs(dy)==1 then
            -- A step for action:walk, never a cardinal move predicate.
            return (dy>0 and 's' or 'n')..(dx>0 and 'e' or 'w')
        end
    end
end

local function optional(fn,...)
    local ok,value=pcall(fn,...)
    if ok then return value end
end

local function item_type(token)
    local kind=df.item_type[token]
    if type(kind)=='number' and kind>=0 and df.item_type[kind]==token then return kind end
end

local parts={body=0,legs=1,feet=2,torso=3,hands=4,head=5,shield=6,weapon=7}
-- Formats 1-6 retain all former layer numbers. Format 7 has two
-- portrait overlays and independent left/right variants of the held layers.
local extended_parts={body=0,legs=1,feet=2,torso=3,hands=4,hair=5,beard=6,head=7,shield=8,weapon=9,
    ['shield.left']=8,['weapon.left']=9,['shield.right']=10,['weapon.right']=11}
-- Each partner has a complete set of layers, including both hands. New
-- anatomical overlays are drawn from artwork, never from inventory entries.
local stage_parts={tail=0,wings=1,hindlegs=2,body=3,markings=4,forelegs=5,mane=6,face=7,saddle=8}
for part,offset in pairs(extended_parts) do
    if part~='body' then stage_parts[part]=8+offset end
end
local function worn_part(part) return parts[part] and part~='body' end
local schema,looks,fauna,anatomy,rig,motion,encounter
local function person_facts(u,need)
    looks=looks or reqscript(root..'ascii-v1/looks')
    return looks.person(u,need)
end
local function piece_facts(u,entry,obj,need)
    looks=looks or reqscript(root..'ascii-v1/looks')
    return looks.piece(u,entry,obj,need)
end
local slots={PANTS='legs',SHOES='feet',ARMOR='torso',GLOVES='hands',HELM='head',
    SHIELD='shield',WEAPON='weapon',TOOL='weapon'}
local directions={idle=true,n=true,e=true,s=true,w=true}
local actions={walk=true,idle=true,eat=true,drink=true,sleep=true,work=true,fight=true}
local materials={WOOD='WOOD',METAL='IS_METAL',STONE='IS_STONE',LEATHER='LEATHER',
    BONE='BONE',CLOTH='THREAD_PLANT'}
local function canonical(token)
    return (token:gsub(':','.'):gsub('^PLANT_MAT%.','PLANT.'):gsub('^CREATURE_MAT%.','CREATURE.'))
end

local function parse(key,format)
    local name,body=key:match('^(%a+)%[([^%[%]]+)%]$')
    name=name or key
    if name~='citizen' and (format<6 or name~='creature') then return end
    if format>=7 then schema=schema or reqscript(root..'ascii-v1/manifest') end
    local c,count,match={},0
    if body then
        for pair in (body..','):gmatch('(.-),') do
            local k,v=pair:match('^([a-z]+):([%w_.%-]+)$')
            if not k or c[k]~=nil then return end
            local extra=format>=7 and schema.appearance_field(k,v)
            if format<10 and (k=='pivot' or k=='trail' or k=='contact' or k=='duel' or k=='impact') then return end
            local field=format>=8 and schema.stage_field(k,v) or format>=9 and schema.pose_field(k,v)
            if field then
                -- Layout and facing are evaluated separately from appearance.
            elseif extra=='unit' then
                match=match or {}
                match[k]=v
            elseif extra then
                -- Validated equipment filters, diagonal direction or portrait overlay.
            elseif k=='move' then
                if format<3 or not directions[v] then return end
            elseif format<6 then return
            elseif k=='part' then
                if not parts[v] then return end
            elseif k=='action' then
                if not actions[v] then return end
            elseif k=='race' or k=='gear' then
                -- Codes supplied by independent raws can be absent in this world.
                if not v:match('^[A-Z0-9_%-]+$') then return end
            elseif k=='profession' then
                if not v:match('^[A-Z][A-Z0-9_]*$') then return end
                local id=df.profession[v]
                if type(id)~='number' or id<0 or df.profession[id]~=v then return end
                v=id
            elseif k=='item' then
                if not slots[v] or not item_type(v) then return end
            elseif k=='material' then
                if not materials[v] and not (v:match('^[A-Z][A-Z0-9_]*%.[A-Z0-9_%-]+$')
                    or v:match('^[A-Z][A-Z0-9_]*%.[A-Z0-9_%-]+%.[A-Z0-9_%-]+$')) then return end
                v=canonical(v)
            else return end
            c[k]=v
            if k~='part' and field~='layout' then count=count+1 end
        end
    end
    if format>=9 and not schema.pose_valid(c,name) then return end
    if c.pivot then
        local px,py=c.pivot:match('^(%d+)x(%d+)$')
        c.px,c.py=tonumber(px),tonumber(py)
    end
    if c.trail then c.trail=tonumber(c.trail) end
    -- Recovery is a distinct native action. Match its known source using
    -- the same action record as the phase, not another simultaneous action.
    if c.phase and match then match.combat=nil end
    if match and next(match) then c.match=match end
    c.citizen,c.count=name=='citizen',count
    c.part=c.part or 'body'
    if not worn_part(c.part) and (c.gear or c.material or c.item or c.dye or c.wear) then return end
    if c.hand and c.part~='weapon' and c.part~='shield' then return end
    c.slot=c.hand and c.part..'.'..c.hand or c.part
    if c.item and slots[c.item]~=c.part then return end
    if c.span then
        local w,h=c.span:match('^(%d+)x(%d+)$')
        c.w,c.h=tonumber(w),tonumber(h)
        if not c.w or not c.h or c.w<1 or c.w>8 or c.h<1 or c.h>8 then return end
        if c.anchor then
            local x,y=c.anchor:match('^(%d+)x(%d+)$')
            c.ax,c.ay=tonumber(x),tonumber(y)
            if not c.ax or not c.ay or c.ax>=c.w or c.ay>=c.h then return end
        else c.ax,c.ay=c.w//2,c.h-1 end
    elseif c.anchor then return
    else c.w,c.h,c.ax,c.ay=1,1,0,0 end
    return c,table.concat({name,c.part,c.move or '',c.action or '',c.race or '',
        c.profession or '',c.item or '',c.gear or '',c.material or '',c.sex or '',c.age or '',
        c.size or '',c.injury or '',c.combat or '',c.hair or '',c.beard or '',c.skin or '',
        c.hairstyle or '',c.beardstyle or '',c.hand or '',c.wear or '',c.dye or '',
        c.role or '',c.facing or '',c.coat or '',c.pattern or '',c.marking or '',
        c.pose or '',c.bone or '',c.missing or '',c.phase or '',c.contact or '',c.duel or '',c.impact or ''},'/')
end

local function race(u)
    local raws=df.global.world.raws.creatures.all
    local i=u.race
    if i>=0 and i<#raws then return raws[i].creature_id end
end
local function profession(u) return u.profession end

local fighting={Attack=true,Block=true,Parry=true,Dodge=true,Shoot=true,ShootRangedWeapon=true}
local life={Eat='eat',Drink='drink',DrinkItem='drink',Sleep='sleep'}
local work_classes={Digging=true,Carving=true,Hauling=true,Building=true,Gathering=true,
    Manufacture=true,Improvement=true,Medicine=true,UnitHandling=true}
local work_jobs={FellTree=true,PlantSeeds=true,HarvestPlants=true,FertilizeField=true,PrepareMeal=true,
    CustomReaction=true,Clean=true,CleanTrap=true,ManageWorkOrders=true,UpdateStockpileRecords=true,
    SpinThread=true,DestroyBuilding=true,RemoveConstruction=true}
local jobs,units
local function activity(u,move)
    local moving=move and move~='idle'
    local actions=u.actions
    local busy=false
    if #actions>128 then return end
    for _,a in ipairs(actions) do
        local kind=df.unit_action_type[a.type]
        if kind~='None' then busy=true end
        if fighting[kind] then return 'fight' end
        if kind=='Move' then moving=true end
    end
    if moving then return 'walk' end
    units=units or reqscript(root..'host-units')
    local j=units.current_job(u)
    if not j then
        if not busy and move=='idle' and u.counters.unconscious==0 then return 'idle' end
        return
    end
    -- Orders and workers on the way to a job have no positive execution
    -- timer. A sleep order by itself does not prove the resident is asleep.
    if (j.flags.suspend~=false and j.flags.suspend~=0) or not (j.completion_timer>0) then return end
    jobs=jobs or reqscript(root..'host-jobs')
    local worker=jobs.worker(j)
    if not worker or worker.id~=u.id then return end
    local id=jobs.kind(j)
    local token=df.job_type[id]
    if life[token] then
        if token~='Sleep' or u.counters.unconscious>0 then return life[token] end
        return
    end
    if work_jobs[token] then return 'work' end
    local attr=df.job_type.attrs[id]
    if attr and work_classes[df.job_type_class[attr.type]] then return 'work' end
end

local function subtype(obj,kind,cache)
    local i=items.subtype(obj)
    if i<0 then return end
    local by_kind=cache[kind] or {}
    cache[kind]=by_kind
    if by_kind[i]==nil and i<items.subtype_count(kind) then by_kind[i]=items.subtype_def(kind,i).id end
    return by_kind[i]
end
local function yes(flag) return flag==true or flag==1 end
local function family(flags)
    if yes(flags.IS_METAL) then return 'METAL' end
    if yes(flags.IS_STONE) then return 'STONE' end
    if yes(flags.WOOD) then return 'WOOD' end
    if yes(flags.LEATHER) then return 'LEATHER' end
    if yes(flags.THREAD_PLANT) or yes(flags.SILK) or yes(flags.YARN) then return 'CLOTH' end
    if yes(flags.BONE) then return 'BONE' end
end
local function material(e,obj,need,cache)
    local t,i=items.material_type(obj),items.material_index(obj)
    if t<0 or i< -1 then return end
    local key=t..':'..i
    local m=cache[key] or {}
    cache[key]=m
    if need.token and m.token==nil then
        local token=optional(items.material_token,t,i)
        m.token=token and token~='NONE' and canonical(token) or false
    end
    if need.family and m.family==nil then
        local decoded=optional(items.decode,t,i)
        m.family=decoded and family(decoded.material.flags) or false
    end
    e.token,e.family=m.token,m.family
end

-- Only worn clothing and actively equipped hands are eligible. A hauled
-- sword, pieces in a pack or assignments on a uniform do not prove wear.
local function read_piece(entry,wanted,result,budget,u)
    local role=df.inv_item_role_type
    local mode=entry.mode
    if type(mode)~='number' or (mode~=role.Worn and mode~=role.Weapon and mode~=role.Strapped) then return end
    local obj=items.live(entry.item)
    if not obj or obj.flags.in_inventory~=true or obj.flags.hidden~=false then return end
    local kind=items.kind(obj)
    local token=df.item_type[kind]
    local part=slots[token]
    local need=wanted[part]
    if not need then return end
    if part=='weapon' then
        if mode~=role.Weapon then return end
    elseif part=='shield' then
        if mode~=role.Weapon and mode~=role.Strapped then return end
    elseif mode~=role.Worn then return end
    local e={item=token}
    if need.identity then
        local id=obj.id
        if type(id)=='number' and math.tointeger(id) and id>=0 then e.id=id end
    end
    if need.gear then e.gear=optional(subtype,obj,kind,budget.subtypes) end
    if need.family or need.token then optional(material,e,obj,need,budget.materials) end
    if need.hand or need.dye or need.wear then
        local fact=optional(piece_facts,u,entry,obj,need)
        if type(fact)=='table' then e.hand,e.dye,e.wear=fact.hand,fact.dye,fact.wear end
    end
    local list=result[part] or {}
    result[part]=list
    list[#list+1]=e
end

local function inventory(u,wanted,budget)
    local inv=u.inventory
    if #inv>256 or #inv>budget.left then return end
    budget.left=budget.left-#inv
    local result={}
    for _,entry in ipairs(inv) do optional(read_piece,entry,wanted,result,budget,u) end
    return result
end

local function equipped(entries,c,attacking,require_attack)
    -- All equipment conditions must match one and the same physical item.
    if not entries or require_attack and not attacking then return false end
    local fallback
    for _,e in ipairs(entries) do
        -- DF uses Weapon also for held books and scrolls. Tools must be
        -- opted into by type or raw code before replacing the weapon art.
        if (e.item~='TOOL' or c.item=='TOOL' or c.gear)
            and (not c.hand or c.hand==e.hand) and (not c.wear or c.wear==e.wear)
            and (not c.dye or c.dye==e.dye)
            and (not c.gear or c.gear==e.gear) and (not c.item or c.item==e.item)
            and (not c.material or c.material==e.family or c.material==e.token) then
            if not attacking or e.id==attacking then return e end
            if not require_attack then fallback=fallback or e end
        end
    end
    return fallback or false
end

local function matches(need,facts)
    if type(facts)~='table' then return false end
    for name,value in pairs(need) do if facts[name]~=value then return false end end
    return true
end

-- Pose clocks belong to one visible unit, not its location or its mount.
-- Repeated render passes in a paused tick preserve both visual phases.
local function consecutive(old,s)
    if not old or not s or old.z~=s.z then return end
    local dt=s.tick-old.tick
    if dt>=0 and dt<=1 and math.abs(s.x-old.x)<=dt and math.abs(s.y-old.y)<=dt then return old end
end

local function anatomy_sample(u,need,budget,old,s)
    local f=optional(anatomy.observe,u,budget,need) or {}
    -- Visual choreography only. No hit, miss or damage is inferred. A real
    -- recovery action can be visible even if its attack was not observed.
    if not s or not f.attack or f.action_id==nil then return f end
    s.attack,s.action_id,s.attack_kind=f.attack,f.action_id,f.attack_kind
    local continuing=old and old.attack==s.attack and old.action_id==s.action_id
    if need.enhanced then
        if s.attack=='recover' and old then
            -- Only an adjacent shot can identify a PostShootRecovery item.
            if s.attack_kind=='shoot' and (old.attack=='shoot' or continuing and old.attack_kind=='shoot') then
                f.attack_item=old.attack_item
            elseif s.attack_kind==nil and f.attack_item and f.attack_item==old.attack_item and
                (old.attack=='attack' or continuing and old.attack_kind=='attack') then
                f.attack_kind,s.attack_kind='attack','attack'
            end
        end
        s.attack_item=f.attack_item
        continuing=continuing and old.attack_item==s.attack_item
        s.cooling=s.attack=='recover' or f.strike_timer==0
    end
    s.begin=continuing and old.begin or s.tick
    local age=s.tick-s.begin
    if not need.choreograph then return f end
    if s.attack=='recover' then s.phase='recover'
    elseif s.attack=='attack' or s.attack=='shoot' then
        -- DF's native countdown, when present, keeps long windups intact.
        -- Phase-less tracks use the action clock and do not restart here.
        if f.strike_timer then
            s.phase=f.strike_timer>1 and 'windup' or f.strike_timer==1 and 'strike' or 'recover'
        else
            s.phase=age==0 and 'windup' or age==1 and 'strike' or 'recover'
        end
    end
    return f
end

local function elapsed(old,s,cache,role)
    if not s then return 0 end
    s.pose,s.role,s.activity=cache.form and cache.form.pose,role,cache.action
    local phased=cache.keep_phase and s.phase
    s.combat=phased and s.attack or cache.facts and cache.facts.combat
    s.since=old and old.pose==s.pose and old.role==s.role and old.activity==s.activity
        and old.combat==s.combat and old.action_id==s.action_id and old.attack==s.attack
        and old.attack_item==s.attack_item and (phased or old.phase==s.phase)
        and old.since or s.tick
    if phased then
        s.phase_since=old and old.since==s.since and old.phase==s.phase and old.phase_since or s.tick
        return s.tick-s.phase_since
    end
    return s.tick-s.since
end

local function select_tiles(info,u,citizen,move,budget,role,facing,cache)
    -- A second selection for a turn reuses today's equipment and appearance.
    -- It changes direction alone and cannot restore a dropped item or old wound.
    cache=cache or {}
    if not cache.ready then
        cache.species=info.race and optional(race,u)
        cache.job=info.profession and optional(profession,u)
        cache.action=info.action and (cache.phase and 'fight' or optional(activity,u,move))
        cache.ready=true
    end
    local tiles,paired
    for _,c in ipairs(info.rules) do
        local part=c.part
        local duel=c.duel and cache.cues and cache.cues[c.duel]
        if not c.dead and (not tiles or not tiles[c.slot]) and (not c.citizen or citizen)
            and (not c.move or c.move==move) and (not c.race or c.race==cache.species)
            and (not c.profession or c.profession==cache.job) and (not c.action or c.action==cache.action)
            and (not c.role or c.role==role)
            and (not c.duel or duel) and (not c.impact or cache.cues and cache.cues[c.impact])
            and (not c.facing or duel and c.facing==duel.facing or not duel and c.facing==facing)
            and (not c.pose or c.pose==cache.form.pose)
            and (not c.contact or cache.ground and cache.ground[c.contact])
            and (not c.bone or cache.form.bones and cache.form.bones[c.bone]==true)
            and (not c.missing or cache.form.bones and cache.form.bones[c.missing]==false)
            and (not c.phase or duel and c.phase==duel.phase and (not c.combat or c.combat==duel.kind)
                or not duel and c.phase==cache.phase and (not c.combat or c.combat==cache.form.attack_kind)) then
            if c.match and cache.facts==nil then cache.facts=optional(person_facts,u,info.need) or false end
            if (c.coat or c.pattern or c.marking) and not cache.colors then
                cache.colors=optional(fauna.appearance,u,budget) or {}
            end
            if (not c.match or matches(c.match,cache.facts))
                and (not c.coat or c.coat==cache.colors.coat)
                and (not c.pattern or c.pattern==cache.colors.pattern)
                and (not c.marking or c.marking==cache.colors.marking) then
                if worn_part(part) and cache.worn==nil then
                    cache.worn=optional(inventory,u,info.equipment,budget) or false
                end
                local worn=worn_part(part)
                local weapon=info.enhanced and part=='weapon'
                local attacking=weapon and cache.form and cache.form.attack_item
                -- An incoming phase belongs to the opponent. It must not
                -- require the defender to attack with the held item.
                local specific=weapon and not (c.duel=='target' and c.phase)
                    and (c.phase or c.duel=='attack' or c.duel=='mutual' or c.combat=='attack' or c.combat=='shoot'
                    or c.action=='fight' and cache.form and cache.form.attack)
                local piece=worn and cache.worn and equipped(cache.worn[part],c,attacking,specific)
                if not worn or piece then
                    if piece and cache.keep_items then
                        cache.items=cache.items or {}
                        cache.items[c.slot]=piece.id or false
                    end
                    tiles=tiles or {}
                    tiles[c.slot]=info.stage and c or c.index
                    if c.role then paired=true end
                end
            end
        end
    end
    if tiles and info.split then
        -- A generic icon is a fallback for the pair, never a third hand.
        if tiles['weapon.left'] or tiles['weapon.right'] then tiles.weapon=nil end
        if tiles['shield.left'] or tiles['shield.right'] then tiles.shield=nil end
    end
    return tiles,paired
end

-- Interpolate a confirmed adjacent step in sixteenths of a map cell. The
-- history is scalar, keyed by unit, and finite even when the clock is paused.
-- Losing a sample, sight of the origin, or a z-level breaks continuity.
local function advance(v,info,s,old)
    if not s.move then return end
    if s.move=='idle' or s.tick==old.tick then
        s.facing,s.turn,s.from=old.facing,old.turn,old.from
        s.step,s.ox,s.oy=old.step,old.ox,old.oy
    else
        s.facing=s.move
        if info.smooth>0 then s.step,s.ox,s.oy=s.tick,old.x,old.y end
        if info.turn>0 then
            if old.facing and s.facing~=old.facing then s.turn,s.from=s.tick,old.facing
            else s.turn,s.from=old.turn,old.from end
        end
    end
    if s.step then
        local left=info.smooth-(s.tick-s.step)
        if left>0 and inside(v,s.ox,s.oy,s.z)
            and revealed(host.tile_block(s.ox,s.oy,s.z),s.ox,s.oy) then
            local shift=math.floor(left*16/(info.smooth+1)+0.5)
            s.dx,s.dy=(s.ox-s.x)*shift,(s.oy-s.y)*shift
            s.move=s.facing
        else
            s.step,s.ox,s.oy=nil,nil,nil
            if left>0 then s.turn,s.from=nil,nil end
        end
    end
    if s.turn then
        if s.tick-s.turn>=info.turn then s.turn,s.from=nil,nil
        else s.mix=(s.tick-s.turn+1)/(info.turn+1) end
    end
end

local function stage_actors(v,cells,info,owners,members,observed,budget,previous,tick)
    local scanned=0
    -- A diagonal step also covers two side cells and the corner between
    -- them. Do not slide a foot or tail across another visible anchor.
    local function guards(owner,key,dx,dy)
        if not dx or (dx==0 and dy==0) then return end
        local x=dx==0 and 0 or (dx<0 and -65536 or 65536)
        local y=dy==0 and 0 or (dy<0 and -1 or 1)
        local function other(delta)
            local anchor=owners[key+delta]
            return anchor and anchor~=owner
        end
        local cut=(other(x) and 1 or 0) + (other(y) and 2 or 0)
            + (x~=0 and y~=0 and other(x+y) and 4 or 0)
        return cut>0 and cut or nil
    end
    -- Footprints cannot displace a different live anchor. When two outer
    -- pieces overlap, award the entire cell to the nearer group. Stable
    -- priority and unit ID resolve ties independently of Lua hash order.
    local function occupy(owner,x,y,rx,ry)
        local k=x*65536+y
        if not inside(v,x,y,v.z) or owners[k] and owners[k]~=owner
            or owner~=owners[k] and not revealed(host.tile_block(x,y,v.z),x,y) then return end
        local d=rx*rx+ry*ry
        local t=cells[k]
        if not t or d<t.d or d==t.d and (owner.rank>t.rank or
            owner.rank==t.rank and owner.id<t.id) then
            t={x=x,y=y,rank=owner.rank,id=owner.id,d=d,parts={},owner=owner}
            cells[k]=t
        end
        if t.owner==owner then return t,k end
    end
    local extra=0
    local function reserve(n,optional)
        -- Bound decorative overdraw separately from actual sprite coverage.
        if optional then
            if extra+n>4096 or scanned+n>LIMIT then return false end
            extra=extra+n
        end
        scanned=scanned+n
        assert(scanned<=LIMIT,'marker_limit')
        return true
    end
    local function stamp(owner,id,rule,layer,alpha,pose,turning,joint,trail_age,variant)
        if joint and (joint.angle~=0 or joint.scale~=100) then
            local cell,x1,x2,y1,y2=rig.project(rule,joint,pose.dx or 0,pose.dy or 0)
            if not reserve((x2-x1+1)*(y2-y1+1),trail_age) then return end
            for ry=math.max(y1,v.y1-owner.y),math.min(y2,v.y2-owner.y) do
                for rx=math.max(x1,v.x1-owner.x),math.min(x2,v.x2-owner.x) do
                    local warp=cell(rx,ry)
                    if warp then
                        local t=occupy(owner,owner.x+rx,owner.y+ry,rx,ry)
                        if t then
                            local name=rx==0 and ry==0 and id or id..'.w.'..rx..'.'..ry
                            t.parts[#t.parts+1]={id=name,index=joint.index,offset=layer,opacity=alpha,
                                dx=0,dy=0,turning=turning,warp=warp,trail_age=trail_age,variant_id=variant or id}
                        end
                    end
                end
            end
            return
        end
        if not reserve(rule.w*rule.h,trail_age) then return end
        local dx,dy,index=pose.dx,pose.dy,rule.index
        local sx,sy=0,0
        if joint then
            -- Fold whole-cell offsets into the source position. The
            -- projection packet then always carries a signed fraction.
            index=joint.index
            dx,dy=(dx or 0)+joint.dx,(dy or 0)+joint.dy
            sx,sy=math.modf(dx/16),math.modf(dy/16)
            dx,dy=dx-sx*16,dy-sy*16
        end
        for j=0,rule.h-1 do
            local ry=j-rule.ay+sy
            local y=owner.y+ry
            for i=0,rule.w-1 do
                local rx=i-rule.ax+sx
                local x=owner.x+rx
                local t,k=occupy(owner,x,y,rx,ry)
                if t then
                    local name=i==rule.ax and j==rule.ay and id or id..'.'..i..'.'..j
                    t.parts[#t.parts+1]={id=name,index=index+j*info.columns+i,
                        offset=layer,opacity=alpha,dx=dx,dy=dy,turning=turning,cut=guards(owner,k,dx,dy),
                        trail_age=trail_age,variant_id=variant}
                end
            end
        end
    end
    local function choose(u,role,pose)
        local citizen=host.is_citizen(u)==true
        local cache={keep_items=info.enhanced,keep_phase=info.enhanced}
        local s=observed and observed[u.id]
        local old=consecutive(previous and previous[u.id],s)
        cache.cues=s and s.cues
        if info.anatomy then
            cache.form=anatomy_sample(u,info.anatomy,budget,old,s)
            cache.phase=s and s.phase
            if info.contact then cache.ground=optional(motion.footfall,s,old,cache.form.pose,role) end
        end
        local tiles,paired=select_tiles(info,u,citizen,pose.move,budget,role,pose.facing,cache)
        cache.keep_items=false
        local before
        if tiles and pose.from and info.directed then
            before=select_tiles(info,u,citizen,pose.move=='idle' and 'idle' or pose.from,
                budget,role,pose.from,cache)
        end
        return {tiles=tiles,before=before,paired=paired,id='u'..u.id,
            state=s,old=old,items=cache.items,ground=cache.ground,age=info.tracked and elapsed(old,s,cache,role)}
    end
    local function draw(owner,actor,pose,base)
        if not actor.tiles then return end
        local adjust=(info.blend>0 or info.contact) and motion.adjust(rig,actor,info.blend)
        local s=actor.state
        local action_age=s and s.phase_since and s.tick-s.since
        local joints=info.tracked and rig.sample(actor.tiles,actor.age,adjust,action_age,s and s.cues)
        local former=joints and actor.before and rig.sample(actor.before,actor.age,nil,action_age,s and s.cues)
        for part,rule in pairs(actor.tiles) do
            local id=part=='body' and actor.id or actor.id..'.'..part
            local offset=base+stage_parts[part]
            local alpha=info.opacity
            local old=actor.before and actor.before[part]
            local joint=joints and joints[part]
            local last=former and former[part]
            if info.trails and rule.part=='weapon' then
                motion.trail(actor,part,rule,joint,pose,info.opacity,function(age,opacity,x,y,q,sub,sample)
                    if inside(v,x,y,v.z) and revealed(host.tile_block(x,y,v.z),x,y) then
                        local trail=id..'.trail.'..age..(sub and '.'..sub or '')
                        stamp(owner,trail,rule,offset,opacity,pose,nil,q,sample,id)
                    end
                end)
            end
            if joint and joint.from then
                alpha=math.floor(info.opacity*joint.mix+0.5)
                if alpha<info.opacity then
                    local n=joint.index
                    joint.index=joint.from
                    stamp(owner,id..'.blend',rule,offset,info.opacity-alpha,pose,true,joint,nil,id)
                    joint.index=n
                end
            elseif old and (old~=rule or last and (last.dx~=joint.dx or last.dy~=joint.dy
                or last.angle~=joint.angle or last.scale~=joint.scale)) then
                alpha=math.floor(info.opacity*pose.mix+0.5)
                if alpha<info.opacity then stamp(owner,id..'.turn',old,offset,info.opacity-alpha,pose,true,last) end
            end
            if alpha>0 then stamp(owner,id,rule,offset,alpha,pose,nil,joint) end
        end
    end
    local function draw_living(k,c)
        local group=members and members[k]
        local links=group and next(group,(next(group))) and optional(fauna.links,group)
        local link=links and links[c.id]
        local partner=link and links[link.partner]
        local joined=false
        if partner and partner.partner==c.id and group[link.partner] then
            local base,top=c.id,link.partner
            if link.role=='rider' or link.role=='passenger' then base,top=top,base end
            local pose=observed and observed[base] or {}
            local first=choose(group[base],links[base].role,pose)
            local second=choose(group[top],links[top].role,pose)
            -- Seeing a pair alone must not duplicate ordinary generic art.
            if first.paired or second.paired then
                draw(c,first,pose,0)
                draw(c,second,pose,20)
                joined=true
            end
        end
        if not joined then
            local pose=observed and observed[c.id] or {}
            draw(c,choose(c.index.unit,nil,pose),pose,0)
        end
    end
    for k,c in pairs(owners) do
        if c.index.remains then
            -- Corpse items and units have independent ID spaces. A dead
            -- unit's old position can never substitute for a corpse item.
            local id='d'..c.id
            local age=0
            if info.tracked and tick then
                local s={tick=tick,x=c.x,y=c.y,z=v.z}
                age=elapsed(consecutive(previous and previous[id],s),s,{})
                observed[id]=s
            end
            draw(c,{id=id,tiles=c.index.remains,age=age},{},0)
        else draw_living(k,c) end
    end
end

local function actors(v,cells,info,previous,tick,remains)
    local observed=info.observe and {}
    local count=0
    local budget={left=LIMIT*2,materials={},subtypes={}}
    -- Resolve occupants before filtering by outfit or profession. Independent
    -- format 6+ packs must pick the same unit even if only one has a body rule.
    local owners=remains or info.shared and {}
    local members=info.paired and {}
    local roster=owners and df.global.world.units.active or host.citizens()
    for _,u in ipairs(roster) do
        count=count+1
        assert(count<=LIMIT,'marker_limit')
        local x,y,z=host.unit_position(u)
        if inside(v,x,y,z) and host.is_active(u)==true and host.is_alive(u)==true
            and u.flags1.caged==false and dfhack.units.isVisible(u)==true
            and revealed(host.tile_block(x,y,z),x,y) then
            local citizen=host.is_citizen(u)==true
            -- A wide citizen sprite must leave visible animal anchors
            -- uncovered, even if this pack has no animal rules of its own.
            if citizen or info.all or members or info.wide then
                local move
                if observed and tick then
                    local old=previous and previous[u.id]
                    move=movement(old,tick,x,y,z)
                    observed[u.id]={x=x,y=y,z=z,tick=tick,move=move}
                    if info.stage then advance(v,info,observed[u.id],old) end
                end
                if members then
                    local key=x*65536+y
                    local group=members[key] or {}
                    members[key]=group
                    group[u.id]=u
                end
                if owners then
                    claim(owners,x,y,u.id,citizen and 4 or 3,{unit=u,move=move})
                else
                    local tiles=select_tiles(info,u,citizen,move,budget)
                    if tiles then claim(cells,x,y,u.id,4,tiles) end
                end
            end
        end
    end
    if info.stage then
        if info.encounter and tick then
            encounter.observe(owners,observed,previous,info.encounter,consecutive)
        end
        stage_actors(v,cells,info,owners,members,observed,budget,previous,tick)
    elseif owners then
        for key,c in pairs(owners) do
            c.index=select_tiles(info,c.index.unit,c.rank==4,c.index.move,budget)
            if c.index then cells[key]=c end
        end
    end
    return observed
end

local function on_ground(obj)
    local f=obj.flags
    return f.on_ground==true and f.hidden==false and f.in_inventory==false
        and f.in_building==false and f.construction==false and f.encased==false
end

local function dead_layers(rules,obj)
    local facts=optional(anatomy.corpse,obj)
    if not facts or not facts.race then return end
    local tiles
    for _,rule in ipairs(rules) do
        if not rule.race or facts.race==rule.race then
            tiles=tiles or {}
            tiles[rule.slot]=tiles[rule.slot] or rule
        end
    end
    return tiles
end

local function ground(v,cells,types,fallback,remains,info)
    -- Read the spatial index of intersecting map blocks, never IN_PLAY.
    local remaining=LIMIT*2
    for bx=v.x1-v.x1%16,v.x2,16 do
        for by=v.y1-v.y1%16,v.y2,16 do
            local b=host.tile_block(bx,by,v.z)
            if b then
                local ids=b.items
                remaining=remaining-#ids
                assert(remaining>=0,'item_scan_limit')
                for _,id in ipairs(ids) do
                    local obj=items.live(items.find(id))
                    if obj and on_ground(obj) then
                        local x,y,z=items.position(obj)
                        if inside(v,x,y,z) and x//16==bx//16 and y//16==by//16 and revealed(b,x,y) then
                            local kind=(types or remains) and items.kind(obj)
                            local index=types and types[kind]
                            if index or fallback then claim(cells,x,y,id,index and 2 or 1,index or fallback) end
                            if remains and kind==info.corpse_kind then
                                local tiles=dead_layers(info.dead,obj)
                                if tiles then claim(remains,x,y,id,2.5,{remains=tiles}) end
                            end
                        end
                    end
                end
            end
        end
    end
end

function compile(spec)
    local rules,lines=spec.rules,spec.lines or {}
    local layer,opacity=spec.layer or 0,spec.opacity or 255
    local fallback,types=rules.item
    local enhanced=spec.format==10
    local stage=spec.format==8 or spec.format==9 or enhanced
    local offsets=stage and stage_parts or spec.format==7 and extended_parts or parts
    local info={rules={},shared=stage or spec.format==6 or spec.format==7,need={},stage=stage,
        columns=spec.columns or 1,opacity=opacity,smooth=spec.smooth or 0,turn=spec.turn or 0,
        enhanced=enhanced,blend=enhanced and spec.blend or 0}
    if stage then
        for _,k in ipairs{'smooth','turn','blend'} do
            local n=info[k]
            if type(n)~='number' or not math.tointeger(n) or n<0 or n>12 then return nil,'range',k end
        end
        if info.smooth>0 then info.observe=true end
    end
    local keys,seen={},{}
    for key in pairs(rules) do keys[#keys+1]=key end
    table.sort(keys,function(a,b)
        local x,y=lines[a] or math.huge,lines[b] or math.huge
        if x~=y then return x<y end
        return a<b
    end)
    for order,key in ipairs(keys) do
        local token=key:match('^item%.([A-Z0-9_]+)$')
        if token then
            local kind=optional(item_type,token)
            if not kind then return nil,'unknown_rule',key end
            types=types or {}
            types[kind]=rules[key]
        elseif key~='item' then
            local ok,c,signature=pcall(parse,key,spec.format or 1)
            if not ok or not c then return nil,'unknown_rule',key end
            if seen[signature] then return nil,'duplicate_condition',key end
            if layer+offsets[c.slot]>32767 then return nil,'range',key end
            if stage then
                if c.span and (type(spec.columns)~='number' or not math.tointeger(spec.columns)
                    or c.w>spec.columns) then return nil,'rectangle_bounds',key end
                if c.w>1 or c.h>1 then info.wide=true end
                if c.role then info.paired=true end
                if c.coat or c.pattern or c.marking or c.role then
                    fauna=fauna or reqscript(root..'ascii-v1/fauna')
                end
                if c.facing or c.move then info.directed,info.observe=true,true end
                c.key=key
            end
            seen[signature]=true
            c.order,c.index=order,rules[key]
            if spec.format==9 or enhanced then
                c.track=spec.tracks and spec.tracks[key]
                if c.play and not c.track then return nil,'invalid_sequence',key end
                if c.duel or c.impact then
                    encounter=encounter or reqscript(root..'ascii-v1/encounter')
                    local want=info.encounter or {}
                    info.encounter,info.observe=want,true
                    if c.duel then want.duel,info.wide=true,true end
                    if c.impact then want[c.impact]=true end
                    want.actions=want.duel or want.block or want.parry or want.dodge
                end
                if enhanced and (info.blend>0 or c.trail or c.contact) then
                    motion=motion or reqscript(root..'ascii-v1/motion')
                    if c.trail then info.trails=true end
                    if c.contact then info.contact=true end
                end
                if c.track or c.parent or c.contact or c.trail or info.blend>0 then
                    rig=rig or reqscript(root..'ascii-v1/rig')
                    info.tracked,info.observe,info.wide=true,true,true
                end
                local strike=enhanced and c.part=='weapon' and (c.action=='fight' or c.duel=='attack' or c.duel=='mutual'
                    or c.combat=='attack' or c.combat=='shoot')
                if c.pose=='dead' then
                    c.dead=true
                    info.corpse_kind=info.corpse_kind or optional(item_type,'CORPSE')
                elseif strike or c.pose or c.phase or c.bone or c.missing or c.trail or c.contact or (c.combat and c.track) then
                    local need=info.anatomy or {}
                    info.anatomy=need
                    if c.pose or c.contact then need.pose=true end
                    if c.phase then need.choreograph=true end
                    if strike or c.phase or c.trail or c.combat and c.track then
                        need.phase,info.observe,need.enhanced=true,true,enhanced
                    end
                    if c.bone or c.missing then
                        need.bones=need.bones or {}
                        need.bones[c.bone or c.missing]=true
                    end
                end
            end
            info.rules[#info.rules+1]=c
            if not c.citizen then info.all=true end
            if c.move or c.action then info.observe=true end
            if c.race then info.race=true end
            if c.profession then info.profession=true end
            if c.action then info.action=true end
            if c.match then
                for k in pairs(c.match) do info.need[k]=true end
                if enhanced and c.combat then info.need.prefer_attack=true end
            end
            if worn_part(c.part) then
                info.equipment=info.equipment or {}
                local part=info.equipment[c.part] or {}
                if enhanced then part.identity=true end
                if c.hand then part.hand=true;info.split=true end
                if c.wear then part.wear=true end
                if c.dye then part.dye=true end
                if c.gear then part.gear=true end
                if c.material then part[materials[c.material] and 'family' or 'token']=true end
                info.equipment[c.part]=part
            end
        end
    end
    if info.paired then
        for _,c in ipairs(info.rules) do
            if c.role~='carrier' and c.role~='mount' and layer+20+offsets[c.slot]>32767 then
                return nil,'range',c.key
            end
        end
    end
    table.sort(info.rules,function(a,b)
        if a.citizen~=b.citizen then return a.citizen end
        if a.count~=b.count then return a.count>b.count end
        return a.order<b.order
    end)
    if info.corpse_kind or info.anatomy then
        anatomy=anatomy or reqscript(root..'ascii-v1/anatomy')
    end
    if info.corpse_kind then
        info.dead={}
        for _,rule in ipairs(info.rules) do
            if rule.dead then info.dead[#info.dead+1]=rule end
        end
    end
    local clock=info.observe and reqscript(root..'host-time').tick
    local history
    local last={}
    return function(view)
        local cells={}
        local observed
        local remains,loose
        if #info.rules>0 then
            -- Failed observations break continuity. Keep the last completed
            -- draw set for delta removal at the next successful pass.
            local previous,tick=history
            history=nil
            if clock then
                tick=clock()
                if type(tick)~='number' or not math.tointeger(tick) or tick<0 then tick=nil end
            end
            if info.dead then
                remains,loose={},{}
                ground(view,loose,types,fallback,remains,info)
            end
            observed=actors(view,cells,info,previous,tick,remains)
        end
        if loose then
            for k,c in pairs(loose) do if not cells[k] then cells[k]=c end end
        elseif types or fallback then ground(view,cells,types,fallback) end
        local current,changed,removed={},{},{}
        local count=0
        local function same_warp(a,b)
            return a==b or a and b and a.w==b.w and a.h==b.h and a.px==b.px and a.py==b.py
                and a.x==b.x and a.y==b.y and a.angle==b.angle and a.scale==b.scale
        end
        local function emit(c,id,tile,offset,alpha,dx,dy,turning,cut,warp,trail_age,variant_id)
            count=count+1
            assert(count<=LIMIT,'marker_limit')
            local old=last[id]
            if not old or old.x~=c.x or old.y~=c.y or old.z~=view.z or old.index~=tile
                or old.offset~=offset or old.alpha~=alpha or old.dx~=dx or old.dy~=dy or old.cut~=cut
                or old.trail_age~=trail_age or not same_warp(old.warp,warp) then
                changed[#changed+1]={id=id,x=c.x,y=c.y,z=view.z,atlas='art',
                    index=tile,layer=layer+offset,opacity=alpha or opacity,dx=dx,dy=dy,turning=turning,cut=cut,
                    warp=warp,trail_age=trail_age,variant_id=variant_id}
                current[id]={x=c.x,y=c.y,z=view.z,index=tile,offset=offset,alpha=alpha,dx=dx,dy=dy,cut=cut,
                    warp=warp,trail_age=trail_age}
            else current[id]=old end
        end
        for _,c in pairs(cells) do
            if c.parts then
                for _,p in ipairs(c.parts) do
                    emit(c,p.id,p.index,p.offset,p.opacity,p.dx,p.dy,p.turning,p.cut,p.warp,p.trail_age,p.variant_id)
                end
            elseif c.rank>=3 then
                local id='u'..c.id
                for part,tile in pairs(c.index) do
                    emit(c,part=='body' and id or id..'.'..part,tile,offsets[part])
                end
            else emit(c,'i'..c.id,c.index,0) end
        end
        for id in pairs(last) do
            if not current[id] then removed[#removed+1]=id end
        end
        last,history=current,observed
        if #changed>0 or #removed>0 then return changed,removed end
    end
end
