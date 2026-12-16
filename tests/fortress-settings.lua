-- DFHack lua -f <path> test-copy core   (fresh, paused QA fortress)
-- Add DwarfTalk 0.70 with default preferences to run the optional "talk"
-- phase, then restart, reload the same copy and run "restore".
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local manager=reqscript('internal/anvilweave/manager')
local editor=reqscript('internal/anvilweave/editor')
local m=aw.mod('anvilweave_demo')
assert(aw.SETTINGS_API==1 and not manager.view)
local function selectSetting(key)
    local v=m:openSettings(key)
    local w=v.subviews.manager
    assert(w.item and w.item.setting==key and w.item.owner==m.id,'Missing '..key)
    return v,w
end
local function edit(key)
    local v=selectSetting(key)
    v:onInput{SELECT=true}
    return assert(editor.active,'Editor missing for '..key)
end
local function choose(key,index)
    local box=edit(key)
    box.subviews.list:setSelected(index)
    box:onInput{SELECT=true}
    assert(not editor.active)
end
local function resetAll(accept)
    selectSetting('bonus'):onInput{CUSTOM_CTRL_X=true}
    local box=assert(editor.active)
    if accept then box:onInput{SELECT=true} else box:onInput{LEAVESCREEN=true} end
end
local function core()
    local old=m:config()
    local box=edit('bonus')
    local input=box.subviews.input
    local track=box.subviews.track
    track:pick(0)
    assert(box.preview==1)
    track:pick(track.frame_body.width-1)
    assert(box.preview==500 and m:config('bonus')==old.bonus)
    box:onInput{CURSOR_DOWN=true}
    assert(box.preview==499 and input.text=='499')
    box:onInput{CUSTOM_CTRL_D=true}
    assert(box.preview==100)
    input:setText('76')
    box:onInput{LEAVESCREEN=true}
    assert(editor.active==nil and m:config('bonus')==old.bonus)
    box=edit('bonus')
    for _,s in ipairs{'', '501', '-2', '2.25', '1e309'} do
        box.subviews.input:setText(s)
        box:onInput{SELECT=true}
        assert(editor.active==box and m:config('bonus')==old.bonus)
    end
    box.subviews.input:setText('247')
    box:onInput{SELECT=true}
    assert(m:config('bonus')==247)
    choose('reportStyle',3)
    assert(m:config('reportStyle')=='both')
    selectSetting('dailyReport'):onInput{SELECT=true}
    assert(m:config('dailyReport')~=old.dailyReport)
    resetAll(false)
    assert(m:config('bonus')==247 and m:config('reportStyle')=='both')
    resetAll(true)
    local defaults=m:config()
    assert(defaults.bonus==100 and defaults.reportStyle=='jobs' and defaults.dailyReport)
    m:configure(old)
    print('PASS: numeric range, draft, arrows, invalid input, choices, toggle and reset confirmation')
end
local function talk(restore)
    local t=reqscript('dwarf-talk')
    local function check(seconds,pace)
        assert(t.config.speech_bubble_seconds==seconds and t.config.pacing==pace)
        assert(m:optionValue('talkSeconds')==seconds and m:optionValue('talkPacing')==pace)
        local file=require('json').decode_file(root..'/dfhack-config/dwarf-talk.json')
        assert(file.speech_bubble_seconds==seconds and file.pacing==pace)
        local cfg=m:config()
        assert(cfg.talkSeconds==nil and cfg.talkPacing==nil)
    end
    dfhack.run_script('anvilweave-demo','talk')
    local w=manager.view.subviews.manager
    assert(w.item.setting=='talkSeconds' and w.item.option and not w.subviews.reset_all.visible)
    if restore then
        check(9,'quiet')
        selectSetting('talkSeconds'):onInput{CUSTOM_CTRL_D=true}
        selectSetting('talkPacing'):onInput{CUSTOM_CTRL_D=true}
        check(3,'balanced')
        dfhack.run_script('anvilweave-demo','unlink')
        assert(not pcall(m.optionValue,m,'talkSeconds'))
        print('PASS: DwarfTalk restart, individual defaults and cleanup')
        return
    end
    assert(t.config.speech_bubble_seconds==3 and t.config.pacing=='balanced','Start with default QA settings')
    local box=edit('talkSeconds')
    box.subviews.input:setText('9')
    assert(t.config.speech_bubble_seconds==3)
    box:onInput{SELECT=true}
    choose('talkPacing',1)
    check(9,'quiet')
    local previous=m:config()
    resetAll(true)
    check(9,'quiet')
    m:configure(previous)
    print('PASS: DwarfTalk owns both settings, fortress reset left preferences intact')
end
local ok,err=xpcall(function()
    if phase=='core' then core()
    elseif phase=='talk' or phase=='restore' then talk(phase=='restore')
    else error('Expected core, talk or restore') end
end,debug.traceback)
editor.close()
if manager.view then manager.view:dismiss() end
if not ok then error(err) end
