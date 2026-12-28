-- Manage Classic ASCII PNG packs without loading scripts from the pack.
local op,id,n=...
local aw=reqscript('anvilweave')
if not op or op=='ui' then aw.show('packs');return end
if op=='preload' then
    if select('#',...)~=1 then qerror('aw-art preload') end
    local ok,why=reqscript('internal/anvilweave/ascii-v1/prefetch').start()
    if not ok then qerror(why) end
    return
end
if op=='edit' or op=='pick' or op=='paint' or op=='region' or op=='clear-edit' then
    if select('#',...)>2 or (id and (op=='clear-edit' or (id~='zh' and id~='en'))) then qerror('aw-art edit|pick|paint|region [zh|en] or aw-art clear-edit') end
    local ok,why
    if op~='clear-edit' then ok,why=reqscript('internal/anvilweave/ascii-v1/studio').show(op=='pick',id,op=='paint',op=='region')
    else
        reqscript('internal/anvilweave/ascii-v1/follow').stop()
        ok,why=reqscript('anvilweave-ascii').packs().preview()
    end
    if not ok then qerror(why or 'studio_unavailable') end
    return
end
if op=='scan' then
    if select('#',...)~=1 then qerror('aw-art scan') end
    local fort,why=reqscript('anvilweave-ascii').scanFort()
    if not fort then qerror(why or 'scan_failed') end
    local path=dfhack.getDFPath()..'/dfhack-config/aw-fort.json'
    local bytes=require('json').encode(fort)
    local f=io.open(path,'wb')
    if not f then qerror('Cannot write dfhack-config/aw-fort.json') end
    local written=f:write(bytes)
    local closed=f:close()
    if not written or not closed then qerror('Failed to save aw-fort.json') end
    print(('Exported %d structures to dfhack-config/aw-fort.json'):format(#fort.buildings))
    return
end
if op=='survey' then
    local args={...}
    local usage='aw-art survey [levels] | aw-art survey x y z width height [levels]'
    if #args~=1 and #args~=2 and #args~=6 and #args~=7 then qerror(usage) end
    for i=2,#args do
        if not tostring(args[i]):match('^%d+$') then qerror(usage) end
        args[i]=tonumber(args[i])
    end
    local map=reqscript('anvilweave-ascii')
    local data,why
    if #args<=2 then data,why=map.survey(nil,nil,nil,nil,nil,args[2])
    else data,why=map.survey(table.unpack(args,2)) end
    if not data then
        local hints={cut_wall='Include the whole outer wall or select a separate building.',
            no_enclosed_floor='Choose a base level with an enclosed visible floor on every storey.',
            invalid_area='Use 3-32 cells per side and 1-4 storeys.',
            out_of_map='Move the selection inside the map.'}
        qerror((why or 'survey_failed')..' '..(hints[why] or usage))
    end
    local path=dfhack.getDFPath()..'/dfhack-config/aw-layout.json'
    local bytes=require('json').encode(data)
    local file=io.open(path,'wb')
    if not file then qerror('Cannot write dfhack-config/aw-layout.json') end
    local written=file:write(bytes)
    local closed=file:close()
    if not written or not closed then qerror('Failed to save aw-layout.json') end
    print(('Exported %dx%d, %d storeys to dfhack-config/aw-layout.json'):format(data.width,data.height,#data.levels))
    return
end
local art=reqscript('anvilweave-ascii').packs()
if op=='roofs' then
    if n then qerror('aw-art roofs [auto|hide]') end
    local mode=art.roofs(id)
    if not mode then qerror('aw-art roofs [auto|hide]') end
    print('Classic ASCII roofs',mode)
    return
end
if op=='list' or op=='check' or op=='status' or op=='workshop' then
    local rows,why=art.list(op=='workshop' and (id or true))
    if not rows then qerror(why) end
    local found,bad=0,0
    for _,r in ipairs(rows) do
        if not id or r.id==id then
            found=found+1
            local dist=r.workshop
            if r.error or dist and not dist.ready then bad=bad+1 end
            print(r.id or '?',r.source..'/'..r.dir,r.active and 'on' or r.enabled and 'pending' or 'off',
                'priority',r.priority,'tiles',r.tiles or 0,'rules',r.rules and #r.rules or 0,
                'visible',r.visible,'suppressed',r.suppressed,'pending',r.pending,'updates',r.updates,
                'animations',r.animations or 0,'variants',r.variants or 0,'conditions',r.conditions or 0,
                'joins',r.joins or 0,'seasons',r.seasons or 0,'directions',r.directions or 0,
                'corners',r.corners or 0,'overlays',r.planes or 0,'buildings',r.buildings or 0,'repeat',r.repeats or 0,
                'building_conditions',r.building_conditions or 0,'animated_rectangles',r.rectangle_animations or 0,
                'actors',r.actor_rules or 0,'actions',r.actions or 0,'equipment',r.outfits or 0,'power',r.power_rules or 0,
                'appearance',r.appearances or 0,'finish',r.finishes or 0,'hand',r.hands or 0,'combat',r.combat or 0,
                'spans',r.footprints or 0,'parts',r.parts or 0,'roles',r.roles or 0,'coat',r.coats or 0,
                'smooth',r.smooth or 0,'turn',r.turn or 0,
                'poses',r.poses or 0,'phases',r.phases or 0,'bones',r.bones or 0,
                'blend',r.blend or 0,'transforms',r.transforms or 0,'pivots',r.pivots or 0,
                'duels',r.duels or 0,'impacts',r.impacts or 0,'projectiles',r.projectiles or 0,
                'effects',r.fx_rules or 0,'particles',r.particles or 0,'spells',r.spells or 0,
                'keep',r.keep or 0,'citadel',r.citadel or 0,'decor',r.decor or 0,'rooms',r.rooms or 0,'interior',r.interior or 0,'goods',r.goods or 0,'habitat',r.habitat or 0,'wild',r.wild or 0,'forest',r.forest or 0,'arbor',r.arbor or 0,'canopy',r.canopy or 0,'orchard',r.orchard or 0,'grove',r.grove or 0,'meadow',r.meadow or 0,
                'optics',r.optics or 0,'wake',r.wake or 0,'climate',r.climate or 0,
                'river',r.river or 0,'contact',r.contact or 0,'auto_wind',r.auto_wind or 0,'wall_glows',r.wall_glows or 0,
                'surface',r.surface or 0,'sky',r.sky or 0,'smoke',r.smoke or 0,'budget_skipped',r.budget_skipped or 0,
                'weather',r.weather or 0,'glows',r.glows or 0,'fronts',r.fronts or 0,
                'travelling',r.travelling or 0,'highest_track',r.fx_tracks or 0,
                'lights',r.lights or 0,'phase',r.light_phase or '-',
                'contacts',r.contacts or 0,'trails',r.trails or 0,
                'links',r.joints or 0,'timelines',r.timelines or 0,'keys',r.keyframes or 0,
                'season',r.season or '-', 'palette',r.frame_changes,
                r.error or r.render_error or 'ok',r.detail or '')
            if dist then print('Distribution',dist.ready and 'metadata_ok' or dist.issue,
                dist.detail or '',dist.numeric or '-',dist.width or '-',dist.height or '-') end
        end
    end
    if id and found==0 then qerror('missing_pack') end
    if why then print(why) end
    print('Classic ASCII packs',found,'issues',bad,'(full PNG decode on enable)')
    if (op=='check' or op=='workshop') and bad>0 then qerror('pack_check_failed') end
    return
end
if op=='priority' and n~='auto' then
    if not n or not n:match('^%d+$') then qerror('priority requires 0-999 or auto') end
    n=tonumber(n)
elseif op=='priority' then n=nil
elseif op~='enable' and op~='disable' and op~='reload' then
    qerror('aw-art ui | preload | edit | pick | paint | clear-edit | scan | survey [levels] | roofs [auto|hide] | list | check [id] | workshop [id] | enable id | disable id | priority id 0-999/auto | reload [id]')
end
local ok,why,detail=art.change(op,id,n)
if not ok then qerror(why..(detail and ' '..detail or '')) end
print('Classic ASCII',op,id or 'enabled packs',why or '')
