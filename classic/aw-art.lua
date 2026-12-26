-- Manage Classic ASCII PNG packs without loading scripts from the pack.
local op,id,n=...
local aw=reqscript('anvilweave')
if not op or op=='ui' then aw.show('packs');return end
local art=reqscript('anvilweave-ascii').packs()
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
    qerror('aw-art ui | list | check [id] | workshop [id] | enable id | disable id | priority id 0-999/auto | reload [id]')
end
local ok,why,detail=art.change(op,id,n)
if not ok then qerror(why..(detail and ' '..detail or '')) end
print('Classic ASCII',op,id or 'enabled packs',why or '')
