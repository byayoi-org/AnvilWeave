-- Native DFHack prompts for one validated AnvilWeave setting.
--@ module=true
local host_ui=reqscript('internal/anvilweave/host-ui')

local dialogs = host_ui.dialogs()
local gui = host_ui.gui()
local widgets = host_ui.widgets()
local settings = reqscript('internal/anvilweave/settings')

local function hint(field)
    if type(field.default) == 'string' then return 'Enter text.' end
    local label = field.integer and 'Enter an integer' or 'Enter a number'
    if field.min and field.max then
        return label..' from '..field.min..' to '..field.max..'.'
    elseif field.min then
        return label..' of at least '..field.min..'.'
    elseif field.max then
        return label..' no greater than '..field.max..'.'
    end
    return label..'.'
end

local function parse(text, field)
    if type(field.default) == 'string' then return text end
    local n = tonumber(text)
    if not n or n ~= n or math.abs(n) == math.huge then return nil end
    if field.min and n < field.min or field.max and n > field.max then return nil end
    if field.integer then return math.tointeger(n) end
    return n
end

-- Map columns to values instead of allocating a native stop for each integer.
-- Even a 1..500 control fits the narrowest supported window.
local Track = defclass(Track,widgets.Widget)
Track.ATTRS{field=DEFAULT_NIL, value=DEFAULT_NIL, change=DEFAULT_NIL}

function Track:pick(x)
    self.change(settings.sliderValue(self.field,x/math.max(1,self.frame_body.width-1)))
end

function Track:onInput(keys)
    if not keys._MOUSE_L then return false end
    local x=self:getMousePos()
    if not x then return false end
    self.dragging=true
    self:pick(x)
    return true
end

function Track:onRenderBody(dc)
    if self.dragging then
        if not host_ui.mouse_down() then self.dragging=false
        else
            local x=self.frame_body:localXY(host_ui.mouse_pos())
            if x then self:pick(x) end
        end
    end
    local lo,hi=settings.range(self.field)
    local width=math.max(1,self.frame_body.width)
    local pos=math.floor((self.value()*1.0-lo)/(hi*1.0-lo)*(width-1)+0.5)
    pos=math.min(width-1,math.max(0,pos))
    dc:seek(0,0):string(('='):rep(pos),COLOR_CYAN)
    dc:string('#',COLOR_YELLOW)
    dc:string(('-'):rep(width-pos-1),COLOR_DARKGREY)
end

local Adjust = defclass(Adjust,gui.ZScreen)
Adjust.ATTRS{focus_path='anvilweave/adjust', pass_mouse_clicks=false, pass_pause=false,
    initial_pause=true, field=DEFAULT_NIL, title=DEFAULT_NIL, initial=DEFAULT_NIL,
    submit=DEFAULT_NIL}

function Adjust:init()
    local field=self.field
    local lo,hi,step=settings.range(field)
    self.preview=self.initial
    self:addviews{widgets.Window{frame_title='Adjust  /  '..self.title:sub(1,35),
        frame={w=54,h=17},resizable=false,subviews={
            widgets.Label{frame={t=0,l=1},text='Current  '..self.initial..'     Default  '..field.default,
                text_pen=COLOR_CYAN},
            widgets.EditField{view_id='input', frame={t=2,l=1,r=1}, label_text='Value  ',
                text=tostring(self.initial), on_change=function(text) self:validate(text) end},
            widgets.Label{frame={t=4,l=1},text=tostring(lo)},
            widgets.Label{frame={t=4,r=1,w=#tostring(hi)},text=tostring(hi)},
            Track{view_id='track',frame={t=5,l=1,r=1,h=1},field=field,
                value=function() return self.preview end,
                change=function(n) self:setValue(n) end},
            widgets.Label{frame={t=7,l=1},text='Drag or type. Up / Down  +/- '..step},
            widgets.Label{view_id='warning',frame={t=8,l=1},text=' ',text_pen=COLOR_LIGHTRED},
            widgets.Divider{frame={b=3,h=1}},
            widgets.HotkeyLabel{frame={b=1,l=1,w=15},key='SELECT',label='Apply',
                on_activate=function() self:apply() end},
            widgets.HotkeyLabel{frame={b=1,l=17,w=17},key='CUSTOM_CTRL_D',label='Default',
                on_activate=function() self:setValue(field.default) end},
            widgets.HotkeyLabel{frame={b=1,r=1,w=12},key='LEAVESCREEN',label='Cancel',
                on_activate=function() self:dismiss() end},
        }}}
end

function Adjust:validate(text)
    local n=parse(text,self.field)
    if n then self.preview=n end
    self.subviews.warning:setText(n and ' ' or hint(self.field))
    return n
end

function Adjust:setValue(value)
    local input=self.subviews.input
    local text=tostring(math.tointeger(value) or value)
    if input.text~=text then input:setText(text) end
end

function Adjust:apply()
    local value=self:validate(self.subviews.input.text)
    if not value then return end
    self:dismiss()
    self.submit(value)
end

function Adjust:onInput(keys)
    if keys.LEAVESCREEN or keys._MOUSE_R then self:dismiss()
    elseif keys.SELECT then self:apply()
    elseif keys.CUSTOM_CTRL_D then self:setValue(self.field.default)
    elseif keys.CURSOR_UP or keys.CURSOR_DOWN then
        local lo,hi,step=settings.range(self.field)
        local n=self.preview*1.0+(keys.CURSOR_UP and step or -step)
        self:setValue(math.max(lo,math.min(hi,n)))
    else return Adjust.super.onInput(self,keys) end
    return true
end

function Adjust:onDismiss()
    if active==self then active=nil end
end

function close()
    if active and active:isActive() then active:dismiss() end
    active=nil
end

-- Only request native keyboard capture while the picker is visible. An
-- invalid or occupied key leaves the old binding intact and allows a retry.
local Capture=defclass(Capture,gui.ZScreenModal)
Capture.ATTRS{focus_path='anvilweave/hotkey',binding=DEFAULT_NIL,submit=DEFAULT_NIL}

function Capture:init()
    self:addviews{widgets.Window{frame_title='Rebind  /  '..self.binding.label:sub(1,32),
        frame={w=62,h=15},resizable=false,subviews={
            widgets.Label{frame={t=0,l=1},text='Current  '..self.binding.combo..
                '    Default  '..self.binding.default},
            widgets.Label{frame={t=2,l=1},text='Use Ctrl, Alt or Super with A-Z, 0-9 or F1-F12.'},
            widgets.Label{view_id='combo',frame={t=4,l=1},text=' ',text_pen=COLOR_LIGHTCYAN},
            widgets.WrappedLabel{view_id='problem',frame={t=6,l=1,r=1,h=3},auto_height=false,
                text_to_wrap='',text_pen=COLOR_YELLOW},
            widgets.HotkeyLabel{frame={b=1,l=1,w=15},key='SELECT',label='Apply',
                on_activate=function() self:apply() end},
            widgets.HotkeyLabel{frame={b=1,l=18,w=17},key='CUSTOM_CTRL_R',label='Retry',
                on_activate=function() self:listen() end},
            widgets.HotkeyLabel{frame={b=1,r=1,w=13},key='LEAVESCREEN',label='Cancel',
                on_activate=function() self:dismiss() end},
        }}}
end

function Capture:listen()
    self.combo=nil
    self.subviews.problem.text_to_wrap=''
    self.subviews.problem:updateLayout()
    self.subviews.combo:setText('Press a combination now. Esc to cancel.')
    host_ui.hotkeys().requestKeybindingInput()
end

function Capture:onIdle()
    Capture.super.onIdle(self)
    if self.combo then return end
    local key=host_ui.hotkeys().getKeybindingInput()
    if not key then return end
    if key=='Escape' then self:dismiss();return end
    self.combo=key
    self.subviews.combo:setText(key..'    Enter to apply')
end

function Capture:apply()
    if not self.combo then return end
    local ok,err=pcall(self.submit,self.combo)
    if ok then self:dismiss();return end
    self.subviews.problem.text_to_wrap=tostring(err):gsub('^.-%.lua:%d+: ','')
    self.subviews.problem:updateLayout()
end

function Capture:onDismiss()
    host_ui.hotkeys().requestKeybindingInput(true)
    if active==self then active=nil end
end

function capture(binding,submit)
    close()
    assert(host_ui.hotkeys() and host_ui.hotkeys().requestKeybindingInput and host_ui.hotkeys().getKeybindingInput,
        'Key capture unavailable. Use anvilweave bind.')
    active=Capture{binding=binding,submit=submit}:show()
    active:listen()
    return active
end

function choose(title,choices,selected,submit)
    close()
    active=dialogs.ListBox{
        frame_title=title,text='Choose a value.',text_pen=COLOR_WHITE,frame_width=42,
        row_height=2,choices=choices,selected=selected,
        on_select=function(_,row) active=nil;submit(row.value) end,
        on_cancel=function() active=nil end,
    }:show()
    return active
end

function edit(key, field, value, submit)
    close()
    if field.choices then
        local choices, selected = {}, 1
        for i, item in ipairs(field.choices) do
            choices[i] = {text=tostring(item), value=item}
            if item == value then selected = i end
        end
        local box = dialogs.showListPrompt('Edit '..key, 'Choose a value.', COLOR_WHITE,
            choices, function(_, choice) active=nil; submit(choice.value) end,
            function() active=nil end, 36)
        box.subviews.list:setSelected(selected)
        active=box
        return box
    end
    if type(field.default) == 'boolean' then return submit(not value) end
    if settings.range(field) then
        active=Adjust{field=field,title=key,initial=value,submit=submit}:show()
        return active
    end

    local function prompt(text, invalid)
        local message = hint(field)..'\nEnter to save, Esc to cancel.'
        if invalid then message = 'Invalid value. Nothing saved.\n'..message end
        active=dialogs.showInputPrompt('Edit '..key, message,
            invalid and COLOR_LIGHTRED or COLOR_WHITE, text, function(input)
                active=nil
                local parsed = parse(input, field)
                if parsed == nil then return prompt(input, true) end
                submit(parsed)
            end, function() active=nil end, 40)
        return active
    end
    return prompt(tostring(value))
end

-- Preview the actual encoded counts, not the filtered List length. The
-- report never includes the separate SDK sample, even on the SDK-only tab.
local function conflict_prompt(lang,plan)
    local zh=lang=='zh-cn' or lang=='zh-tw'
    if zh then
        local tw=lang=='zh-tw'
        local lines=tw and {
            '儲存本機診斷報告到遊戲根目錄？',
            '包含全部 AW 與遊戲內記錄，忽略目前篩選。',
            '不含離線樣本。只寫入本機，不會上傳。',
            '含模組 ID、版本、快速鍵及命令名稱。',
            '分享前請先檢查內容。',
            ('%d 個套件，%d 筆記錄。'):format(plan.packages,plan.findings),
        } or {
            '保存本机诊断报告到游戏根目录？',
            '包含全部 AW 与游戏内记录，忽略当前筛选。',
            '不含离线样本。仅保存到本机，不会上传。',
            '含模组 ID、版本、快捷键及命令名称。',
            '分享前请先检查内容。',
            ('%d 个包，%d 条记录。'):format(plan.packages,plan.findings),
        }
        if plan.partial then
            lines[#lines+1]=tw and '檢查不完整，只會儲存已取得的資料。'
                or '检查不完整，仅保存已取得的证据。'
        end
        local glyphs=reqscript('internal/anvilweave/glyphs')
        local ok,tokens=pcall(glyphs.tokens,table.concat(lines,'\n'),48)
        if ok and tokens then return tokens end
    end
    return table.concat({
        'Save a TSV in the game folder?',
        'All AW and in-game evidence, regardless of filters.',
        'Excludes offline samples. No upload.',
        'Includes mod IDs, versions, hotkeys and command names.',
        'Review the file before sharing.',
        ('%d packages, %d findings.'):format(plan.packages,plan.findings),
        plan.partial and 'Partial coverage. Some evidence is unavailable.' or nil,
    },'\n')
end

function confirmConflicts(lang,plan,accept)
    close()
    local dialog
    local function finish(confirmed)
        -- Do not let a delayed event consume a newer dialog or write twice.
        if not dialog or active~=dialog then return end
        active=nil
        if confirmed then accept() end
    end
    dialog=dialogs.showYesNoPrompt('AnvilWeave / Export TSV',conflict_prompt(lang,plan),
        COLOR_YELLOW,function() finish(true) end,function() finish(false) end)
    active=dialog
    return dialog
end

function confirmReport(scope,fn)
    close()
    active=dialogs.showYesNoPrompt('Save local debug report',
        'Include all entries for '..(scope or 'all mods')..' in this fortress session?\n'..
        'Includes mod messages and watches, even if filtered out.\nReview the file before sharing.',
        COLOR_YELLOW,function() active=nil;fn() end,function() active=nil end)
    return active
end

function confirmReset(id, fn)
    close()
    active=dialogs.showYesNoPrompt('Restore defaults',
        'Reset fortress settings for '..id..'?\nMod-managed options will be kept.',
        COLOR_YELLOW, function() active=nil; fn() end, function() active=nil end)
    return active
end
