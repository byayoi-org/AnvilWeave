--@ module=true
-- All changes run synchronously outside rendering. Decode in a spare slot
-- before retiring the current channels. No pack receives a client or a callback.
local root='internal/anvilweave/'
local catalog=reqscript(root..'ascii-v1/catalog')
local data=reqscript(root..'data')
local site=reqscript(root..'host-site')
local path='anvilweave.ascii/preferences'

local function id_ok(id)
    return type(id)=='string' and #id<=48 and id:match('^[a-z][a-z0-9_%-]*$')
end
local function valid(n)
    return type(n)=='number' and math.tointeger(n) and n>=0 and n<=999
end
local function preferences()
    local p=data.read(path,{version=1,enabled={},priority={}})
    if type(p)~='table' or p.version~=1 or type(p.enabled)~='table' or type(p.priority)~='table' then return end
    for id,v in pairs(p.enabled) do if not id_ok(id) or v~=true then return end end
    for id,n in pairs(p.priority) do if not id_ok(id) or not valid(n) then return end end
    return p
end
local function read()
    if not site.loaded() then return nil,'no_fortress' end
    local ok,p=pcall(preferences)
    if not ok or not p then return nil,'preferences_unavailable' end
    return p
end
local function stop(pack)
    if not pack then return end
    for _,h in ipairs(pack.handles) do h:stop() end
end
local function status(pack)
    local r={visible=0,suppressed=0,budget_skipped=0,pending=0,updates=0,frame_changes=0,region_loads=0}
    if pack then
        for _,h in ipairs(pack.handles) do
            local s=h:status()
            r.season=s.season or r.season
            r.light_phase=s.light_phase or r.light_phase
            r.season_changes=(r.season_changes or 0)+(s.season_changes or 0)
            for _,k in ipairs{'visible','suppressed','budget_skipped','pending','updates','frame_changes','region_loads'} do r[k]=r[k]+(s[k] or 0) end
            r.render_error=r.render_error or s.error
            r.closed=r.closed or s.closed
        end
    end
    return r
end

function new(open,is_busy)
    local api,active,errors={},{},{}
    local revision=0
    local changing=false
    local function lookup()
        local ok,cat,why=pcall(catalog.scan)
        if not ok then return nil,'inventory_unavailable' end
        -- A syntax error may prevent the parser from returning an ID. Keep
        -- the diagnostic on the live source without authorizing a new pack.
        if cat then
            for _,row in ipairs(cat.rows) do
                if row.error and not row.id then
                    for id,live in pairs(active) do
                        if not cat.index[id] and live.dir==row.dir and live.source==row.source then
                            row.id,cat.index[id]=id,row
                            break
                        end
                    end
                end
            end
        end
        return cat,why
    end
    local function stage(row,priority,old,inline)
        local bytes,why=inline
        if not bytes then bytes,why=catalog.image(row) end
        if not bytes then return nil,why end
        local spec=row.spec
        local pack={handles={},spec=spec,dir=row.dir,source=row.source,priority=priority,slot=old and 1-old.slot or 0}
        local function bind()
            for _,ch in ipairs(row.channels) do
                local h,err=open({id=inline and ".studio" or spec.id,kind=ch.kind,slot=pack.slot,timeline=ch.timeline,tint=ch.tint,
                    timed=spec.timed,interpolate=ch.kind=='forest' or ch.kind=='canopy' or ch.kind=='orchard' or ch.kind=='grove' or ch.kind=='smoke' or ch.kind=='effects' or ch.kind=='weather' or ch.kind=='projectiles' or ch.kind=='actors' and (spec.format==10 or (spec.smooth or 0)>0 or (spec.timelines or 0)>0)},bytes)
                if not h then return nil,err end
                pack.handles[#pack.handles+1]=h
                local n,reason=h:atlas('art',spec.image,spec.tw,spec.th)
                if not n then return nil,reason end
                local ok
                ok,reason=h:composition{group=ch.group,priority=priority}
                if not ok then return nil,reason end
                if ch.kind=='ground' then
                    ok,reason=h:onRegion(ch.fn,{prefetch=0,loads_per_frame=4,max_regions=128,
                        watch=(spec.corners or 0)>0 and 'terrain8' or (spec.joins or 0)>0 and 'terrain4' or 'terrain',
                        seasonal=(spec.seasons or 0)>0,budget_us=900,checks_per_frame=1})
                elseif ch.kind=='lights' then
                    ok,reason=h:onRegion(ch.fn,{watch=ch.watch,prefetch=0,loads_per_frame=4,
                        max_regions=128,budget_us=900,checks_per_frame=2})
                else ok,reason=h:onDelta(ch.fn) end
                if not ok then return nil,reason end
            end
            return true
        end
        local ran,ok,reason=pcall(bind)
        if not ran or not ok then stop(pack);return nil,reason or 'activation_failed' end
        return pack
    end
    local function change(p,cat,op,id,n)
        local row=cat and cat.index[id]
        local old=active[id]
        if op~='disable' then
            if not row then return nil,'missing_pack' end
            if row.error then return nil,row.error,row.detail end
        end
        if op=='enable' then p.enabled[id]=true
        elseif op=='disable' then p.enabled[id]=nil
        elseif op=='priority' then
            if n~=nil and not valid(n) then return nil,'invalid_priority' end
            p.priority[id]=n
        elseif op~='reload' then return nil,'unknown_action' end
        local pack,why
        if p.enabled[id] then
            pack,why=stage(row,p.priority[id] or row.spec.priority,old)
            if not pack then errors[id]=why;return nil,why end
        end
        if op~='reload' and not pcall(data.write,path,p) then
            stop(pack)
            return nil,'save_failed'
        end
        stop(old)
        active[id],errors[id]=pack,nil
        return true
    end
    local function apply(op,id,n,token)
        if token and token~=revision then return nil,'stale_selection' end
        local p,why=read()
        if not p then return nil,why end
        if id~=nil and not id_ok(id) then return nil,'invalid_id' end
        revision=revision+1
        if op=='disable' and id then return change(p,nil,op,id) end
        if op=='reload' and not id and not next(p.enabled) then return true,0 end
        local cat,err=lookup()
        if not cat then return nil,err end
        if id then return change(p,cat,op,id,n) end
        if op~='reload' then return nil,'id_required' end
        local ids,failed={},{}
        for key in pairs(p.enabled) do ids[#ids+1]=key end
        table.sort(ids)
        for _,key in ipairs(ids) do
            local ok,reason=change(p,cat,op,key)
            if not ok then failed[#failed+1]=key..' '..reason end
        end
        if #failed>0 then return nil,'reload_incomplete',table.concat(failed,', ') end
        return true,#ids
    end
    function api.change(...)
        if changing or (is_busy and is_busy()) then return nil,'busy' end
        changing=true
        local ran,ok,why,detail=pcall(apply,...)
        changing=false
        if not ran then return nil,'change_failed' end
        return ok,why,detail
    end
    -- Only consult committed handles. An installed or rejected manifest
    -- must never enable a signal source or cause filesystem I/O on a cue.
    function api.accepts_effect(token)
        for _,pack in pairs(active) do
            if pack.spec.spell_tokens and pack.spec.spell_tokens[token] then return true end
        end
        return false
    end
    function api.list(check_workshop)
        local cat,err=lookup()
        if not cat then return nil,err end
        local p,why=read()
        local rows={}
        local function add(row)
            local id,spec=row.id,row.spec
            local live=active[id]
            local source=live and (row.dir==live.dir and row.source==live.source or row.dir=='?')
            local r=status(source and live)
            r.id,r.dir,r.revision=id,row.dir,revision
            r.source=row.source or 'mods'
            r.enabled=p and p.enabled[id] and (not live or source) or false
            r.active=not not (source and not r.closed)
            r.valid=row.error==nil
            r.error,r.detail=row.error or errors[id],row.detail
            r.name=spec and spec.name or id or row.dir
            r.priority=p and p.priority[id] or spec and spec.priority or 0
            r.pinned=p and p.priority[id]~=nil
            r.current=live and live.priority
            if spec then
                r.version,r.group,r.image=spec.version,spec.group,spec.image
                r.tw,r.th,r.tiles=spec.tw,spec.th,row.count
                r.rules={}
                r.format,r.animations,r.variants,r.conditions=spec.format,spec.animations,spec.variants,spec.conditions
                r.joins,r.seasons,r.directions=spec.joins,spec.seasons,spec.directions
                r.corners,r.planes,r.buildings,r.repeats=spec.corners,spec.planes,spec.buildings,spec.repeats
                r.building_conditions,r.rectangle_animations=spec.building_conditions,spec.rectangle_animations
                r.actor_rules,r.actions,r.outfits,r.power_rules=spec.actor_rules,spec.actions,spec.outfits,spec.power_rules
                r.keep=spec.keep
                r.citadel=spec.citadel
                r.decor=spec.decor
                r.rooms=spec.rooms
                r.interior=spec.interior
                r.goods=spec.goods
                r.habitat=spec.habitat
                r.wild=spec.wild
                r.forest=spec.forest
                r.arbor=spec.arbor
                r.canopy=spec.canopy
                r.orchard=spec.orchard
                r.grove,r.meadow=spec.grove,spec.meadow
                r.optics,r.wake,r.climate=spec.optics,spec.wake,spec.climate
                r.river,r.contact,r.auto_wind,r.wall_glows=spec.river,spec.contact,spec.auto_wind,spec.wall_glows
                r.surface,r.smoke,r.sky=spec.surface,spec.smoke,spec.sky
                r.weather,r.glows,r.fronts=spec.weather,spec.glows,spec.fronts
                r.travelling,r.fx_tracks=spec.travelling,spec.fx_tracks
                r.fx_rules,r.particles,r.lights,r.spells=spec.fx_rules,spec.particles,spec.lights,spec.spells
                r.duels,r.impacts,r.projectiles=spec.duels,spec.impacts,spec.projectiles
                r.appearances,r.finishes,r.hands,r.combat=spec.appearances,spec.finishes,spec.hands,spec.combat
                r.smooth,r.turn,r.footprints,r.roles,r.parts,r.coats=spec.smooth,spec.turn,spec.footprints,spec.roles,spec.parts,spec.coats
                r.timelines,r.keyframes,r.joints=spec.timelines,spec.keyframes,spec.joints
                r.blend,r.transforms,r.pivots,r.contacts,r.trails=spec.blend,spec.transforms,spec.pivots,spec.contacts,spec.trails
                r.poses,r.phases,r.bones=spec.poses,spec.phases,spec.bones
                if check_workshop==true or check_workshop==id then
                    r.workshop=reqscript(root..'ascii-v1/workshop').inspect(row.origin,spec,row.dir)
                end
                for key,value in pairs(spec.rules) do
                    local seq=spec.effects[key] or spec.tracks and spec.tracks[key]
                    r.rules[#r.rules+1]=key..' = '..(seq and seq.text or value)
                end
                table.sort(r.rules)
            end
            rows[#rows+1]=r
        end
        for _,row in ipairs(cat.rows) do add(row) end
        local known={}
        if p then for id in pairs(p.enabled) do known[id]=true end end
        for id in pairs(active) do known[id]=true end
        for id in pairs(known) do
            if not cat.index[id] then add{id=id,dir='?',error='missing_pack'} end
        end
        table.sort(rows,function(a,b)
            if a.priority~=b.priority then return a.priority>b.priority end
            return a.dir<b.dir
        end)
        return rows,why,revision
    end
    function api.roofs(mode)
        return reqscript(root..'ascii-v1/keep').roof_mode(mode)
    end
    -- Temporary, isolated from installed IDs and save preferences. Stage
    -- the next preview completely before retiring the previous handles.
    local preview
    function api.preview(text,png)
        if changing or (is_busy and is_busy()) then return nil,'busy' end
        if text==nil then stop(preview);preview=nil;return true end
        if not site.loaded() then return nil,'no_fortress' end
        if type(text)~='string' or #text>589824 or type(png)~='string' or #png>8388608 then return nil,'studio_limit' end
        local row,why=catalog.studio_row(text,png)
        if not row then return nil,why end
        local pack,reason=stage(row,999,preview,png)
        if not pack then return nil,reason end
        stop(preview)
        preview=pack
        return true
    end
    function api.reset()
        if changing or (is_busy and is_busy()) then return nil,'busy' end
        for _,pack in pairs(active) do stop(pack) end
        stop(preview);preview=nil
        active,errors={},{}
        api.roofs('auto')
        revision=revision+1
    end
    return api
end
