-- Graphical detail pages. The catalog, selection model, scrollbar, panel
-- controls and action callbacks are shared with the text-mode manager.
--@ module=true
local host=reqscript('internal/anvilweave/host-ui')
local widgets=host.widgets()
local art=reqscript('internal/anvilweave/center-art')
local glyphs=reqscript('internal/anvilweave/glyphs')
local home=reqscript('internal/anvilweave/center-home')
local text=home.drawText

local labels={
    Home={'首页','首頁'}, Close={'关闭','關閉'}, Check={'诊断','診斷'}, Refresh={'刷新','重新整理'},
    Settings={'设置','設定'}, Diagnose={'诊断','診斷'}, ['View mod']={'查看模组','查看模組'},
    Unread={'未读','未讀'}, ['Show all']={'全部','全部'}, ['Mark read']={'已读','已讀'},
    Category={'分类','分類'}, ['All types']={'全部类型','全部類別'}, ['Mute mod']={'静音','靜音'},
    Unmute={'取消静音','取消靜音'}, Skills={'技能','技能'}, Traits={'性格','性格'},
    Needs={'需求','需求'}, Nearby={'附近','附近'}, View={'视图','檢視'}, Trace={'追踪','追蹤'},
    Freeze={'冻结','凍結'}, Live={'实时','即時'}, Export={'导出','匯出'}, Priority={'优先级','優先順序'},
    Contents={'内容','內容'}, Preview={'预览','預覽'}, ['Next sample']={'下一项','下一項'},
    Replay={'重播','重播'}, ['Reset all packs']={'全部重置','全部重設'},
    Previous={'上一页','上一頁'}, Next={'下一页','下一頁'}, Group={'分组','分組'},
    Default={'默认值','預設值'}, Open={'打开','開啟'}, Disable={'禁用','停用'}, Enable={'启用','啟用'},
    Reset={'重置','重設'}, ['Reset mod']={'重置模组','重設模組'}, Memories={'回忆','記憶'},
    Stats={'统计','統計'}, Back={'返回','返回'}, All={'全部','全部'}, Cause={'原因','原因'},
    Packs={'资源包','資源包'}, Languages={'语言','語言'}, Hotkeys={'快捷键','快速鍵'},
    Choose={'选择','選擇'}, Toggle={'切换','切換'}, Edit={'编辑','編輯'}, Stop={'停止','停止'},
    Adjust={'调整','調整'}, Read={'已读','已讀'}, Locate={'定位','定位'}, Use={'使用','使用'},
    ['Filter mod']={'筛选模组','篩選模組'}, Rebind={'改键','改鍵'}, ['Test backup']={'验证备份','驗證備份'},
    Start={'开始','開始'}, Clear={'清除','清除'}, Run={'执行','執行'}, Relations={'关系','關係'},
    Citizen={'居民','居民'}, Version={'版本','版本'}, Ready={'可用','可用'}, Blocked={'受阻','受阻'},
    Warning={'警告','警告'}, Required={'必需','必要'}, Optional={'可选','選用'}, Conflicts={'冲突','衝突'},
    Exclusive={'独占','獨佔'}, Error={'错误','錯誤'}, Entries={'条目','項目'},
    Current={'当前值','目前值'}, Bounds={'范围','範圍'}, Options={'可选值','可選值'},
    Enabled={'已启用','已啟用'}, Disabled={'已禁用','已停用'},
    ['This switch uses the owning mod settings.']={'此开关使用所属模组的设置。','此開關使用所屬模組的設定。'},
    ['Managed by the mod. Ctrl-D restores this option.']={'由模组管理。按 Ctrl-D 恢复默认值。','由模組管理。按 Ctrl-D 還原預設值。'},
    ['This fortress only. Save the game to keep changes.']={'仅对当前要塞生效。保存游戏以保留更改。','僅適用目前要塞。儲存遊戲以保留變更。'},
    ['No declared conflicts.']={'未发现已声明的冲突。','未發現已宣告的衝突。'},
    ['Shared library for registered mods.']={'为已登记模组提供公共接口。','為已登記模組提供共用介面。'},
    ['Select a mod to check its dependencies.']={'选择左侧模组，查看前置要求。','選擇左側模組，查看相依需求。'},
    ['See Discovery for unregistered packages.']={'未登记的模组可在“模组包与脚本来源”查看。','未登記的模組可在「模組包與指令碼來源」檢視。'},
}
local states={READY={'Ready',COLOR_LIGHTGREEN},BLOCKED={'Blocked',COLOR_LIGHTRED},WARNING={'Warning',COLOR_YELLOW}}
local styles={[COLOR_YELLOW]='gold',[COLOR_LIGHTGREEN]='good',[COLOR_LIGHTRED]='alert',[COLOR_GREY]='muted'}
local function paper(m) return m.atlas.frame[4][5] end
local function caption(m,key,pen)
    local col=m.lang=='zh-cn' and 1 or m.lang=='zh-tw' and 2
    local names=home.captions[key]
    local en=names and names[1] or key
    local translated=col and (names and names[col+1] or labels[key] and labels[key][col])
    if not translated then return en end
    local style=styles[pen] or 'normal'
    local id=style..translated
    if m.lines[id]==nil then
        local ok,line=pcall(glyphs.prepare,translated,style)
        m.lines[id]=ok and line or false
    end
    return en,m.lines[id]
end
local function label(m,dc,x,y,key,pen,w,bg)
    local en,line=caption(m,key,pen)
    if line and glyphs.height(line,w)==2 then glyphs.draw(dc,line,x,y,w,2)
    else text(dc,x,y,en,pen,w,bg or paper(m)) end
end

function button(self,dc)
    local m,over=self.parent_view,self:getMousePos()~=nil
    if not self.back then return art.drawClose(dc,1,m.atlas,over) end
    local hub=m.atlas.hub
    local bg=over and art.drawBand(dc,hub.hover,0,0,10) or paper(m)
    art.drawSprite(dc,1,0,hub.anvil)
    label(m,dc,5,0,'Home',over and COLOR_YELLOW or COLOR_WHITE,5,bg)
end

-- The same slots drive both hover and click. The two arrows wrap through
-- every registered page, including pages provided by third-party mods.
Header=defclass(Header,widgets.Widget)
local function direction(self)
    local x=self:getMousePos()
    if not x then return end
    local offset=x-self.frame_body.width
    local span=self.frame_body.width<55 and 7 or 10
    if offset>=-span then return 1 elseif offset>=-2*span-7 and offset< -span-7 then return -1 end
end
function Header:onInput(keys)
    local m=self.parent_view
    local delta=keys.CUSTOM_CTRL_T and 1 or keys.CUSTOM_CTRL_Y and -1
    if keys._MOUSE_L then delta=direction(self)
    elseif self:getMousePos() then
        if keys.CONTEXT_SCROLL_UP then delta=-1 elseif keys.CONTEXT_SCROLL_DOWN then delta=1 end
    end
    if not delta then return end
    m:selectPage((m.page-1+delta)%#m.pages+1)
    return true
end
function Header:onRenderBody(dc)
    local m,w,over=self.parent_view,self.frame_body.width,direction(self)
    local page=m.pages[m.page]
    local bg,span=paper(m),w<55 and 7 or 10
    local limit=w-2*span-10
    text(dc,0,0,'>',COLOR_GREY,1,bg)
    if page.owner then text(dc,2,0,page.title,COLOR_YELLOW,limit,bg)
    else label(m,dc,2,0,page.id,COLOR_YELLOW,limit,bg) end
    local function arrow(x,d,s)
        local field=over==d and art.drawBand(dc,m.atlas.hub.hover,x,0,span) or bg
        text(dc,x+1,0,s,over==d and COLOR_YELLOW or COLOR_LIGHTGREEN,8,field)
    end
    arrow(w-2*span-7,-1,span==7 and '< C-Y' or '< Ctrl-Y')
    local pos=m.page..'/'..#m.pages
    text(dc,w-span-7+math.max(0,(7-#pos)//2),0,pos,COLOR_GREY,7,bg)
    arrow(w-span,1,span==7 and 'C-T >' or 'Ctrl-T >')
end

Key=defclass(Key,widgets.Widget)
Key.ATTRS{key=DEFAULT_NIL,label=DEFAULT_NIL,on_activate=DEFAULT_NIL}
function Key:setLabel(s) self.label=s end
function Key:onInput(keys)
    if keys[self.key] or keys._MOUSE_L and self:getMousePos() then
        self.on_activate()
        return true
    end
end
function Key:onRenderBody(dc)
    local m,w,over=self.parent_view,self.frame_body.width,self:getMousePos()~=nil
    local bg=over and art.drawBand(dc,m.atlas.hub.hover,0,0,w) or paper(m)
    if self.view_id=='find' then return art.drawSprite(dc,1,0,m.atlas.hub.find) end
    local key=self.key=='SELECT' and 'Enter' or self.key=='LEAVESCREEN' and 'Esc'
        or (w<18 and 'C-' or 'Ctrl-')..self.key:sub(-1)
    text(dc,1,0,key,over and COLOR_YELLOW or COLOR_LIGHTGREEN,#key,bg)
    label(m,dc,#key+2,0,self.label,over and COLOR_YELLOW or COLOR_WHITE,w-#key-2,bg)
end

local actions={'action','refresh','diagnose','reset','reset_all','restore_key','disable_key',
    'panel_prev','panel_next','panel_group','panel_reset','pack_priority','pack_filter','pack_preview',
    'pack_defaults','unread','read','category','mute','skills','personality','needs','nearby','memory',
    'debug_mode','debug_trace','debug_live','debug_save'}
local function layout_keys(m,body,update)
    local v,keys=m.subviews,{}
    for _,id in ipairs(actions) do
        if v[id].visible then keys[#keys+1]=v[id] end
    end
    -- Home and close always have buttons in the header. Give dense pages
    -- room for their contextual controls without disabling either shortcut.
    v.next_tab.visible=false
    v.home_link.visible=#keys<3
    if v.home_link.visible then keys[#keys+1]=v.home_link end
    v.exit.visible=#keys<4 or #keys>4 and #keys<8
    if v.exit.visible then keys[#keys+1]=v.exit end
    local rows=(#keys+3)//4
    local cols=(#keys+rows-1)//rows
    local step=body.width//cols
    for i,k in ipairs(keys) do
        k.frame={l=((i-1)%cols)*step,b=2*(rows-1-(i-1)//cols),w=step,h=2}
        if update then k:updateLayout() end
    end
    m.bar=body.height-(rows==1 and 4 or 5)
end

local function render_list(list,dc)
    local m=list.parent_view
    -- Panel authors can supply their own tile tokens, checkboxes and
    -- progress bars. Preserve those exactly as the panel renderer wrote them.
    if m.pages[m.page].id=='panels' then return widgets.List.onRenderBody(list,dc) end
    local hub,over=m.atlas.hub,list:getIdxUnderMouse()
    local w=list.frame_body.width-2
    for i=list.page_top,math.min(#list.choices,list.page_top+list.page_size-1) do
        local item=list.choices[i].item
        local y=(i-list.page_top)*list.row_height
        local active=list.selected==i
        local band=active and hub.chosen or i==over and hub.hover
        local bg=band and art.drawBand(dc,band,0,y,w) or paper(m)
        text(dc,2,y,tostring(item.label or item.title):gsub('%c',' '),active and COLOR_YELLOW or COLOR_WHITE,w-3,bg)
        local state=states[item.state]
        if m.pages[m.page].id=='mods' and item.report and state then
            label(m,dc,2,y+2,state[1],state[2],8)
            text(dc,12,y+2,item.report.version or '?',COLOR_GREY,w-12,paper(m))
        else
            local sub=item.setting and tostring(item.value)..'  /  '..item.sub or item.sub or ''
            sub=tostring(sub):gsub('%c',' ')
            if #sub>w-3 then sub=sub:sub(1,w-6)..'...' end
            dc:seek(2,y+2):string(sub,state and state[2] or COLOR_GREY)
        end
    end
end

local function mod_lines(item,line)
    local r=item.report
    line('Version',r.version or '?',COLOR_GREY)
    line(states[item.state][1],nil,states[item.state][2])
    for _,s in ipairs(r.errors) do line('Error',s,COLOR_LIGHTRED) end
    for _,s in ipairs(r.warnings) do line('Warning',s,COLOR_YELLOW) end
    if item.state=='READY' then line('No declared conflicts.',nil,COLOR_GREY) end
    local function dependencies(key,map)
        local ids={}
        for id in pairs(map) do ids[#ids+1]=id end
        table.sort(ids)
        for _,id in ipairs(ids) do line(key,id..' '..map[id],COLOR_GREY) end
    end
    dependencies('Required',r.requires)
    dependencies('Optional',r.optional)
    dependencies('Conflicts',r.conflicts)
    for _,s in ipairs(r.exclusive) do line('Exclusive',s,COLOR_GREY) end
    if r.id=='anvilweave' then
        line('Shared library for registered mods.')
        line('Select a mod to check its dependencies.')
        line('See Discovery for unregistered packages.')
    elseif #r.configKeys>0 then line('Settings',table.concat(r.configKeys,', '),COLOR_GREY) end
end

local function setting_lines(item,line)
    local f=item.field
    line('',item.owner..'/'..item.setting)
    line('Current',tostring(item.value),COLOR_GREY)
    line('Default',tostring(f.default),COLOR_GREY)
    if f.help then line('',f.help) end
    if f.min or f.max then line('Bounds',(f.min or '...')..' - '..(f.max or '...'),COLOR_GREY) end
    if f.choices then
        local choices={}
        for i,choice in ipairs(f.choices) do choices[i]=tostring(choice) end
        line('Options',table.concat(choices,', '),COLOR_GREY)
    end
    line(item.option and 'Managed by the mod. Ctrl-D restores this option.'
        or 'This fortress only. Save the game to keep changes.',nil,COLOR_GREY)
end

local function feature_lines(item,line)
    local f=item.feature
    line('',f.owner..' / '..f.key)
    if f.error then return line('Error',f.error,COLOR_LIGHTRED) end
    line(f.enabled and 'Enabled' or 'Disabled',nil,f.enabled and COLOR_LIGHTGREEN or COLOR_GREY)
    line('This switch uses the owning mod settings.',nil,COLOR_GREY)
end
local function renderer(m)
    local item,page=m.item,m.pages[m.page].id
    if not item then return end
    if page=='mods' and item.report then return mod_lines end
    if page=='settings' and item.field then return setting_lines end
    if page=='features' and item.feature then return feature_lines end
end

-- Build a scrollable label only when the selected row or the width changes.
-- Third-party IDs, versions, constraints and diagnostics remain verbatim.
local function report(m,width)
    local item=m.item
    local render=renderer(m)
    if not render then return end
    local out={}
    local function line(key,value,pen)
        pen=pen or COLOR_WHITE
        local en,prepared=caption(m,key,pen)
        local top,bottom={},{}
        local function flush()
            for _,t in ipairs(top) do out[#out+1]=t end
            out[#out+1]=NEWLINE
            for _,t in ipairs(bottom) do out[#out+1]=t end
            out[#out+1]=NEWLINE
            top,bottom={},{}
        end
        local function native(s,color)
            for spaces,word in s:gmatch('(%s*)(%S+)') do
                if #top>0 and (#top+#spaces+#word>width or spaces:find('\n')) then flush() end
                local part=#top>0 and spaces..word or word
                for i=1,#part do
                    if #top>=width then flush() end
                    local ch=part:byte(i)
                    top[#top+1]={tile={ch=ch,tile=paper(m),fg=color,write_to_lower=true,top_of_text=true}}
                    bottom[#bottom+1]={tile={ch=ch,tile=paper(m),fg=color,write_to_lower=true,bottom_of_text=true}}
                end
            end
        end
        if prepared then
            for _,g in ipairs(prepared) do
                if #top+g.width>width then flush() end
                for i,h in ipairs(g.tiles) do
                    local row=i<=g.width and top or bottom
                    row[#row+1]={tile={ch=32,tile=host.texpos(h),fg=COLOR_WHITE,keep_lower=true}}
                end
            end
        else native(en,pen) end
        if value then native('   '..value,COLOR_WHITE) end
        flush()
        out[#out+1]=NEWLINE
    end
    render(item,line)
    local view=m.subviews.mod_report
    local old=view.start_line_num or 1
    view:setText(out)
    if old>1 then view:scroll(old-1) end
    m.report_width=width
end

function arrange(m,body)
    layout_keys(m,body)
    local width=math.max(4,body.width-37)
    if m.subviews.mod_report.visible and m.report_width~=width then report(m,width) end
end

function describe(m)
    local v=m.subviews
    layout_keys(m,m.frame_body,true)
    v.mod_report.visible=renderer(m)~=nil
    if v.mod_report.visible then
        v.detail.visible=false
        v.mod_report.start_line_num=1
        report(m,math.max(4,m.frame_body.width-37))
    end
end

function install(m)
    m.lines={}
    m:addviews{
        Key{view_id='exit',label='Close',key='LEAVESCREEN',on_activate=function() m.parent_view:dismiss() end},
        widgets.Label{view_id='mod_report',frame={t=9,l=34,r=0,b=5},visible=false,
            auto_height=false,scroll_keys={},text=''},
    }
    local v=m.subviews
    v.list.onRenderBody=render_list
    v.title.onRenderBody=function(self,dc)
        local width=self.frame_body.width
        local bg=art.drawBand(dc,m.atlas.hub.cursor,0,0,width)
        if m.item or m.pages[m.page].owner then
            text(dc,2,0,self.text,COLOR_YELLOW,width-3,bg)
        else label(m,dc,2,0,m.pages[m.page].id,COLOR_YELLOW,width-3,bg) end
    end
    v.heading_line.visible=false
end

function updatePage(m,heading,items)
    local v,page=m.subviews,m.pages[m.page]
    local mods=page.id=='mods'
    local height=mods and 4 or 3
    if v.list.row_height~=height then
        v.list.row_height=height
        v.list:updateLayout()
    end
    m.subtitle,m.counts=heading,nil
    if m.query and m.query~='' then return end
    if mods then
        -- As on the home screen, count clients only. AW itself remains
        -- selectable so its version and dependencies can still be inspected.
        local registered,blocked,warnings=0,0,0
        for _,item in ipairs(items) do
            if item.id~='anvilweave' then
                registered=registered+1
                if item.state=='BLOCKED' then blocked=blocked+1 end
                warnings=warnings+#item.report.warnings
            end
        end
        m.counts={registered,blocked,warnings}
    elseif page.id=='settings' or page.id=='features' then
        m.entries=#items
        m.subtitle=nil
    end
end

local counters={'registered','blocked','warnings'}
local icons={'layers','stop','warn'}
function paint(m,dc)
    local hub,w,h=m.atlas.hub,m.frame_body.width,m.frame_body.height
    local bar=m.bar or h-4
    art.drawRule(dc,hub.rule[1][1],0,2,w-1,2)
    art.drawRule(dc,hub.rule[1][1],0,bar,w-1,bar)
    art.drawRule(dc,hub.rail[1][1],30,6,30,bar-1)
    if m.subviews.message.visible then return end
    if m.counts then
        for i,n in ipairs(m.counts) do
            local x=(i-1)*w//3+1
            local icon=i>1 and n==0 and 'quiet_'..icons[i] or icons[i]
            art.drawSprite(dc,x,3,hub[icon])
            label(m,dc,x+4,3,counters[i],COLOR_WHITE,10)
            local color=i==1 and COLOR_WHITE or n==0 and COLOR_GREY or i==2 and COLOR_LIGHTRED or COLOR_YELLOW
            text(dc,x+15,3,tostring(n),color,5,paper(m))
        end
    elseif m.subtitle then
        text(dc,1,3,m.subtitle,COLOR_GREY,w-2,paper(m))
    else
        label(m,dc,1,3,'Entries',COLOR_GREY,8)
        text(dc,10,3,tostring(m.entries),COLOR_WHITE,6,paper(m))
    end
end
