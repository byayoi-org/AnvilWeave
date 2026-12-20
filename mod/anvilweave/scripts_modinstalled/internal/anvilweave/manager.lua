-- Native control center. Loaded only when a player or mod opens the UI.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')
local host_time=reqscript('internal/anvilweave/host-time')
local host_events=reqscript('internal/anvilweave/host-events')
local gui = host_ui.gui()
local widgets = host_ui.widgets()
local editor = reqscript('internal/anvilweave/editor')
local catalog = reqscript('internal/anvilweave/catalog')
local runtime = reqscript('internal/anvilweave/runtime')
local registry = reqscript('internal/anvilweave/registry')
local glyphs = reqscript('internal/anvilweave/glyphs')
local packview=reqscript('internal/anvilweave/pack-view')
local panelview = reqscript('internal/anvilweave/panelview')
local art = reqscript('internal/anvilweave/center-art')

local DetailButton=defclass(DetailButton,widgets.Widget)
DetailButton.ATTRS{back=DEFAULT_NIL}
function DetailButton:onRenderBody(dc)
    if self.parent_view.skin then
        return self.parent_view.skin.button(self,dc)
    end
    art.detailButton(dc,self.parent_view.atlas,self.back,self:getMousePos()~=nil,glyphs)
end
function DetailButton:onInput(keys)
    if keys._MOUSE_L and self:getMousePos() then
        local center=self.parent_view.parent_view
        if self.back then center:refresh('home') else center:dismiss() end
        return true
    end
end

local Translation=defclass(Translation,widgets.Widget)
function Translation:onRenderBody(dc)
    if self.media then runtime.draw_pack_preview(dc,self.frame_body.width,self.frame_body.height)
    elseif self.line then glyphs.draw(dc,self.line,0,0,self.frame_body.width,self.frame_body.height) end
end

local status_colors = {BLOCKED=COLOR_LIGHTRED, WARNING=COLOR_YELLOW, READY=COLOR_LIGHTGREEN}
local scoped={settings=true,conflicts=true,discovery=true,packs=true,events=true,triggers=true,interactions=true,plugins=true,storage=true,notifications=true,hotkeys=true,languages=true,panels=true,debug=true,compat=true,lifecycle=true}
local function clip(text, width)
    text = tostring(text):gsub('%c', ' ')
    if #text > width then return text:sub(1,width-3)..'...' end
    return text
end

Manager = defclass(Manager, widgets.Window)
Manager.ATTRS{
    frame_title='AnvilWeave  /  Mod center',
    frame={w=92, h=32}, resizable=true, resize_min={w=70,h=22},
    atlas=DEFAULT_NIL, version=DEFAULT_NIL, lang=DEFAULT_NIL,
    pages=DEFAULT_NIL, page=1, unread_only=false, category=DEFAULT_NIL,
}

function Manager:init()
    if self.atlas and self.atlas.hub then self.skin=reqscript('internal/anvilweave/center-detail') end
    local skin=self.skin
    local hotkey=skin and skin.Key or widgets.HotkeyLabel
    if self.atlas then
        self.frame,self.frame_inset={w=100,h=40},{x=4,y=2}
        self.resize_min={w=76,h=24}
        local back={title='Home',width=4}
        local title=({['zh-cn']='首页',['zh-tw']='首頁'})[self.lang]
        if title and not skin then
            local ok,idle,selected=pcall(function()
                return glyphs.prepare(title,'tab'),glyphs.prepare(title,'subactive')
            end)
            if ok and idle and selected then back.idle,back.selected=idle,selected end
        end
        self:addviews{
            DetailButton{view_id='back_button',frame={t=0,l=0,w=10,h=2},back=back},
            DetailButton{view_id='close_button',frame={t=0,r=0,w=skin and 4 or 5,h=skin and 2 or 3}},
        }
    end
    local labels = {}
    for i,p in ipairs(self.pages) do labels[i] = clip(p.title, 20) end
    self:addviews{
        skin and skin.Header{view_id='tabs',frame={t=0,l=10,r=10,h=2}} or
        widgets.TabBar{view_id='tabs', frame={t=0,l=self.atlas and 11 or 0,r=self.atlas and 5 or 0}, labels=labels, wrap=false,
            get_cur_page=function() return self.page end, on_select=self:callback('selectPage')},
        widgets.Label{view_id='heading', frame={t=3,l=1,r=1,h=2},visible=not skin,auto_height=false,text=' ',text_pen=COLOR_LIGHTCYAN},
        widgets.Divider{view_id='heading_line',frame={t=4,h=1}},
        widgets.List{view_id='list', frame={t=skin and 6 or 5,l=skin and 0 or 1,w=skin and 30 or 29,b=5}, row_height=3,
            cursor_pen=skin and {fg=COLOR_YELLOW} or {fg=COLOR_BLACK,bg=self.atlas and COLOR_YELLOW or COLOR_LIGHTCYAN}, text_pen=COLOR_WHITE,
            on_select=function(_, row) self:describe(row and row.item) end,
            on_double_click=self:callback('submit')},
        widgets.Divider{frame={t=5,l=30,w=1,b=5}, interior=true,visible=not skin},
        widgets.Label{view_id='title', frame={t=skin and 6 or 5,l=32,r=1,h=skin and 2 or 1}, auto_height=not skin,text=' ', text_pen=COLOR_YELLOW},
        widgets.WrappedLabel{view_id='detail', frame={t=skin and 9 or 7,l=skin and 34 or 32,r=0,b=5}, auto_height=false,
            text_pen=COLOR_WHITE, scroll_keys={}, text_to_wrap=''},
        Translation{view_id='translation',frame={t=skin and 9 or 7,l=skin and 34 or 32,r=1,b=5}},
        panelview.Preview{view_id='control',frame={t=skin and 6 or 5,l=32,r=1,b=5},visible=false,
            submit=self:callback('submit'),
            change=function(item,value) panelview.change(self,item,value) end},
        widgets.Divider{frame={b=4,h=1},visible=not skin},
        widgets.Label{view_id='message',frame=skin and {t=3,l=1,r=1} or {b=3,l=1,r=15}, text=' ', text_pen=COLOR_GREY},
        hotkey{view_id='watch_focus',frame={b=1,l=52,w=15},key='CUSTOM_CTRL_B',
            label='Affected',visible=false,on_activate=self:callback('toggleWatch')},
        hotkey{view_id='watch_dismiss',frame={b=2,l=1,w=20},key='CUSTOM_CTRL_J',
            label='Dismiss',visible=false,on_activate=function() self:watchAction('dismiss') end},
        hotkey{view_id='watch_forget',frame={b=2,l=22,w=17},key='CUSTOM_CTRL_D',
            label='Forget',visible=false,on_activate=function() self:watchAction('forget') end},
        hotkey{view_id='repair_open',frame={b=2,l=40,w=19},key='CUSTOM_CTRL_H',
            label='Advice',visible=false,on_activate=function()
                local item=self.item
                self:follow('repair',nil,nil,nil,item and {
                    owner=self.scope or item.owner,issue=item.issue})
            end},
        hotkey{view_id='impact_open',frame={b=2,l=1,w=19},key='CUSTOM_CTRL_P',
            label='Preview',visible=false,on_activate=function()
                if self.pages[self.page].id=='watch' then self:watchDrill(true)
                elseif self.comparison then self:openCurrent(true)
                elseif self.item then self:follow('impact',self.item.owner) end
            end},
        hotkey{view_id='plans_open',frame={b=2,l=52,w=14},key='CUSTOM_CTRL_P',
            label='Plans',visible=false,on_activate=function()
                local target=self.pages[self.page].id=='plans' and 'impact' or 'plans'
                self.parent_view:refresh(target,nil,nil,self.impact_plan)
            end},
        hotkey{view_id='impact_remove',frame={b=2,l=1,w=19},key='CUSTOM_CTRL_X',
            label='Try remove',visible=false,on_activate=function() self:changePlan(false) end},
        hotkey{view_id='impact_undo',frame={b=2,l=20,w=13},key='CUSTOM_CTRL_D',
            label='Undo',visible=false,on_activate=function() self:changePlan(nil) end},
        hotkey{view_id='impact_clear',frame={b=2,l=33,w=19},key='CUSTOM_CTRL_J',
            label='Clear plan',visible=false,on_activate=function() self:changePlan(nil,true) end},
        hotkey{view_id='unread',frame={b=2,l=1,w=16},key='CUSTOM_CTRL_U',
            label='Unread',visible=false,on_activate=function()
                self.unread_only=not self.unread_only
                self:selectPage(self.page)
            end},
        hotkey{view_id='read',frame={b=2,l=17,w=17},key='CUSTOM_CTRL_E',
            label='Mark read',visible=false,on_activate=function()
                if self.item and self.item.notification then self:markRead(self.item) end
            end},
        hotkey{view_id='conflict_export',frame={b=2,l=1,w=23},key='CUSTOM_CTRL_E',
            label='Export TSV',visible=false,on_activate=self:callback('exportConflicts')},
        hotkey{view_id='conflict_compare',frame={b=2,l=23,w=17},key='CUSTOM_CTRL_D',
            label='Compare',visible=false,on_activate=self:callback('compareConflicts')},
        hotkey{view_id='category',frame={b=2,l=41,w=23},key='CUSTOM_CTRL_J',
            label='Category',visible=false,on_activate=function()
                if self.comparison then
                    local c=self.comparison
                    if c.stage~='results' then return end
                    c.added=not c.added
                    self.query=nil
                    self:selectPage(self.page)
                    return
                end
                if self.pages[self.page].id=='conflicts' then
                    if self.category=='offline' then self.category=nil
                    elseif self.category=='live' then self.category='offline'
                    else self.category='live' end
                    self.query=nil
                    self:selectPage(self.page)
                    return
                end
                if self.category then self.category=nil
                elseif self.item and self.item.notification then self.category=self.item.notification.category
                else return end
                self:selectPage(self.page,nil,self.item and self.item.id)
            end},
        hotkey{view_id='mute',frame={b=2,l=51,w=16},key='CUSTOM_CTRL_H',
            label='Mute mod',visible=false,on_activate=function()
                local item=self.item
                if not item or not item.notification then return end
                runtime.mute_notifications(item.owner,not item.notification.muted)
                self:selectPage(self.page,nil,item.id)
            end},
        hotkey{view_id='skills',frame={b=2,r=45,w=15},key='CUSTOM_CTRL_S',
            label='Skills',visible=false,on_activate=function()
                if not self.item or not self.item.citizen_id then return end
                self.scope,self.query={skills=self.item.citizen_id},nil
                self:selectPage(self.page)
            end},
        hotkey{view_id='personality',frame={b=3,r=45,w=15},key='CUSTOM_CTRL_K',
            label='Traits',visible=false,on_activate=function()
                if not self.item or not self.item.citizen_id then return end
                self.scope,self.query={personality=self.item.citizen_id},nil
                self:selectPage(self.page)
            end},
        hotkey{view_id='needs',frame={b=3,r=30,w=15},key='CUSTOM_CTRL_N',
            label='Needs',visible=false,on_activate=function()
                if not self.item or not self.item.citizen_id then return end
                self.scope,self.query={needs=self.item.citizen_id},nil
                self:selectPage(self.page)
            end},
        hotkey{view_id='nearby',frame={b=3,r=14,w=16},key='CUSTOM_CTRL_P',
            label='Nearby',visible=false,on_activate=function()
                if not self.item or not self.item.citizen_id then return end
                self.scope,self.query={nearby=self.item.citizen_id},nil
                self:selectPage(self.page)
            end},
        hotkey{view_id='find',frame=skin and {t=0,r=4,w=6,h=2} or {b=3,r=0,w=13},key='CUSTOM_CTRL_F',
            label='Find',on_activate=self:callback('find')},
        hotkey{view_id='home_link',frame={b=3,r=14,w=15},key='CUSTOM_CTRL_O',
            label='Home',on_activate=function() self.parent_view:refresh('home') end},
        hotkey{view_id='debug_mode',frame={b=2,l=1,w=15},key='CUSTOM_CTRL_J',
            label='View',visible=false,on_activate=function()
                self.debug_mode=reqscript('internal/anvilweave/debugview').next_mode(self.debug_mode)
                self:selectPage(self.page)
            end},
        hotkey{view_id='debug_trace',frame={b=2,l=17,w=16},key='CUSTOM_CTRL_H',
            label='Trace',visible=false,on_activate=function()
                local _,on=runtime.debug_state()
                runtime.set_trace(not on,not on and self.scope or nil)
                self:selectPage(self.page)
            end},
        hotkey{view_id='debug_live',frame={b=2,l=34,w=15},key='CUSTOM_CTRL_L',
            label='Freeze',visible=false,on_activate=function()
                self.frozen=not self.frozen
                self.subviews.debug_live:setLabel(self.frozen and 'Live' or 'Freeze')
                if not self.frozen then self:selectPage(self.page) end
            end},
        hotkey{view_id='debug_save',frame={b=2,l=50,w=16},key='CUSTOM_CTRL_E',
            label='Export',visible=false,on_activate=function()
                local scope=self.scope
                editor.confirmReport(scope,function()
                    self:guard(function()
                        local path,file=reqscript('internal/anvilweave/debugview').export(scope)
                        print('Saved '..path..'  Review messages and watched values before sharing.')
                        self:message('Saved '..file,COLOR_LIGHTGREEN)
                    end)
                end)
            end},
        hotkey{view_id='pack_priority',frame={b=2,l=1,w=16},key='CUSTOM_CTRL_H',
            label='Priority',visible=false,on_activate=function()
                self:guard(function() packview.priority(self,self.item) end)
            end},
        hotkey{view_id='pack_filter',frame={b=2,l=18,w=16},key='CUSTOM_CTRL_E',
            label='Contents',visible=false,on_activate=function()
                self.parent_view:refresh('packs',self.item.pack)
            end},
        hotkey{view_id='pack_preview',frame={b=2,l=1,w=18},key='CUSTOM_CTRL_P',
            label='Preview',visible=false,on_activate=function()
                self:guard(function() self:previewPack() end)
            end},
        hotkey{view_id='pack_defaults',frame={b=2,l=35,w=25},key='CUSTOM_CTRL_D',
            label='Reset all packs',visible=false,on_activate=function()
                self:guard(function() packview.reset(self,self.item) end)
            end},
        hotkey{view_id='panel_prev',frame={b=2,l=1,w=16},key='CUSTOM_CTRL_P',
            label='Previous',visible=false,on_activate=function() panelview.move(self,-1) end},
        hotkey{view_id='panel_next',frame={b=2,l=18,w=15},key='CUSTOM_CTRL_N',
            label='Next',visible=false,on_activate=function() panelview.move(self,1) end},
        hotkey{view_id='panel_group',frame={b=2,l=34,w=16},key='CUSTOM_CTRL_J',
            label='Group',visible=false,on_activate=function() panelview.filter(self) end},
        hotkey{view_id='panel_reset',frame={b=2,l=34,w=17},key='CUSTOM_CTRL_D',
            label='Default',visible=false,on_activate=function()
                if self.item and self.item.field then panelview.change(self,self.item,nil,true) end
            end},
        hotkey{view_id='action',frame={b=1,l=1,w=16},key='SELECT',
            label='Open',on_activate=self:callback('submit')},
        hotkey{view_id='refresh',frame={b=1,l=18,w=16},key='CUSTOM_CTRL_R',
            label='Refresh',on_activate=function()
                if self.pages[self.page].id=='hotkeys' and runtime.ready() then runtime.hotkeys(nil,true) end
                self.parent_view:refresh()
            end},
        hotkey{view_id='restore_key',frame={b=2,l=1,w=17},key='CUSTOM_CTRL_D',
            label='Default',visible=false,on_activate=function()
                self:guard(function() self:bind(self.item,'default') end)
            end},
        hotkey{view_id='disable_key',frame={b=2,l=18,w=17},key='CUSTOM_CTRL_X',
            label='Disable',visible=false,on_activate=function()
                self:guard(function() self:bind(self.item,'off') end)
            end},
        hotkey{view_id='reset',frame={b=1,l=34,w=14},key='CUSTOM_CTRL_D',
            label='Reset',on_activate=function() self:reset(false) end},
        hotkey{view_id='reset_all',frame={b=1,l=48,w=18},key='CUSTOM_CTRL_X',
            label='Reset mod',on_activate=function() self:reset(true) end},
        hotkey{view_id='next_tab',frame={b=1,l=36,w=16},key='CUSTOM_CTRL_T',
            label='Next',on_activate=function() self:selectPage(self.page % #self.pages + 1) end},
        hotkey{view_id='memory',frame={b=1,l=52,w=16},key='CUSTOM_CTRL_M',
            label='Memories',visible=false,on_activate=function()
                if not self.item or not self.item.citizen_id then return end
                self.scope,self.query={memory=self.item.citizen_id},nil
                self:selectPage(self.page)
            end},
        -- Keep the scope action away from the destructive Ctrl-X on row 1.
        hotkey{view_id='settings_filter',frame={b=2,l=1,w=23},key='CUSTOM_CTRL_G',
            label='This mod',visible=false,on_activate=function() self:toggleSettings() end},
        hotkey{view_id='diagnose',frame={b=1,l=52,w=14},key='CUSTOM_CTRL_G',
            label='Check',on_activate=function()
                local page = self.pages[self.page].id
                if page=='panels' then panelview.back(self);return end
                if scoped[page] then self.parent_view:refresh(page);return end
                if page=='behavior' and self.scope then
                    local id=type(self.scope)=='table' and (self.scope.memory or self.scope.nearby or
                        self.scope.needs or self.scope.personality or self.scope.skills) or self.scope
                    self.parent_view:refresh('behavior',tostring(id))
                    return
                end
                local id = page=='mods' and self.item and self.item.owner or nil
                local stats = page=='performance' or page=='runtime'
                self:follow(stats and 'performance' or 'diagnostics',id)
            end},
    }
    if skin then skin.install(self) end
end

function Manager:postComputeFrame(body)
    if self.skin then self.skin.arrange(self,body) end
end

function Manager:onRenderBody(dc)
    if self.skin then self.skin.paint(self,dc) end
end

function Manager:message(text, pen)
    local v = self.subviews.message
    v.text_pen = pen or COLOR_GREY
    if self.skin then
        v.visible=text~=''
        v:setText(clip(text,self.frame_body.width-3))
        return
    end
    v:setText(clip(text, self.frame_body.width-(self.subviews.nearby.visible and 62 or 31)))
end

function Manager:onRenderFrame(dc,rect)
    Manager.super.onRenderFrame(self,dc,rect)
    if self.atlas and self.frame_body.width>=46 and self.frame_body.height>=17 then
        art.border(dc,rect,self.atlas,self.version or 'Mod Center')
    end
end

function Manager:onInput(keys)
    -- Some behavior detail pages use the entire hotkey row.
    if keys.CUSTOM_CTRL_O and not self.subviews.home_link.visible then
        self.parent_view:refresh('home')
        return true
    end
    if Manager.super.onInput(self,keys) then return true end
    -- The window gets first refusal (cancel a drag, resize or modal).
    if keys.LEAVESCREEN or keys._MOUSE_R then
        self:back()
        return true
    end
end

-- Keep only the selection and filters for a drill-down, never live rows,
-- scripts or controls. Rebuild the page against the current registry on Back.
function Manager:follow(target,owner,key,plan,advice)
    local center=self.parent_view
    local page=self.pages[self.page].id
    if page~=target then
        local stack=center.history or {}
        if #stack>=16 then table.remove(stack,1) end
        stack[#stack+1]={page=page,group=self.route_group,scope=self.scope,selected=self.item and self.item.id,
            query=self.query,unread_only=self.unread_only,category=self.category,comparison=self.comparison,watch_only=self.watch_only}
        center.history=stack
    end
    center:refresh(target,owner,key,plan,nil,advice)
end

function Manager:back()
    local center=self.parent_view
    if self.query and self.query~='' then
        self.query=nil
        self:selectPage(self.page,nil,self.item and self.item.id)
    elseif self.watch_only then
        self:toggleWatch()
    elseif self.comparison then
        local c=self.comparison
        if c.added then
            c.added=false
            self:selectPage(self.page)
        else
            local prev,selected=reqscript('internal/anvilweave/conflict-history').back(c)
            self.comparison=prev
            self:selectPage(self.page,nil,selected,nil,nil,not prev and c.initial or nil)
        end
    elseif self.panel and self.panel.list then
        panelview.back(self)
    elseif self.pages[self.page].id=='behavior' and self.scope then
        self.subviews.diagnose.on_activate()
    elseif center.history and #center.history>0 then
        local prior=table.remove(center.history)
        center:refresh(prior.page,nil,nil,nil,prior)
    elseif center.navigation.home_frame then
        center:refresh('home')
    else
        -- A direct command or API call did not come from the dashboard.
        center:dismiss()
    end
end

function Manager:guard(fn)
    local ok, err = pcall(fn)
    if not ok then
        self:message('Error: '..tostring(err):gsub('^.-%.lua:%d+: ', ''), COLOR_LIGHTRED)
        dfhack.printerr('[AnvilWeave UI] '..tostring(err))
    end
end

function Manager:previewPack()
    local v,item=self.subviews,self.item
    if not item or not item.previews then return end
    local i=(self.preview_index or 0)%#item.previews+1
    self.preview_index=i
    local id=item.previews[i]
    local sample,why=runtime.preview_pack(item.id,id,item.revision)
    v.translation.line,v.translation.media=nil,false
    v.title:setText(clip(('Preview %d/%d  %s'):format(i,#item.previews,id),self.frame_body.width-34))
    local text=''
    if not sample then
        text='Preview unavailable ('..why..').'
    elseif sample.text then
        local ok,line=pcall(glyphs.prepare,sample.text)
        if ok and line then v.translation.line=line
        else text=host_ui.native(sample.text) or 'This translation requires graphics mode.' end
    elseif item.id:find('/sounds/',1,true) then
        text='Playing once   '..sample.label
    else
        v.translation.media=true
    end
    v.detail.text_to_wrap=text
    v.detail.start_line_num=1
    v.detail:updateLayout()
    self:message(sample and sample.label or 'No changes made.',sample and COLOR_LIGHTCYAN or COLOR_YELLOW)
    v.pack_preview:setLabel(#item.previews>1 and 'Next sample' or 'Replay')
end

function Manager:describe(item)
    local v = self.subviews
    if self.preview_index then runtime.close_pack_preview() end
    self.preview_index,v.translation.media=nil,false
    self.item = item
    local panel=self.pages[self.page].id=='panels' and self.panel
    local component=panel and item and item.kind and item or nil
    v.control:set(component)
    v.title.visible,v.detail.visible=not component,not component
    v.panel_prev.visible=panel and panel.count>1 or false
    v.panel_next.visible=v.panel_prev.visible
    v.panel_reset.visible=component and component.field~=nil or false
    v.panel_group.visible=panel and panel.groups and #panel.groups>0 or false
    v.title:setText(clip(item and item.title or self.pages[self.page].title, self.frame_body.width-34))
    v.detail.text_to_wrap = item and item.detail or self.empty or ''
    if item and item.citizen_id and runtime.ready() then
        -- Read history only for the highlighted citizen.
        local social=reqscript('internal/anvilweave/social')
        v.detail.text_to_wrap=item.detail..'\n'..social.emotion_line(runtime.latest_emotion(item.citizen_id))
    end
    v.translation.line=nil
    local translated=item and (item.debug_text or item.notification and item.notification.bitmap and item.notification.text)
    if translated then
        local ok,line=pcall(glyphs.prepare,translated)
        if ok and line then
            v.translation.line=line
            -- Use the original UTF-8 message above the existing metadata.
            local text=v.detail.text_to_wrap:match('^[^\n]*\n\n(.*)$') or ''
            local rows=glyphs.height(line,self.frame_body.width-(self.skin and 35 or 33))
            v.detail.text_to_wrap=string.rep('\n',rows+1)..text
        end
    end
    v.detail.start_line_num = 1
    v.detail:updateLayout()
    v.action.visible = item and item.action ~= nil or false
    if v.action.visible then v.action:setLabel(item.action) end
    local setting = item and item.setting ~= nil or false
    v.reset.visible, v.reset_all.visible, v.next_tab.visible = setting, setting and not item.option, not setting
    local page = self.pages[self.page].id
    local monitor=page=='watch' and item and item.watch
    v.watch_dismiss.visible=monitor and monitor.pending or false
    v.watch_forget.visible=monitor and monitor.mode=='saved' and item.id=='watch/summary' or false
    v.watch_focus.visible=monitor and #monitor.review.items>0 or false
    v.watch_focus:setLabel(self.watch_only and 'Show all' or 'Affected')
    v.repair_open.visible=page=='diagnostics' or page=='watch'
    local preview=page=='impact'
    v.plans_open.visible=page=='repair' or preview or page=='plans'
    v.plans_open:setLabel(page=='plans' and (self.impact_plan and 'Back' or 'Edit') or 'Plans')
    v.impact_open.visible=page=='mods' and item~=nil or
        (page=='watch' or self.comparison~=nil) and item~=nil and item.preview_id~=nil
    if not self.skin then
        v.impact_open.frame.l=page=='watch' and 22 or 1
        v.impact_open.frame.w=page=='watch' and 17 or 19
        v.impact_open:updateLayout()
    end
    v.impact_remove.visible=preview and item~=nil and item.action~=nil and item.id~='anvilweave' and item.target~=false
    v.impact_undo.visible=preview and item~=nil and item.target~=nil
    v.impact_clear.visible=preview and self.impact_plan~=nil
    local pack=page=='packs' and item~=nil
    v.pack_priority.visible=pack and item.pack~=nil and item.action~=nil
    v.pack_filter.visible=pack and item.pack~=nil and self.scope~=item.pack
    v.pack_preview.visible=pack and item.previews~=nil
    v.pack_preview:setLabel('Preview')
    v.pack_defaults.visible=pack and item.revision~=nil and not registry.pack_index().prefs.problem
    local journal=page=='debug' and runtime.ready()
    v.debug_mode.visible,v.debug_trace.visible=journal,journal
    v.debug_live.visible,v.debug_save.visible=journal,journal
    if journal then
        local _,on=runtime.debug_state()
        v.debug_live:setLabel(self.frozen and 'Live' or 'Freeze')
        v.debug_trace:setLabel(on and 'Stop' or 'Trace')
    end
    local note=item and item.notification
    v.restore_key.visible=item~=nil and item.hotkey~=nil
    v.disable_key.visible=v.restore_key.visible and item.hotkey.combo~='off'
    v.unread.visible=page=='notifications' and runtime.ready()
    v.unread:setLabel(self.unread_only and 'Show all' or 'Unread')
    v.read.visible=note and note.unread or false
    local cmp=self.comparison
    v.conflict_export.visible=page=='conflicts' and not cmp
    v.conflict_compare.visible=page=='conflicts' and (not cmp or cmp.stage=='results')
    v.category.visible=page=='conflicts' and (not cmp or cmp.stage=='results')
        or page=='notifications' and (note~=nil or self.category~=nil)
    if not self.skin then
        v.category.frame.l=page=='conflicts' and 41 or 34
        v.category.frame.w=page=='conflicts' and 23 or 17
        v.category:updateLayout()
    end
    if cmp then
        v.category:setLabel(cmp.added and 'Show all' or 'New only')
    elseif page=='conflicts' then
        v.category:setLabel(self.category=='live' and 'SDK only' or self.category=='offline' and 'Show all' or 'Game only')
    else v.category:setLabel(self.category and 'All types' or 'Category') end
    v.mute.visible=note~=nil
    if note then v.mute:setLabel(note.muted and 'Unmute' or 'Mute mod') end
    v.memory.visible = page=='behavior' and item~=nil and item.citizen_id~=nil
    v.nearby.visible = v.memory.visible
    v.home_link.visible = not v.nearby.visible
    v.needs.visible = v.memory.visible
    v.personality.visible = v.memory.visible
    v.skills.visible = v.memory.visible
    v.settings_filter.visible=page=='settings' and (self.scope~=nil or item and item.owner~=nil) or false
    v.settings_filter:setLabel(self.scope and 'All mods' or 'This mod')
    v.diagnose.visible = page=='mods' or page=='runtime' or page~='settings' and self.scope~=nil
    v.diagnose:setLabel(page=='mods' and 'Check' or page=='runtime' and 'Stats' or page=='behavior' and 'Back' or 'All')
    if panel and panel.list then v.diagnose:setLabel('Back') end
    if self.skin then
        self:message('')
        self.skin.describe(self)
    else
        self:message(v.nearby.visible and 'Esc Back' or 'Ctrl-T / Ctrl-Y  Switch tabs     Esc  Back')
    end
end

function Manager:toggleSettings()
    if self.pages[self.page].id~='settings' then return end
    if self.scope then self.scope=nil
    elseif self.item then self.scope=self.item.owner
    else return end
    -- Keep the highlighted row in both directions, including live options.
    self:selectPage(self.page,nil,self.item and self.item.id)
end

function Manager:find()
    local page=self.pages[self.page]
    editor.close()
    local prompt='Enter text to filter. Leave blank to show all.'
    local localized=({['zh-cn']='输入关键词。留空确认可清除筛选。',
        ['zh-tw']='輸入關鍵字。留空確認可清除篩選。'})[self.lang]
    if localized then
        local ok,tokens=pcall(glyphs.tokens,localized,44)
        if ok and tokens then prompt=tokens end
    end
    editor.active=host_ui.dialogs().showInputPrompt('Find on this tab',prompt,COLOR_WHITE, self.query or '',
        function(value)
            editor.active=nil
            if self.pages[self.page]~=page then return end
            self.query = value:match('^%s*(.-)%s*$')
            if self.panel and self.panel.list then self.panel.number=1 end
            self:selectPage(self.page)
        end,function() editor.active=nil end)
end

-- The text-mode footer can clip a complete filename. Use the full status
-- line in both layouts and never surface an OS error containing a local path.
local function conflict_status(m,en,cn,tw,pen)
    local label=m.skin and m.subviews.message or m.subviews.heading
    local width=m.frame_body.width-3
    local localized=m.lang=='zh-cn' and cn or m.lang=='zh-tw' and tw
    local text=clip(en,width)
    if localized then
        local ok,tokens=pcall(glyphs.tokens,localized,width)
        if ok and tokens then text=tokens end
    end
    label.visible,label.text_pen=true,pen
    if not m.skin then m.subviews.heading_line.visible=false end
    label:setText(text)
end

local function history_error(m,reason)
    if reason=='changed' then
        conflict_status(m,'First report changed. Select it again.',
            '前一份报告已更改或移除，请重新选择。','前一份報告已變更或移除，請重新選擇。',COLOR_LIGHTRED)
    elseif reason=='unavailable' then
        conflict_status(m,'Game scan unavailable. Press Ctrl-R to retry.',
            '无法读取当前游戏，请刷新后重试。','無法讀取目前遊戲，請重新整理後再試。',COLOR_LIGHTRED)
    else
        conflict_status(m,'Cannot read this report. Select another AWCS1 file.',
            '无法读取这份报告，请选择其他 AWCS1 文件。','無法讀取這份報告，請選擇其他 AWCS1 檔案。',COLOR_LIGHTRED)
    end
end

function Manager:compareConflicts()
    if self.pages[self.page].id~='conflicts' then return end
    local initial=self.comparison and self.comparison.initial or {
        selected=self.item and self.item.id,scope=self.scope,query=self.query,category=self.category}
    self.comparison=reqscript('internal/anvilweave/conflict-history').start(initial)
    self.scope,self.query,self.category=nil,nil,nil
    self:selectPage(self.page)
end

function Manager:openCurrent(preview)
    local item,c=self.item,self.comparison
    if not item or not item.issue or not item.delta or not c or c.second or c.meta~=item.context then return end
    local center=reqscript('internal/anvilweave/conflict-center')
    local ok,_,targets=pcall(center.capture,self.version)
    local current=ok and center.live_target(targets,item.delta)
    if not current then
        return conflict_status(self,'Game evidence changed. Refresh the comparison.',
            '游戏内证据已变化，请刷新对照结果。','遊戲內證據已變更，請重新整理對照結果。',COLOR_YELLOW)
    end
    if preview then self:follow('impact',item.preview_id)
    else self:follow('diagnostics',current.owners[1],nil,nil,{conflict=current}) end
end

function Manager:advanceComparison(item)
    if item.delta then return self:openCurrent(false) end
    local next_view,why=reqscript('internal/anvilweave/conflict-history').choose(self.comparison,item,self.version)
    if not next_view then return history_error(self,why) end
    self.comparison,self.query=next_view,nil
    self:selectPage(self.page)
end

function Manager:exportConflicts()
    local page=self.pages[self.page]
    if self.comparison or page.id~='conflicts' or not view or view.subviews.manager~=self then return end
    local function prepare()
        return reqscript('internal/anvilweave/conflict-center').prepare_export(self.version)
    end
    local ok,plan=pcall(prepare)
    if not ok then
        return conflict_status(self,'Scan failed. Refresh and retry. No file saved.',
            '读取失败，请刷新重试。未保存文件。','讀取失敗，請重新整理。未儲存檔案。',COLOR_LIGHTRED)
    end
    local item=self.item
    editor.confirmConflicts(self.lang,plan,function()
        if not view or view.subviews.manager~=self or self.pages[self.page]~=page
                or self.item~=item then return end
        local saved,file=pcall(plan.save)
        if not saved or not file then
            return conflict_status(self,'Export failed. Check game folder permissions and free space.',
                '导出失败，请检查游戏目录写入权限和剩余空间。',
                '匯出失敗，請檢查遊戲目錄寫入權限和剩餘空間。',COLOR_LIGHTRED)
        end
        if plan.partial then
            conflict_status(self,'Partial   '..file,'已保存部分报告  '..file,'已儲存部分報告  '..file,COLOR_YELLOW)
        else
            conflict_status(self,'Saved   '..file,'已保存  '..file,'已儲存  '..file,COLOR_LIGHTGREEN)
        end
    end)
end

function Manager:toggleWatch()
    if self.pages[self.page].id~='watch' then return end
    self.watch_only=not self.watch_only
    self.query=nil
    self:selectPage(self.page,nil,self.item and self.item.id)
end

function Manager:watchDrill(preview)
    local item=self.item
    if not item or not item.owner or (preview and not item.preview_id) then return end
    if not reqscript('internal/anvilweave/compat-watch').is_current(item.stamp) then
        self:selectPage(self.page,nil,item.id)
        return self:message('Changes refreshed. Check the selected mod.',COLOR_YELLOW)
    end
    if preview then
        self:follow('impact',item.preview_id)
    else
        local target=item.review and item.review.chain[2]
        self:follow('diagnostics',item.owner,nil,nil,target and {watch_target=target})
    end
end

function Manager:watchAction(action)
    local item=self.item
    if self.pages[self.page].id~='watch' or not item or not item.stamp then return end
    local function apply()
        if not view or view.subviews.manager~=self or self.item~=item then return end
        local ok,why=reqscript('internal/anvilweave/compat-watch')[action](item.stamp)
        self.query=nil
        self:selectPage(self.page,nil,item.id)
        if not ok then self:message('Version watch: '..why..'. Refresh and try again.',COLOR_LIGHTRED)
        elseif action~='dismiss' then self:message('Save this fortress to keep the change.',COLOR_LIGHTGREEN) end
    end
    if action=='dismiss' then return apply() end
    local forget=action=='forget'
    local prompt=forget and 'Forget the saved baseline for this fortress?'
        or 'Use the current versions and dependency status as the new baseline?'
    local localized=({['zh-cn']=forget and '删除本要塞的巡检基准？' or '用当前版本与依赖状态作为新基准？',
        ['zh-tw']=forget and '刪除本要塞的巡檢基準？' or '用目前版本與相依狀態作為新基準？'})[self.lang]
    if localized then
        local ok,tokens=pcall(glyphs.tokens,localized,44)
        if ok and tokens then prompt=tokens end
    end
    editor.close()
    editor.active=host_ui.dialogs().showYesNoPrompt('AnvilWeave / Version watch',prompt,COLOR_YELLOW,
        function() editor.active=nil; apply() end,function() editor.active=nil end)
end

-- Plans belong to the current window. Build a candidate separately so failed
-- edits cannot erase a working preview. false is a removal, nil undoes an edit.
function Manager:changePlan(value,clear)
    local item=self.item
    if self.pages[self.page].id~='impact' or not (item or clear) then return end
    local plan={}
    if not clear then
        for k,v in pairs(self.impact_plan or {}) do plan[k]=v end
        if value==item.version then value=nil end
        plan[item.id]=value
    end
    self:selectPage(self.page,nil,item and item.id,nil,plan)
end

function Manager:editVersion(item)
    local prompt='Enter a target version, e.g. 2.1.0.\nPreview only. No files are changed.'
    local localized=({['zh-cn']='输入目标版本，例如 2.1.0。\n仅用于预演，不会修改文件。',
        ['zh-tw']='輸入目標版本，例如 2.1.0。\n僅用於預演，不會修改檔案。'})[self.lang]
    if localized then
        local ok,tokens=pcall(glyphs.tokens,localized,42)
        if ok and tokens then prompt=tokens end
    end
    editor.close()
    local dialog
    dialog=host_ui.dialogs().showInputPrompt('AW / '..clip(item.id,28)..'  '..clip(item.version,14),
        prompt,COLOR_WHITE,item.target or '',function(value)
            if editor.active~=dialog then return end
            editor.active=nil
            if view~=self.parent_view or view.subviews.manager~=self or self.item~=item then return end
            self:changePlan(value:match('^%s*(.-)%s*$'))
        end,function() if editor.active==dialog then editor.active=nil end end,50)
    editor.active=dialog
end

function Manager:selectPage(index, owner, selected, key, candidate, prior, advice)
    local switching=index~=self.page
    if switching or owner then self.query = nil end
    if switching then
        self.scope,self.unread_only,self.category,self.comparison=nil,false,nil,nil
        self.watch_only=nil
    end
    self.page = index
    local page = self.pages[index]
    if page.id~='debug' or owner then self.debug_mode,self.frozen=nil,false end
    if page.id=='debug' then self.debug_revision=runtime.debug_state() end
    if page.id~='panels' then self.panel=nil
    elseif owner then self.panel={page=key} end
    if page.id=='settings' and switching then self.scope=self.settings_owner end
    if page.id=='diagnostics' or page.id=='performance' or scoped[page.id] then
        if owner then self.scope,owner = owner,nil end
    elseif page.id~='behavior' then
        self.scope = nil
    end
    if prior then
        self.query,self.scope=prior.query,prior.scope
        self.category,self.unread_only=prior.category,prior.unread_only
        self.comparison,self.watch_only=prior.comparison,prior.watch_only
        selected=prior.selected
    end
    if page.id=='settings' then self.settings_owner=self.scope end
    -- Only the inputs survive tab changes. Recompute current results even
    -- if a target disappeared, and leave Ctrl-J available on an invalid draft.
    local preview=page.id=='impact' or page.id=='plans'
    self.impact_plan=preview and self.parent_view.preview_draft or nil
    local plan=candidate or self.impact_plan
    local load_page=catalog.content
    if page.id=='watch' and self.watch_only then
        load_page=function()
            return reqscript('internal/anvilweave/watch-view').content(true)
        end
    elseif self.comparison then
        load_page=function()
            return reqscript('internal/anvilweave/conflict-history').content(self.comparison)
        end
    end
    local ok, items, heading, empty, panel, failure = pcall(load_page,page,self.scope,self.unread_only,
        self.category,self.panel,self.query,self.debug_mode,plan)
    if self.watch_only and (not ok or not items[1] or not items[1].review) then
        self.watch_only,self.query=nil,nil
    end
    if candidate then
        if not ok or failure then
            if not ok then dfhack.printerr('[AnvilWeave UI] '..tostring(items)) end
            local reason=failure=='invalid_version' and 'Enter a stable version, e.g. 2.1.0.'
                or empty or 'Preview unavailable. Press Ctrl-R to refresh.'
            self:message(reason,COLOR_LIGHTRED)
            return
        end
        self.impact_plan=next(candidate) and candidate or nil
        self.parent_view.preview_draft=self.impact_plan
        self.query=nil -- reveal all dependents even if the provider was found with Ctrl-F
    end
    self.panel=panel
    if not ok then
        dfhack.printerr('[AnvilWeave UI] '..tostring(items))
        empty, items, heading = tostring(items), {}, 'Page unavailable'
    elseif #items>0 and self.query and self.query~='' and not (panel and panel.list) then
        local filtered, pattern = {}, self.query:lower()
        for _, item in ipairs(items) do
            local text = table.concat({item.title, item.sub, item.detail,item.search or ''}, ' '):lower()
            if text:find(pattern, 1, true) then filtered[#filtered+1] = item end
        end
        heading = ('Found %d of %d   /   %s'):format(#filtered,#items,self.query)
        empty, items = 'No matches. Press Esc to clear the filter.', filtered
    end
    -- A caller may target an exact declared key or a live option. A stale
    -- link must never put an unrelated editable setting under Enter.
    if page.id=='settings' and self.scope and key and ok and #items>0 then
        owner=self.scope
    end
    if page.id=='diagnostics' and advice and advice.watch_target and ok then
        for _,row in ipairs(items) do
            if row.issue and row.issue.target==advice.watch_target then
                selected=row.id
                break
            end
        end
    end
    if page.id=='diagnostics' and advice and advice.conflict and ok then
        -- A mod can have several issues of the same kind. Recheck the
        -- original owners and required range against the fresh diagnostics.
        local prior_issue=advice.conflict
        for _,row in ipairs(items) do
            local f=row.issue
            if f and f.code==prior_issue.code and (f.target or f.resource)==prior_issue.subject
                    and f.range==prior_issue.range and
                    table.concat(f.affected,'/')==table.concat(prior_issue.owners,'/') then
                selected=row.id
                break
            end
        end
        if not selected then
            -- The provider may have been replaced while the list was open.
            -- Keep Enter inert until the player chooses a current problem.
            selected='diagnostic/changed'
            table.insert(items,1,{id=selected,title=self.scope,sub='Check again',
                detail='This finding is no longer listed separately. Press Ctrl-R to refresh.'})
        end
    end
    if page.id=='repair' and advice and advice.owner and ok then
        selected=reqscript('internal/anvilweave/repair-view').focus(items,advice.owner,advice.issue)
    end
    self.empty = empty
    local choices, position = {}, 1
    if page.id=='languages' and not selected then selected='language/'..runtime.language() end
    if page.id=='packs' and key then selected=key end
    local found = false
    for i, item in ipairs(items) do
        local pen = status_colors[item.state] or COLOR_CYAN
        local sub=item.setting and tostring(item.value)..'  /  '..item.sub or item.sub
        choices[i] = {item=item, text=page.id=='panels' and panelview.choice(item,pen) or
            {{text=' '..clip(item.label or item.title,25)..' '}, NEWLINE,
            {text=' '..clip(sub,25),pen=pen}}}
        if selected == item.id or (not found and owner and item.owner==owner
                and (not key or key==item.setting)) then
            position, found = i, true
        end
    end
    if owner and not found then
        choices,items = {},{}
        self.empty = page.id=='settings' and 'No setting for '..owner..'/'..key..'. Press Ctrl-R to reload this mod.'
            or 'No entry for '..owner..'. Check Mods or press Ctrl-R to show all.'
    end
    if self.skin then
        self.skin.updatePage(self,heading,items)
    else
        self.subviews.tabs:scrollTabIntoView(index)
        local width=self.frame_body.width-3
        local nav=self.parent_view and self.parent_view.navigation
        if page.id=='settings' then
            local total=#items..' entries'
            heading=(self.scope or 'All mods')..'  /  '..total..
                (self.query and self.query~='' and '  /  '..self.query or '')
        end
        local home=reqscript('internal/anvilweave/center-home')
        if self.route_group then
            heading=home.captions[self.route_group][1]..'  '..index..'/'..#self.pages..'   '..heading
        end
        local localized=nav and nav.lang~='en' and home.heading(nav.lang,page.id,heading,width)
        if self.subviews.heading_line then self.subviews.heading_line.visible=not localized end
        self.subviews.heading.text_pen=COLOR_LIGHTCYAN
        self.subviews.heading:setText(localized or clip(heading,width))
    end
    self.subviews.list:setChoices(choices, position)
    if owner and not found then self:message('No available entry for '..owner, COLOR_YELLOW) end
end

function Manager:save(item, fn)
    self:guard(function()
        fn()
        self:selectPage(self.page, nil, item.id)
        self:message(item.option and 'Updated by '..item.owner..'.' or
            'Updated. Save the game to keep changes.', COLOR_LIGHTGREEN)
    end)
end

local function currentConfig(item)
    local spec=registry.schema(item.owner)
    assert(spec.config and spec.config[item.setting]==item.field,
        'Definition changed. Press Ctrl-R to refresh.')
    local client=runtime.open(item.owner)
    assert(client:config(item.setting)==item.value, 'Value changed. Press Ctrl-R to refresh.')
    return client
end

function Manager:reset(all)
    local item = self.item
    if not item or not item.setting then return end
    self:guard(function()
        if item.option then
            if not all then
                self:save(item,function() runtime.set_option(item.option,item.field.default) end)
            end
            return
        end
        local client = currentConfig(item)
        local function apply()
            self:save(item, function()
                assert(currentConfig(item)==client, 'Session changed')
                if all then client:resetConfig() else client:resetConfig(item.setting) end
            end)
        end
        if all then editor.confirmReset(item.owner, apply) else apply() end
    end)
end

function Manager:markRead(item)
    runtime.read_notification(item.notification.id)
    self:selectPage(self.page,nil,item.id)
end

function Manager:bind(item,value)
    local r=item.hotkey
    local result=runtime.set_hotkey(r.owner,r.key,value,r.revision)
    self:selectPage(self.page,nil,item.id)
    if result.reason then self:message(result.reason,COLOR_YELLOW)
    else self:message('Updated. Save the game to keep changes.',COLOR_LIGHTGREEN) end
end

function Manager:submit()
    local item, page = self.item, self.pages[self.page]
    if not item or not item.action then return end
    self:guard(function()
        if page.id=='watch' then
            if item.change or item.review then self:watchDrill(false)
            else self:watchAction('accept') end
        elseif page.id=='plans' then
            self.parent_view:refresh('impact',nil,nil,item.plan.changes)
        elseif page.id=='repair' then
            local p=item.preview
            if p then
                -- Re-evaluate just this hypothesis against today's registry.
                -- A stale target leaves an error page with a clearable plan.
                self:follow('impact',nil,nil,{[p.id]=p.version})
            else self:follow('diagnostics',item.owner) end
        elseif page.id=='impact' then
            self:editVersion(item)
        elseif page.id == 'mods' then
            if item.action=='Diagnose' then self:follow('diagnostics',item.owner)
            else self:follow('settings',item.owner) end
        elseif page.id=='conflicts' then
            if self.comparison then self:advanceComparison(item)
            elseif item.source=='aw' then self:follow('diagnostics',item.owner,nil,nil,{conflict=item.issue})
            elseif item.source=='live' then self:follow('discovery',item.owner) end
        elseif page.id=='discovery' then
            self:follow('diagnostics',item.owner)
        elseif page.id=='packs' then
            packview.submit(self,item)
        elseif page.id=='debug' then
            self.scope=item.owner
            self:selectPage(self.page,nil,item.id)
        elseif page.id=='panels' then
            panelview.submit(self,item)
        elseif page.id == 'diagnostics' then
            if item.package_hint then
                self:follow('discovery',item.package_hint)
            elseif item.pack_issue then
                self:follow('packs',item.owner,item.pack_issue)
            elseif item.translation then
                self:follow('languages',item.owner)
            elseif item.hotkey_id then
                self:follow('hotkeys',item.owner)
                self:selectPage(self.page,nil,item.hotkey_id)
            else self:follow('mods',item.owner) end
        elseif page.id=='languages' then
            self:save(item,function() runtime.set_language(item.language) end)
        elseif page.id=='hotkeys' then
            editor.capture(item.hotkey,function(value) self:bind(item,value) end)
        elseif page.id=='notifications' then
            if item.action=='Read' then self:markRead(item);return end
            local ok,reason=runtime.locate_notification(item.notification.id)
            if ok then self.parent_view:dismiss()
            else self:message(reason,COLOR_YELLOW) end
        elseif page.id=='storage' then
            local r=item.record
            local msg=reqscript('internal/anvilweave/records').run(r.owner,r.kind,r.key,r.status~='pending',false)
            self:message(msg,COLOR_LIGHTGREEN)
        elseif page.id == 'features' then
            runtime.set_feature(item.feature, not item.feature.enabled)
            if self.pages[self.page]==page then self:selectPage(self.page, nil, item.id) end
        elseif page.id=='behavior' then
            if self.scope then
                self.parent_view:refresh('behavior',item.owner)
            else
                self.scope,self.query=item.citizen_id,nil
                self:selectPage(self.page)
            end
        elseif page.id=='performance' and item.owner then
            self.parent_view:refresh('performance',item.owner)
        elseif page.id=='runtime' or page.id=='performance' then
            runtime.profile(item.operation)
            self:selectPage(self.page, nil, item.id)
        elseif page.id == 'settings' then
            local client = not item.option and currentConfig(item)
            editor.edit(item.field.label or item.setting, item.field, item.value, function(value)
                self:save(item, function()
                    if item.option then return runtime.set_option(item.option,value) end
                    assert(currentConfig(item)==client, 'Session changed')
                    if value~=item.value then client:configure({[item.setting]=value}) end
                end)
            end)
        else
            local result = runtime.activate(page.id, item.index, item.callback)
            if self.pages[self.page] ~= page then return end
            self.parent_view:refresh()
            if type(result)=='string' then self:message(result, COLOR_LIGHTGREEN) end
        end
    end)
end

Center = defclass(Center, gui.ZScreen)
Center.ATTRS{focus_path='anvilweave', pass_mouse_clicks=false, pass_pause=false, initial_pause=true}

-- Refresh only the visible journal, never start a game timer or re-run
-- callbacks. Follow the newest row unless the player selected an older one.
function Center:onIdle()
    Center.super.onIdle(self)
    local w=self.subviews.manager
    if not w or w.pages[w.page].id~='debug' or w.frozen or editor.active or not runtime.ready() then return end
    local now=host_time.milliseconds()
    if w.debug_ms and now>=w.debug_ms and now-w.debug_ms<500 then return end
    w.debug_ms=now
    if w.debug_revision~=runtime.debug_state() then
        local index=w.subviews.list:getSelected()
        w:selectPage(w.page,nil,index and index>1 and w.item and w.item.id or nil)
    end
end

-- Give the DFHack tab strip and the graphical arrows the same ordered
-- page list. Direct commands, search results and extensions stay global.
local function detail_pages(group,target)
    local pages=catalog.pages()
    if group then
        local by_id,ordered={},{}
        for _,page in ipairs(pages) do by_id[page.id]=page end
        local found=false
        for _,id in ipairs(reqscript('internal/anvilweave/center-index').route(group)) do
            if by_id[id] then
                ordered[#ordered+1]=by_id[id]
                if id==target then found=true end
            end
        end
        if found then return ordered,group end
    end
    return pages
end

-- Rebuild the native tab strip when a provider is added, removed or renamed.
function Center:refresh(target, owner, key, plan, prior, advice)
    if not self.navigation then
        self.navigation={lang=reqscript('internal/anvilweave/center-index').preference(),
            atlas=art.resolve(),version=reqscript('anvilweave').VERSION}
    end
    if target=='home' or not target and self.subviews.home then
        self.history,self.navigation.route_group=nil,nil
        local home=self.subviews.home
        if not home then
            local dashboard=reqscript('internal/anvilweave/center-home')
            runtime.close_pack_preview()
            home=dashboard.Home{view_id='home',state=self.navigation,frame=self.navigation.home_frame or {w=100,h=40}}
            home:reload()
            self.subviews,self.focus_group={},{self}
            self:addviews{home}
            self:updateLayout()
        else
            home:reload()
        end
        return
    end
    local old = self.subviews.manager
    local scope = not target and old and old.scope or nil
    local refreshing=not target and old
    local keep_panel = refreshing and old.pages[old.page].id=='panels'
    local keep_debug = not target and old and old.pages[old.page].id=='debug'
    local previous = old and old.pages[old.page].id
    local keep_impact = not target and (previous=='impact' or previous=='plans')
    if old and (target=='diagnostics' or target=='performance' or scoped[target]) then
        old.query=nil
        old.unread_only,old.category=false,nil
        old.panel=nil
    end
    local selected = not target and old and old.item and old.item.id
    if keep_debug and old.subviews.list:getSelected()==1 then selected=nil end
    target = target or previous or 'mods'
    if prior then self.navigation.route_group=prior.group end
    local pages,group=detail_pages(self.navigation.route_group,target)
    self.navigation.route_group=group
    local replace = not old or #old.pages ~= #pages
    local index
    for i,p in ipairs(pages) do
        if p.id == target then index = i end
        if not replace and (old.pages[i].id ~= p.id or old.pages[i].title ~= p.title) then replace=true end
    end
    if replace then
        if self.subviews.home then
            self.navigation.home_frame=self.subviews.home.frame or {w=100,h=40}
        end
        runtime.close_pack_preview()
        self.subviews, self.focus_group = {}, {self}
        self:addviews{Manager{view_id='manager', pages=pages, page=index or 1,
            atlas=self.navigation.atlas, version=self.navigation.version, lang=self.navigation.lang}}
        self:updateLayout()
    else
        old.pages = pages
    end
    local window = self.subviews.manager
    window.scope,window.route_group=scope,group
    if refreshing and target=='watch' then
        window.watch_only,window.query=old.watch_only,old.query
    else
        window.watch_only=nil
        if target=='watch' then window.query=nil end
    end
    local compare_failure
    if refreshing and target=='conflicts' and old.comparison then
        local session=old.comparison
        local history=reqscript('internal/anvilweave/conflict-history')
        window.comparison,compare_failure=history.refresh(session,window.version)
        if not window.comparison then
            window.comparison=history.start(session.initial)
            selected='file/'..session.first
            old.query=nil
        end
    else
        window.comparison=nil
    end
    if refreshing and target=='conflicts' then
        -- Provider tabs can change during Ctrl-R and replace the window.
        window.query,window.category=old.query,old.category
    end
    if target=='settings' then
        window.settings_owner=scope
        window.query=refreshing and old.query or nil
    end
    if keep_impact then
        window.query=old.query
    elseif target=='impact' or target=='plans' then
        if plan then self.preview_draft=plan end
        window.query=nil
    end
    if replace and keep_panel then window.panel,window.query=old.panel,old.query end
    if replace and keep_debug then
        window.debug_mode,window.frozen,window.query=old.debug_mode,old.frozen,old.query
    end
    window:selectPage(index or 1, owner, selected, key, nil, index and prior, advice)
    if compare_failure then history_error(window,compare_failure) end
    if not index then window:message('Page unavailable: '..target, COLOR_YELLOW) end
end

function Center:onDismiss()
    self.preview_draft,self.history=nil,nil
    runtime.close_pack_preview()
    editor.close()
    if view == self then view = nil end
end

function show(page, owner, key)
    if view then
        editor.close()
        view.history=nil
        view.navigation.route_group=nil
    end
    view = view and view:raise() or Center{}:show()
    view:refresh(page or (owner and 'mods' or 'home'), owner, key)
    return view
end

function open_panel(owner,page)
    if view then
        local w=view.subviews.manager
        local tab=w and w.pages[w.page]
        if (editor.active and editor.active:isActive()) or
                (tab and tab.id=='panels' and w.scope and w.scope~=owner) or (tab and tab.owner and tab.owner~=owner) then
            return nil,'busy'
        end
    end
    return show('panels',owner,page)
end

host_events.on_state('anvilweave_ui',function(event)
    if view and (event=='map_unloaded' or event=='world_unloaded' or event=='map_loaded') then
        view:dismiss()
    end
end)
