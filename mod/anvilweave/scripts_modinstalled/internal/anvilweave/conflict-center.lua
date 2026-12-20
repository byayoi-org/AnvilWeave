--@ module=true
-- One explicit query, one package inventory. No provider callbacks, file
-- fingerprints, key refreshes, automatic fixes, or actions from imported data.
local registry=reqscript('internal/anvilweave/registry')
local discovery=reqscript('internal/anvilweave/discovery')
local review=reqscript('internal/anvilweave/review')
local advice=reqscript('internal/anvilweave/conflict-advice')
local source_order={aw=1,live=2,offline=3}
local severity_order={blocked=1,warning=2,unknown=3,info=4}
local limits={aw=128,live=256,offline=128}
local matches={matched=1,unknown=2,missing=3,ambiguous=4,mismatch=5}

local function unique(list,value)
    if not value then return end
    for _,v in ipairs(list) do if v==value then return end end
    list[#list+1]=value
end

local function contains(list,id)
    for _,v in ipairs(list) do if id==v then return true end end
    return false
end

local function include(out,f)
    if out.scope and not contains(f.packages,out.scope) then return end
    local c=out.counts
    if c[f.source]>=limits[f.source] then
        out.partial,out.truncated=true,true
        return
    end
    c[f.source]=c[f.source]+1
    c[f.severity]=c[f.severity]+1
    out.issues[#out.issues+1]=f
end

-- Map package filters through observed registration roots, never by name
-- alone. A matching DF ID is a lookup hint, not a registered dependency.
local function registered(out,inventory)
    local packages={}
    for _,row in ipairs(inventory.packages) do
        for _,d in ipairs(row.declarations) do
            packages[d.id]=packages[d.id] or {}
            unique(packages[d.id],row.id)
        end
    end
    local stats,issues=registry.findings()
    out.registered=stats.registered
    for _,v in ipairs(issues) do
        local ids={}
        for _,id in ipairs(v.affected) do
            for _,pkg in ipairs(packages[id] or {}) do unique(ids,pkg) end
        end
        -- The registry marks only the consumer as affected by an unsuitable
        -- dependency. Track the provider's actual package too, so a change
        -- of provider build cannot look like an unchanged observation.
        if v.code=='version' or v.code=='optional_version' or v.code=='blocked' or v.code=='optional_blocked' then
            for _,pkg in ipairs(packages[v.target] or {}) do unique(ids,pkg) end
        end
        -- Avoid messages, local paths and untrusted provider error text.
        include(out,{source='aw',code=v.code,severity=v.severity=='error' and 'blocked' or 'warning',
            packages=ids,owners=v.affected,subject=v.target or v.resource,range=v.range})
    end
end

local function live(out,inventory)
    local seen={}
    for _,row in ipairs(inventory.packages) do
        for _,f in ipairs(row.findings) do
            local code=f.code
            -- The losing script already names both ends. Use one row per
            -- displaced entry. The declaration view supplies blocking causes.
            if code~='entry_shadows' and code~='declaration_blocked' and code~='legacy_client' then
                local ids={row.id}
                local owners,key,subject,context
                if code=='entry_shadowed' or code=='hotkey_overlap' then unique(ids,f.peer) end
                if code=='hotkey_overlap' then
                    local x,y=f.entry,f.peer_entry
                    if x>y then x,y=y,x end
                    key=table.concat({'key',f.combo,x,y},'\0')
                    subject,context=f.combo,f.focus=='' and '*' or f.focus
                elseif code=='duplicate_id' then
                    key='package\0'..row.id
                elseif code=='missing_provider' then
                    owners={f.peer}
                    subject=row.id
                elseif code=='active_version_mismatch' then
                    subject=('world #%d / disk #%d'):format(f.world_build,f.disk_build)
                else subject=f.entry end
                if not key or not seen[key] then
                    if key then seen[key]=true end
                    include(out,{source='live',code=code,severity=f.severity,packages=ids,
                        owners=owners,subject=subject,context=context,entry=f.entry,scope=f.scope,
                        peer_entry=f.peer_entry,peer_scope=f.peer_scope,range=f.range})
                end
            end
        end
    end
end

local function offline(out,data,inventory)
    local refs,by_id={},{}
    for _,p in ipairs(inventory.packages) do
        if not p.duplicate then by_id[p.id]=p end
    end
    local related=0
    for _,p in ipairs(data.packages) do
        refs[p.ref]=p
        if not out.scope or p.id==out.scope then related=related+1 end
    end
    out.offline={status=data.status,reason=data.reason,partial=data.partial,utc=data.utc,
        packages=#data.packages,related=related,findings=#data.findings}
    for _,f in ipairs(data.findings) do
        local ids,builds,match={},{},'matched'
        for _,ref in ipairs(f.refs) do
            local p=refs[ref]
            unique(ids,p.id)
            if matches[p.match]>matches[match] then match=p.match end
            local disk=by_id[p.id]
            builds[#builds+1]={ref=ref,id=p.id,sample=p.numeric_version,
                current=disk and disk.numeric_version,world=disk and disk.active_numeric_version,
                match=p.match}
        end
        local severity=(match~='matched' or f.context=='unknown' and f.code=='raw_duplicate')
            and 'unknown' or f.code=='raw_duplicate' and f.context=='same' and 'info' or 'warning'
        include(out,{source='offline',code=f.code,subject=f.subject,context=f.context,
            packages=ids,locations=f.locations,builds=builds,match=match,severity=severity})
    end
end

local function collect(scope,game_only)
    assert(scope==nil or type(scope)=='string' and #scope<=255 and scope:find('%S')
        and not scope:find('[/\\:%c]'),'Expected one DF package ID')
    local inv=discovery.snapshot()
    local ok,data=true,{status='absent',partial=false,packages={},findings={}}
    if not game_only then ok,data=pcall(review.snapshot,inv) end
    if not ok then data={status='unavailable',reason='read_failed',partial=true,packages={},findings={}} end
    local out={scope=scope,issues={},counts={aw=0,live=0,offline=0,blocked=0,warning=0,unknown=0,info=0},
        inventory={available=inv.available,partial=inv.partial,reason=inv.reason,world=inv.world,
            packages=#inv.packages,related=0,shortcuts=inv.shortcuts.status},
        partial=not inv.available or inv.partial or inv.shortcuts.status~='observed' or data.partial,
        truncated=false}
    for _,p in ipairs(inv.packages) do
        if not scope or p.id==scope then out.inventory.related=out.inventory.related+1 end
    end
    registered(out,inv)
    live(out,inv)
    offline(out,data,inv)
    local counts={blocked=0,observed=0,potential=0,informational=0,unknown=0}
    out.assessments=counts
    for _,f in ipairs(out.issues) do
        f.classification,f.action,f.advice=advice.assess(f,inv)
        counts[f.classification]=counts[f.classification]+1
    end
    table.sort(out.issues,function(a,b)
        if a.severity~=b.severity then return severity_order[a.severity]<severity_order[b.severity] end
        if a.source~=b.source then return source_order[a.source]<source_order[b.source] end
        if a.code~=b.code then return a.code<b.code end
        local left,right=a.packages[1] or '',b.packages[1] or ''
        if left~=right then return left<right end
        return (a.subject or '')<(b.subject or '')
    end)
    return out,inv
end

function snapshot(scope)
    local report=collect(scope,false)
    return report
end

-- Both paths collect unfiltered game evidence, never the imported SDK report.
function prepare_export(aw_version)
    local report,inv=collect(nil,true)
    return reqscript('internal/anvilweave/conflict-export').prepare(report,inv,aw_version)
end

function export(aw_version)
    return prepare_export(aw_version).save()
end

local names={
    scope_override='Same-package override',
    missing='Missing dependency',version='Version mismatch',blocked='Dependency blocked',
    optional_version='Optional version',optional_blocked='Optional mod blocked',
    conflict='Declared conflict',exclusive='Exclusive resource',cycle='Dependency cycle',
    invalid_declaration='Invalid declaration',unavailable='Mod unavailable',
    host_version='Host version mismatch',host_unknown='Host version unknown',
    duplicate_id='Duplicate ID',different_origin='Unmatched source',active_version_mismatch='Build mismatch',
    resolution_changed='Source changed',entry_unresolved='Unresolved command',
    entry_shadowed='Command shadowed',hotkey_overlap='Hotkey overlap',missing_provider='Missing AW provider',
    raw_duplicate='Duplicate RAW',state_callback_collision='Shared callback key',
    keybinding_overlap='Shortcut in source',
}
function finding_name(code) return names[code] or code end

function capture(aw_version)
    local report,inv=collect(nil,true)
    return reqscript('internal/anvilweave/conflict-export').capture(report,inv,aw_version)
end

-- Match the complete projected AW record, never just a mod ID in a file.
function live_target(targets,f)
    if not targets or not f.after or f.source~='aw' then return end
    local pkgs=#f.packages>0 and table.concat(f.packages,',') or '?'
    local owners=#f.owners>0 and table.concat(f.owners,',') or '?'
    return targets[table.concat({'F','aw',f.code,f.after.classification,f.after.action,
        pkgs,owners,f.subject,f.detail,f.focus},'\t')]
end

local badges={aw='AW',live='Live',offline='SDK'}
local origins={aw='AW declarations',live='Current inventory',offline='Offline sample'}
local comparisons={matched='Build numbers match',unknown='Build not confirmed',missing='Package not found',
    ambiguous='Package ID ambiguous',mismatch='Different build'}
local disk_status={loaded='Report loaded',invalid='Invalid report',unavailable='Report unreadable',absent='No report'}
local verdict={
    blocked='Blocked by AW',observed='Observed in game',potential='Needs verification',
    informational='For reference',unknown='Insufficient evidence',
}
-- Discovery can report candidates even when ownership or the winning
-- command is ambiguous. Avoid stating a diagnosis in that case.
local uncertain={
    entry_shadowed='Command source unclear',scope_override='Entry scope unclear',
    active_version_mismatch='Build not confirmed',missing_provider='Provider not verified',
}
-- Search the same plain ASCII phrases on localized and text-only hosts.
local keywords={
    blocked='shouzu',observed='yiguance',potential='daiyanzheng',informational='cankao',
    unknown='zhengjubuzu weizhi',offline='lixian',live='youxinei',aw='dengji',
    missing='queshaoqianzhi qianzhiqueshi',version='banbenbufu',cycle='xunhuanyilai',
    hotkey_overlap='kuaijiejian',keybinding_overlap='kuaijiejian',raw_duplicate='raw chongfu',
    entry_shadowed='mingling',state_callback_collision='huidiao',
}

local function short_list(list)
    if #list<=8 then return table.concat(list,', ') end
    return table.concat(list,', ',1,8)..'  +'..(#list-8)
end
local function report_time(utc)
    return utc:sub(1,4)..'-'..utc:sub(5,6)..'-'..utc:sub(7,8)..'  '..utc:sub(10,11)..':'..utc:sub(12,13)..' UTC'
end

local function describe(item,line,cli)
    local f=item.issue
    if f then
        -- Preserve the command's evidence order. Both UI renderers put the
        -- assessment and next step before variable-length IDs and file lists.
        if cli then line(origins[f.source],nil,'source') end
        line(verdict[f.classification],nil,f.classification)
        if not cli then line(f.advice,nil,'next') end
        line(item.sub or names[f.code] or 'Check',f.subject)
        if not cli then
            line(origins[f.source],nil,'info')
            if f.source=='offline' then line('Offline evidence cannot prove a live conflict.',nil,'info') end
        end
        if #f.packages>0 then line('DF package',short_list(f.packages)) end
        if f.owners then line('AW ID',short_list(f.owners)) end
        if f.range then line('Required',f.range) end
        if f.source=='offline' then
            line(comparisons[f.match],report_time(item.utc),'info')
            if f.code=='raw_duplicate' then
                line(({same='Same definition text',different='Different definition text',
                    unknown='Definition text unknown'})[f.context])
            elseif f.code=='keybinding_overlap' then line('Shared focus',f.context) end
            if cli then line(f.advice) end
            for _,b in ipairs(f.builds) do
                local pair=('[%d] %s  #%s / #%s'):format(b.ref,b.id,b.sample or '?',b.current or '?')
                if b.world and b.world~=b.current then pair=pair..'  world #'..b.world end
                line('Sample / disk',pair,'info')
            end
            for _,loc in ipairs(f.locations) do
                line('Source line',('[%d] %s:%d'):format(loc.ref,loc.path,loc.line),'info')
            end
            if cli then line('Offline evidence cannot prove a live conflict.',nil,'info') end
        else
            if f.code=='hotkey_overlap' then
                line('Shared focus',f.context)
                line('Commands',f.entry..' / '..f.peer_entry)
            elseif f.code=='entry_shadowed' and f.classification=='observed' then
                line('Resolved by',f.packages[2])
            elseif f.code=='scope_override' and f.classification=='informational' then
                line('Selected scope',f.peer_scope)
            end
            if cli then line(f.advice) end
        end
        return
    end
    local r=item.summary
    if item.source=='offline' then
        local data=r.offline
        line('Offline sample',data.utc and report_time(data.utc),'source')
        line(disk_status[data.status],data.reason)
        if data.status=='loaded' then
            line('Packages in sample',tostring(data.packages))
            if data.partial then line('Incomplete sample',nil,'unknown') end
            if r.scope and data.related==0 then line('ID not in sample',r.scope) end
            line('Offline evidence cannot prove a live conflict.',nil,'info')
        else
            line('Optional SDK report. Live checks work without it.')
            line('SDK export','PackageReview.ps1 -GameReport')
            line('Report file','dfhack-config/anvilweave-review.tsv')
        end
    else
        local data=r.inventory
        line('Current inventory',data.world and 'World' or 'Title','source')
        line('AW declarations',tostring(r.registered))
        line('DF package',tostring(data.packages))
        if not data.available or data.partial then line('Incomplete inventory',data.reason,'unknown') end
        if data.shortcuts~='observed' then line('Hotkey check incomplete',data.shortcuts,'unknown') end
        if r.scope and data.related==0 and data.available and not data.partial then line('Package not found',r.scope) end
        line('Verify the actual features in game.',nil,'info')
    end
    if r.truncated then line('Result limit reached. Filter by package ID.',nil,'unknown') end
end

function draw(item,line)
    local color={blocked=COLOR_LIGHTRED,observed=COLOR_YELLOW,potential=COLOR_YELLOW,
        unknown=COLOR_GREY,informational=COLOR_GREY,info=COLOR_GREY,source=COLOR_LIGHTCYAN,next=COLOR_LIGHTCYAN}
    describe(item,function(key,value,tone) line(key,value,color[tone]) end)
end

local function detail(item,cli)
    local lines={}
    describe(item,function(key,value)
        lines[#lines+1]=key..(value and '   '..value or '')
    end,cli)
    return table.concat(lines,'\n')
end

local function visible(source,filter)
    return not filter or (source=='offline')==(filter=='offline')
end

-- A rescan can insert unrelated findings ahead of the selection. The key
-- stays inside the UI and never serves as a mod ID or a command argument.
local function row_id(f,seen)
    local key=table.concat({f.source,f.code,f.subject or '',f.range or '',f.context or '',
        f.entry or '',f.peer_entry or '',f.scope or '',f.peer_scope or '',
        table.concat(f.owners or {},'\1'),table.concat(f.packages,'\1')},'\0')
    seen[key]=(seen[key] or 0)+1
    return key..'\0'..seen[key]
end

local function list(report,filter,cli)
    local items,seen={},{}
    for _,f in ipairs(report.issues) do
        if visible(f.source,filter) then
            local title=f.source=='aw' and f.owners[1] or f.source=='offline' and f.subject or f.packages[1]
            if f.code=='raw_duplicate' then title=f.subject:match('([^:]+)$') end
            -- Distinguish multiple failed requirements on the same client.
            -- The action target remains the original owner, never the label.
            if f.source=='aw' and f.subject and f.subject~=title then title=title..' / '..f.subject end
            local unclear=not cli and f.classification=='unknown' and uncertain[f.code]
            local item={id=row_id(f,seen),title=badges[f.source]..'  '..title,
                sub=unclear or names[f.code] or 'Check',issue=f,source=f.source,utc=report.offline.utc,
                search=table.concat({f.source,f.severity,f.code,f.classification,f.action,
                    table.concat(f.packages,' '),table.concat(f.owners or {},' '),
                    keywords[f.source],keywords[f.classification],keywords[f.code] or ''},' '),
                state=f.classification=='blocked' and 'BLOCKED' or
                    (f.classification=='observed' or f.classification=='potential') and 'WARNING' or nil}
            -- Only live, attributed data offers navigation. Never use IDs
            -- or paths from an imported report as an action target.
            if f.source=='aw' then item.action,item.owner='Diagnose',f.owners[1]
            elseif f.source=='live' then item.action,item.owner='Locate',f.packages[1] end
            item.detail=detail(item,cli)
            items[#items+1]=item
        end
    end
    local n=#items
    for _,source in ipairs{'live','offline'} do
        if visible(source,filter) then
            local item={id='summary/'..source,title=source=='offline' and 'SDK' or 'AW + Live',
                sub=source=='offline' and disk_status[report.offline.status] or 'Scan coverage',
                summary=report,source=source,search=source}
            item.detail=detail(item)
            items[#items+1]=item
        end
    end
    local c=report.counts
    local heading=('%s%s  %d   /   AW %d   Live %d   SDK %d'):format(
        report.partial and 'PARTIAL   ' or '',filter=='offline' and 'SDK' or filter and 'Game' or 'All',
        n,c.aw,c.live,c.offline)
    return items,heading
end

function content(scope,filter)
    return list(snapshot(scope),filter)
end

function format(report)
    local items,heading=list(report,nil,true)
    local lines={heading}
    for _,item in ipairs(items) do
        local f=item.issue
        if f then lines[#lines+1]=('[%s / %s / %s]'):format(f.source,f.severity,f.code) end
        lines[#lines+1]=item.detail
    end
    return table.concat(lines,'\n')
end
