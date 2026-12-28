--@ module=true
-- One level of local data directories. Never execute or require pack content.
local root='internal/anvilweave/'
local media=reqscript(root..'media-files')
local format=reqscript(root..'ascii-v1/manifest')
local mapping=reqscript(root..'ascii-v1/mapping')
local markers=reqscript(root..'ascii-v1/markers')
local manifest='aw-ascii.txt'

local function compile(spec)
    local ground,actors,buildings,shots,lighting,effects,weather={},{},{},{},{},{},{}
    local grove,meadow,orchard,canopy,arbor,forest,wild,habitat,goods,interior,rooms,decor,citadel,keeps={},{},{},{},{},{},{},{},{},{},{},{},{},{}
    local optics,wake,climate={},{},{}
    local river,contact={},{}
    local surface,smoke,sky={},{},{}
    for key,index in pairs(spec.rules) do
        local dynamic=key=='citizen' or key:match('^citizen%[') or key=='creature'
            or key:match('^creature%[') or key=='item' or key:match('^item%.')
        local shot=key=='projectile' or key:match('^projectile%[')
        local subset=dynamic and actors or shot and shots
            or key:match('^keep%[') and keeps
            or key:match('^citadel%[') and citadel
            or key:match('^decor%[') and decor
            or key:match('^rooms%[') and rooms
            or key:match('^interior%[') and interior
            or key:match('^goods%[') and goods
            or key:match('^habitat%[') and habitat
            or key:match('^wild%[') and wild
            or key:match('^forest%[') and forest
            or key:match('^arbor%[') and arbor
            or key:match('^canopy%[') and canopy
            or key:match('^orchard%[') and orchard
            or key:match('^grove%[') and grove
            or key:match('^meadow%[') and meadow
            or key:match('^optics%[') and optics
            or key:match('^wake%[') and wake
            or key:match('^climate%[') and climate
            or key:match('^river%[') and river
            or key:match('^contact%[') and contact
            or key:match('^surface%[') and surface
            or key:match('^smoke%[') and smoke
            or key:match('^sky%[') and sky
            or key:match('^weather%[') and weather
            or key:match('^effect%[') and effects or key:match('^light%[') and lighting
            or key:match('^building%.') and buildings or ground
        subset[key]=index
    end
    -- Preserve the previous dedicated fruit/nut slots only where provided.
    local fruit_layer={}
    if next(wild) then
        for key in pairs(forest) do
            local tag=key:match('[%[,]kind:([a-z]+)')
            if tag=='fruit' or tag=='nut' then
                local id=key:match('[%[,]species:([A-Z0-9_]+)') or '*'
                fruit_layer[tag]=fruit_layer[tag] or {}
                fruit_layer[tag][id]=true
            end
        end
    end
    local channels={}
    local function add(kind,module,rules,layer,group)
        if not next(rules) then return end
        local wrap,timeline
        local physical=rules
        if next(spec.effects) then
            rules,wrap,timeline=reqscript(root..'ascii-v1/patterns').prepare(spec,rules)
            if not rules then return {code=wrap,key='image',line=spec.lines.image or 1} end
        end
        local rectangular=kind=='buildings' or kind=='decor' or kind=='citadel' or kind=='keep'
        local fn,code,key,watch,tint=module.compile{rules=rectangular and physical or rules,
            selectors=rectangular and rules or nil,lines=spec.lines,format=spec.format,
            layer=layer,opacity=spec.opacity,columns=spec.columns,smooth=spec.smooth,turn=spec.turn,blend=spec.blend,
            fruit_layer=kind=='wild' and fruit_layer,
            tracks=spec.tracks,signals=kind=='effects' and next(spec.spell_tokens)
                and reqscript(root..'ascii-v1/signals').source(spec.spell_tokens) or nil}
        if not fn then
            return {code=code,key=key,line=spec.lines[key]}
        end
        channels[#channels+1]={kind=kind,fn=wrap and wrap(fn) or fn,group=group,timeline=timeline,watch=watch,tint=tint}
    end
    local a=add('ground',mapping,ground,spec.layer,spec.group)
    local function group(prefix)
        if #prefix+#spec.group<=64 then return prefix..spec.group end
        return prefix..reqscript(root..'sha256').digest(spec.group):sub(1,64-#prefix)
    end
    local top=spec.layer+(spec.top_plane or 0)
    local structure
    if next(buildings) then
        if next(ground) then top=top+1 end
        if top>32767 then return nil,'range','leave a layer above terrain for buildings' end
        structure=add('buildings',reqscript(root..'ascii-v1/buildings'),buildings,top,group('buildings.'))
    end
    if spec.format>=4 and next(actors) and top>=32767 and (next(ground) or next(buildings) or next(lighting) or next(keeps) or next(citadel) or next(decor) or next(rooms) or next(interior) or next(goods) or next(habitat) or next(wild) or next(forest) or next(arbor) or next(canopy) or next(orchard) or next(grove) or next(meadow) or next(optics) or next(wake) or next(climate) or next(river) or next(contact) or next(surface) or next(sky)) then
        return nil,'range','leave a layer for actors'
    end
    local b=add('actors',markers,actors,math.min(32767,top+1),group('actors.'))
    local issue=(not a or b and b.line<a.line) and b or a
    if structure and (not issue or structure.line<issue.line) then issue=structure end
    if next(shots) then
        -- Reserve both 20-layer actor slots even for a standalone projectile
        -- pack so defaults remain above a different pack's rider and mount.
        if top>32726 then return nil,'range','leave 41 layers above the map for projectiles' end
        local shot=add('projectiles',reqscript(root..'ascii-v1/projectile'),shots,top+41,group('projectiles.'))
        if shot and (not issue or shot.line<issue.line) then issue=shot end
    end
    if next(smoke) and top>32725 then return nil,'range','leave 42 layers above the map for smoke' end
    local function environment(name,subset,layer)
        if not next(subset) then return end
        local problem=add(name,reqscript(root..'ascii-v1/'..name),subset,layer,group(name..'.'))
        if problem and (not issue or problem.line<issue.line) then issue=problem end
    end
    environment('surface',surface,spec.layer+(spec.top_plane or 0))
    environment('meadow',meadow,spec.layer+(spec.top_plane or 0))
    environment('decor',decor,spec.layer+(spec.top_plane or 0))
    environment('citadel',citadel,spec.layer+(spec.top_plane or 0))
    environment('keep',keeps,spec.layer+(spec.top_plane or 0))
    environment('rooms',rooms,spec.layer+(spec.top_plane or 0))
    environment('interior',interior,spec.layer+(spec.top_plane or 0))
    environment('goods',goods,spec.layer+(spec.top_plane or 0))
    environment('habitat',habitat,spec.layer+(spec.top_plane or 0))
    environment('wild',wild,spec.layer+(spec.top_plane or 0))
    environment('forest',forest,spec.layer+(spec.top_plane or 0))
    environment('arbor',arbor,spec.layer+(spec.top_plane or 0))
    environment('canopy',canopy,spec.layer+(spec.top_plane or 0))
    environment('orchard',orchard,spec.layer+(spec.top_plane or 0))
    environment('grove',grove,spec.layer+(spec.top_plane or 0))
    environment('optics',optics,spec.layer+(spec.top_plane or 0))
    environment('wake',wake,spec.layer+(spec.top_plane or 0))
    environment('climate',climate,spec.layer+(spec.top_plane or 0))
    environment('river',river,spec.layer+(spec.top_plane or 0))
    environment('contact',contact,spec.layer+(spec.top_plane or 0))
    environment('smoke',smoke,top+42)
    environment('sky',sky,top)
    if next(lighting) then
        local l=add('lights',reqscript(root..'ascii-v1/light'),lighting,top,group('lights.'))
        if l and (not issue or l.line<issue.line) then issue=l end
    end
    if next(weather) then
        if top>32725 then return nil,'range','leave 42 layers above the map for weather' end
        local w=add('weather',reqscript(root..'ascii-v1/weather'),weather,top+42,group('weather.'))
        if w and (not issue or w.line<issue.line) then issue=w end
    end
    if next(effects) then
        if top>32725 then return nil,'range','leave 42 layers above the map for effects' end
        local f=add('effects',reqscript(root..'ascii-v1/effects'),effects,top+42,group('effects.'))
        if f and (not issue or f.line<issue.line) then issue=f end
    end
    if issue then return nil,issue.code,('line %d (%s)'):format(issue.line,issue.key) end
    return channels
end

local function inspect(base,dir)
    local origin='@'..base..'/'..dir..'/'..manifest
    local raw,err=media.read_file(origin,manifest,65536,'empty_file')
    if not raw and err=='too_large' then
        -- The parser grants the larger limit only after validating every
        -- selector as a ward rule, including the required positional pins.
        raw,err=media.read_file(origin,manifest,format.ward_bytes,'empty_file')
    end
    if not raw then
        if err=='missing' then return end
        return {dir=dir,error=err,detail=manifest}
    end
    local spec,code,detail=format.parse(raw,dir)
    if not spec then return {dir=dir,error=code,detail=detail} end
    local row={dir=dir,id=spec.id,spec=spec,origin=origin}
    if not next(spec.rectangles) then
        row.channels,row.error,row.detail=compile(spec)
        if not row.channels then return row end
    end
    -- Inventory checks geometry only. Decode just the selected pack on activation.
    local f=io.open(base..'/'..dir..'/'..spec.image,'rb')
    if not f then row.error,row.detail='missing',spec.image;return row end
    local size=f:seek('end')
    f:seek('set',0)
    local head=f:read(33)
    f:close()
    if not size or size>8388608 then row.error,row.detail='too_large',spec.image;return row end
    row.count,row.error,row.detail=format.check_image(spec,head or '')
    if row.count and not row.channels then row.channels,row.error,row.detail=compile(spec) end
    return row
end

-- Follow DFHack's selected version for installed packages. Loose packs need
-- no metadata and still work if the optional path inventory is unavailable.
-- Restrict paths to the three documented host roots and a single directory.
local function candidates(game)
    local base=game..'/mods'
    local entries=dfhack.filesystem.listdir_recursive(base,0,false)
    if type(entries)~='table' or #entries>4096 then return nil,'inventory_unavailable' end
    local paths,seen,selected={},{},{}
    local function append(parent,dir,source,package_id)
        if type(dir)~='string' or dir:find('[/:\\%c]') or dir=='' or dir=='.' or dir=='..' then return end
        local path=(parent..'/'..dir):lower()
        if seen[path] then return end
        seen[path]=true
        if package_id then selected[package_id]=true end
        paths[#paths+1]={parent=parent,dir=dir,source=source,package_id=package_id}
    end
    local ok,host=pcall(require,'script-manager')
    if ok and type(host)=='table' and host.get_mod_paths then
        local got,mounted=pcall(host.get_mod_paths,'.')
        if got and type(mounted)=='table' and #mounted<=4096 then
            local installed=game..'/data/installed_mods'
            local workshop='../../workshop/content/975370'
            for _,mount in ipairs(mounted) do
                if type(mount.path)=='string' then
                    local path=mount.path:gsub('\\','/'):gsub('/%./?$',''):gsub('/+$','')
                    local parent,dir=path:match('^(.+)/([^/]+)$')
                    if parent==installed then append(parent,dir,'installed',mount.id)
                    elseif parent==workshop or parent==game..'/'..workshop then
                        append(parent,dir,'workshop',mount.id)
                    elseif parent==base then append(parent,dir,'mods',mount.id) end
                end
            end
        end
    end
    for _,entry in ipairs(entries) do
        if entry.isdir then append(base,entry.path,'mods') end
    end
    return paths,nil,selected
end

-- DF can retain downloaded and installed copies of the same version. Keep
-- the host's choice only for real versioned packages. Loose folders which
-- claim the same ID must still be diagnosed, not silently preferred.
local function superseded(row,entry,selected)
    if entry.package_id or not row.id or not selected[row.id] then return false end
    local raw=media.read_file(row.origin,'info.txt',65536,'invalid_info')
    if not raw then return false end
    raw='\n'..raw:gsub('^\239\187\191',''):gsub('\r','\n')
    return raw:match('\n%[ID:([^%]]+)%]')==row.id and raw:match('\n%[NUMERIC_VERSION:%d+%]')
end

function scan()
    local paths,err,selected=candidates(dfhack.getDFPath():gsub('\\','/'):gsub('/+$',''))
    if not paths then return nil,err end
    local rows,index={},{}
    for _,entry in ipairs(paths) do
        local row=inspect(entry.parent,entry.dir)
        if row and not superseded(row,entry,selected) then
            if #rows>=256 then return nil,'pack_limit' end
            row.source=entry.source
            rows[#rows+1]=row
            local id=row.id
            if id and entry.package_id and id~=entry.package_id then
                row.error,row.detail='id_mismatch','Match info.txt ID to aw-ascii.txt'
            end
            if id and index[id] then
                local other=index[id]
                other.error,other.detail='duplicate_id',id..' in '..row.dir
                row.error,row.detail='duplicate_id',id..' in '..other.dir
            elseif id then index[id]=row end
        end
    end
    table.sort(rows,function(a,b) return a.dir<b.dir end)
    return {rows=rows,index=index}
end

-- The editor takes the same parser, geometry and rule compiler path as packs.
function studio_row(text,png,checkpoint)
    local spec,why=format.parse(text,nil,checkpoint)
    if not spec or spec.id~='aw_studio' then return nil,why or 'invalid_studio' end
    local count,err=format.check_image(spec,png)
    if not count then return nil,err end
    local channels,reason=compile(spec)
    if not channels or #channels~=1 or channels[1].kind~='keep' then return nil,reason or 'invalid_studio' end
    return {spec=spec,channels=channels,source='studio'}
end

function image(row)
    local bytes,err=media.read_file(row.origin,row.spec.image,8388608,'invalid_png')
    if not bytes then return nil,err end
    local n,why=format.check_image(row.spec,bytes)
    if not n then return nil,why end
    return bytes
end
