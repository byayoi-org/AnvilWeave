--@ module=true
local function manager() return reqscript('anvilweave-ascii').packs() end
local function text(s)
    if s:find('[\128-\255]') and dfhack.utf2df then return dfhack.utf2df(s) end
    return s
end
function extend(rows,heading,scope)
    if scope and not scope:match('^ascii/') then return rows,heading end
    -- Keep the ordinary Packs page independent of the optional renderer.
    local ok,graphics=pcall(function()return dfhack.screen.inGraphicsMode() end)
    if not ok or graphics~=false then return rows,heading end
    local list,why,token=manager().list()
    local count,has_roofs=0,false
    for _,r in ipairs(list or {}) do
        local id=r.id
        local key=id and 'ascii/'..id
        if not scope or scope==key then
            count=count+1
            local label=r.active and 'On' or r.enabled and 'Pending' or 'Off'
            local issue=r.error or why
            local detail={'Classic ASCII   /   '..(id or '?'),r.source..'/'..text(r.dir),'Status   '..label}
            if issue then
                detail[#detail+1]=text(issue..' '..(r.detail or ''))
                if r.active then detail[#detail+1]='Previous version still in use.' end
                if r.valid and not r.active then detail[#detail+1]='Last attempt failed. Fix the file and retry.' end
            end
            if r.version then
                detail[#detail+1]=('v%s   /   %s   /   %dx%d'):format(r.version,r.image,r.tw,r.th)
                if r.format and r.format>=2 then
                    detail[#detail+1]=('%d animations / %d variants / %d conditions'):format(r.animations,r.variants,r.conditions)
                end
                if r.format and r.format>=3 then
                    detail[#detail+1]=('%d joins / %d seasonal / %d movement'):format(r.joins,r.seasons,r.directions)
                    if r.season then detail[#detail+1]='Current season   '..r.season end
                end
                if r.format and r.format>=4 then
                    detail[#detail+1]=('%d corner / %d overlay / %d building / %d repeat rules'):format(
                        r.corners,r.planes,r.buildings,r.repeats)
                end
                if r.format and r.format>=5 then
                    detail[#detail+1]=('%d conditional buildings / %d animated rectangles'):format(
                        r.building_conditions,r.rectangle_animations)
                end
                if r.format and r.format>=6 then
                    detail[#detail+1]=('%d actor / %d action / %d equipment / %d power rules'):format(
                        r.actor_rules,r.actions,r.outfits,r.power_rules)
                end
                if r.format and r.format>=7 then
                    detail[#detail+1]=('%d appearance / %d finish / %d hand / %d injury or combat rules'):format(
                        r.appearances,r.finishes,r.hands,r.combat)
                end
                if r.format and r.format>=8 then
                    detail[#detail+1]=('%d spans / %d parts / %d roles / %d patterns'):format(
                        r.footprints,r.parts,r.roles,r.coats)
                    detail[#detail+1]=('Motion in ticks   Walk %d   Turn %d'):format(r.smooth,r.turn)
                end
                if r.format and r.format>=9 then
                    detail[#detail+1]=('%d timelines / %d keys / %d links'):format(r.timelines,r.keyframes,r.joints)
                    detail[#detail+1]=('%d poses / %d attack phases / %d bone tests'):format(r.poses,r.phases,r.bones)
                end
                if r.format==10 then
                    detail[#detail+1]=('%d transformed keys / %d pivots / blend %dt'):format(r.transforms,r.pivots,r.blend)
                    detail[#detail+1]=('%d weapon trails / %d foot contacts'):format(r.trails,r.contacts)
                end
                if (r.keep or 0)>0 then
                    detail[#detail+1]=('%d keep rules'):format(r.keep)
                end
                if (r.citadel or 0)>0 then
                    detail[#detail+1]=('%d citadel rules'):format(r.citadel)
                end
                if (r.decor or 0)>0 then
                    detail[#detail+1]=('%d decor rules'):format(r.decor)
                end
                if (r.rooms or 0)>0 then
                    detail[#detail+1]=('%d room rules'):format(r.rooms)
                end
                if (r.interior or 0)>0 then
                    detail[#detail+1]=('%d interior rules'):format(r.interior)
                end
                if (r.goods or 0)>0 then
                    detail[#detail+1]=('%d goods rules'):format(r.goods)
                end
                if (r.habitat or 0)>0 then
                    detail[#detail+1]=('%d habitat rules'):format(r.habitat)
                end
                if (r.wild or 0)>0 then
                    detail[#detail+1]=('%d wild rules'):format(r.wild)
                end
                if (r.forest or 0)>0 then
                    detail[#detail+1]=('%d forest rules'):format(r.forest)
                end
                if (r.arbor or 0)>0 then
                    detail[#detail+1]=('%d arbor rules'):format(r.arbor)
                end
                if (r.canopy or 0)>0 then
                    detail[#detail+1]=('%d canopy rules'):format(r.canopy)
                end
                if (r.orchard or 0)>0 then
                    detail[#detail+1]=('%d orchard rules'):format(r.orchard)
                end
                if (r.grove or 0)+(r.meadow or 0)>0 then
                    detail[#detail+1]=('%d grove / %d meadow'):format(r.grove,r.meadow)
                end
                if (r.optics or 0)+(r.wake or 0)+(r.climate or 0)>0 then
                    detail[#detail+1]=('%d water optics / %d wake / %d climate'):format(r.optics,r.wake,r.climate)
                end
                if (r.river or 0)+(r.contact or 0)+(r.auto_wind or 0)+(r.wall_glows or 0)>0 then
                    detail[#detail+1]=('%d river / %d contact / %d linked wind / %d wall-aware lights'):format(
                        r.river,r.contact,r.auto_wind,r.wall_glows)
                end
                if (r.weather or 0)+(r.surface or 0)+(r.smoke or 0)+(r.sky or 0)+(r.river or 0)+(r.contact or 0)+(r.keep or 0)+(r.citadel or 0)+(r.decor or 0)+(r.rooms or 0)+(r.interior or 0)+(r.goods or 0)+(r.habitat or 0)+(r.wild or 0)+(r.forest or 0)+(r.arbor or 0)+(r.canopy or 0)+(r.orchard or 0)+(r.grove or 0)+(r.meadow or 0)+(r.optics or 0)+(r.wake or 0)+(r.climate or 0)>0 then
                    detail[#detail+1]=('%d surface / %d smoke / %d sky rules'):format(r.surface,r.smoke,r.sky)
                    if (r.budget_skipped or 0)>0 then
                        detail[#detail+1]=('Frame limit   %d environment fragments skipped'):format(r.budget_skipped)
                    end
                end
                if (r.weather or 0)+(r.glows or 0)+(r.travelling or 0)+(r.fronts or 0)>0 or (r.fx_tracks or 0)>1 then
                    detail[#detail+1]=('%d weather / %d glows / %d fire fronts'):format(r.weather,r.glows,r.fronts)
                    detail[#detail+1]=('%d travelling / highest track %d'):format(r.travelling,r.fx_tracks)
                end
                if (r.fx_rules or 0)+(r.lights or 0)>0 then
                    detail[#detail+1]=('%d effects / %d particle styles / %d spells / %d lights'):format(
                        r.fx_rules,r.particles,r.spells,r.lights)
                    if r.light_phase then detail[#detail+1]='Lighting   '..r.light_phase end
                end
                if (r.duels or 0)+(r.impacts or 0)+(r.projectiles or 0)>0 then
                    detail[#detail+1]=('%d interactions / %d reactions / %d projectile rules'):format(
                        r.duels,r.impacts,r.projectiles)
                end
                detail[#detail+1]=('Group   %s   /   Priority %d%s'):format(r.group,r.priority,r.pinned and ' (pinned)' or '')
                detail[#detail+1]='Higher wins. Ties use pack ID order.'
                detail[#detail+1]=''
                for _,rule in ipairs(r.rules) do detail[#detail+1]=rule end
            end
            local on=r.active or r.enabled
            if r.active and (r.keep or 0)>0 then has_roofs=true end
            local title=text(r.name)
            if title:find('?',1,true) then title=id or title end
            rows[#rows+1]={id='ascii/pack/'..(r.source=='mods' and '' or r.source..'/')..r.dir,owner=id or 'ascii',title=title,art=true,
                art_id=id,token=token,operation=on and 'disable' or 'enable',
                pack=not issue and key or nil,priority=r.priority,
                state=issue and 'WARNING' or r.active and 'READY' or nil,
                sub='ASCII  /  '..label..'  /  '..(issue or 'P'..r.priority),
                search='ascii '..(id or '')..' '..title,detail=table.concat(detail,'\n'),
                action=not why and id and (on and 'Disable' or r.valid and 'Enable') or nil}
        end
    end
    if has_roofs and not scope then
        local hidden=manager().roofs()=='hide'
        rows[#rows+1]={id='ascii/@roofs',title='Castle roofs',art=true,roof_toggle=true,
            sub=hidden and 'Hidden' or 'Automatic',action=hidden and 'Show' or 'Hide',
            detail='Toggle roof art for Keep packs in this session.\nThe original map and lower floors stay unchanged.'}
    end
    if not scope then
        rows[#rows+1]={id='ascii/@scan',title='Scan fortress',art=true,fort_scan=true,
            sub='Art maker  /  aw-fort.json',action='Scan',
            search='ascii scan fortress buildings export layout',
            detail='Scan all enclosed buildings in the loaded fortress.\nReplaces dfhack-config/aw-fort.json on export.\nDrag that file into the art maker to apply a theme.'}
        rows[#rows+1]={id='ascii/@edit',title='Paint fortress',art=true,studio=true,
            sub='Paint, import PNG and export packs',action='Edit',search='ascii edit paint fortress studio room',
            detail='Paint walls, floors and roofs on a live survey.\nThe game pauses while you edit.\nApply to save a local project and preview on the map.\nFor map selection use aw-art pick from the map.\nUse aw-art clear-edit to stop the preview.'}
        rows[#rows+1]={id='ascii/reload',title='ASCII packs',art=true,token=token,
            sub=why or ('Rescan  /  '..count..' found'),state=why and 'WARNING' or nil,
            operation='reload',action=not why and 'Reload' or nil,
            detail='Install in mods/<pack>/\n  tiles.png\n  aw-ascii.txt\n\nReload to apply changes to enabled packs.\nA failed replacement keeps the previous image.\nSave the game to remember your choices.'}
    end
    return rows,heading..'   /   ASCII '..count
end

local function change(w,item,op,value)
    w:guard(function()
        assert(w.item==item,'Selection changed. Refresh Packs.')
        local ok,reason,detail=manager().change(op,item.art_id,value,item.token)
        w:selectPage(w.page,nil,item.id)
        if ok then
            w:message(op=='reload' and 'ASCII packs refreshed.' or 'Updated. Save game to keep changes.',COLOR_LIGHTGREEN)
        else w:message(reason..(detail and ' '..detail or ''),COLOR_LIGHTRED) end
    end)
end
function submit(w,item)
    if item.studio then
        return w:guard(function()
            assert(w.item==item,'Selection changed. Refresh Packs.')
            local ok,reason=reqscript('internal/anvilweave/ascii-v1/studio').show()
            if not ok then w:message(reason,COLOR_LIGHTRED) end
        end)
    end
    if item.fort_scan then
        return w:guard(function()
            assert(w.item==item,'Selection changed. Refresh Packs.')
            -- Same export as the console. Never scan just by browsing the list.
            local output,status=dfhack.run_command_silent('aw-art scan')
            if status==CR_OK then
                w:message('Saved dfhack-config/aw-fort.json',COLOR_LIGHTGREEN)
            else
                local msg=output and output:match('([^\r\n]+)')
                w:message(msg or 'Scan failed. Check the fortress and output folder.',COLOR_LIGHTRED)
            end
        end)
    end
    if not item.roof_toggle then return change(w,item,item.operation) end
    w:guard(function()
        assert(w.item==item,'Selection changed. Refresh Packs.')
        local api=manager()
        local mode=api.roofs(api.roofs()=='hide' and 'auto' or 'hide')
        w:selectPage(w.page,nil,item.id)
        w:message('Castle roofs: '..mode,COLOR_LIGHTGREEN)
    end)
end
function priority(w,item)
    if item.roof_toggle or item.fort_scan or item.studio then return end
    reqscript('internal/anvilweave/editor').edit('ASCII priority',
        {default=0,min=0,max=999,integer=true},item.priority,function(n) change(w,item,'priority',n) end)
end
