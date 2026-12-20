--@ module=true
local watch=reqscript('internal/anvilweave/compat-watch')
local actions={blocked='Newly blocked',lost='Optional loss',removed='No longer registered',
    review='Status changed',updated='Version changed',added='New registration',
    restored='Restored',gained='Optional restored'}
local hostnames={df='Dwarf Fortress',dfhack='DFHack',platform='Platform'}
local function delta(a,b) return (a or '-')..' -> '..(b or '-') end

local function recommendation(item,line)
    local row=item.review
    if row.kind=='check' then
        line('Still available. Retest after updating.',nil,COLOR_LIGHTCYAN)
    end
    if #row.host>0 then
        local related={}
        for _,key in ipairs(row.host) do related[key]=true end
        for _,h in ipairs(item.watch.host) do
            if related[h.key] then line(hostnames[h.key],delta(h.before,h.after)) end
        end
    end
    if row.source then
        local via=row.via=='optional' and 'Optional' or row.via=='required' and 'Required' or 'Upstream mod'
        line(via,row.source..(row.range and '  '..row.range or ''))
        if item.provider then line('Provider version',delta(item.provider.previous,item.provider.proposed)) end
        if row.via=='indirect' then
            line('Dependency chain',table.concat(row.chain,' -> ')..(row.truncated and ' ...' or ''))
        end
    end
end

function draw(item,line)
    local r,row=item.watch,item.change
    if row or item.review then
        line(item.sub,nil,item.state=='BLOCKED' and COLOR_LIGHTRED or COLOR_YELLOW)
        if item.review then recommendation(item,line) end
        if not row then return end
        line('Version',delta(row.previous,row.proposed))
        line('Status',delta(row.before,row.after))
        if #row.lost>0 then line('Optional loss',table.concat(row.lost,', '),COLOR_YELLOW) end
        if #row.gained>0 then line('Optional restored',table.concat(row.gained,', '),COLOR_LIGHTGREEN) end
        for _,reason in ipairs(row.reasons) do line('Cause',reason,COLOR_GREY) end
        if row.after=='absent' then line('Check registration in Diagnostics.',nil,COLOR_GREY) end
        return
    end
    local c=r.counts
    line(item.sub,nil,COLOR_YELLOW)
    for _,h in ipairs(r.host) do line(hostnames[h.key],delta(h.before,h.after)) end
    if r.changed then
        line('Newly blocked',tostring(c.blocked),c.blocked>0 and COLOR_LIGHTRED or COLOR_GREY)
        line('Optional loss',tostring(c.lost),c.lost>0 and COLOR_YELLOW or COLOR_GREY)
        if r.review.unavailable then
            line('Review unavailable. Check diagnostics.',nil,COLOR_YELLOW)
        elseif #r.review.items>0 then
            line('Retest',tostring(r.review.counts.check),COLOR_LIGHTCYAN)
            line('Ctrl-B shows affected mods.',nil,COLOR_LIGHTCYAN)
        end
        line('Restored',tostring(c.restored),COLOR_GREY)
        line('Optional restored',tostring(c.gained),COLOR_GREY)
        line('Added / removed / updated',('%d / %d / %d'):format(c.added,c.removed,c.updated))
    else
        line('No changes since the baseline.',nil,COLOR_GREY)
    end
    if item.action then
        line('Remember to compare after loading this fortress again.')
        line('Save the game to keep the baseline.',nil,COLOR_GREY)
    end
    line('Only registered mods and declared dependencies.',nil,COLOR_GREY)
end

local function detail(item)
    local lines={}
    draw(item,function(label,value)
        lines[#lines+1]=label..(value and '  '..value or '')
    end)
    return table.concat(lines,'\n\n')
end

function content(only)
    local r,why,stamp=watch.report()
    if not r then
        return {},'Version watch',why=='fortress_required' and 'Load a fortress first.'
            or 'Version check unavailable ('..why..'). No baseline overwritten.'
    end
    local first={id='watch/summary',title='Version watch',watch=r,stamp=stamp,
        sub=r.mode=='saved' and 'Fortress baseline' or 'Session baseline',
        state=r.changed and 'WARNING' or 'IDLE'}
    if r.mode=='session' or r.changed then first.action='Remember' end
    first.detail=detail(first)
    local items,changes,listed,available={},{},{},{}
    for _,row in ipairs(r.mods) do changes[row.id]=row end
    if #r.review.items>0 then
        for _,m in ipairs(reqscript('internal/anvilweave/registry').preview_roster()) do
            if not m.reason then available[m.id]=true end
        end
    end
    if not only or #r.review.items==0 then items[1]=first end
    local function add(id,row,review)
        local sub=review and review.kind=='check' and 'Retest' or actions[row.action]
        local item={id=id,owner=id,title=id,sub=sub,watch=r,review=review,change=row,stamp=stamp,
            state=row and row.after=='blocked' and 'BLOCKED' or review and review.kind=='check' and 'IDLE'
                or row and (row.action=='gained' or row.action=='restored') and 'READY' or 'WARNING'}
        if not row or row.after~='absent' then item.action='Diagnose' end
        if review then
            item.provider=changes[review.source]
            item.preview_id=available[review.source] and review.source or nil
            item.search=review.kind..' '..review.via..' '..table.concat(review.host,' ')..' '..
                (review.kind=='check' and 'fuyan retest' or review.kind=='lost' and 'kexuan jiangji' or 'shouzu')
        end
        item.detail=detail(item)
        items[#items+1]=item
        listed[id]=true
    end
    -- Keep the API's original change set intact. In the UI, one mod gets
    -- one row, even if its own version and an upstream dependency both moved.
    for _,review in ipairs(r.review.items) do add(review.id,changes[review.id],review) end
    if only and #r.review.items>0 then return items,'Affected mods' end
    for _,row in ipairs(r.mods) do
        if not listed[row.id] then add(row.id,row) end
    end
    return items,('Changed %d   New blocks %d   Optional losses %d'):format(
        #r.mods+#r.host,r.counts.blocked,r.counts.lost)
end

function format(r)
    local lines={('Version watch (%s)  %d host changes, %d mod changes'):format(r.mode,#r.host,#r.mods)}
    for _,h in ipairs(r.host) do lines[#lines+1]=hostnames[h.key]..'  '..delta(h.before,h.after) end
    for _,row in ipairs(r.mods) do
        lines[#lines+1]=('%s  %s  %s  %s'):format(row.id,row.action,delta(row.previous,row.proposed),
            delta(row.before,row.after))
        for _,reason in ipairs(row.reasons) do lines[#lines+1]='  '..reason end
        if #row.lost>0 then lines[#lines+1]='  Optional loss: '..table.concat(row.lost,', ') end
        if #row.gained>0 then lines[#lines+1]='  Optional gain: '..table.concat(row.gained,', ') end
    end
    if r.review and r.review.unavailable then
        lines[#lines+1]='Review unavailable. Check diagnostics.'
    elseif r.review and #r.review.items>0 then
        lines[#lines+1]=('Affected mods   New blocks %d   Optional losses %d   Retest %d'):format(
            r.review.counts.blocked,r.review.counts.lost,r.review.counts.check)
        for _,v in ipairs(r.review.items) do
            lines[#lines+1]=('  %s  %s  %s%s%s%s'):format(v.kind,v.via,table.concat(v.chain,' -> '),
                v.truncated and ' ... '..(v.source or '') or '',v.range and '  '..v.range or '',
                #v.host>0 and '  '..table.concat(v.host,', ') or '')
        end
    end
    lines[#lines+1]='Registered declarations only. Open anvilweave ui watch for details.'
    return table.concat(lines,'\n')
end
