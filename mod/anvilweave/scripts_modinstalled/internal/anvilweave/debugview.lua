-- Formatting and explicit local exports for the Debug page.
--@ module=true
local host_api=reqscript('internal/anvilweave/hosts')
local runtime=reqscript('internal/anvilweave/runtime')
local journal=reqscript('internal/anvilweave/journal')
local modes={
    {name='All'}, {name='Logs',kind='log'}, {name='Warn+',level='warn'},
    {name='Errors',level='error'}, {name='Watches',kind='watch'}, {name='Trace',kind='trace'},
}

function next_mode(index)
    return (index or 1)%#modes+1
end

local function description(r)
    if r.kind=='watch' then return r.key..' = '..tostring(r.value) end
    if r.kind=='log' then return r.message end
    return r.label..'   '..r.outcome
end
local function context(r)
    local parts={('#%d  tick %d  %s  %s'):format(r.seq,r.tick,r.kind,r.level:upper())}
    if r.source then parts[#parts+1]='From '..r.source end
    if r.parent then parts[#parts+1]='Parent #'..r.parent end
    if r.kind=='log' and r.label then parts[#parts+1]=r.label end
    if r.reason then parts[#parts+1]=r.reason end
    if r.changes then parts[#parts+1]='Changes '..r.changes end
    if r.ms then parts[#parts+1]=('%.3f ms inclusive'):format(r.ms) end
    return table.concat(parts,'  ')
end

function lines(snapshot)
    local out={('%s  %d of %d  trace %s  overwritten (all mods) %d logs, %d traces'):format(
        snapshot.scope or 'All mods',#snapshot.entries,snapshot.matched,
        snapshot.tracing and (snapshot.trace_owner or 'all') or 'off',
        snapshot.overwritten_logs,snapshot.overwritten_traces)}
    for _,r in ipairs(snapshot.entries) do
        out[#out+1]=r.owner..'  '..context(r)..'  '..description(r)
    end
    return out
end

-- Convert only round-trippable strings to native DF text. Prepare any glyphs
-- for the selected entry in the manager, never for the whole history.
local function native(s)
    if not s:find('[\128-\255]') then return s end
    if dfhack.utf2df and dfhack.df2utf then
        local v=dfhack.utf2df(s)
        if not v:find('%c') and dfhack.df2utf(v)==s then return v end
    end
end

function content(scope,index)
    local mode=modes[index or 1]
    local s=runtime.debug_snapshot(scope,{kind=mode.kind,level=mode.level})
    local items={}
    for _,r in ipairs(s.entries) do
        local text=description(r)
        local shown=native(text)
        local label=shown or r.key or r.label or 'UTF-8 message'
        local tag=r.kind=='log' and r.level:upper() or r.kind=='watch' and 'WATCH' or 'TRACE'
        local meta=context(r)
        local key=r.kind=='watch' and ('watch/'..r.owner..'/'..r.key) or tostring(r.seq)
        items[#items+1]={id='debug/'..key,owner=r.owner,title=r.owner,label=label,
            sub=tag..' / '..r.owner,detail=(shown or label)..'\n\n'..meta,
            debug_text=not shown and text or nil,search=text,action=not scope and 'Filter mod' or nil,
            state=r.level=='error' and 'BLOCKED' or r.level=='warn' and 'WARNING' or nil}
    end
    local heading=('%s  /  %s  %d    Trace %s'):format(scope or 'All mods',mode.name,#items,
        s.tracing and (s.trace_owner or 'ALL') or 'off')
    return items,heading,'No matching entries. Ctrl-J changes the view. Try anvilweave-demo debug.'
end

function report(scope)
    local s=runtime.debug_snapshot(scope)
    local audit=reqscript('internal/anvilweave/audit')
    local checks=audit.snapshot(scope)
    local host=host_api.info()
    local out={'AnvilWeave '..reqscript('anvilweave').VERSION..'   DF '..(host.df_raw or '?')
        ..'   DFHack '..(host.dfhack or '?'),
        'Local snapshot. Review mod messages and watch values before sharing.',
        '', 'Registered mods'}
    for _,m in ipairs(reqscript('internal/anvilweave/registry').diagnose()) do
        if not scope or scope==m.id then
            out[#out+1]=m.id..'  '..(m.version or '?')..(m.ok and '  OK' or '  BLOCKED')
        end
    end
    out[#out+1]='\nCompatibility and performance'
    for _,v in ipairs(audit.lines(checks)) do out[#out+1]=journal.line(v) end
    for _,r in ipairs(runtime.performance(scope).owners) do
        out[#out+1]=('%s  %d calls  %d errors  %.3f ms self  %.3f ms peak'):format(
            r.owner,r.calls,r.errors,r.self_ms,r.self_max_ms)
    end
    out[#out+1]='\nDebug history (newest first)'
    for _,v in ipairs(lines(s)) do out[#out+1]=v end
    return table.concat(out,'\n')..'\n'
end

-- Explicit player action only. No mod-supplied paths, no automatic uploads.
function export(scope)
    local text=report(scope)
    local fs=dfhack.filesystem
    local root=fs.getBaseDir():gsub('[/\\]+$','')..'/'
    local prefix=os.date('anvilweave-%Y%m%d-%H%M%S')
    for n=1,100 do
        local file=prefix..(n>1 and '-'..n or '')..'.txt'
        local path=root..file
        if not fs.exists(path) then
            local f,err=io.open(path,'wb')
            assert(f,err)
            local wrote,problem=f:write(text)
            local closed,why=f:close()
            assert(wrote,problem)
            assert(closed,why)
            return path,file
        end
    end
    error('No free report filename. Try again in a moment.')
end
