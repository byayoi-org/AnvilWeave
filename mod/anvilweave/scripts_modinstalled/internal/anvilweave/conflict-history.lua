--@ module=true
-- The UI never executes the SDK or invokes a mod from saved evidence.
-- Only the second, freshly projected game inventory may supply UI targets.
local disk=reqscript('internal/anvilweave/host-conflict-history')
local diff=reqscript('internal/anvilweave/conflict-compare')
local center=reqscript('internal/anvilweave/conflict-center')
local order={'added','changed','uncertain','disappeared','persistent'}
local status={
    added={'New finding','BLOCKED','xinzeng'},changed={'Finding changed','WARNING','bianhua'},
    uncertain={'Insufficient evidence','WARNING','zhengjubuzu'},
    disappeared={'No longer seen','IDLE','xiaoshi'},persistent={'Still present','IDLE','chixu'},
}
local packages={added='Package added',removed='Package removed',changed='Package changed',
    uncertain='Insufficient evidence'}
local gaps={snapshot_partial='Incomplete inventory',scope_changed='Title and world differ',
    host_unknown='Unknown host version',shortcuts_incomplete='Incomplete shortcut check',
    package_incomplete='Some packages cannot be matched',finding_incomplete='Some findings cannot be compared',
    package_added='Missing from first inventory',package_removed='Missing from second inventory',
    duplicate_id='Duplicate ID',build_unknown='Build not confirmed',disk_changed='Disk build changed',
    world_changed='World build changed',active_changed='Active status changed',unmapped='No package mapping',
    classification_unknown='Unknown classification',entry_unresolved='Unresolved command'}
local function stamp(utc)
    return utc:sub(1,4)..'-'..utc:sub(5,6)..'-'..utc:sub(7,8)..'  '..utc:sub(10,11)..':'..
        utc:sub(12,13)..':'..utc:sub(14,15)
end
local function inventory(h)
    return stamp(h.utc)..' UTC   '..h.scope..'   AW '..h.aw..'   DF '..h.df..'   DFHack '..h.dfhack
end
local function state(s)
    return s and s.classification..' / '..s.action or '-'
end
local function builds(list)
    local out={}
    for i,p in ipairs(list) do
        if i>6 then out[#out+1]='...';break end
        out[i]=(p.disk or '?')..' / '..(p.active and (p.world or '?') or '-')
    end
    return #out>0 and table.concat(out,', ') or '-'
end
local function reasons(line,why)
    for _,reason in ipairs(why) do line(gaps[reason] or reason,nil,COLOR_YELLOW) end
end
function draw(item,line)
    local c=item.context
    if item.file or item.id=='current' then
        if c.stage=='after' then line('First report',c.first) end
        if item.file then line(item.sub,item.file)
        else line('Compare with the game now. No file will be saved.',nil,COLOR_LIGHTCYAN) end
        if item.file then line('Only open reports you trust in the game folder.',nil,COLOR_GREY) end
        line('Selection order determines before and after.',nil,COLOR_GREY)
        if c.truncated then line('Showing the newest 100 reports.',nil,COLOR_YELLOW) end
        return
    end
    if item.hint then line(item.hint,nil,COLOR_YELLOW);return end
    local report,f,p=c.report,item.delta,item.package
    if f then
        line(item.sub,center.finding_name(f.code),COLOR_YELLOW)
        line('Before',state(f.before))
        line('After',state(f.after))
        if f.status=='disappeared' then line('Absence does not prove a fix.',nil,COLOR_YELLOW) end
        reasons(line,f.reasons)
        if item.preview_id then line('Preview',item.preview_id,COLOR_LIGHTCYAN) end
        if f.subject~='?' then line('Subject',f.subject) end
        if f.detail~='?' then line('Details',f.detail) end
        if f.focus~='?' then line('Focus',f.focus) end
        if #f.owners>0 then line('AW ID',table.concat(f.owners,', ')) end
        if #f.packages>0 then line('DF package',table.concat(f.packages,', ')) end
        line('Source',f.source..' / '..f.code,COLOR_GREY)
    elseif p then
        line(item.sub,p.id,COLOR_YELLOW)
        line('Builds on disk / in world',nil,COLOR_GREY)
        line('Before',builds(p.before))
        line('After',builds(p.after))
        reasons(line,p.reasons)
    else
        local counts=report.counts
        for _,s in ipairs(order) do
            line(status[s][1],tostring(counts[s]),counts[s]==0 and COLOR_GREY or COLOR_YELLOW)
        end
        line('Package changes',tostring(#report.packageChanges))
        if report.partial then reasons(line,report.reasons) end
        line('Absence does not prove a fix.',nil,COLOR_GREY)
        line('Before',inventory(report.before))
        line('After',inventory(report.after))
        line('First report',c.first,COLOR_GREY)
        if c.second then line('Second report',c.second,COLOR_GREY)
        else line('Current game',nil,COLOR_LIGHTCYAN) end
    end
end

local function finish(c,item)
    if not c.meta then
        c.meta={stage=c.stage,first=c.first,second=c.second,report=c.report,truncated=c.truncated}
    end
    item.context=c.meta
    local lines={}
    draw(item,function(key,value) lines[#lines+1]=value and key..'   '..value or key end)
    item.detail=table.concat(lines,'\n')
    return item
end
local function identity(f)
    return table.concat({f.source,f.code,table.concat(f.packages,','),table.concat(f.owners,','),
        f.subject,f.detail,f.focus,state(f.before),state(f.after)},'\t')
end
local function build_results(c)
    local items,seen={},{}
    local r=c.report
    local function insert(row) items[#items+1]=finish(c,row) end
    insert{id='summary',title='Comparison',sub=r.partial and 'Limited coverage' or 'All findings',
        state=r.partial and 'WARNING' or 'IDLE'}
    for _,s in ipairs(order) do
        for _,f in ipairs(r.items) do
            if f.status==s then
                local key=identity(f)
                seen[key]=(seen[key] or 0)+1
                local main=f.subject~='?' and f.subject or f.owners[1] or f.packages[1] or f.code
                local title=f.owners[1] and f.owners[1]~=main and main..' / '..f.owners[1] or main
                local item={id='diff/'..key..'\t'..seen[key],title=title,delta=f,
                    sub=status[s][1],state=status[s][2],search=s..' '..status[s][3]..' '..table.concat(f.reasons,' ')}
                if c.targets and f.after and f.source=='aw' then
                    local actual=center.live_target(c.targets,f)
                    if actual then
                        item.action,item.issue,item.owner='Diagnose',actual,actual.owners[1]
                        item.preview_id=(actual.code=='version' or actual.code=='optional_version')
                            and actual.subject or item.owner
                    end
                end
                insert(item)
            end
        end
    end
    for _,p in ipairs(r.packageChanges) do
        insert{id='package/'..p.id,title=p.id,package=p,sub=packages[p.status],
            state=p.status=='uncertain' and 'WARNING' or 'IDLE',search=table.concat(p.reasons,' ')}
    end
    c.rows=items
    c.targets=nil
end

-- The first choice is validated immediately. Pin its bytes so replacing a
-- file between the two selections cannot silently switch the baseline.
local function picker(stage,initial,first,bytes)
    local ok,names,truncated=pcall(disk.list)
    local c={stage=stage,initial=initial,first=first,bytes=bytes,truncated=truncated,rows={}}
    if stage=='after' then
        c.rows[1]=finish(c,{id='current',title='Current game',sub='Live comparison',action='Compare'})
    end
    for _,file in ipairs(ok and names or {}) do
        if file~=first then
            local date,time,n=file:match('(%d%d%d%d%d%d%d%d)%-(%d%d%d%d%d%d)(.-)%.tsv$')
            local title=stamp(date..'T'..time)..n
            c.rows[#c.rows+1]=finish(c,{id='file/'..file,file=file,title=title,
                sub=first and 'Second report' or 'First report',action=first and 'Compare' or 'Select'})
        end
    end
    if not ok or #c.rows==0 then
        c.rows[#c.rows+1]=finish(c,{id='hint',title='Comparison',sub='No reports',state='WARNING',
            hint=ok and 'Export a report with Ctrl-E in Conflict center.' or 'Cannot list reports. Check the game folder.'})
    end
    return c
end

function start(initial)
    return picker('before',initial)
end
local function evaluate(c,second,version)
    local ok,left=pcall(disk.read,c.first)
    if not ok or left~=c.bytes then return nil,'changed' end
    local right,targets
    if second then
        ok,right=pcall(disk.read,second)
    else
        ok,right,targets=pcall(center.capture,version)
    end
    if not ok then return nil,second and 'invalid' or 'unavailable' end
    local valid,report=pcall(diff.compare,left,right)
    if not valid then return nil,second and 'invalid' or 'unavailable' end
    local next_c={stage='results',first=c.first,second=second,initial=c.initial,bytes=left,
        report=report,targets=targets,added=c.added}
    build_results(next_c)
    return next_c
end
function choose(c,item,version)
    if item.context~=c.meta then return nil,'invalid' end
    if c.stage=='before' and item.file then
        local ok,text=pcall(disk.read,item.file)
        if not ok or not pcall(diff.parse,text) then return nil,'invalid' end
        return picker('after',c.initial,item.file,text)
    elseif c.stage=='after' and (item.id=='current' or item.file and item.file~=c.first) then
        return evaluate(c,item.file,version)
    end
    return nil,'invalid'
end
function back(c)
    if c.stage=='results' then
        return picker('after',c.initial,c.first,c.bytes),c.second and 'file/'..c.second or 'current'
    elseif c.stage=='after' then
        return start(c.initial),'file/'..c.first
    end
end
function refresh(c,version)
    if c.stage=='results' then return evaluate(c,c.second,version) end
    return picker(c.stage,c.initial,c.first,c.bytes)
end
function content(c)
    if c.stage=='before' then return c.rows,'Choose first report' end
    if c.stage=='after' then return c.rows,'Choose second report' end
    if c.added then
        local rows={}
        for _,item in ipairs(c.rows) do
            if item.delta and item.delta.status=='added' then rows[#rows+1]=item end
        end
        return rows,'New findings only','No confirmed new findings. Press Ctrl-J to review all evidence.'
    end
    return c.rows,c.report.partial and 'Comparison with gaps' or 'Comparison'
end
