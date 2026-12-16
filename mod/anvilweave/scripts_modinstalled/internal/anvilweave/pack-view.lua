--@ module=true
-- Build the Packs page on demand. Rows hold display data and an opaque
-- revision token, never references to media declarations or active owners.
local registry=reqscript('internal/anvilweave/registry')
local runtime=reqscript('internal/anvilweave/runtime')
local function sorted(map)
    local keys={}
    for k in pairs(map) do keys[#keys+1]=k end
    table.sort(keys)
    return keys
end

local function media_row(slot,p,revision)
    local path=slot.path
    local choice=p.choices[path]
    local missing=choice and choice~=slot.target and
        (p.disabled[choice] or not slot.options[choice] or slot.options[choice].invalid)
    local conflict=slot.reason
    local ids=sorted(slot.options)
    local choices={{text='Automatic',value=false},{text='Original / '..slot.target,value=slot.target}}
    local selected=choice==slot.target and 2 or 1
    local preview={slot.source}
    if slot.source~=slot.target then preview[#preview+1]=slot.target end
    local lines={'Mod   '..slot.target,'Using   '..slot.source}
    if missing then table.insert(lines,'Saved source unavailable   '..choice)
    elseif choice then table.insert(lines,'Pinned   '..choice) end
    if conflict then
        table.insert(lines,conflict=='resource_animation' and 'Incompatible preset. Original in use.'
            or 'Tied overrides. Original in use.')
    end
    table.insert(lines,'')
    for _,id in ipairs(ids) do
        local status=p.disabled[id] and 'off' or 'priority '..(p.priority[id] or 0)
        if slot.options[id].invalid then status='invalid' end
        table.insert(lines,id..'  /  '..status)
        if not p.disabled[id] and not slot.options[id].invalid then
            table.insert(choices,{text=id,value=id})
            if choice==id then selected=#choices end
        end
        if id~=slot.source then table.insert(preview,id) end
    end
    local state=conflict or missing
    local mode=state and 'Check' or choice and 'Pinned' or 'Auto'
    return {id=path,owner=slot.target,title=slot.key,sub=slot.kind..'  /  '..mode,
        detail=table.concat(lines,'\n'),search=path,state=state and 'WARNING' or choice and 'READY' or nil,
        action=not p.problem and (#ids>0 or choice) and 'Choose' or nil,
        revision=revision,previews=preview,choices=choices,selected=selected}
end

function content(scope)
    local index=registry.pack_index()
    local p=index.prefs
    local rows,keys={},{}
    local counts={}
    for path,slot in pairs(index.slots) do
        for id in pairs(slot.options) do counts[id]=(counts[id] or 0)+1 end
        if not scope or slot.target==scope or slot.options[scope] then keys[#keys+1]=path end
    end
    for id,mod in pairs(index.providers) do
        if not scope or scope==id or mod.targets[scope] then
            local enabled,priority=not p.disabled[id],p.priority[id] or 0
            local detail={'Version   '..mod.version,'Overrides   '..(counts[id] or 0),
                'For   '..table.concat(sorted(mod.targets),', '),'',
                'Higher priority wins. Equal priorities keep the original on conflict.',
                'A per-item choice takes precedence while its pack is enabled.'}
            rows[#rows+1]={id='provider/'..id,owner=id,title=id,pack=id,priority=priority,
                state=enabled and 'READY' or nil,sub=(enabled and 'On' or 'Off')..'  /  Priority '..priority,
                detail=table.concat(detail,'\n'),action=not p.problem and (enabled and 'Disable' or 'Enable') or nil,
                operation=enabled and 'disable' or 'enable',revision=index.revision}
        end
    end
    table.sort(rows,function(a,b)
        if a.priority~=b.priority then return a.priority>b.priority end
        return a.id<b.id
    end)
    local total=#rows
    table.sort(keys,function(a,b)
        local x,y=index.slots[a],index.slots[b]
        if (not x.reason)~=(not y.reason) then return not not x.reason end
        return a<b
    end)
    for _,path in ipairs(keys) do
        rows[#rows+1]=media_row(index.slots[path],p,index.revision)
    end
    local heading=('%d packs   /   %d resources   /   %s'):format(total,#keys,scope or 'This fortress')
    if p.problem then
        heading='Read only. Saved pack preferences could not be read.'
        table.insert(rows,1,{id='error',title='Preferences unavailable',sub='Defaults in use',
            state='WARNING',detail='No saved values were changed.\n\n'..p.problem})
    end
    return rows,heading,'No resource packs found. Install Demo and Luna Chimes to try this page.'
end

local function change(w,item,action,key,value)
    w:guard(function()
        assert(w.item==item,'Selection changed. Refresh Packs.')
        local _,changed,failed=runtime.change_pack(action,key,value,item.revision)
        w:selectPage(w.page,nil,item.id)
        if failed>0 then
            w:message(('Updated. Check %d bindings in anvilweave packs.'):format(failed),COLOR_YELLOW)
        else
            w:message(('Updated %d bindings. Save the game to keep changes.'):format(changed),COLOR_LIGHTGREEN)
        end
    end)
end

function submit(w,item)
    if item.pack then return change(w,item,item.operation,item.pack) end
    reqscript('internal/anvilweave/editor').choose('Source / '..item.title:sub(1,26),
        item.choices,item.selected,function(value)
            change(w,item,'choose',item.id,value or nil)
        end)
end

function priority(w,item)
    reqscript('internal/anvilweave/editor').edit('Pack priority',
        {default=0,min=0,max=999,integer=true},item.priority,
        function(n) change(w,item,'priority',item.pack,n) end)
end

function reset(w,item)
    local editor=reqscript('internal/anvilweave/editor')
    editor.close()
    editor.active=reqscript('internal/anvilweave/host-ui').dialogs().showYesNoPrompt(
        'Restore pack defaults','Enable all packs and clear all priorities and source choices\nfor this fortress?',
        COLOR_YELLOW,function() editor.active=nil;change(w,item,'reset') end,
        function() editor.active=nil end)
end
