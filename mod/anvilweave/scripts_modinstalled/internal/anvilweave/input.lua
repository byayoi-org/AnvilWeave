--@ module=true
-- Only the most recently committed frame can handle events. A region ID is
-- scoped to an owner, a render registration and a key within that layer.
local ui=reqscript('internal/anvilweave/host-ui')
local viewport=reqscript('internal/anvilweave/viewport')
local Router={}
Router.__index=Router

function new(ready,name,invoke,live)
    return setmetatable({ready=ready,name=name,invoke=invoke,live=live,rows={},index={}},Router)
end

local function line(s,ascii)
    if s==nil then return end
    local n=type(s)=='string' and #s<=512 and utf8.len(s)
    assert(n and n>0 and n<=128 and not s:find('%c') and
        (not ascii or not s:find('[^ -~]')),'invalid tooltip or ASCII fallback')
    return s
end

local options={drag=true,right=true,keyboard=true,scroll=true,tooltip=true,tooltipFallback=true,
    color=true,fallback=true}
function Router:region(ctx,key,fn,opts)
    self.name(key)
    assert(type(fn)=='function','expected an input callback')
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain input options')
    for k in pairs(opts) do assert(options[k],'unknown input option '..tostring(k)) end
    for _,k in ipairs({'drag','right','keyboard','scroll'}) do
        assert(opts[k]==nil or type(opts[k])=='boolean','expected boolean '..k)
    end
    ctx.keys=ctx.keys or {}
    assert(not ctx.keys[key],'duplicate input region '..key)
    local e=ctx.entry
    local r={id=e.id..'/'..key,key=key,entry=e,owner=e.owner,events=0,
        label='input/'..e.key..'/'..key,fn=fn,is_input=true,
        drag=opts.drag,right=opts.right,keyboard=opts.keyboard,scroll=opts.scroll,
        tooltip=line(opts.tooltip),fallback=line(opts.tooltipFallback,true) or '?'}
    ctx.keys[key]=true
    return r
end

-- Keep the clipped rectangle of the actual native text or bitmap.
function place(ctx,r,x,y,w,h)
    if not r then return end
    local left,top=math.max(x,0),math.max(y,0)
    local right,bottom=math.min(ctx.view.width,x+w),math.min(ctx.view.height,y+h)
    if right<=left or bottom<=top then return end
    r.x,r.y,r.width,r.height=left,top,right-left,bottom-top
    ctx.regions=ctx.regions or {}
    ctx.regions[#ctx.regions+1]=r
end

local function valid(self,r)
    return r and not r.last_error and self.index[r.id]==r and self.live(r.entry)
end

local function detach(self,id)
    if self.focus==id then self.focus=nil end
    if self.hover==id then self.hover=nil end
    if self.capture and self.capture.id==id then self.capture=nil end
end

function Router:forget(entry)
    for i=#self.rows,1,-1 do
        local r=self.rows[i]
        if r.entry==entry then
            detach(self,r.id)
            self.index[r.id]=nil
            table.remove(self.rows,i)
        end
    end
    if #self.rows==0 then self.view=nil end
end

local function inside(r,x,y)
    return x and x>=r.x and x<r.x+r.width and y>=r.y and y<r.y+r.height
end

local function hit(self,x,y)
    for i=#self.rows,1,-1 do
        local r=self.rows[i]
        if inside(r,x,y) and valid(self,r) then return r end
    end
end

local function position(view)
    local ok,x,y=pcall(ui.mouse_pos)
    if not ok or type(x)~='number' or type(y)~='number' or x<0 or y<0
        or x>=view.screen_width or y>=view.screen_height then return end
    return x-view.left,y-view.top
end

local function send(self,r,kind,x,y,cap,reason,delta,page)
    if self.busy or not valid(self,r) or not self.ready() then return false end
    local e={kind=kind,key=r.key,layer_key=r.entry.key,x=x,y=y,reason=reason,delta=delta,page=page,
        inside=not not inside(r,x,y),focused=self.focus==r.id}
    if cap then
        e.start_x,e.start_y=cap.start_x,cap.start_y
        e.dx,e.dy=x-cap.start_x,y-cap.start_y
    end
    self.busy=true
    r.events=r.events+1
    local ran,ok,err=pcall(self.invoke,r,e)
    self.busy=false
    if not ran or not ok then
        local readable,msg=pcall(tostring,ran and err or ok)
        r.last_error=readable and msg:sub(1,1024) or 'input callback failed'
        if self.index[r.id]==r then detach(self,r.id) end
        return false
    end
    return true
end

local function cancel(self,reason)
    local cap=self.capture
    if not cap then return end
    self.capture=nil
    send(self,self.index[cap.id],'cancel',cap.x,cap.y,cap,reason)
end

-- Match the new draw order immediately, including clicks before the next paint.
function Router:front(entry)
    if self.capture then
        local r=self.index[self.capture.id]
        if not r or r.entry~=entry then cancel(self,'focus') end
    end
    self.focus,self.hover=nil,nil
    local base,front={},{}
    for _,r in ipairs(self.rows) do
        local list=r.entry==entry and front or base
        list[#list+1]=r
    end
    for _,r in ipairs(front) do base[#base+1]=r end
    self.rows=base
end

function Router:reset(reason)
    self.focus,self.hover=nil,nil
    cancel(self,reason)
    self.rows,self.index,self.view={},{},nil
end

local function same(a,b)
    return a and b and a.width==b.width and a.height==b.height and
        a.left==b.left and a.top==b.top and a.screen_width==b.screen_width and
        a.screen_height==b.screen_height and a.graphics==b.graphics
end

-- The overlay can disappear behind a menu without receiving another draw.
function Router:check()
    if not self.view or self.busy then return false end
    if not self.ready() or not ui.input_allowed() then
        self:reset('focus')
        return false
    end
    for i=#self.rows,1,-1 do
        local r=self.rows[i]
        if not self.live(r.entry) then
            detach(self,r.id)
            self.index[r.id]=nil
            table.remove(self.rows,i)
        end
    end
    if #self.rows==0 then self.view=nil end
    return self.view~=nil
end

local function usable(self)
    if not self:check() then return false end
    if same(self.view,viewport.read()) then return true end
    self:reset('resize')
    return false
end

local function drag(self,x,y)
    local cap=self.capture
    if not cap then return end
    local r=self.index[cap.id]
    if not valid(self,r) or not r.drag then self.capture=nil;return end
    local ok,down=pcall(ui.mouse_down)
    if not x or not ok then cancel(self,'pointer');return end
    if not down then
        self.capture=nil
        send(self,r,'release',x,y,cap)
    elseif x~=cap.x or y~=cap.y then
        cap.x,cap.y=x,y
        send(self,r,'drag',x,y,cap)
    end
end

function Router:publish(view,rows)
    if #rows==0 then
        if self.view then self:reset('hidden') end
        return
    end
    if not ui.input_allowed() then
        if self.view then self:reset('focus') end
        return
    end
    if self.view and not same(self.view,view) then self:reset('resize') end
    local index={}
    for _,r in ipairs(rows) do
        local prev=self.index[r.id]
        if prev and prev.entry==r.entry then
            r.events,r.last_error=prev.events,prev.last_error
        end
        index[r.id]=r
    end
    local target=self.capture and index[self.capture.id]
    if self.capture and (not target or not target.drag) then cancel(self,'hidden') end
    self.view,self.rows,self.index=view,rows,index
    local focus=index[self.focus]
    if not valid(self,focus) or not focus.keyboard then self.focus=nil end
    local x,y=position(view)
    drag(self,x,y)
    local hovered=not self.capture and hit(self,x,y)
    self.hover=hovered and hovered.id or nil
    if hovered and hovered.tooltip then return hovered,x,y end
end

function Router:feed(keys)
    local page=keys.CONTEXT_SCROLL_PAGEUP or keys.CONTEXT_SCROLL_PAGEDOWN
    local delta=(keys.CONTEXT_SCROLL_UP or keys.CONTEXT_SCROLL_PAGEUP) and -1
        or (keys.CONTEXT_SCROLL_DOWN or keys.CONTEXT_SCROLL_PAGEDOWN) and 1
    if not (delta or keys._MOUSE_L or keys._MOUSE_R or keys._MOUSE_L_DOWN or
        keys.LEAVESCREEN or keys.SELECT) or not usable(self) then return false end
    if self.capture then
        if keys.LEAVESCREEN or keys._MOUSE_R then
            self.focus=nil
            cancel(self,'escape')
            return true
        end
        if keys._MOUSE_L_DOWN or keys._MOUSE_L then
            drag(self,position(self.view))
            return true
        end
        return false
    end
    if delta then
        local x,y=position(self.view)
        local r=hit(self,x,y)
        if not r or not r.scroll then return false end
        send(self,r,'scroll',x,y,nil,nil,delta,not not page)
        return true
    end
    if keys._MOUSE_L or keys._MOUSE_R then
        local x,y=position(self.view)
        local r=hit(self,x,y)
        self.focus=nil
        if not r or (keys._MOUSE_R and not r.right) then return false end
        local window=r.entry.window
        if window then window.renderer:focus_window(r.owner,window.key) end
        if r.keyboard then self.focus=r.id end
        if keys._MOUSE_R then
            send(self,r,'right',x,y)
        elseif r.drag then
            self.capture={id=r.id,start_x=x,start_y=y,x=x,y=y}
            send(self,r,'press',x,y,self.capture)
        else
            send(self,r,'click',x,y)
        end
        -- Do not replay a handled click in DF, even if its callback failed.
        return true
    end
    local r=self.index[self.focus]
    if not valid(self,r) then return false end
    if keys.LEAVESCREEN then self.focus=nil;return true end
    if keys.SELECT then send(self,r,'activate');return true end
    return false
end

function Router:activate(owner,layer,key)
    local id=owner.id..'/'..self.name(layer)..'/'..self.name(key)
    if self.capture or not usable(self) then return false end
    return send(self,self.index[id],'activate')
end

function Router:blur(owner)
    local r=self.index[self.focus]
    if not r or r.owner~=owner then return false end
    self.focus=nil
    return true
end

function Router:report(owner)
    if owner~=nil then self.name(owner) end
    local out={}
    for _,r in ipairs(self.rows) do
        if (not owner or owner==r.owner.id) and self.live(r.entry) then
            out[#out+1]={owner=r.owner.id,layer_key=r.entry.key,key=r.key,
                x=r.x,y=r.y,width=r.width,height=r.height,events=r.events,
                hovered=self.hover==r.id,focused=self.focus==r.id,
                captured=self.capture~=nil and self.capture.id==r.id,
                last_error=r.last_error,state=r.last_error and 'failed' or 'active'}
        end
    end
    return out
end
