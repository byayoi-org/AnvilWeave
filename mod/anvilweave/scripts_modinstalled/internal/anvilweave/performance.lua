-- Read-only presentation of a single performance snapshot.
--@ module=true

local function heading(report)
    return ('%s  /  %s   Calls %d   Slow %d   Recent error sources %d'):format(
        report.scope or 'All mods',report.active and 'ON' or 'OFF',report.calls,
        report.slow,#report.failures)
end

local function metrics(row)
    return ('Self time   %.3f ms\nSelf mean   %.3f ms\nSelf peak   %.3f ms\n'..
        'Calls       %d\nSlow calls  %d\nTimed errors  %d'):format(
        row.self_ms,row.self_ms/row.calls,row.self_max_ms,row.calls,row.slow,row.errors)
end

local function overview(report)
    local lines = {report.scope or 'All mods', ''}
    if report.calls>0 then
        lines[#lines+1] = metrics(report)
    else
        lines[#lines+1] = 'No timed calls in this view.'
    end
    lines[#lines+1] = ('\nSelf time excludes nested timed callbacks. Slow means at least %d ms of self time.'):
        format(report.slow_ms)
    if report.overflow then
        lines[#lines+1] = 'Label limit reached. Extra callbacks appear under */other.'
    end
    lines[#lines+1] = report.active and '\nClose the window and play, then reopen to refresh.'
        or '\nStart to time AnvilWeave callbacks across all mods. Existing totals are kept.'
    return table.concat(lines,'\n')
end

local function measurement(row,report)
    local detail = {row.owner, ''}
    if row.label then detail[1] = row.owner..' / '..row.label end
    detail[#detail+1] = metrics(row)
    if row.owner=='anvilweave' and row.label=='behavior.sample' then
        detail[#detail+1] = '\nShared citizen poll. Self time excludes timed mod listeners.'
    end
    if row.label then
        detail[#detail+1] = ('\nIncluding nested calls\nTotal  %.3f ms    Peak  %.3f ms'):format(
            row.total_ms,row.max_ms)
    elseif report.self_ms>0 then
        detail[#detail+1] = ('\n%.1f%% of measured self time'):format(100*row.self_ms/report.self_ms)
    end
    if row.self_ms==0 then
        detail[#detail+1] = '\nShort calls may fall below the timer resolution.'
    elseif row.slow>0 then
        detail[#detail+1] = ('\nCheck work per invocation. Slow threshold is %d ms.'):format(report.slow_ms)
    end
    local summary = row.errors>0 and row.errors..' err' or row.slow>0 and row.slow..' slow'
        or row.calls..(row.calls==1 and ' call' or ' calls')
    return {id=row.owner..'/'..(row.label or ''), title=row.label or row.owner, owner=row.owner,
        sub=('%.2f ms  %s'):format(row.self_ms,summary),
        detail=table.concat(detail,'\n'), state=row.errors>0 and 'BLOCKED' or row.slow>0 and 'WARNING' or nil,
        action=not row.label and 'Inspect' or nil}
end

local function failure(row,scope)
    local retry=row.owner=='anvilweave' and row.label=='behavior.sample'
    return {id='error/'..row.owner..'/'..row.label, owner=row.owner, title=row.label,
        sub=('Error x%d  %s'):format(row.count,row.owner),state='BLOCKED',
        action=not scope and 'Inspect' or nil,
        detail=('%s / %s\n\nRecent failures  %d\n%s\n\n'..
            'Errors are retained even while timing is off. Check the DFHack log for the traceback. '..
            '%s'):format(row.owner,row.label,row.count,row.message,
                retry and 'The sampler retries automatically while subscribers remain.'
                    or 'After fixing the callback, register it again.')}
end

local function rule_line(r)
    local c=r.cost
    return ('%s/%s  %d timed batches  %.2f ms total  %.2f ms peak  %d at >=%d ms  %d reused'):format(
        r.owner,r.key,c.timed,c.total_ms,c.peak_ms,c.slow,c.slow_ms,c.reused)
end

function content(report)
    local items = {
        {id='profile',title='Callback timing',sub=report.active and 'ON' or 'OFF',
            operation=report.active and 'stop' or 'start',action=report.active and 'Stop' or 'Start',
            detail=overview(report)},
    }
    local rows = report.scope and report.callbacks or report.owners
    for _,f in ipairs(report.failures) do items[#items+1] = failure(f,report.scope) end
    for _,row in ipairs(rows) do items[#items+1] = measurement(row,report) end
    for _,r in ipairs(report.triggers or {}) do
        local c=r.cost
        items[#items+1]={id='rule/'..r.owner..'/'..r.key,title='Rule  '..r.key,owner=r.owner,
            sub=('%.2f ms peak  %s'):format(c.peak_ms,r.owner),state=r.advice and 'WARNING' or nil,
            detail=rule_line(r)..'\n'..r.description..'\n\nIncluded in behavior.sample. Slow batch threshold '..
                c.slow_ms..' ms.\n'..(r.advice or 'See Triggers for live counts.')}
    end
    if not report.scope then
        items[#items+1] = {id='reset',title='Clear all records',sub='This map only',
            action='Clear',operation='reset',
            detail='Clear timing data and recent errors for every mod. This leaves timing on or off as it is.'}
    end
    return items, heading(report)
end

function lines(report)
    local out = {heading(report),
        ('Self time excludes nested timed calls. Slow threshold %d ms.'):format(report.slow_ms)}
    if report.calls==0 then
        out[#out+1] = report.active and 'No timed calls in this view yet.'
            or 'No timed calls in this view. Run anvilweave profile start to begin.'
    end
    if report.overflow then out[#out+1] = 'Label limit reached. Extra callbacks appear under */other.' end
    for _,row in ipairs(report.scope and report.callbacks or report.owners) do
        out[#out+1] = ('%s  %.3f ms self  %.3f ms peak  Calls %d  Slow %d  Errors %d'):format(
            row.label and row.owner..'/'..row.label or row.owner,
            row.self_ms,row.self_max_ms,row.calls,row.slow,row.errors)
    end
    for _,r in ipairs(report.triggers or {}) do
        out[#out+1]='[Rule] '..rule_line(r)..(r.advice and '  '..r.advice or '')
    end
    for _,f in ipairs(report.failures) do
        out[#out+1] = ('[ERROR x%d] %s/%s  %s'):format(f.count,f.owner,f.label,f.message)
    end
    return out
end
