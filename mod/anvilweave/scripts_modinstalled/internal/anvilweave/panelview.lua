-- Rendering and navigation for the shared Panels tab. Never poll mod code
-- from onRenderBody. The current row is rebuilt on selection or refresh.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local widgets=host_ui.widgets()
local glyphs=reqscript('internal/anvilweave/glyphs')
local settings=reqscript('internal/anvilweave/settings')
local runtime=reqscript('internal/anvilweave/runtime')
local editor=reqscript('internal/anvilweave/editor')

local function prepare(text)
    if not text then return end
    local ok,line=pcall(glyphs.prepare,text)
    if ok then return line end
end

local function clip(s,w)
    return #s>w and s:sub(1,w-3)..'...' or s
end

-- Limit a label to two terminal rows, including full-width glyphs.
local function tokens(s,width)
    if not s then return end
    local line=prepare(s)
    if not line then return end
    local n=0
    for i,g in ipairs(line) do
        n=n+g.width
        if n>width then s=s:sub(1,utf8.offset(s,i)-1);break end
    end
    local t=glyphs.tokens(s,width)
    if t then table.insert(t,1,{text=' '}) end
    return t
end

function choice(item,pen)
    if not item.kind then return end
    local name=tokens(item.unicode,23) or {{text=' '..clip(item.title,24)..' '}}
    local sub=item.sub
    if item.kind=='toggle' then sub=item.value and '[x] On' or '[ ] Off'
    elseif item.kind=='dropdown' then sub='v  '..sub
    elseif item.kind=='progress' then sub=('%d%%   %s'):format(math.floor(item.fraction*100+0.5),sub)
    elseif item.kind=='button' then sub='> Run' end
    name[#name+1]=NEWLINE
    name[#name+1]={text=' '..clip(sub,24),pen=pen}
    return name
end

local colors={WARNING=COLOR_YELLOW,BLOCKED=COLOR_LIGHTRED,READY=COLOR_LIGHTGREEN,INFO=COLOR_LIGHTCYAN}
Preview=defclass(Preview,widgets.Widget)
Preview.ATTRS{submit=DEFAULT_NIL,change=DEFAULT_NIL}

function Preview:set(item)
    self.visible=item~=nil
    self.item=item
    if not item then return end
    self.heading=prepare(item.unicode)
    self.value_line=prepare(item.status_utf or item.choice_utf)
    self.help=prepare(item.help_utf)
end

function Preview:onInput(keys)
    local item=self.item
    if not item or not item.action or not keys._MOUSE_L then return false end
    local x,y=self:getMousePos()
    if not x or y<2 or y>4 then return false end
    if item.kind=='slider' and y==3 then
        local w=math.max(1,self.frame_body.width-3)
        self.change(item,settings.sliderValue(item.field,(x-1)/w))
    else
        self.submit()
    end
    return true
end

local function bar(dc,width,fraction,slider)
    local n=width-2
    local count=math.floor((slider and n-1 or n)*fraction+0.5)
    dc:seek(0,3):string('[',COLOR_GREY):string(('='):rep(count),COLOR_LIGHTCYAN)
    if slider then dc:string('#',COLOR_YELLOW) end
    dc:string(('-'):rep(n-count-(slider and 1 or 0)),COLOR_DARKGREY):string(']',COLOR_GREY)
end

function Preview:onRenderBody(dc)
    local r=self.item
    if not r then return end
    local w,h=self.frame_body.width,self.frame_body.height
    if w<8 or h<4 then return end
    if self.heading then glyphs.draw(dc,self.heading,0,0,w,2)
    else dc:seek(0,0):string(clip(r.title,w),COLOR_YELLOW) end
    local x,y=self:getMousePos()
    local highlight=x and y>=2 and y<=4 and r.action
    local pen=highlight and COLOR_WHITE or colors[r.state] or COLOR_LIGHTCYAN
    if r.kind=='toggle' then
        dc:seek(0,3):string(r.value and '[x]  ON' or '[ ]  OFF',r.value and COLOR_LIGHTGREEN or pen)
    elseif r.kind=='progress' or r.kind=='slider' then
        if r.kind=='slider' then
            local lo,hi=settings.range(r.field)
            bar(dc,w,(r.value*1.0-lo)/(hi*1.0-lo),true)
            dc:seek(0,2):string(clip(('%g   /   %g to %g'):format(r.value,lo,hi),w),pen)
        else
            bar(dc,w,r.fraction,false)
            dc:seek(0,2):string(clip(('%s    %d%%'):format(r.sub,math.floor(r.fraction*100+0.5)),w),pen)
        end
    elseif r.kind=='dropdown' or r.kind=='status' then
        dc:seek(0,3):string(r.kind=='dropdown' and '[v]' or '(*)',pen)
        if self.value_line then glyphs.draw(dc,self.value_line,4,2,w-4,2)
        else dc:seek(4,3):string(clip(r.sub,w-4),pen) end
    else
        local msg=r.action and ('[ '..r.action..' ]  '..r.sub) or r.sub
        dc:seek(0,3):string(clip(msg,w),pen)
    end
    if h<=5 then return end
    dc:seek(0,5):string(('-'):rep(w),COLOR_DARKGREY)
    local detail=r.detail
    if self.help then
        local used=glyphs.draw(dc,self.help,0,6,w,math.max(0,h-6))
        detail=detail:match('^(.-)\n\n') or ''
        if detail~='' and 7+used<h then dc:seek(0,7+used):string(clip(detail,w),COLOR_GREY) end
        return
    end
    local line=6
    for s in (detail..'\n'):gmatch('([^\n]*)\n') do
        repeat
            if line>=h then return end
            dc:seek(0,line):string(s:sub(1,w),r.state=='WARNING' and COLOR_YELLOW or COLOR_GREY)
            s,line=s:sub(w+1),line+1
        until s==''
    end
end

local function update(w,selected)
    w:selectPage(w.page,nil,selected)
end

function move(w,step)
    local p=w.panel
    if not p or p.count<2 then return end
    local n=(p.number-1+step)%p.count+1
    if p.list then p.number=n
    else p.page,w.query=p.sections[n],nil end
    update(w)
end

function filter(w)
    local p=w.panel
    if not p or not p.groups then return end
    local i=0
    for j,label in ipairs(p.groups) do if label==p.group then i=j end end
    p.group,p.number=p.groups[i+1],1
    update(w)
end

function back(w)
    if w.panel and w.panel.list then
        local key=w.panel.list
        w.query,w.panel.list=nil,nil
        update(w,w.scope..'/control/'..key)
    else
        w.parent_view:refresh('panels')
    end
end

function change(w,item,value,reset)
    w:guard(function()
        local _,ok=runtime.set_control(item,value,reset)
        if w.pages[w.page].id~='panels' or w.scope~=item.owner then return end
        update(w,item.id)
        if not ok then w:message('Saved. Change callback failed. See Performance.',COLOR_YELLOW)
        else w:message('Updated. Save the game to keep changes.',COLOR_LIGHTGREEN) end
    end)
end

function submit(w,item)
    if not w.scope then
        w.parent_view:refresh('panels',item.owner,item.page)
    elseif item.kind=='list' then
        w.panel.list,w.panel.number,w.query=item.key,1,nil
        update(w)
    elseif item.field then
        local function apply(value) change(w,item,value,false) end
        if item.choices then
            local list,selected={},1
            for i,c in ipairs(item.choices) do
                list[i]={text=tokens(c.unicode,36) or clip(c.label,38),value=c.value}
                if c.value==item.value then selected=i end
            end
            editor.choose(clip(item.title,42),list,selected,apply)
        else editor.edit(clip(item.title,42),item.field,item.value,apply) end
    else
        local result=runtime.run_control(item)
        if w.pages[w.page].id~='panels' or w.scope~=item.owner then return end
        update(w,item.id)
        if type(result)=='string' then w:message(result,COLOR_LIGHTGREEN) end
    end
end
