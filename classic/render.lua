--@ module=true
-- A single shared overlay for all clients. Nothing polls the map when idle.
local ui=reqscript('internal/anvilweave/host-ui')
local viewport=reqscript('internal/anvilweave/viewport')
local glyphs=reqscript('internal/anvilweave/glyphs')
local input=reqscript('internal/anvilweave/input')
local hud=reqscript('internal/anvilweave/hud')
local assets=reqscript('internal/anvilweave/assets')
local animation=reqscript('internal/anvilweave/animation')
local windows=reqscript('internal/anvilweave/windows')
local icons={star={'★','*'},heart={'♥','+'},warning={'⚠','!'},info={'ⓘ','i'},check={'✓','v'}}
local frames={}
local Frame={}
local frame_mt={__index=Frame,__metatable=false}

local function context(frame)
    return assert(frames[frame],'expired AnvilWeave render frame')
end

local function integer(n)
    return type(n)=='number' and math.tointeger(n)~=nil
end

local function enqueue(ctx,x,y,color,cost)
    if color==nil then color=15 end
    assert(integer(x) and integer(y),'expected integer coordinates')
    assert(integer(color) and color>=0 and color<=15,'expected color 0..15')
    -- Larger limits apply only to validated layouts composed by AW itself.
    local window=ctx.entry.window
    assert(#ctx.commands<(window and 384 or 128) and ctx.cost+cost<=(window and 8192 or 2048),
        'render layer budget exceeded')
    local cmd={x=x,y=y,color=color}
    ctx.commands[#ctx.commands+1]=cmd
    ctx.cost=ctx.cost+cost
    return cmd
end

function Frame:text(x,y,s,color,fallback)
    local ctx=context(self)
    local length=type(s)=='string' and #s<=1024 and utf8.len(s)
    assert(length and length>0 and length<=256 and not s:find('%c'),
        'expected one line of 1..256 UTF-8 characters')
    assert(fallback==nil or (type(fallback)=='string' and #fallback>0 and #fallback<=256
        and not fallback:find('[^ -~]')),'expected printable ASCII fallback')
    local cmd=enqueue(ctx,x,y,color,math.max(length,fallback and #fallback or 1))
    cmd.text,cmd.fallback=s,fallback or '?'
end

function Frame:button(key,x,y,text,fn,opts)
    local ctx=context(self)
    local r=ctx.router:region(ctx,key,fn,opts)
    Frame.text(self,x,y,text,opts and opts.color,opts and opts.fallback)
    ctx.commands[#ctx.commands].region=r
end

function Frame:region(key,x,y,w,h,fn,opts)
    local ctx=context(self)
    assert(integer(w) and integer(h) and w>=1 and h>=1 and w<=65535 and h<=65535,
        'expected a positive input region size up to 65535')
    local r=ctx.router:region(ctx,key,fn,opts)
    local cmd=enqueue(ctx,x,y,nil,1)
    cmd.region,cmd.width,cmd.height=r,w,h
end

function Frame:icon(x,y,key,color)
    local icon=assert(icons[key],'unknown AnvilWeave icon')
    Frame.text(self,x,y,icon[1],color,icon[2])
end

function Frame:image(x,y,key,index)
    local ctx=context(self)
    local image,cost=ctx.assets:command(ctx.entry.owner,key,index)
    enqueue(ctx,x,y,15,cost).image=image
end

local function animate(f,t,pose)
    local ctx=context(f)
    Frame.image(f,t.x,t.y,t.image,pose.tile)
    local cmd=ctx.commands[#ctx.commands]
    cmd.dx,cmd.dy,cmd.image.level=pose.dx,pose.dy,pose.level
end

function Frame:imageButton(key,x,y,image,fn,opts,index)
    local ctx=context(self)
    local r=ctx.router:region(ctx,key,fn,opts)
    Frame.image(self,x,y,image,index)
    ctx.commands[#ctx.commands].region=r
end

function Frame:mapToScreen(pos)
    return viewport.project(context(self).view,pos)
end

function Frame:screenToMap(x,y)
    return viewport.unproject(context(self).view,x,y)
end

function Frame:mark(pos,char,color)
    local ctx=context(self)
    if char==nil then char='X' end
    assert(type(char)=='string' and char:match('^[!-~]$'),'expected an ASCII marker')
    local p=viewport.project(ctx.view,pos)
    if not p then return false end
    enqueue(ctx,p.x,p.y,color,1).mark=char
    return true
end

-- Resolve all handles before drawing the first tile. Graphics mode, font
-- coverage and texture availability can all change independently.
local function bitmap(s)
    local line=glyphs.prepare(s)
    if not line then return end
    local cells={}
    for _,g in ipairs(line) do
        for i=1,g.width do
            local top,bottom=ui.texpos(g.tiles[i]),ui.texpos(g.tiles[i+g.width])
            if not top or not bottom then return end
            cells[#cells+1]={top,bottom}
        end
    end
    return cells
end

local function anchor(n,size,extent)
    if n<0 then return size+n+1-extent end
    return n
end

-- Positions here are resolved, clipped UI cells, not world coordinates.
-- Record only while a Classic provider is attached. Never rerun a callback
-- during compositing to discover what it drew.
local function protect(ctx,x,y,w,h)
    local rects=ctx and ctx.coverage
    if not rects then return end
    local v=ctx.view
    local l,t=math.max(0,x),math.max(0,y)
    local r,b=math.min(v.width,x+w),math.min(v.height,y+h)
    if l<r and t<b then rects[#rects+1]={l+v.left,t+v.top,r-l,b-t} end
end

function reserve_classic(frame,x,y,w,h)
    local ctx=frames[frame]
    if not ctx or not ctx.coverage then return nil,'inactive_frame' end
    if not (integer(x) and integer(y) and integer(w) and integer(h) and
        x>=0 and x<ctx.view.width and y>=0 and y<ctx.view.height and
        w>=1 and h>=1 and w<=65535 and h<=65535) then return nil,'argument' end
    ctx.reserved=ctx.reserved or {}
    if #ctx.reserved>=128 then return nil,'capacity' end
    ctx.reserved[#ctx.reserved+1]={x,y,w,h}
    return true
end

local function paint(view,cmd,ctx)
    if cmd.mark then
        if ctx and ctx.coverage then ctx.coverage[#ctx.coverage+1]={cmd.x,cmd.y,1,1} end
        ui.mark(cmd.x,cmd.y,cmd.mark,cmd.color,view.graphics)
        return false
    end
    local w,h=view.width,view.height
    if not cmd.dx and (cmd.x>=w or cmd.y>=h or cmd.x < -w or cmd.y < -h) then return false end
    if cmd.width then
        local x,y=anchor(cmd.x,w,cmd.width),anchor(cmd.y,h,cmd.height)
        protect(ctx,x,y,cmd.width,cmd.height)
        input.place(ctx,cmd.region,x,y,cmd.width,cmd.height)
        return false
    end
    local raw
    if cmd.image then
        local cells,cols,rows=assets.resolve(cmd.image,view.graphics)
        if cells then
            -- Offset after anchoring. Crossing the left or top edge must clip,
            -- never wrap the animated image around to the opposite edge.
            local x,y=anchor(cmd.x,w,cols)+(cmd.dx or 0),anchor(cmd.y,h,rows)+(cmd.dy or 0)
            protect(ctx,x,y,cols,rows)
            input.place(ctx,cmd.region,x,y,cols,rows)
            for row=math.max(0,-y),math.min(rows,h-y)-1 do
                for col=math.max(0,-x),math.min(cols,w-x)-1 do
                    ui.tile(view.left+x+col,view.top+y+row,cells[1+row*cols+col],cmd.color)
                end
            end
            return false
        end
        cmd.fallback=cols
    else raw=ui.native(cmd.text) end
    if not cmd.image and not raw and view.graphics and h>=2 then
        local cells=bitmap(cmd.text)
        if cells then
            local x,y=anchor(cmd.x,w,#cells),anchor(cmd.y,h,2)
            if y>=0 and y+1<h then
                input.place(ctx,cmd.region,x,y,#cells,2)
                for i=math.max(1,1-x),math.min(#cells,w-x) do
                    local sx,sy=view.left+x+i-1,view.top+y
                    ui.tile(sx,sy,cells[i][1],cmd.color)
                    ui.tile(sx,sy+1,cells[i][2],cmd.color)
                end
                return false
            end
        end
    end
    local s=raw or cmd.fallback
    local x,y=anchor(cmd.x,w,#s)+(cmd.dx or 0),anchor(cmd.y,h,1)+(cmd.dy or 0)
    if y<0 or y>=h or x>=w or x+#s<=0 then return not raw end
    local slice=s:sub(math.max(1,1-x),w-x)
    protect(ctx,math.max(0,x),y,#slice,1)
    input.place(ctx,cmd.region,x,y,#s,1)
    if #slice>0 then ui.text(view.left+math.max(0,x),view.top+y,slice,cmd.color) end
    return not raw
end

local Renderer={}
Renderer.__index=Renderer
local current

-- Optional Classic ASCII backend. Only the opt-in component loads native
-- code. Keep batches scoped to AW's existing frame and client lifetimes.
function attach_classic(service)
    if not current or current.drawing then return nil,'busy' end
    if current.classic and current.classic~=service then return nil,'already_active' end
    current.classic=service
    return true
end

function stage_classic(frame,owner,batch)
    local ctx=context(frame)
    assert(ctx.entry.owner==owner and not ctx.classic,'wrong or duplicate frame owner')
    ctx.classic=batch
end

local function active(self,e)
    return e.fn and self.entries[e.id]==e and
        (not e.resource or self.claims:owns(e.owner,e.resource))
end

function new(ready,name,invoke,claims)
    current=setmetatable({ready=ready,name=name,invoke=invoke,claims=claims,entries={}},Renderer)
    local renderer=current
    renderer.assets=assets.new(name)
    renderer.timeline=animation.new(renderer,animate,active)
    renderer.input=input.new(ready,name,invoke,function(entry) return active(renderer,entry) end)
    return renderer
end

local function ordered(self)
    if self.order then return self.order end
    local rows={}
    for _,e in pairs(self.entries) do rows[#rows+1]=e end
    table.sort(rows,function(a,b)
        if a.window or b.window then
            if not a.window or not b.window then return not a.window end
            return a.window.order<b.window.order
        end
        if a.layer~=b.layer then return a.layer<b.layer end
        if a.owner.id~=b.owner.id then return a.owner.id<b.owner.id end
        return a.key<b.key
    end)
    self.order=rows
    return rows
end

function Renderer:add(owner,key,fn,opts,panel,window)
    assert(type(fn)=='function','expected a render callback')
    if opts==nil then opts={} end
    assert(type(opts)=='table','expected render options')
    local layer=opts.layer
    if layer==nil then layer=0 end
    assert(integer(layer),'expected an integer layer')
    local resource=opts.resource
    if resource~=nil then self.name(resource) end
    local id=owner.id..'/'..self.name(key)
    if self.entries[id] then
        local old=self.entries[id]
        assert((not old.hud)==(not panel) and (not old.window)==(not window),
            'HUD, window and render keys must be distinct')
        self.input:forget(self.entries[id])
    end
    self.entries[id]={id=id,owner=owner,key=key,label='render/'..key,fn=fn,is_render=true,hud=panel,window=window,
        layer=layer,resource=resource,frames=0,fallbacks=0}
    self.order=nil
    return true
end

local function window_entry(self,owner,key)
    local entry=self.entries[owner.id..'/window.'..self.name(key)]
    if entry and entry.window then return entry end
end

local function raise(self,e)
    self.window_order=(self.window_order or 0)+1
    e.window.order=self.window_order
    self.order=nil
    self.input:front(e)
end

function Renderer:open_window(owner,key,opts)
    self.name(key)
    local count=0
    for _,e in pairs(self.entries) do
        if e.window and (e.owner~=owner or e.window.key~=key) then count=count+1 end
    end
    local win=windows.new(owner,key,opts,self,count%6)
    local layer='window.'..key
    self:add(owner,layer,function(f) win:draw(f) end,
        {resource=opts and opts.resource},nil,win)
    win.entry=self.entries[owner.id..'/'..layer]
    raise(self,win.entry)
    return true
end

function Renderer:close_window(owner,key)
    local e=window_entry(self,owner,key)
    return e~=nil and self:remove(owner,e.key)
end

function Renderer:focus_window(owner,key)
    local e=window_entry(self,owner,key)
    if not e or not active(self,e) or (e.window.measured and not e.window.box) then return false end
    raise(self,e)
    return true
end

function Renderer:select_tab(owner,key,tab)
    local e=window_entry(self,owner,key)
    if not e or not active(self,e) then return false end
    return e.window:select(tab)
end

function Renderer:reset_window(owner,key)
    local e=window_entry(self,owner,key)
    return e~=nil and e.window:reset()
end

function Renderer:window_status(id)
    if id~=nil then self.name(id) end
    local rows,top={}
    local entries=ordered(self)
    for i=#entries,1,-1 do
        local e=entries[i]
        if not e.window then break end
        if active(self,e) and e.window.box then top=e;break end
    end
    for _,e in ipairs(entries) do
        if e.window and (not id or id==e.owner.id) then
            local state=not e.fn and 'failed' or active(self,e) and 'active' or 'waiting'
            rows[#rows+1]=e.window:report(state,e==top)
        end
    end
    return rows
end

function Renderer:show_hud(owner,page,opts)
    local panel=hud.new(owner,page,opts,self)
    return self:add(owner,'hud.'..page,function(f) hud.draw(panel,f) end,opts,panel)
end

function Renderer:hide_hud(owner,page)
    local key='hud.'..page
    local entry=self.entries[owner.id..'/'..key]
    if not entry or not entry.hud then return false end
    return self:remove(owner,key)
end

function Renderer:hud_status(id)
    if id~=nil then self.name(id) end
    local rows={}
    for _,e in ipairs(ordered(self)) do
        if e.hud and (not id or id==e.owner.id) then
            local state=not e.fn and 'failed' or active(self,e) and 'active' or 'waiting'
            rows[#rows+1]=hud.report(e.hud,state,e.last_error)
        end
    end
    return rows
end

function Renderer:remove(owner,key)
    local id=owner.id..'/'..self.name(key)
    if not self.entries[id] then return false end
    self.input:forget(self.entries[id])
    self.entries[id],self.order=nil,nil
    return true
end

function Renderer:clear(owner)
    if self.classic then self.classic.release(owner) end
    for id,e in pairs(self.entries) do
        if e.owner==owner then
            self.input:forget(e)
            self.entries[id],self.order=nil,nil
        end
    end
    self.assets:clear(owner)
end

function Renderer:report(id)
    if id then self.name(id) end
    local rows={}
    for _,e in ipairs(ordered(self)) do
        if id==nil or id==e.owner.id then
            rows[#rows+1]={owner=e.owner.id,key=e.key,layer=e.layer,resource=e.resource,
                state=not e.fn and 'failed' or active(self,e) and 'active' or 'waiting',
                frames=e.frames,fallbacks=e.fallbacks,last_error=e.last_error}
        end
    end
    return rows
end

local function stop(self,e,err,logged)
    if self.entries[e.id]~=e then return end
    local ok,msg=pcall(tostring,err)
    self.input:forget(e)
    e.fn,e.last_error=nil,ok and msg:sub(1,1024) or 'unprintable render error'
    if not logged then dfhack.printerr('[AnvilWeave] '..e.id..' stopped: '..e.last_error) end
end

local function flush(e,ctx)
    if ctx.reserved then
        for _,rect in ipairs(ctx.reserved) do protect(ctx,table.unpack(rect)) end
    end
    local panel=e.window or e.hud
    if ctx.coverage and panel and panel.box then
        local b=panel.box
        protect(ctx,b.x,b.y,b.w,b.h)
    end
    for _,cmd in ipairs(ctx.commands) do
        if paint(ctx.view,cmd,ctx) then e.fallbacks=e.fallbacks+1 end
    end
    e.frames=e.frames+1
end

local function render(self,events)
    local view=viewport.read()
    if not view then
        if self.input.view then self.input:reset('resize') end
        return
    end
    local pending,rows={},{}
    local coverage=self.classic and self.classic.coverage and not view.graphics and {} or nil
    local failed=false
    local entries=ordered(self)
    hud.layout(view,entries,active,self,stop)
    local front
    for i=#entries,1,-1 do
        local e=entries[i]
        local win=e.window
        if not win then break end
        win.front=false
        if active(self,e) then
            local ok,err=pcall(win.measure,win,view)
            if not ok then stop(self,e,err)
            elseif win.box and not front then front,win.front=e,true end
        else win.box,win.drag=nil,nil end
    end
    for _,e in ipairs(entries) do
        if not self.ready() then return end
        if active(self,e) then
            local f=setmetatable({width=view.width,height=view.height,graphics=view.graphics},frame_mt)
            local ctx={view=view,commands={},cost=0,entry=e,router=self.input,assets=self.assets,coverage=coverage}
            frames[f]=ctx
            local ran,ok,result=pcall(self.invoke,e,f)
            frames[f]=nil
            if not ran then stop(self,e,ok)
            elseif not ok then stop(self,e,result,true)
            else pending[#pending+1]=ctx end
        end
    end
    -- Later callbacks can replace a layer, clear a client or take a claim.
    for _,ctx in ipairs(pending) do
        local e=ctx.entry
        if not self.ready() then return end
        if active(self,e) then
            local ok,err=pcall(flush,e,ctx)
            if not ok then failed=true;stop(self,e,err)
            elseif e.animation then self.timeline:commit(e,events)
            elseif ctx.regions then
                for _,region in ipairs(ctx.regions) do rows[#rows+1]=region end
            end
        end
    end
    local r,x,y=self.input:publish(view,rows)
    if r then
        local width=math.max(utf8.len(r.tooltip)*2,#r.fallback)
        local col=math.max(0,math.min(x+1,view.width-width))
        local row=r.y+r.height
        if row+2>view.height then
            row=r.y>=2 and r.y-2 or math.max(0,math.min(view.height-2,y+1))
        end
        paint(view,{x=col,y=row,text=r.tooltip,color=14,fallback=r.fallback},{view=view,coverage=coverage})
    end
    if self.classic then
        local batches={}
        local covered=failed or (r~=nil and not coverage)
        for _,ctx in ipairs(pending) do
            if active(self,ctx.entry) then
                if ctx.classic then batches[#batches+1]=ctx.classic end
                if not coverage and (ctx.entry.window or ctx.entry.hud or #ctx.commands>0) then covered=true end
            end
        end
        self.classic.present(batches,covered,coverage)
    end
end

function input_active()
    return current~=nil and current.input.view~=nil and not current.drawing
end

function feed(keys)
    if not input_active() then return false end
    return current.input:feed(keys)
end

function check_input()
    if input_active() then current.input:check() end
end

function disable_input()
    if current and current.input.view then current.input:reset('disabled') end
end

function visible()
    if not current or current.drawing or current.dispatching or not next(current.entries) then return false end
    if not current.ready() then return false end
    for _,e in ipairs(ordered(current)) do
        if active(current,e) then return true end
    end
    return false
end

function draw()
    if not visible() then return end
    local self=current
    self.drawing=true
    local events={}
    local ok,err=pcall(render,self,events)
    self.drawing=false
    if ok and #events>0 then
        self.dispatching=true
        ok,err=pcall(self.timeline.dispatch,self.timeline,events)
        self.dispatching=false
    end
    if not ok then disable_input() end
    if not ok and not self.warned then
        self.warned=true
        dfhack.printerr('[AnvilWeave] overlay unavailable: '..tostring(err))
    elseif ok then self.warned=nil end
end
