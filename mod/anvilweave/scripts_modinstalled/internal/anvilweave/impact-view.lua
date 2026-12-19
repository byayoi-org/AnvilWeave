-- Read-only presentation of the registered dependency graph. Both renderers
-- consume the same evidence, including the old cause when a mod recovers.
--@ module=true
local registry=reqscript('internal/anvilweave/registry')
local results={
    blocked={'Newly blocked','BLOCKED',1}, optional_lost={'Optional loss','WARNING',2},
    restored={'Restored','READY',3}, optional_restored={'Optional restored','READY',4},
    compatible={'In range','READY',5}, still_blocked={'Already blocked','WARNING',6},
    unaffected={'Unchanged','IDLE',7}, removed={'Removal preview','WARNING',0},
    review={'Version preview','READY',0},
}
local causes={missing='Missing dependency',version='Version mismatch',blocked='Dependency blocked',
    conflict='Declared conflict',exclusive='Exclusive resource',cycle='Dependency cycle',
    duplicate_id='Duplicate ID',unavailable='Mod unavailable',invalid_declaration='Invalid declaration',
    host_version='Host version mismatch',host_unknown='Host version unknown'}

local function show_issue(root,line)
    local target=root.target or root.resource or ''
    if root.range then target=target..' '..root.range end
    if root.found then target=target..'  ('..root.found..')' end
    line(causes[root.code] or root.code,target,COLOR_GREY)
end

function draw(item,line)
    local row=item.impact
    if not row then
        if item.unavailable then
            line(item.sub,nil,COLOR_LIGHTRED)
            line('Check registration in Diagnostics.',nil,COLOR_GREY)
            return
        end
        line('Version',item.version)
        line('Enter a target version, e.g. 2.1.0.',nil,COLOR_YELLOW)
        if item.id~='anvilweave' then line('Ctrl-X previews removal.') end
        line('Uses current declarations only. No files are changed.',nil,COLOR_GREY)
        return
    end
    local pen=item.state=='BLOCKED' and COLOR_LIGHTRED or item.state=='WARNING' and COLOR_YELLOW
        or item.state=='READY' and COLOR_LIGHTGREEN or COLOR_GREY
    line(item.sub,row.previous and (row.previous==row.proposed and row.previous
        or row.previous..' -> '..(row.proposed or '-')) or '?',pen)
    if #row.chain>1 then line('Dependency chain',table.concat(row.chain,' -> ')) end
    if row.root then
        if row.action=='restored' then line('Previous cause',nil,COLOR_GREY) end
        show_issue(row.root,line)
    end
    if item.target~=nil then
        local s=item.summary
        if #s.affected>0 then
            line('Check first',table.concat(s.affected,', ')..(s.more and ' ...' or ''),COLOR_YELLOW)
        end
        line('Restored',tostring(s.restored),COLOR_GREY)
        line('In range',tostring(s.compatible),COLOR_GREY)
        line('Already blocked',tostring(s.still_blocked),COLOR_GREY)
        line('Uses current declarations only. No files are changed.',nil,COLOR_GREY)
    end
    for _,edge in ipairs(row.dependencies) do
        line(edge.optional and 'Optional' or 'Required',edge.target..' '..edge.range)
        line('Change',('%s (%s) -> %s (%s)'):format(edge.previous or '-',edge.before,
            edge.proposed or '-',edge.after),COLOR_GREY)
    end
end

local function detail(item)
    local lines={}
    draw(item,function(key,value)
        lines[#lines+1]=value and key..'  '..value or key
    end)
    return table.concat(lines,'\n\n')
end

local function sort_items(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    return a.id<b.id
end

local function choices()
    local items={}
    for _,r in ipairs(registry.preview_roster()) do
        local version=r.version or '?'
        local item={id=r.id,owner=r.id,title=r.id,action='Version',version=version,sub=version,
            state=not r.ok and 'BLOCKED' or r.warning and 'WARNING' or 'IDLE',
            rank=r.id=='anvilweave' and 1 or 0}
        if r.reason then
            item.unavailable=true
            item.sub=causes[r.reason]
            item.action,item.version=nil,nil
        end
        item.detail=detail(item)
        items[#items+1]=item
    end
    table.sort(items,sort_items)
    return items,'Select a mod to preview a version change or removal.','No registered mods.'
end

function content(plan)
    if not plan or not next(plan) then return choices() end
    local report,code,who=registry.update_impact(plan)
    if not report then
        return {},'Preview unavailable. Ctrl-J clears the plan.',code..'  '..(who or ''),nil,code
    end
    local items,c={},report.counts
    local s={planned=#report.changes,blocked=c.blocked,lost=0,affected={},
        restored=c.restored,compatible=c.compatible,still_blocked=c.still_blocked}
    for _,row in ipairs(report.mods) do
        local kind=row.action=='optional' and row.reason or row.action
        if kind=='optional_lost' then s.lost=s.lost+1 end
        local result=results[kind]
        local target=plan[row.id]
        local can_edit=true
        for _,issue in ipairs(row.previous_errors) do
            if issue.code=='duplicate_id' or issue.code=='invalid_declaration' or issue.code=='unavailable' then
                can_edit=false
            end
        end
        items[#items+1]={id=row.id,owner=row.id,title=row.id,action=can_edit and 'Version' or nil,state=result[2],
            sub=result[1],rank=target~=nil and 0 or result[3],version=row.previous or '?',
            target=target,impact=row,summary=s}
    end
    table.sort(items,sort_items)
    for _,item in ipairs(items) do
        if item.impact.action=='blocked' or item.impact.reason=='optional_lost' then
            if #s.affected==4 then s.more=true;break end
            s.affected[#s.affected+1]=item.id
        end
    end
    for _,item in ipairs(items) do item.detail=detail(item) end
    return items,('Planned %d   New blocks %d   Optional losses %d'):format(s.planned,s.blocked,s.lost)
end
