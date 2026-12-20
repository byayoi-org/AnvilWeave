-- Each alternative opens its own update preview. Never combine alternatives
-- or interpret a version interval as an available release.
--@ module=true
local repair=reqscript('internal/anvilweave/repair')
local versions=reqscript('internal/anvilweave/versions')
local reasons={
    missing={'Missing dependency','Check installation and AW registration.'},
    version={'Version mismatch','Compare the installed version with the required range.'},
    incompatible={'No common version','Check for compatible releases of the dependent mods.'},
    optional_version={'Optional version','Check whether you use this optional mod feature.'},
    conflict={'Declared conflict','Check the declarations. Test one choice per test world.'},
    exclusive={'Exclusive resource','Test one provider at a time in a separate world.'},
    cycle={'Dependency cycle','Ask the authors to check the dependency chain.'},
    duplicate_id={'Duplicate ID','Check for multiple packages registering the same ID.'},
    invalid_declaration={'Invalid declaration','Ask the author to check the AW declaration.'},
    unavailable={'Mod unavailable','Check registration in Diagnostics.'},
    host_version={'Host version mismatch','Check the supported DF and DFHack versions.'},
    host_unknown={'Host version unknown','Check the supported DF and DFHack versions.'},
    component_unavailable={'AW component unavailable','Check the installed AW components.'},
}
local kinds={required='Required',conflict='Conflicts',optional='Optional'}
local directions={
    upgrade='Check for a newer release within the range.',
    downgrade='Check for an older release within the range.',
    either='Check for another release within the range.',
}

local function projection(p,line)
    if p.version==false then line('Removal preview',p.id,COLOR_YELLOW)
    else
        line(p.source=='baseline' and 'Baseline preview' or 'Version preview',p.id..'  '..p.version,COLOR_YELLOW)
        if p.fits==false then line('Outside the common range.',nil,COLOR_LIGHTRED) end
    end
    line('Restored / new blocks',#p.restored..' / '..#p.blocked,#p.blocked>0 and COLOR_LIGHTRED or COLOR_WHITE)
    line('Optional loss / gain',#p.lost..' / '..#p.gained,#p.lost>0 and COLOR_YELLOW or COLOR_GREY)
    line('Still blocked in total',tostring(p.remaining),COLOR_GREY)
    line('Uses current declarations only. No files are changed.',nil,COLOR_GREY)
    if p.version~=false then line('Check release availability separately.',nil,COLOR_GREY) end
    if #p.blocked>0 then line('Newly blocked',table.concat(p.blocked,', '),COLOR_LIGHTRED) end
    if #p.lost>0 then line('Optional loss',table.concat(p.lost,', '),COLOR_YELLOW) end
    if #p.restored>0 then line('Restored',table.concat(p.restored,', '),COLOR_LIGHTGREEN) end
    if #p.gained>0 then line('Optional restored',table.concat(p.gained,', '),COLOR_LIGHTGREEN) end
end

function draw(item,line)
    local r=item.issue
    if item.repair.truncated then line('Preview limit reached. Try Update preview.',nil,COLOR_YELLOW) end
    if not r then
        line(item.sub)
        return line('Only registered mods and declared dependencies.',nil,COLOR_GREY)
    end
    local current=not r.host and r.found and r.target..'  '..r.found or r.target
    line(item.sub,current,item.state=='BLOCKED' and COLOR_LIGHTRED or COLOR_YELLOW)
    local reason=reasons[r.code]
    if r.code=='optional_version' and #r.ranges==0 then
        line('Keep required dependencies working first.')
    elseif directions[r.direction] then
        line(directions[r.direction])
        if r.code=='optional_version' or r.code=='conflict' then line(reason[2],nil,COLOR_GREY) end
    else line(reason and reason[2] or 'Check registration in Diagnostics.') end
    if r.resource then line('Exclusive',r.resource) end
    if r.host then line('Host',r.host..'  '..(r.found or '?')) end
    if r.expected then line('Required',r.expected) end
    if #r.ranges>0 then line('Common range',table.concat(r.ranges,'  |  ')) end
    if item.preview then projection(item.preview,line) end
    if #r.owners>0 then line('Directly involved',table.concat(r.owners,', ')) end
    if #r.affected>0 then line('Affected',table.concat(r.affected,', ')) end
    for _,rule in ipairs(r.rules) do
        line(kinds[rule.kind],rule.id..'  '..rule.range,COLOR_GREY)
    end
end

local function add(items,item,first)
    local lines={}
    draw(item,function(k,v) lines[#lines+1]=v and k..'  '..v or k end)
    item.detail=table.concat(lines,'\n\n')
    table.insert(items,first and 1 or #items+1,item)
end

-- A provider card can group blocked clients and optional warnings. Open the
-- failing requirement (or the conflict issuer), even if a warning sorts first.
local function diagnostic_owner(issue)
    local conflict
    for _,rule in ipairs(issue.rules) do
        if rule.kind=='required' and (not issue.found or not versions.matches(issue.found,rule.range)) then
            return rule.id
        elseif rule.kind=='conflict' and not conflict and issue.found and versions.matches(issue.found,rule.range) then
            conflict=rule.id
        end
    end
    return conflict or issue.owners[1] or issue.target
end

-- Prefer the selected dependency, not just the first problem of the same mod.
-- The graph stays global so shared requirements and downstream users remain visible.
function match_issue(items,owner,issue)
    local target=issue and issue.target
    if issue and issue.chain then
        target=issue.chain[#issue.chain]
        owner=issue.cause_owner or owner
    end
    local indirect
    for _,item in ipairs(items) do
        local r=item.issue
        if r then
            local direct=false
            for _,id in ipairs(r.owners) do
                if id==owner then direct=true;break end
            end
            if direct and (not issue or
                    (issue.resource and r.resource==issue.resource) or
                    (target and (r.target==target or r.host==target)) or
                    (not target and not issue.resource and r.code==(issue.cause_code or issue.code))) then
                return item.id
            end
            if not issue and not indirect then
                if r.target==owner then indirect=item.id end
                for _,id in ipairs(r.affected) do
                    if id==owner then indirect=item.id;break end
                end
            end
        end
    end
    return indirect
end

-- If this particular issue has no dependency advice, do not make Enter
-- act on the first unrelated mod. The global suggestions stay below it.
function focus(items,owner,issue)
    local id=match_issue(items,owner,issue)
    if id or not items[1] or not items[1].issue then return id end
    local row={id='repair/no_match',title=owner,sub='No matching advice',repair=items[1].repair}
    add(items,row,true)
    return row.id
end

function content()
    local report,items=repair.report(),{}
    for _,r in ipairs(report.items) do
        local reason=reasons[r.code]
        local owner=diagnostic_owner(r)
        local key=table.concat({r.code,r.target,r.resource or r.host or ''},'/')
        if r.code=='cycle' then key=key..table.concat(r.owners,'/') end
        for i=1,math.max(1,#r.previews) do
            local p=r.previews[i]
            local title=p and p.id..' -> '..(p.version or '-') or r.target
            add(items,{id=key..(p and '/'..title or ''),owner=owner,
                title=title,sub=reason and reason[1] or r.code,search=r.code,
                repair=report,issue=r,preview=p,action=p and 'Preview' or 'Diagnose',
                state=r.code=='optional_version' and 'WARNING' or 'BLOCKED'})
        end
    end
    if #items==0 then
        add(items,{id='repair/summary',title='AnvilWeave',sub='No advice to show',repair=report})
    end
    return items,('Issues %d   Blocked %d   Warnings %d'):format(#report.items,report.blocked,report.warnings)
end
