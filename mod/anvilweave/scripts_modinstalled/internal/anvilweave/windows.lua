--@ module=true
-- Non-modal fortress windows. Only geometry is persisted. Page declarations,
-- scroll positions, focus and drag previews live in the current registration.
local hud=reqscript('internal/anvilweave/hud')
local controls=reqscript('internal/anvilweave/controls')
local data=reqscript('internal/anvilweave/data')
local Window={}
Window.__index=Window
local MAX_W,MAX_H=84,34

local function integer(v,min,max)
    return type(v)=='number' and math.tointeger(v) and min<=v and v<=max
end

local function plain(t)
    assert(type(t)=='table' and not getmetatable(t),'expected a plain window declaration')
end

local function fields(t,allowed)
    plain(t)
    for k in pairs(t) do assert(allowed[k],'unknown window option '..tostring(k)) end
end

local function sequence(t,min,max)
    plain(t)
    local count=0
    for i in pairs(t) do
        assert(integer(i,1,max),'expected a dense window array')
        count=count+1
    end
    assert(count>=min and count==#t,'wrong number of window elements')
    for i=1,count do assert(t[i]~=nil,'sparse window array') end
end

-- Compile each tab once. Minima include the separators between siblings.
local function compile(win,tab,spec,depth)
    if type(spec)=='string' then
        local name=win.renderer.name(spec)
        local index=#tab.panes+1
        assert(index<=8,'at most 8 panes per tab')
        local pane=hud.new(win.owner,name,nil,win.renderer)
        tab.panes[index]=pane
        return {pane=pane,prefix=('t%d.p%d.'):format(tab.index,index),w=18,h=5}
    end
    assert(depth<4,'layout exceeds four levels or contains a cycle')
    fields(spec,{row=true,column=true})
    assert((spec.row~=nil)~=(spec.column~=nil),'expected either row or column')
    local row=spec.row~=nil
    local list=row and spec.row or spec.column
    sequence(list,2,8)
    local node={row=row,w=0,h=0}
    for i,v in ipairs(list) do
        local child=compile(win,tab,v,depth+1)
        node[i]=child
        local gap=i==1 and 0 or 1
        if row then
            node.w,node.h=node.w+gap+child.w,math.max(node.h,child.h)
        else
            node.w,node.h=math.max(node.w,child.w),node.h+gap+child.h
        end
    end
    return node
end

local function valid_box(b)
    return type(b)=='table' and integer(b.x,0,65535) and integer(b.y,0,65535)
        and integer(b.w,20,MAX_W) and integer(b.h,8,MAX_H)
end

local function restore(win)
    local ok,box=pcall(data.read,win.path)
    if ok and box==nil then return end
    if ok and valid_box(box) then win.saved=box
    else win.save_error='Invalid or unavailable window record. Using declared dimensions.' end
end

local options={title=true,layout=true,tabs=true,x=true,y=true,width=true,height=true,
    remember=true,resource=true}
function new(owner,key,opts,renderer,offset)
    if opts==nil then opts={} end
    fields(opts,options)
    assert(opts.tabs==nil or opts.layout==nil,'use tabs or layout, not both')
    assert(opts.remember==nil or type(opts.remember)=='boolean','expected boolean remember')
    if opts.title~=nil then controls.check_button(opts.title) end
    if opts.resource~=nil then renderer.name(opts.resource) end
    for _,v in pairs({x=opts.x,y=opts.y}) do
        assert(integer(v,-65535,65535),'expected integer window coordinates')
    end
    assert(opts.width==nil or integer(opts.width,20,MAX_W),'window width must be 20..84')
    assert(opts.height==nil or integer(opts.height,8,MAX_H),'window height must be 8..34')
    local win=setmetatable({owner=owner,renderer=renderer,key=key,title=opts.title or key,
        path='anvilweave.windows/'..owner.id..'/'..key,remember=opts.remember~=false,
        index=1,tabs={},min_w=20,min_h=8,offset=offset},Window)
    local tabs=opts.tabs
    if tabs==nil then
        local layout=opts.layout
        if layout==nil then layout='General' end
        tabs={{title=win.title,layout=layout}}
    end
    sequence(tabs,1,12)
    for i,v in ipairs(tabs) do
        local title,layout
        if type(v)=='string' then title,layout=v,v
        else
            fields(v,{title=true,layout=true})
            title,layout=v.title,v.layout
            controls.check_button(title)
        end
        local tab={index=i,title=title,panes={}}
        tab.root=compile(win,tab,layout,0)
        win.tabs[i]=tab
        win.min_w=math.max(win.min_w,tab.root.w+2)
        win.min_h=math.max(win.min_h,tab.root.h+3+(#tabs>1 and 2 or 0))
    end
    assert(win.min_w<=MAX_W and win.min_h<=MAX_H,'layout exceeds window limits')
    win.defaults={x=opts.x,y=opts.y,w=math.max(win.min_w,opts.width or 44),
        h=math.max(win.min_h,opts.height or 17)}
    if win.remember then restore(win) end
    return win
end

local function limit(n,lo,hi)
    return math.max(lo,math.min(n,hi))
end

local function origin(n,space,size,offset)
    if not n then n=(space-size)//2+offset end
    if n<0 then n=space+n+1-size end
    return limit(n,0,space-size)
end

function Window:measure(view)
    self.measured=true
    self.box=nil
    if view.width<self.min_w or view.height<self.min_h then
        self.drag=nil
        return
    end
    local cap=self.renderer.input.capture
    if self.drag and (not cap or cap.id~=self.drag.id or
            view.width~=self.drag.width or view.height~=self.drag.height) then self.drag=nil end
    local b=self.drag and self.drag.preview or self.saved or self.defaults
    local w=limit(b.w,self.min_w,view.width)
    local h=limit(b.h,self.min_h,view.height)
    self.box={x=origin(b.x,view.width,w,self.offset*3),
        y=origin(b.y,view.height,h,self.offset*2),w=w,h=h}
end

local function update(win,region,e,width,height)
    if e.kind=='cancel' then win.drag=nil;return end
    if e.kind=='press' then
        win.drag={id=win.entry.id..'/'..region,start=win.box,width=width,height=height}
        return
    end
    local drag=win.drag
    if not drag or (e.kind~='drag' and e.kind~='release') then return end
    local b=drag.start
    local next_box={x=b.x,y=b.y,w=b.w,h=b.h}
    if region=='move' then
        next_box.x=limit(b.x+e.dx,0,width-b.w)
        next_box.y=limit(b.y+e.dy,0,height-b.h)
    else
        next_box.w=limit(b.w+e.dx,win.min_w,math.min(MAX_W,width-b.x))
        next_box.h=limit(b.h+e.dy,win.min_h,math.min(MAX_H,height-b.y))
    end
    if e.kind=='drag' then drag.preview=next_box;return end
    win.drag=nil
    if b.x==next_box.x and b.y==next_box.y and b.w==next_box.w and b.h==next_box.h then return end
    win.saved=next_box
    if win.remember then
        local ok=pcall(data.write,win.path,next_box)
        win.save_error=nil
        if not ok then win.save_error='Window moved for this session only. Could not save geometry.' end
    end
end

function Window:reset()
    if self.remember then
        local ok,result=pcall(data.delete,self.path)
        if not ok or result==false then
            self.save_error='Could not remove saved window geometry.'
            return false
        end
    end
    self.saved,self.save_error,self.drag,self.box=nil,nil,nil,nil
    self.measured=false
    self.renderer.input:forget(self.entry)
    return true
end

function Window:select(index)
    assert(integer(index,1,#self.tabs),'invalid tab index')
    if self.index==index then return true end
    self.index,self.drag,self.painted=index,nil,nil
    self.renderer.input:forget(self.entry)
    return true
end

-- Allocate every child its minimum before sharing remaining cells evenly.
local function compose(node,panes,lines,x,y,w,h)
    if node.pane then
        panes[#panes+1]={node=node,x=x,y=y,w=w,h=h}
        return
    end
    local extra=node.row and w-node.w or h-node.h
    for i,child in ipairs(node) do
        local bonus=extra//#node+(i<=extra%#node and 1 or 0)
        local cw=node.row and child.w+bonus or w
        local ch=node.row and h or child.h+bonus
        compose(child,panes,lines,x,y,cw,ch)
        if node.row then
            x=x+cw+1
            if i<#node then
                -- Fold vertical separators into the shared background.
                for j=y,y+h-1 do
                    local line=lines[j]
                    lines[j]=line:sub(1,x-1)..'|'..line:sub(x+1)
                end
            end
        else
            y=y+ch+1
        end
    end
end

local function caption(win,text,width)
    local s=hud.clip(controls.caption(win.owner,text),width)
    return s=='' and '?' or s
end

local function strip(win,f,x,y,w)
    local n=#win.tabs
    local slots=math.min(n,(w-8)//9)
    local first=limit(win.index-slots//2,1,n-slots+1)
    local size=(w-8)//slots
    local function arrow(key,s,col,delta)
        f:button(key,col,y,s,function()
            win:select((win.index-1+delta)%n+1)
        end,{color=11})
    end
    arrow('previous','[<]',x+1,-1)
    arrow('next','[>]',x+w-4,1)
    for i=first,first+slots-1 do
        local col=x+4+(i-first)*size
        local text=caption(win,win.tabs[i].title,size-3)
        f:text(col,y,(i==win.index and '>' or ' ')..text,i==win.index and 14 or 7,tostring(i))
        f:region('tab.'..i,col,y,size,2,function() win:select(i) end)
    end
end

function Window:draw(f)
    local b=self.box
    if not b then return end
    local x,y,w,h=b.x,b.y,b.w,b.h
    local tone=self.front and 11 or 8
    local top=#self.tabs>1 and 4 or 2
    local panes,lines={},{}
    local blank='|'..(' '):rep(w-2)..'|'
    for j=0,h-2 do lines[j]=blank end
    compose(self.tabs[self.index].root,panes,lines,1,top,w-2,h-top-1)
    for j=0,h-2 do f:text(x,y+j,lines[j],tone) end
    f:text(x,y+h-1,'+'..('-'):rep(w-2)..'+',tone)
    f:region('surface',x,y,w,h,function() end)
    f:text(x+1,y,self.front and '*' or '-',tone)
    f:text(x+3,y,caption(self,self.title,w-8),self.front and 15 or 7)
    local width,height=f.width,f.height
    local function track(key,sx,sy,sw,sh)
        f:region(key,sx,sy,sw,sh,function(e)
            update(self,key,e,width,height)
        end,{drag=true})
    end
    track('move',x,y,w-4,2)
    f:button('close',x+w-4,y,'[x]',function()
        self.renderer:remove(self.owner,self.entry.key)
    end,{color=12})
    f:text(x+w-3,y+h-1,'[/]',tone)
    track('resize',x+w-3,y+h-1,3,1)
    if #self.tabs>1 then strip(self,f,x,y+2,w) end
    for _,p in ipairs(panes) do
        hud.mount(p.node.pane,f,p.node.prefix,x+p.x,y+p.y,p.w,p.h)
    end
    self.painted=self.index
end

function Window:report(state,front)
    local row={owner=self.owner.id,key=self.key,tab=self.index,tab_count=#self.tabs,
        state=state,front=front,remember=self.remember,save_error=self.save_error,
        last_error=self.entry.last_error,panes={}}
    local b=self.box
    if state=='active' then
        if not b then
            row.state=self.measured and 'no_space' or 'pending'
        else
            row.x,row.y,row.width,row.height=b.x,b.y,b.w,b.h
            if self.painted==self.index then
                for i,pane in ipairs(self.tabs[self.index].panes) do
                    row.panes[i]=hud.report(pane,'active')
                end
            end
        end
    end
    return row
end
