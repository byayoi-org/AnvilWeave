--@ module=true
-- The fortress toolbar and the management center share this one dialog.
local host=reqscript('internal/anvilweave/host-ui')
local events=reqscript('internal/anvilweave/host-events')
local launcher=reqscript('internal/anvilweave/launcher')
local art=reqscript('internal/anvilweave/center-art')
local glyphs=reqscript('internal/anvilweave/glyphs')
local gui,widgets=host.gui(),host.widgets()

local captions={
    title={'Quick menu','快捷菜单','快捷選單'},
    open={'Open manager','打开管理中心','開啟管理中心'},
    blocked={'Blocked mods','受阻模组','受阻模組'},
    shown={'Show toolbar icon','显示工具栏图标','顯示工具列圖示'},
    badge={'Status badge','显示状态标记','顯示狀態標記'},
    watch={'Version watch','版本巡检','版本巡檢'},
    on={'On','开启','開啟'},off={'Off','关闭','關閉'},
    hint={'Quick menu from Home','在首页打开此菜单','在首頁開啟此選單'},
    failed={'Could not save setting','无法保存设置','無法儲存設定'},
}
local rows={'open','blocked','shown','badge'}
local watch_index=#rows+1
local icons={'anvil','stop','sliders','warn'}
local pens={normal=COLOR_WHITE,gold=COLOR_YELLOW,muted=COLOR_GREY,
    good=COLOR_LIGHTGREEN,alert=COLOR_LIGHTRED}

local function prepare(atlas)
    local language=reqscript('internal/anvilweave/center-index').preference()
    local col=({['zh-cn']=2,['zh-tw']=3})[language]
    if not atlas or not col then return end
    local labels={}
    local function add(key,style)
        labels[key..style]=assert(glyphs.prepare(captions[key][col],style))
    end
    local ok=pcall(function()
        for _,key in ipairs(rows) do add(key,'normal');add(key,'gold') end
        add('watch','normal')
        add('watch','gold')
        add('title','gold')
        add('on','good')
        add('off','muted')
        add('hint','muted')
        add('failed','alert')
    end)
    if ok then return labels end
end

local Menu=defclass(Menu,widgets.Window)
Menu.ATTRS{
    frame_title='AnvilWeave',frame={w=42,h=23},frame_inset={x=3,y=2},
    drag_anchors={title=true,frame=true,body=false},
}

function Menu:init()
    self.index=1
    self.row_count=#rows
    self.options=launcher.settings()
    self.atlas=art.resolve()
    self.labels=prepare(self.atlas)
    self.version=reqscript('anvilweave').VERSION
    -- Read the alert once per menu, never while drawing or moving the cursor.
    local ok,pending=pcall(function()
        if reqscript('internal/anvilweave/hosts').in_fortress()
                and reqscript('internal/anvilweave/host-site').loaded() then
            return reqscript('internal/anvilweave/compat-watch').pending(false)
        end
    end)
    if ok and type(pending)=='boolean' then
        self.row_count,self.pending=watch_index,pending
    end
end

function Menu:activate(i)
    if i==watch_index then
        if self.row_count==watch_index and view==self.parent_view then
            self.parent_view:dismiss()
            reqscript('internal/anvilweave/manager').show('watch')
        end
        return
    end
    self.index=i
    if i<=2 then
        self.parent_view:dismiss()
        local home=reqscript('internal/anvilweave/manager').show('home').subviews.home
        if i==2 then
            -- showStatus toggles. Clicking Blocked twice must keep it open.
            if home.state.status~=3 then home:showStatus(2)
            elseif home.state.query then home.state.query=nil;home:rebuild() end
        end
        return
    end
    local key=rows[i]
    self.failed=not launcher.set(key,not self.options[key])
    self.options=launcher.settings()
end

local function layout(frame)
    if frame.width<29 or frame.height<14 then return end
    return frame.height>=17 and 3 or 2
end

function Menu:hit()
    local x,y=self:getMousePos()
    local frame=self.frame_body
    local step=layout(frame)
    if not step or not x or x<0 or x>=frame.width or y<0 or y>=frame.height then return end
    if y<2 and x>=frame.width-3 then return 'close' end
    if self.row_count==watch_index and y>=frame.height-2 then return watch_index end
    local i=(y-3)//step+1
    if rows[i] and (y-3)%step<2 then return i end
end

function Menu:onInput(keys)
    if Menu.super.onInput(self,keys) then return true end
    if keys.LEAVESCREEN or keys._MOUSE_R then self.parent_view:dismiss()
    elseif not layout(self.frame_body) then return false
    elseif keys.CUSTOM_CTRL_W and self.row_count==watch_index then self:activate(watch_index)
    elseif keys.STANDARDSCROLL_UP or keys.KEYBOARD_CURSOR_UP or keys.CONTEXT_SCROLL_UP then
        self.index=(self.index-2)%self.row_count+1
    elseif keys.STANDARDSCROLL_DOWN or keys.KEYBOARD_CURSOR_DOWN or keys.CONTEXT_SCROLL_DOWN then
        self.index=self.index%self.row_count+1
    elseif keys.SELECT then self:activate(self.index)
    elseif keys._MOUSE_L then
        local hit=self:hit()
        if hit=='close' then self.parent_view:dismiss()
        elseif hit then self:activate(hit) end
    else return false end
    return true
end

function Menu:onRenderFrame(dc,rect)
    Menu.super.onRenderFrame(self,dc,rect)
    if self.atlas and layout(self.frame_body) then art.border(dc,rect,self.atlas,self.version) end
end

function Menu:onRenderBody(dc)
    local w,h=self.frame_body.width,self.frame_body.height
    local step=layout(self.frame_body)
    if not step then dc:seek(0,0):string(('Press Esc to close'):sub(1,w),COLOR_YELLOW);return end
    local a,hover=self.atlas,self:hit()
    local hub,bg=a and a.hub,a and a.frame[4][5]
    -- Use the same two-cell baseline as the home page for ASCII and CJK.
    local function text(x,y,s,style,paper)
        if not paper then dc:seek(x,y):string(s,pens[style]);return end
        for j=0,1 do
            local pen={fg=pens[style],write_to_lower=true,top_of_text=j==0,bottom_of_text=j==1}
            dc:seek(x,y+j)
            for i=1,#s do dc:tile(s:byte(i),paper,pen) end
        end
    end
    local function label(x,y,key,style,paper)
        local line=self.labels and self.labels[key..style]
        if line then glyphs.draw(dc,line,x,y,w-x,2)
        else text(x,y,captions[key][1],style,paper) end
    end
    local watch=self.row_count==watch_index
    if watch and self.failed then label(1,0,'failed','alert',bg)
    else label(1,0,'title','gold',bg) end
    if a then art.drawClose(dc,w-3,a,hover=='close')
    else text(w-3,0,'[x]','alert') end
    for _,y in ipairs{2,h-3} do
        if a then art.drawRule(dc,(hub or a).rule[1][1],0,y,w-1,y)
        else text(0,y,string.rep('-',w),'muted') end
    end
    for i,key in ipairs(rows) do
        local y,selected=3+(i-1)*step,self.index==i
        local active,paper=selected or hover==i,bg
        if hub then
            if active then paper=art.drawBand(dc,selected and hub.chosen or hub.hover,0,y,w) end
            art.drawSprite(dc,2,y,hub[icons[i]])
        elseif active then text(0,y,'>','gold',paper) end
        label(hub and 6 or 2,y,key,active and 'gold' or 'normal',paper)
        if i<=2 then text(w-3,y,'>',active and 'gold' or 'muted',paper)
        elseif self.options[key] then label(w-6,y,'on','good',paper)
        else label(w-6,y,'off','muted',paper) end
    end
    -- Reuse the two-line hint area. The four existing hit targets and the
    -- gap above the footer keep their positions on the smallest layout.
    if watch then
        local selected=self.index==watch_index
        local active,paper=selected or hover==watch_index,bg
        if active and hub then
            paper=art.drawBand(dc,selected and hub.chosen or hub.hover,0,h-2,w)
        end
        text(1,h-2,'Ctrl-W','good',paper)
        label(8,h-2,'watch',active and 'gold' or 'normal',paper)
        if self.pending then text(w-6,h-2,'!','gold',paper) end
        text(w-3,h-2,'>',active and 'gold' or 'muted',paper)
    elseif self.failed then label(1,h-2,'failed','alert',bg)
    else
        text(1,h-2,'Ctrl-I','good',bg)
        label(8,h-2,'hint','muted',bg)
    end
end

local QuickScreen=defclass(QuickScreen,gui.ZScreen)
QuickScreen.ATTRS{focus_path='anvilweave/launcher',pass_mouse_clicks=false,
    pass_pause=false,initial_pause=true}
function QuickScreen:init()
    self:addviews{Menu{view_id='menu'}}
end
function QuickScreen:onDismiss()
    if view==self then view=nil end
end

function show()
    view=view and view:raise() or QuickScreen{}:show()
    return view
end

events.on_state('anvilweave_launcher_menu',function(event)
    if view and (event=='map_unloaded' or event=='world_unloaded' or event=='map_loaded') then
        view:dismiss()
    end
end)
