-- First screen only. Detailed pages keep their native widgets, IDs and inputs.
--@ module=true
local host=reqscript('internal/anvilweave/host-ui')
local clock=reqscript('internal/anvilweave/host-time')
local widgets=host.widgets()
local model=reqscript('internal/anvilweave/center-index')
local glyphs=reqscript('internal/anvilweave/glyphs')
local art=reqscript('internal/anvilweave/center-art')

-- English also serves as a byte-safe fallback when bitmap fonts are unavailable.
local names={
    overview={'Overview','总览','總覽'}, configure={'Mod settings','模组设置','模組設定'},
    health={'Compatibility','兼容检查','相容檢查'}, resources={'Resources','资源管理','資源管理'},
    fortress={'Fortress','要塞信息','要塞資訊'}, developer={'Developer','开发工具','開發工具'},
    registered={'Registered','已登记','已登記'}, blocked={'Blocked','受阻','受阻'},
    warnings={'Warnings','警告','警告'}, locked={'Load a fortress first','请先载入要塞','請先載入要塞'},
    extension={'Mod tab','模组页面','模組頁面'},
    launcher={'Toolbar icon','工具栏图标','工具列圖示'},
    help_launcher={'Show icon and blocked badge','显示铁砧和受阻红点','顯示鐵砧與受阻紅點'},
    mods={'Registered mods','已登记模组','已登記模組'},
    all_settings={'All mod settings','全部模组设置','全部模組設定'},
    settings={'Fortress settings','要塞设置','要塞設定'}, buffs={'Attribute effects','属性效果','屬性效果'},
    features={'Feature switches','功能开关','功能開關'}, runtime={'Shared resources','资源占用','資源占用'},
    diagnostics={'Dependency diagnostics','依赖诊断','相依性診斷'},
    performance={'Callback performance','回调耗时','回呼耗時'}, work={'Background tasks','后台任务','背景工作'},
    behavior={'Citizen behavior','居民行为','居民行為'}, events={'Event queue','事件队列','事件佇列'},
    triggers={'Triggers','触发器','觸發器'}, interactions={'Interactions','居民互动','居民互動'},
    plugins={'Native plugins','原生插件','原生外掛'}, storage={'Save records','存档记录','存檔記錄'},
    notifications={'Notifications','通知中心','通知中心'}, hotkeys={'Hotkeys','快捷键','快速鍵'},
    languages={'Mod translations','模组翻译','模組翻譯'}, panels={'Mod panels','模组面板','模組面板'},
    debug={'Debug journal','调试日志','除錯日誌'}, world={'Time and weather','时间与天气','時間與天氣'},
    inventory={'Inventory','库存','庫存'}, buildings={'Buildings','建筑','建築'},
    jobs={'Jobs and hauling','任务与搬运','工作與搬運'}, terrain={'Terrain','地形','地形'},
    farms={'Farms and crops','农场与作物','農場與作物'}, compat={'Host support','宿主兼容性','宿主相容性'},
    lifecycle={'Mod lifecycle','模组运行状态','模組執行狀態'}, packs={'Resource packs','资源包','資源包'},
    repair={'Repair advice','修复建议','修復建議'},
    help_repair={'Find a compatible version','查找符合要求的前置版本','找出符合需求的前置版本'},
    plans={'Repair plans','联合修复','聯合修復'},
    help_plans={'Compare several fixes at once','比较同时调整多个模组的影响','比較同時調整多個模組的影響'},
    watch={'Version watch','版本巡检','版本巡檢'},
    watch_blocked={'New blocks','新增受阻','新增受阻'},
    watch_lost={'Optional losses','可选降级','選用降級'},
    watch_check={'Retest','建议复验','建議複驗'},
    watch_notice={'Changes to review','版本或依赖有变化','版本或相依關係有變化'},
    help_watch={'Compare with this fortress','查看本要塞的版本及依赖变化','檢視本要塞的版本及相依變化'},
    impact={'Update preview','更新预演','更新預演'},
    conflicts={'Conflict center','冲突中心','衝突中心'},
    discovery={'Packages and scripts','模组包与脚本来源','模組包與指令碼來源'},
    refresh={'Refresh','刷新','重新整理'}, open={'Open','打开','開啟'}, language={'Language','简体中文','繁體中文'},
    lang_short={'Lang','简中','繁中'},
    exit_search={'Back','返回','返回'},
    help_mods={'Versions and requirements','查看版本和前置要求','查看版本和前置需求'},
    help_diagnostics={'Check missing mods and versions','检查前置缺失或版本不符','檢查前置缺漏或版本不符'},
    help_all_settings={'Edit options for this fortress','修改本要塞的模组配置','修改此要塞的模組設定'},
    help_panels={'Custom controls and actions','使用作者提供的控件和按钮','使用作者提供的控制項和按鈕'},
    help_notifications={'Messages from mods','查看模组发来的消息','查看模組傳來的訊息'},
    help_buffs={'Active changes and sources','查看属性变化及其来源','查看屬性變動及其來源'},
    help_features={'Enable or disable features','切换单项功能','切換個別功能'},
    help_hotkeys={'Bindings and conflicts','检查按键分配和冲突','檢查按鍵配置和衝突'},
    help_languages={'Translation coverage','查看模组翻译情况','查看模組翻譯情況'},
    close={'Close','关闭','關閉'},search={'Search mods and tools','搜索 ID 或拼音','搜尋 ID 或拼音'},
    short_reg={'Mods','登记','登記'},short_block={'Blocked','受阻','受阻'},short_warn={'Warn','警告','警告'},
    short_health={'Checks','兼容','相容'},short_configure={'Settings','设置','設定'},
    profile={'Mod info','模组信息','模組資訊'},
    short_settings={'Settings','设置','設定'},
    ready={'Ready','可用','可用'},empty={'No entries','暂无条目','暫無項目'},
    no_hits={'No results. Esc to return','没有找到结果，按 Esc 返回','找不到結果，按 Esc 返回'},
    no_blocked={'No blocked mods','没有受阻的模组','沒有受阻的模組'},
    no_warnings={'No warnings','暂无警告','暫無警告'},
    no_mods={'No registered mods','暂无已登记的模组','暫無已登記的模組'},
    help_packs={'Browse active resource packs','查看和管理已启用的资源包','檢視和管理已啟用的資源包'},
    help_runtime={'Owners and resource conflicts','查看资源由哪个模组占用','檢視資源由哪個模組占用'},
    help_performance={'Time spent in mod callbacks','比较各模组回调耗时','比較各模組回呼耗時'},
    help_storage={'Inspect data stored in this save','检查本存档中的模组数据','檢查此存檔中的模組資料'},
    help_plugins={'Check native plugin availability','检查原生插件是否可用','檢查原生外掛是否可用'},
    help_lifecycle={'Startup and shutdown state','查看模组启动与停止状态','檢視模組啟動與停止狀態'},
    help_compat={'DF and DFHack compatibility','检查游戏与 DFHack 版本','檢查遊戲與 DFHack 版本'},
    help_impact={'Check before updating or removing','先模拟更新或移除模组的影响','先模擬更新或移除模組的影響'},
    help_conflicts={'Review live and offline issues','汇总游戏内和离线检查的问题','彙整遊戲內與離線檢查的問題'},
    help_discovery={'Inspect unregistered mods','检查未登记模组和入口冲突','檢查未登記模組和入口衝突'},
    help_world={'Calendar and weather conditions','查看当地日期和天气','檢視當地日期和天氣'},
    help_behavior={'Activity, skills and needs','查看居民近况、技能和需求','檢視居民近況、技能和需求'},
    help_inventory={'Items in this fortress','查看要塞物品','檢視要塞物品'},
    help_buildings={'Inspect buildings and workshops','查看建筑和工坊','檢視建築和工坊'},
    help_jobs={'Current tasks and hauling','查看作业和搬运进度','檢視作業和搬運進度'},
    help_terrain={'Inspect known terrain','查看已探明的地块','檢視已探明的地塊'},
    help_farms={'Check plots and crops','查看田地和作物','檢視田地和作物'},
    help_interactions={'Interactions provided by mods','查看模组提供的互动','檢視模組提供的互動'},
    help_debug={'Inspect runtime messages','查看模组运行日志','檢視模組執行日誌'},
    help_events={'Pending mod events','查看等待处理的事件','檢視等待處理的事件'},
    help_triggers={'Inspect registered triggers','查看已登记的触发器','檢視已登記的觸發器'},
    help_work={'Check scheduled work','查看后台任务状态','檢視背景工作狀態'},
}
-- Each pinyin phrase is a separate token. Spaces in the query can be
-- ignored for aliases without joining unrelated keywords or changing IDs.
local aliases={
    repair='repair advice fixes risks xiufujianyi',
    plans='plans combine candidates lianhexiufu fangan',
    watch='watch version changes patrol baseline banbenxunjian zidongxunjian banbengengxin shouyingxiang fuyan retest affected update reminder',
    impact='impact update preview upgrade downgrade version remove dependencies gengxinyuyan yichu banben',
    conflicts='chongtuzhongxin jianrongjiancha xiangrongjiancha paicha lixianbaogao baogaoduizhao duizhaobaogao duibi chongtuduibi compare history daochubaogao chongtubaogao huichubaogao export tsv compatibility raw shortcut keybinding sdk report offline review',
    launcher='icon anvil toolbar badge gongjulan tubiao tiezhen hongdian',
    mods='zhuce yidengjimozu mods version',diagnostics='yilaizhenduan xiangyixingzhenduan jiancha chongtu conflict',
    all_settings='quanbumozushezhi quanbumozusheding yaosaishezhi mozushezhi peizhi config options fortress settings',
    settings='yaosaishezhi mozushezhi peizhi config options',panels='mozumianban controls sliders',features='gongnengkaiguan',
    languages='yuyan mozufanyi locale',notifications='tongzhizhongxin',hotkeys='kuaijiejian keys',buffs='shuxingxiaoguo',
    behavior='juminxingwei jineng skills',inventory='kucun wupin',buildings='jianzhu',farms='nongchangyuzuowu',
    terrain='dixing',work='houtairenwu',world='shijianyutianqi',jobs='renwuyubanyun',interactions='juminhudong',
    debug='tiaoshirizhi',triggers='chufaqi',events='shijianduilie',storage='cundangjilu',performance='xingneng huidiaohaoshi',
    compat='suzhujianrongxing dfhack',plugins='yuanshengchajian',discovery='mozubaoyujiaobenlaiyuan chongtu weidengjimozu weizhucemozu unregistered conflicts',runtime='ziyuanzhanyong',
    lifecycle='mozuyunxingzhuangtai',packs='ziyuanbao',
}
local columns={en=1,['zh-cn']=2,['zh-tw']=3}
local function clip(text,width)
    if width<=0 then return '' end
    if #text<=width then return text end
    return width<4 and text:sub(1,width) or text:sub(1,width-3)..'...'
end

-- Keep the real page name and any dynamic status from DFHack alongside the
-- translated heading. TabBar counts single-byte characters, not UTF-8 cells.
function heading(lang,key,status,width)
    local col=columns[lang]
    if not col or col==1 then return end
    local title=(names[key] or names.extension)[col]
    local cells=2*utf8.len(title)
    if width<cells+24 then return end
    local ok,tokens=pcall(glyphs.tokens,title,cells)
    if not ok or not tokens then return end
    table.insert(tokens,cells+1,{text='   '..clip(status,width-cells-4),pen=COLOR_LIGHTCYAN})
    tokens[#tokens+1]={text='   Ctrl-O  Home',pen=COLOR_LIGHTGREEN}
    return tokens
end

-- Prepare the small set of fixed captions once per language change. The
-- glyph cache is shared, but a mod name or search string never consumes it.
local function prepare(self)
    self.labels={}
    self.supported=true
    local column=columns[self.state.lang] or 1
    if column==1 then return end
    local function line(name,style)
        return assert(glyphs.prepare(name,self.atlas and style or nil))
    end
    self.supported=pcall(function()
        for key,translations in pairs(names) do
            local name=translations[column]
            local muted=key:match('^help_') or key=='locked' or key=='search'
            self.labels[key]=line(name,muted and 'muted' or 'normal')
            if self.atlas and not muted then self.labels[key..'_gold']=line(name,'gold') end
        end
        if self.atlas then
            self.labels.blocked_alert=line(names.blocked[column],'alert')
            self.labels.watch_blocked_alert=line(names.watch_blocked[column],'alert')
            self.labels.ready_good=line(names.ready[column],'good')
        end
    end)
    if not self.supported then self.labels={} end
end

-- One local search index, with no calls into a mod's options or panel code.
local function catalog(info)
    local seen,out={},{}
    local function include(rows)
        for _,r in ipairs(rows) do
            if r.caption then r.display=host.native(r.caption) or r.owner or r.page end
            if not seen[r.id] then
                local key=r.label or r.page
                local name=names[key] or names.extension
                local alias=aliases[key] or ''
                -- A warning shortcut does not identify its cause. Offer the
                -- full diagnostic list for cause-specific searches.
                if key=='diagnostics' and not r.owner then
                    alias=alias..' qianzhiqueshi queshaoqianzhi banbenbufu missing version mismatch'
                end
                local parts={r.id,r.caption or '',name[1],alias,r.state or ''}
                out[#out+1]={row=r,text=table.concat(parts,' '):lower(),alias=alias}
                seen[r.id]=true
            end
        end
    end
    for _,g in ipairs(info.groups) do include(g.rows) end
    for i=2,4 do include(info.groups[1].filters[i].rows) end
    return out
end

function layout(w,h,searching)
    return art.geometry(w,h,false,searching)
end

Home=defclass(Home,widgets.Window)
Home.ATTRS{
    frame_title='AnvilWeave',frame={w=100,h=40},frame_inset={x=4,y=2},
    resizable=true,resize_min={w=58,h=23},
    drag_anchors={title=true,frame=true,body=false},
    state=DEFAULT_NIL,
}

function Home:reload()
    local state=self.state
    self.info=model.snapshot()
    self.catalog=catalog(self.info)
    self.frame_title='AnvilWeave   /   '..(self.info.version or 'API 1')
    state.group=math.min(state.group or 1,#self.info.groups)
    if self.info.loaded or not state.lang then state.lang=model.preference() end
    self.atlas=state.atlas
    state.version=self.info.version
    prepare(self)
    self:rebuild()
end

function Home:rebuild()
    local state=self.state
    local group=self.info.groups[state.group]
    self.filter=state.status or 1
    local status=state.status and self.info.groups[1].filters[state.status]
    self.slot=status and 'status/'..status.id or group.id
    self.rows=status and status.rows or group.rows
    local query=state.query and state.query:lower():match('^%s*(.-)%s*$')
    if query and query~='' then
        self.rows={}
        self.slot='matches'
        local compact=query:gsub('%s+','')
        for _,entry in ipairs(self.catalog) do
            if entry.text:find(query,1,true) or entry.alias:find(compact,1,true) then
                self.rows[#self.rows+1]=entry.row
            end
        end
    end
    local index=1
    for i,r in ipairs(self.rows) do
        if r.id==state[self.slot] then index=i;break end
    end
    self.first=1
    self:select(index)
end

function Home:selectGroup(which)
    self.state.query,self.state.status=nil,nil
    self.state.group=(which-1)%#self.info.groups+1
    self:rebuild()
end

-- Status and search temporarily replace only the right pane. Neither
-- overwrites the last selection in the underlying group.
function Home:showStatus(i)
    local s=self.state
    s.query=nil
    if s.status==i+1 then s.status=nil else s.status=i+1 end
    self:rebuild()
end

function Home:back()
    if self.state.query then self.state.query=nil
    elseif self.state.status then self.state.status=nil
    else self.parent_view:dismiss();return end
    self:rebuild()
end

function Home:select(i)
    self.index=math.min(#self.rows,math.max(i,1))
    self.state[self.slot]=self.rows[self.index] and self.rows[self.index].id
    self.error=nil
end

function Home:changeLanguage(auto)
    local tag=auto and 'auto' or model.next_language(self.state.lang)
    local ok,value=pcall(model.choose,tag)
    if not ok then self.error='Language not saved. Check storage.';return end
    self.state.lang=value
    prepare(self)
    self.error=nil
end

function Home:open(row)
    if not row then return end
    if row.locked then self.error='locked';return end
    self.state.route_group=not self.state.query and not self.state.status and row.route_group or nil
    if row.page=='launcher' and not row.extension then
        reqscript('internal/anvilweave/launcher-menu').show()
        return
    end
    self.parent_view:refresh(row.page,row.owner,row.key)
end

function Home:geometry()
    local frame=self.frame_body
    local searching=self.state.query~=nil
    local box=self.atlas and art.layout(frame.width,frame.height,searching)
        or layout(frame.width,frame.height,searching)
    if not box then return end
    self.first=math.max(1,math.min(self.first,self.index,#self.rows-box.count+1))
    self.first=math.max(self.first,self.index-box.count+1)
    box.results=self.slot=='matches'
    box.scrollable=#self.rows>box.count
    if searching then
        -- ASCII insertion position and offset are both zero-based. Reserve
        -- one cell for the caret, even on the dark half of its blink cycle.
        local len=#self.state.query
        box.pos=math.min(self.state.query_pos or len,len)
        box.capacity=box.find-box.field-2
        self.offset=math.max(0,box.pos-box.capacity,
            math.min(self.offset or 0,box.pos,len-box.capacity))
        box.offset=self.offset
    end
    return box
end

function Home:hit(x,y,box)
    if not x or not y or not box or x<0 or y<0 or x>=box.w or y>=box.h then return end
    if y<box.header then
        if x>=box.close then return 'close' end
        if x>=box.find then return 'search' end
        if box.searching and x>=box.field then return 'field' end
        for i,t in ipairs(box.meters) do
            if x>=t.x and x<t.x+t.w then return 'meter',i end
        end
    elseif y>=box.foot then return 'footer',math.min(4,x//box.actions+1)
    elseif y>=box.top and x<box.split then
        local group=(y-box.top)//box.group_step+1
        if self.info.groups[group] then return 'group',group end
    elseif y>=box.top and x>box.split and y<box.top+box.count*box.step then
        if box.scrollable and x>=box.w-2 then
            local dy=y-box.top
            if dy==0 then return 'up' end
            if dy==box.count*box.step-1 then return 'down' end
            return 'scroll',1+(dy-1)*(#self.rows-1)//(box.step*box.count-3)
        end
        local target=self.first+(y-box.top)//box.step
        if self.rows[target] then return 'row',target end
    end
end

local function focus_search(self,query,pos)
    self.state.query=query or ''
    self.state.query_pos=pos or #self.state.query
    self.caret_since=nil
end

local function edit_search(self,keys,pos)
    local q,byte=self.state.query,keys._STRING
    -- Number keys can arrive as printable text and navigation in one event.
    if byte and byte>=32 and byte<127 then
        if #q>=64 then return true end
        q=q:sub(1,pos)..string.char(byte)..q:sub(pos+1)
        pos=pos+1
    elseif byte==0 then
        if pos==0 then return true end
        q=q:sub(1,pos-1)..q:sub(pos+1)
        pos=pos-1
    elseif keys.CUSTOM_DELETE then
        if pos==#q then return true end
        q=q:sub(1,pos)..q:sub(pos+2)
    elseif keys.KEYBOARD_CURSOR_LEFT then pos=math.max(0,pos-1)
    elseif keys.KEYBOARD_CURSOR_RIGHT then pos=math.min(#q,pos+1)
    elseif keys.CUSTOM_HOME then pos=0
    elseif keys.CUSTOM_END then pos=#q
    else return false end
    local changed=q~=self.state.query
    focus_search(self,q,pos)
    if changed then
        self.state.matches=nil
        self:rebuild()
    end
    return true
end

-- Start each focus or edit on the visible half of the cycle. Use real time
-- even while paused and leave a steady caret on hosts without a clock.
local function show_caret(self)
    local ok,now=pcall(clock.milliseconds)
    if not ok or type(now)~='number' then return true end
    self.caret_since=self.caret_since or now
    return (now-self.caret_since)%4294967296%1000<550
end

function Home:onInput(keys)
    if Home.super.onInput(self,keys) then return true end
    local box=self:geometry()
    local q=self.state.query
    if (q or self.state.status) and (keys.LEAVESCREEN or keys._MOUSE_R) then
        self:back()
    elseif keys.CUSTOM_CTRL_R then self:reload()
    elseif keys.CUSTOM_CTRL_I and self.info.loaded then reqscript('internal/anvilweave/launcher-menu').show()
    elseif keys.CUSTOM_CTRL_L then self:changeLanguage()
    elseif keys.CUSTOM_CTRL_D then self:changeLanguage(true)
    elseif not box then return false
    elseif keys.CUSTOM_CTRL_F or not q and keys._STRING==47 then focus_search(self,q,box.pos)
    elseif keys.CUSTOM_CTRL_1 then self:showStatus(1)
    elseif keys.CUSTOM_CTRL_2 then self:showStatus(2)
    elseif keys.CUSTOM_CTRL_3 then self:showStatus(3)
    elseif q and edit_search(self,keys,box.pos) then return true
    elseif keys.KEYBOARD_CURSOR_LEFT or keys.CUSTOM_CTRL_Y then self:selectGroup(self.state.group-1)
    elseif keys.KEYBOARD_CURSOR_RIGHT or keys.CUSTOM_CTRL_T then self:selectGroup(self.state.group+1)
    elseif keys.STANDARDSCROLL_UP or keys.KEYBOARD_CURSOR_UP or keys.CONTEXT_SCROLL_UP then self:select(self.index-1)
    elseif keys.STANDARDSCROLL_DOWN or keys.KEYBOARD_CURSOR_DOWN or keys.CONTEXT_SCROLL_DOWN then self:select(self.index+1)
    elseif keys.STANDARDSCROLL_PAGEUP or keys.KEYBOARD_CURSOR_UP_FAST or keys.CONTEXT_SCROLL_PAGEUP then
        self:select(self.index-box.count)
    elseif keys.STANDARDSCROLL_PAGEDOWN or keys.KEYBOARD_CURSOR_DOWN_FAST or keys.CONTEXT_SCROLL_PAGEDOWN then
        self:select(self.index+box.count)
    elseif keys.CUSTOM_CTRL_HOME then self:select(1)
    elseif keys.CUSTOM_CTRL_END then self:select(#self.rows)
    elseif keys.SELECT then self:open(self.rows[self.index])
    elseif q and keys._STRING then return true
    elseif keys._MOUSE_L then
        local x,y=self:getMousePos()
        local area,i=self:hit(x,y,box)
        if area=='close' then self.parent_view:dismiss()
        elseif area=='group' then self:selectGroup(i)
        elseif area=='meter' then self:showStatus(i)
        elseif area=='search' then
            if q then self:back() else focus_search(self) end
        elseif area=='field' then
            local pos=box.offset+math.max(0,x-box.field-1)
            if pos>box.pos then pos=pos-1 end
            focus_search(self,q,math.min(pos,#q))
        elseif area=='row' then self:select(i);self:open(self.rows[i])
        elseif area=='scroll' then self:select(i)
        elseif area=='up' then self:select(self.index-1)
        elseif area=='down' then self:select(self.index+1)
        elseif area=='footer' then
            if i==1 then self:open(self.rows[self.index])
            elseif i==2 then self:reload()
            elseif i==3 then self:changeLanguage()
            else self:back() end
        else return false end
    else return false end
    return true
end

local function text(dc,x,y,s,pen,w,bg)
    if w<=0 then return end
    s=clip(s,w)
    if not bg then dc:seek(x,y):string(s,pen);return end
    -- Center DF's single-byte text on the same baseline as two-row glyphs.
    for j=1,2 do
        local ink={fg=pen,write_to_lower=true,top_of_text=j==1,bottom_of_text=j==2}
        dc:seek(x,y+j-1)
        for i=1,#s do dc:tile(s:byte(i),bg,ink) end
    end
end
local function label(self,dc,x,y,key,pen,w,bg)
    local variant=pen==COLOR_YELLOW and '_gold' or pen==COLOR_LIGHTRED and '_alert'
        or pen==COLOR_LIGHTGREEN and '_good'
    local line=variant and self.labels[key..variant] or self.labels[key]
    if line and glyphs.height(line,w)<=2 then
        glyphs.draw(dc,line,x,y,w,2)
    else
        text(dc,x,y,names[key][1],pen,w,bg)
    end
end

function Home:onRenderFrame(dc,rect)
    -- Native Window handles drag and resize completion here.
    Home.super.onRenderFrame(self,dc,rect)
    if self.atlas and self.frame_body.width>=46 and self.frame_body.height>=17 then
        art.border(dc,rect,self.atlas,self.info.version or 'API 1')
    end
end

function Home:onRenderBody(dc)
    local box=self:geometry()
    if not box then
        text(dc,0,0,'Enlarge window or press Esc',COLOR_YELLOW,self.frame_body.width)
        return
    end
    local x,y=self:getMousePos()
    local hover,num=self:hit(x,y,box)
    if box.searching then box.caret=show_caret(self) end
    art.paint(self,dc,box,hover,num,label,text,names,glyphs)
end

-- Use the same translated page names and text metrics in the detail view.
captions,drawText=names,text
