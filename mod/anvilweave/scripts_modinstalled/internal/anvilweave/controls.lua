-- Session-scoped components. Store only user choices, never controls or callbacks.
--@ module=true
local settings=reqscript('internal/anvilweave/settings')
local storage=reqscript('internal/anvilweave/storage')
local data=reqscript('internal/anvilweave/data')
local locale=reqscript('internal/anvilweave/localization')
local allowed={
    slider={default=true,step=true,integer=true,changed=true},
    toggle={default=true,changed=true},dropdown={default=true,changed=true,labels=true},
    progress={},status={},list={},
}
local levels={ok='READY',warning='WARNING',error='BLOCKED',info='INFO'}
local function plain(t)
    return type(t)=='table' and not getmetatable(t)
end
local function text(s)
    assert(type(s)=='string' and #s<=240 and utf8.len(s) and s:find('%S') and not s:find('%c')
        and not s:find('\237[\160-\191]') and (#s<=129 or not s:match('^@[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$')),
        'expected single-line UTF-8 text up to 240 bytes')
    return s
end
function check_button(label,help)
    text(label)
    if help~=nil then text(help) end
end
local function name(s)
    assert(type(s)=='string' and s:match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$'),'invalid panel key')
    return s
end
local function sorted(t)
    local out={}
    for k in pairs(t) do out[#out+1]=k end
    table.sort(out)
    return out
end
local function path(client,key)
    return 'anvilweave.controls/'..client.id..'/'..key
end
local function read(client,r)
    local value=data.read(path(client,r.key),r.field.default)
    local ok=pcall(settings.checkValue,r.key,r.field,value)
    if ok then return value,false end
    -- A newer declaration may retire an old choice. Don't rewrite on read.
    return r.field.default,true
end
local function rows(entries)
    assert(plain(entries),'expected a list of rows')
    local out,seen,groups,n={},{},{},0
    for i,row in pairs(entries) do
        assert(math.type(i)=='integer' and i>0 and i<=#entries and plain(row),'expected a dense list')
        for k in pairs(row) do
            assert(k=='id' or k=='label' or k=='detail' or k=='group','unknown list row option')
        end
        local id=row.id
        assert(math.type(id)=='integer' or type(id)=='string' and name(id),'expected row ID')
        assert(not seen[tostring(id)],'duplicate row ID '..id)
        seen[tostring(id)]=true
        local group=row.group
        if group~=nil then groups[name(group)]=true end
        if row.detail~=nil then text(row.detail) end
        out[i]={id=id,label=text(row.label),detail=row.detail,group=group}
        n=n+1
    end
    assert(n==#entries,'expected a dense list')
    return out,sorted(groups)
end

function define(client,kind,key,label,opts,a,b)
    storage.writable()
    if opts==nil then
        opts={}
    elseif (kind=='toggle' and type(opts)=='boolean') or (kind=='slider' and type(opts)=='number') then
        opts={default=opts}
    end
    assert(plain(opts),'expected plain control options')
    for k in pairs(opts) do
        assert(k=='page' or k=='help' or allowed[kind][k],'unknown '..kind..' option '..tostring(k))
    end
    if opts.help~=nil then text(opts.help) end
    assert(opts.changed==nil or type(opts.changed)=='function','expected changed callback')
    local old=client.controls[name(key)]
    local r={kind=kind,key=key,label=text(label),page=opts.page==nil and 'General' or name(opts.page),
        help=opts.help,changed=opts.changed}
    if kind=='slider' then
        assert(type(a)=='number' and type(b)=='number' and a<b,'expected ascending slider bounds')
        local step=opts.step
        if step==nil then step=math.min(1,b*1.0-a) end
        r.field={min=a,max=b,step=step,integer=opts.integer,default=a}
    elseif kind=='toggle' then
        r.field={default=false}
    elseif kind=='dropdown' then
        assert(plain(a) and #a>0,'expected nonempty choices')
        r.field={default=a[1],choices=a}
    elseif kind=='progress' then
        assert(type(a)=='number' and type(b)=='number' and a>=0 and a<=b and b>0 and b<math.huge,
            'expected 0 <= progress <= total with positive finite total')
        r.value,r.total=a,b
    elseif kind=='status' then
        r.value=text(a)
        r.level=b==nil and 'info' or b
        assert(levels[r.level],'expected ok, info, warning or error')
    elseif kind=='list' then
        assert(b==nil or type(b)=='function','expected a list action')
        r.rows,r.groups=rows(a)
        r.action=b
    end
    if r.field then
        local f=r.field
        if opts.default~=nil then f.default=opts.default end
        if kind=='toggle' then assert(type(f.default)=='boolean','expected boolean default') end
        settings.validate{config={[key]=f}}
        if f.choices then
            local copy={}
            for i,v in ipairs(f.choices) do
                if type(v)=='string' then text(v) end
                copy[i]=v
            end
            f.choices=copy
            if opts.labels~=nil then
                assert(plain(opts.labels),'expected a map of choice labels')
                r.labels={}
                for v,s in pairs(opts.labels) do
                    settings.checkValue(key,f,v)
                    r.labels[v]=text(s)
                end
            end
        end
        r.value,r.invalid=read(client,r)
    end
    if old then r.order=old.order
    else client.control_order=client.control_order+1;r.order=client.control_order end
    client.controls[key]=r
    client.control_revision=(client.control_revision or 0)+1
    return r.value
end

function value(client,key)
    local r=assert(client.controls[name(key)],'unknown control')
    assert(r.field,'expected editable control')
    return r.value
end

local function check(client,item)
    local source=item.button and client.buttons or client.controls
    local entry=source[item.key]
    assert(entry and entry==item.entry,'Control changed. Refresh the panel.')
    return entry
end

local function callback(invoke,client,r,fn,...)
    assert(not r.busy,'recursive panel action')
    r.busy=true
    local ok,result=invoke({owner=client,label='panel/'..(r.key or r.label),fn=fn,retry=true},client,...)
    r.busy=nil
    return ok,result
end

function change(client,key,new_value,reset,invoke,item)
    storage.writable()
    local r=item and check(client,item) or assert(client.controls[name(key)],'unknown control')
    assert(r.field and not r.busy,'expected an idle editable control')
    if item then assert(item.revision==r.revision,'Value changed. Refresh the panel.') end
    if reset then new_value=r.field.default end
    settings.checkValue(key,r.field,new_value)
    local old=r.value
    if not reset and not r.invalid and old==new_value then return old,true end
    local p=path(client,key)
    if reset then
        if data.read(p)~=nil then assert(data.delete(p)~=false,'control reset failed') end
    else data.write(p,new_value) end
    r.value,r.invalid,r.revision=new_value,false,(r.revision or 0)+1
    local ok=true
    if r.changed and old~=new_value then ok=callback(invoke,client,r,r.changed,new_value,old) end
    return new_value,ok
end

function run(client,item,invoke)
    local r=check(client,item)
    assert(r.action,'no action for this row')
    local ok,result
    if item.button then ok,result=callback(invoke,client,r,r.action)
    else
        local row=r.rows[item.index]
        assert(row and row.id==item.row_id,'List changed. Refresh the panel.')
        ok,result=callback(invoke,client,r,r.action,row.id)
    end
    if not ok then error('Panel action failed. See anvilweave performance.',0) end
    return result
end

local function pages(client)
    local groups={}
    for _,collection in ipairs{client.controls,client.buttons} do
        for _,r in pairs(collection) do
            local page=r.page or 'General'
            groups[page]=(groups[page] or 0)+1
        end
    end
    local names=sorted(groups)
    for i,p in ipairs(names) do
        if p=='General' then table.remove(names,i);table.insert(names,1,p);break end
    end
    return names,groups
end

function index(clients)
    local out={}
    for _,owner in ipairs(sorted(clients)) do
        local names,counts=pages(clients[owner])
        for _,page in ipairs(names) do
            out[#out+1]={owner=owner,page=page,count=counts[page]}
        end
    end
    return out
end

function caption(client,s)
    if s:sub(1,1)=='@' and s:sub(2):match('^[a-zA-Z0-9_][a-zA-Z0-9_.%-]*$') then
        return (client:t(s:sub(2)):gsub('%c',' '))
    end
    return s
end
local function native(client,s)
    if not s:find('[\128-\255]') then return s end
    local fallback,bitmap=locale.display(client,s,true)
    return fallback,bitmap and s or nil
end
local function item_for(client,key,r,button,row)
    local kind=button and 'button' or row and 'row' or r.kind
    local owner=client.id
    local raw=row and row.label or r.label
    -- Legacy action tabs accept DF native byte strings. Panel buttons use UTF-8.
    local legacy=button and not r.page
    local label=legacy and raw or caption(client,raw)
    local title,unicode
    if legacy then title=label else title,unicode=native(client,label) end
    local id=owner..'/'..(button and 'button/' or 'control/')..key
    if row then id=id..'/'..row.id end
    local item={id=id,owner=owner,key=key,kind=kind,entry=r,button=button,revision=r.revision,
        title=title,unicode=unicode,value=r.value,field=r.field,detail='',sub='',search=label}
    local sub,detail
    if r.field then
        local f=r.field
        sub=tostring(r.value)
        if kind=='dropdown' then
            item.choices={}
            for i,v in ipairs(f.choices) do
                local name=caption(client,r.labels and r.labels[v] or tostring(v))
                local shown,utf=native(client,name)
                item.choices[i]={label=shown,unicode=utf,value=v}
                if r.value==v then sub=shown;item.choice_utf=utf end
            end
        end
        item.action=kind=='toggle' and 'Toggle' or kind=='slider' and 'Adjust' or 'Choose'
        detail='Default  '..tostring(f.default)..'    /    '..key
        if kind=='dropdown' then detail='Choice    /    '..key end
        if r.invalid then
            item.state='WARNING'
            detail='Saved value incompatible. Using default. Ctrl-D to reset.'
        end
    elseif kind=='button' then
        sub,item.action='Action','Run'
    elseif kind=='progress' then
        sub=('%g / %g'):format(r.value,r.total)
        item.fraction=r.value/r.total
    elseif kind=='status' then
        sub,item.status_utf=native(client,caption(client,r.value))
        item.state=levels[r.level]
    elseif kind=='list' then
        sub,item.action=#r.rows..' entries','Browse'
    elseif row then
        sub=row.group or tostring(row.id)
        item.row_id=row.id
        if r.action then item.action='Select' end
    end
    local help=row and row.detail or r.help
    if help then
        local s=legacy and help or caption(client,help)
        item.search=item.search..' '..s
        if not legacy then s,item.help_utf=native(client,s) end
        detail=detail and (detail..'\n\n'..s) or s
    end
    item.detail,item.sub=detail or '',sub
    return item
end

local function listing(client,r,state,query)
    local matched,items={},{}
    local group=state.group
    local found=not group
    for _,g in ipairs(r.groups) do if group==g then found=true end end
    if not found then group=nil end
    local pattern=(query or ''):lower()
    if dfhack.df2utf and pattern:find('[\128-\255]') and not utf8.len(pattern) then
        pattern=dfhack.df2utf(pattern)
    end
    for i,row in ipairs(r.rows) do
        if (not group or group==row.group) and (pattern=='' or
                table.concat({row.id,caption(client,row.label),row.group or '',
                    row.detail and caption(client,row.detail) or ''},' '):lower():find(pattern,1,true)) then
            matched[#matched+1]=i
        end
    end
    local size=12
    local count=math.max(1,math.ceil(#matched/size))
    local page=math.min(count,math.max(1,state.number or 1))
    for i=(page-1)*size+1,math.min(page*size,#matched) do
        local index=matched[i]
        local item=item_for(client,r.key,r,false,r.rows[index])
        item.index=index
        items[#items+1]=item
    end
    local heading=('%s / %s   %d/%d   %d rows   %s'):format(client.id,r.key,page,count,#matched,group or 'All')
    return items,heading,'No rows. Use Ctrl-F to clear search or Ctrl-J to change group.',
        {page=r.page,list=r.key,number=page,count=count,groups=r.groups,group=group}
end

function content(clients,owner,state,query)
    local items={}
    if not owner then
        for _,p in ipairs(index(clients)) do
            items[#items+1]={id=p.owner..'/'..p.page,owner=p.owner,page=p.page,title=p.owner,
                sub=p.page..' / '..p.count,detail=p.owner..'\n\n'..p.page..'   /   '..p.count..' controls',
                action='Open'}
        end
        return items,'Mod panels    /    Open a section','No panels yet. Try anvilweave-demo panel.'
    end
    local client=clients[owner]
    if not client then return {},owner,'No active panel. Ctrl-G returns to all mods.' end
    state=state or {}
    local sections,counts=pages(client)
    local page=state.page or sections[1]
    if not page or not counts[page] then return {},owner,'Panel unavailable. Ctrl-G returns to all mods.' end
    if state.list then
        local r=client.controls[state.list]
        if r and r.kind=='list' and r.page==page then return listing(client,r,state,query) end
    end
    local ordered={}
    for _,r in pairs(client.controls) do if r.page==page then ordered[#ordered+1]=r end end
    table.sort(ordered,function(a,b) return a.order<b.order end)
    for _,r in ipairs(ordered) do items[#items+1]=item_for(client,r.key,r,false) end
    for _,key in ipairs(sorted(client.buttons)) do
        local b=client.buttons[key]
        if (b.page or 'General')==page then items[#items+1]=item_for(client,key,b,true) end
    end
    local pos=1
    for i,p in ipairs(sections) do if p==page then pos=i end end
    return items,('%s / %s   %d/%d   %d controls'):format(owner,page,pos,#sections,#items),nil,
        {page=page,number=pos,count=#sections,sections=sections}
end
