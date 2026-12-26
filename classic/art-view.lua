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
    local count=0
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
                if r.format==9 then
                    detail[#detail+1]=('%d timelines / %d keys / %d links'):format(r.timelines,r.keyframes,r.joints)
                    detail[#detail+1]=('%d poses / %d attack phases / %d bone tests'):format(r.poses,r.phases,r.bones)
                end
                detail[#detail+1]=('Group   %s   /   Priority %d%s'):format(r.group,r.priority,r.pinned and ' (pinned)' or '')
                detail[#detail+1]='Higher wins. Ties use pack ID order.'
                detail[#detail+1]=''
                for _,rule in ipairs(r.rules) do detail[#detail+1]=rule end
            end
            local on=r.active or r.enabled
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
    if not scope then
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
function submit(w,item) change(w,item,item.operation) end
function priority(w,item)
    reqscript('internal/anvilweave/editor').edit('ASCII priority',
        {default=0,min=0,max=999,integer=true},item.priority,function(n) change(w,item,'priority',n) end)
end
