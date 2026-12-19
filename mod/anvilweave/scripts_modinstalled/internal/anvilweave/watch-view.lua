--@ module=true
local watch=reqscript('internal/anvilweave/compat-watch')
local actions={blocked='Newly blocked',lost='Optional loss',removed='No longer registered',
    review='Status changed',updated='Version changed',added='New registration',
    restored='Restored',gained='Optional restored'}
local hostnames={df='Dwarf Fortress',dfhack='DFHack',platform='Platform'}
local function delta(a,b) return (a or '-')..' -> '..(b or '-') end

function draw(item,line)
    local r,row=item.watch,item.change
    if row then
        line(item.sub,nil,item.state=='BLOCKED' and COLOR_LIGHTRED or COLOR_YELLOW)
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

function content()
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
    local items={first}
    for _,row in ipairs(r.mods) do
        local item={id=row.id,owner=row.id,title=row.id,sub=actions[row.action],watch=r,
            change=row,stamp=stamp,state=row.after=='blocked' and 'BLOCKED'
                or (row.action=='gained' or row.action=='restored') and 'READY' or 'WARNING'}
        if row.after~='absent' then item.action='Diagnose' end
        item.detail=detail(item)
        items[#items+1]=item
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
    lines[#lines+1]='Registered declarations only. Open anvilweave ui watch for details.'
    return table.concat(lines,'\n')
end
