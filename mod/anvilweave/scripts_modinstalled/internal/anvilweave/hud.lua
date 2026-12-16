--@ module=true
-- Overlay views of existing panel controls. The manager and HUD share one
-- settings store, one validation path and the same list/action identities.
local controls=reqscript('internal/anvilweave/controls')
local settings=reqscript('internal/anvilweave/settings')
local ui=reqscript('internal/anvilweave/host-ui')
local allowed={x=true,y=true,width=true,height=true,title=true,layer=true,resource=true}
local function integer(v,lo,hi)
    return type(v)=='number' and math.tointeger(v) and v>=lo and v<=hi
end

function new(owner,page,opts,renderer)
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain HUD options')
    for k in pairs(opts) do assert(allowed[k],'unknown HUD option '..tostring(k)) end
    assert(opts.width==nil or integer(opts.width,18,52),'HUD width must be 18..52')
    assert(opts.height==nil or integer(opts.height,5,19),'HUD height must be 5..19')
    for _,v in pairs({x=opts.x,y=opts.y}) do
        assert(integer(v,-65535,65535),'expected HUD coordinates in -65535..65535')
    end
    if opts.title~=nil then controls.check_button(opts.title) end
    return {owner=owner,page=page,renderer=renderer,title=opts.title or page,
        width=opts.width or 34,height=opts.height or 13,x=opts.x,y=opts.y,
        first=1,generation=0}
end

local function changed(s)
    s.generation=s.generation+1
    s.preview=nil
end

local function back(s)
    s.section=nil
    s.first=s.saved or 1
    s.saved=nil
    changed(s)
end

-- Only regroup when the declaration set or available column count changes.
local function refresh(s,w)
    local columns=math.max(1,w//14)
    local m=s.owner
    if s.section and m.controls[s.section.key]~=s.section then back(s) end
    if s.rows and s.revision==m.control_revision and s.columns==columns then return end
    local rows,buttons={},{}
    for _,r in pairs(m.controls) do
        if r.page==s.page then rows[#rows+1]=r end
    end
    table.sort(rows,function(a,b) return a.order<b.order end)
    for k,b in pairs(m.buttons) do
        if (b.page or 'General')==s.page then buttons[#buttons+1]=k end
    end
    table.sort(buttons)
    for i,k in ipairs(buttons) do
        if (i-1)%columns==0 then rows[#rows+1]={kind='buttons'} end
        table.insert(rows[#rows],{key=k,entry=m.buttons[k]})
    end
    s.revision,s.columns,s.rows=m.control_revision,columns,rows
end

local function bound(n,space,size)
    if n<0 then n=space+n+1-size end
    return math.max(0,math.min(n,space-size))
end

-- Prefer the upper right. Only test corners formed by existing rectangles,
-- never scan the map or the entire UI grid. Explicit anchors reserve space.
local function free(view,w,h,used,top)
    local xs={view.width-w}
    for _,b in ipairs(used) do
        if b.x>=w then xs[#xs+1]=b.x-w end
    end
    table.sort(xs,function(a,b) return a>b end)
    for _,x in ipairs(xs) do
        local y=top
        while y+h<=view.height do
            local bottom=y
            for _,b in ipairs(used) do
                if x<b.x+b.w and b.x<x+w and y<b.y+b.h and b.y<y+h then
                    bottom=math.max(bottom,b.y+b.h)
                end
            end
            if y==bottom then return x,y end
            y=bottom
        end
    end
end

local function place(s,x,y,w,h,n,count)
    local old=s.box
    if not old or old.x~=x or old.y~=y or old.w~=w or old.h~=h then changed(s) end
    s.box={x=x,y=y,w=w,h=h}
    s.first=math.max(1,math.min(s.first,n-count+1))
    s.count,s.total=count,n
end

-- Window panes share the HUD's control identities and editing semantics.
-- Each pane owns its scroll position, submenu and hit-area namespace.
function mount(s,f,prefix,x,y,w,h)
    s.prefix=prefix
    refresh(s,w)
    local r=s.section
    local n=r and #(r.rows or r.field.choices) or #s.rows
    place(s,x,y,w,h,n,(h-3)//2)
    draw(s,f)
end

local function arrange(s,view,used,fixed)
    local w,height=math.min(view.width,s.width),math.min(view.height,s.height)
    s.measured=true
    if w<18 or height<5 then s.box=nil;return end
    refresh(s,w)
    local r=s.section
    local n=r and #(r.rows or r.field.choices) or #s.rows
    local count=math.min((height-3)//2,math.max(n,1))
    local h=3+count*2
    local x,y
    if fixed then x,y=bound(s.x or -1,view.width,w),bound(s.y or 0,view.height,h)
    else
        -- Leave the top status bar clear when the viewport permits.
        x,y=free(view,w,h,used,6)
        if not x then x,y=free(view,w,h,used,0) end
    end
    if not x then s.box=nil;return end
    place(s,x,y,w,h,n,count)
    used[#used+1]=s.box
end

function layout(view,entries,active,renderer,stop)
    local used
    for pass=1,2 do
        for _,e in ipairs(entries) do
            local s=e.hud
            if s and (s.x~=nil or s.y~=nil)==(pass==1) then
                if active(renderer,e) then
                    used=used or {}
                    local ok,err=pcall(arrange,s,view,used,pass==1)
                    if not ok then stop(renderer,e,err) end
                else s.box,s.preview=nil,nil end
            end
        end
    end
end

function report(s,state,err)
    local b=s.box
    local r=s.section
    local row={owner=s.owner.id,page=s.page,state=state,section=r and r.kind or 'controls',
        section_key=r and r.key,last_error=err}
    if state=='active' then
        if b then
            row.x,row.y,row.width,row.height=b.x,b.y,b.w,b.h
            row.first,row.last,row.total=s.total==0 and 0 or s.first,
                math.min(s.total,s.first+s.count-1),s.total
        else row.state=s.measured and 'no_space' or 'pending' end
    end
    return row
end

local function label(s,text,legacy)
    local result=legacy and ui.utf_label(text) or controls.caption(s.owner,text)
    return (result:gsub('%c',' '))
end

-- A non-ASCII glyph may take two columns and two rows. Conservative clipping
-- keeps even a mix of native text and bitmap glyphs inside its column.
function clip(text,width)
    if not text:find('[\128-\255]') then return text:sub(1,width) end
    local cells=0
    for i,c in utf8.codes(text) do
        cells=cells+(c<128 and 1 or 2)
        if cells>width then return text:sub(1,i-1) end
    end
    return text
end

local function overflow(text,w)
    if clip(text,w)~=text then return text end
end

local function line(f,x,y,w,text,color,fallback)
    local value=clip(text,w)
    if value=='' then return end
    local alt=fallback and fallback:gsub('[^ -~]','?'):sub(1,w) or '?'
    f:text(x,y,value,color,alt~='' and alt or '?')
end

local function scroll(s,amount)
    local first=math.max(1,math.min(s.total-s.count+1,s.first+amount))
    if first~=s.first then
        s.first=first
        changed(s)
    end
end

local function target(s,f,key,x,y,w,h,handler,tip,drag)
    local generation=s.generation
    local function dispatch(e)
        if generation~=s.generation then return end
        if e.kind=='scroll' then
            scroll(s,e.delta*(e.page and s.count or 1))
        elseif handler then handler(e) end
    end
    f:region((s.prefix or '')..key,x,y,w,h,dispatch,{scroll=s.total>s.count,drag=drag,
        keyboard=handler~=nil and not drag,tooltip=tip and clip(tip,120) or nil})
end

local function edit(s,r,value,revision)
    if s.owner.controls[r.key]~=r or r.revision~=revision then return end
    controls.change(s.owner,r.key,value,false,s.renderer.invoke,
        {key=r.key,entry=r,revision=revision})
end

local function action(s,r,key,button,index)
    local row=index and r.rows[index]
    local item={entry=r,key=key,button=button,index=index,row_id=row and row.id}
    return function()
        local source=button and s.owner.buttons or s.owner.controls
        if source[key]==r then controls.run(s.owner,item,s.renderer.invoke) end
    end
end

local function slider(s,f,r,x,y,w,title,tip)
    local lo,hi=settings.range(r.field)
    local span=math.max(8,w//2)
    local start=x+w-span
    local revision=r.revision
    local key='slider.'..r.key
    local function adjust(e)
        if e.kind=='activate' then return end
        if e.kind=='cancel' then s.preview=nil;return end
        if e.kind=='press' then s.preview={entry=r,revision=revision} end
        local p=s.preview
        if not p or p.entry~=r or p.revision~=r.revision or s.owner.controls[r.key]~=r then return end
        p.value=settings.sliderValue(r.field,(e.x-start)/(span-1))
        if e.kind=='release' then
            s.preview=nil
            edit(s,r,p.value,p.revision)
        end
    end
    local p=s.preview
    local value=p and p.entry==r and p.revision==revision and p.value or r.value
    local pos=math.max(0,math.min(span-1,math.floor((value-lo)/(hi-lo)*(span-1)+0.5)))
    line(f,x,y,w-span-1,title,15,r.key)
    line(f,start,y,span,('%g'):format(value),14)
    f:text(start,y+1,('-'):rep(pos)..'#'..('-'):rep(span-1-pos),11)
    target(s,f,key,start,y,span,2,adjust,tip or overflow(title,w-span-1),true)
end

local function choice(s,r,value)
    return label(s,r.labels and r.labels[value] or tostring(value))
end

local function control(s,f,r,x,y,w)
    if r.kind=='buttons' then
        local width=(w+1)//#r
        for i,b in ipairs(r) do
            local entry=b.entry
            local bx=x+(i-1)*width
            local bw=i==#r and x+w-bx or width-1
            local title=label(s,entry.label,not entry.page)
            line(f,bx,y,bw,'['..clip(title,bw-2)..']',11,b.key)
            local tip=entry.help and label(s,entry.help,not entry.page) or overflow(title,bw-2)
            target(s,f,'button.'..b.key,bx,y,bw,2,action(s,entry,b.key,true),tip)
        end
        return
    end
    local title=label(s,r.label)
    local tip=r.help and label(s,r.help)
    local kind,key,revision=r.kind,r.key,r.revision
    if kind=='slider' then
        slider(s,f,r,x,y,w,title,tip)
    elseif kind=='toggle' then
        local value=r.value
        line(f,x,y,3,value and '[x]' or '[ ]',value and 10 or 7)
        line(f,x+4,y,w-4,title,15,key)
        target(s,f,'toggle.'..key,x,y,w,2,function()
            edit(s,r,not value,revision)
        end,tip or overflow(title,w-4))
    elseif kind=='status' then
        local colors={info=11,warning=14,error=12,ok=10}
        line(f,x,y,w,title..'  '..label(s,r.value),colors[r.level],key)
    elseif kind=='progress' then
        local percent=math.floor(r.value/r.total*100+0.5)
        line(f,x,y,w-5,title,15,key)
        line(f,x+w-4,y,4,percent..'%',10)
    else
        local value=kind=='list' and tostring(#r.rows) or choice(s,r,r.value)
        local split=math.floor(w*0.5)
        line(f,x,y,split,title,15,key)
        line(f,x+split+1,y,w-split-3,value,11,key)
        f:text(x+w-1,y,kind=='list' and '>' or 'v',14)
        target(s,f,kind..'.'..key,x,y,w,2,function()
            if s.owner.controls[key]~=r then return end
            s.saved,s.section,s.first=s.first,r,1
            if kind=='dropdown' then
                for j,v in ipairs(r.field.choices) do
                    if v==r.value then s.first=j;break end
                end
            end
            changed(s)
        end,tip or overflow(title,split) or overflow(value,w-split-3))
    end
end

local function entry(s,f,r,index,x,y,w)
    if r.kind=='dropdown' then
        local value,revision=r.field.choices[index],r.revision
        local title=choice(s,r,value)
        line(f,x,y,3,r.value==value and '(*)' or '( )',11)
        line(f,x+4,y,w-4,title,15,tostring(index))
        target(s,f,'choice.'..index,x,y,w,2,function()
            edit(s,r,value,revision)
            back(s)
        end,overflow(title,w-4))
    else
        local row=r.rows[index]
        local title=label(s,row.label)
        line(f,x,y,w,title,r.action and 11 or 7,tostring(row.id))
        local fn=r.action and action(s,r,r.key,false,index)
        target(s,f,'row.'..index,x,y,w,2,fn,row.detail and label(s,row.detail) or overflow(title,w))
    end
end

function draw(s,f)
    local b=s.box
    if not b then return end
    if s.preview and not s.renderer.input.capture then s.preview=nil end
    local x,y,w,h=b.x,b.y,b.w,b.h
    if not s.prefix then
        local blank=(' '):rep(w)
        for i=0,h-1 do f:text(x,y+i,blank,7) end
    end
    target(s,f,'surface',x,y,w,h)
    local r=s.section
    if r then
        f:text(x+1,y,'<',14)
        target(s,f,'back',x,y,3,2,function() back(s) end,'Back')
    end
    local left=r and 3 or 1
    line(f,x+left,y,w-left-(s.prefix and 1 or 4),label(s,r and r.label or s.title),14,s.page)
    if not s.prefix then
        f:text(x+w-4,y,'[x]',12)
        target(s,f,'close',x+w-4,y,4,2,function()
            s.renderer:hide_hud(s.owner,s.page)
        end,'Close')
    end
    local last=math.min(s.total,s.first+s.count-1)
    if s.total==0 then f:text(x+1,y+2,'Empty',7) end
    for i=s.first,last do
        local sy=y+2+(i-s.first)*2
        if r then entry(s,f,r,i,x+1,sy,w-2)
        else control(s,f,s.rows[i],x+1,sy,w-2) end
    end
    local bottom=y+h-1
    if s.total>s.count then
        local function nav(key,col,text,step,enabled)
            f:text(col,bottom,text,enabled and 11 or 8)
            if enabled then
                target(s,f,key,col,bottom,3,1,function() scroll(s,step) end)
            end
        end
        nav('prev',x+1,'[<]',-s.count,s.first>1)
        nav('next',x+w-4,'[>]',s.count,last<s.total)
        local index=('%d-%d/%d'):format(s.first,last,s.total)
        line(f,x+math.max(5,(w-#index)//2),bottom,w-10,index,7)
    else
        f:text(x,bottom,('-'):rep(w),8)
    end
end
