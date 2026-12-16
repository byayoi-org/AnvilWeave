-- Paused portable clones only. "seed" and "reload" optionally exercise the
-- on-disk override, with a manual QA save and restart between phases.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1,'Use a portable QA copy')
local aw=reqscript('anvilweave')
local mgr=reqscript('internal/anvilweave/manager')
local editor=reqscript('internal/anvilweave/editor')
local h=dfhack.hotkey
assert(aw.HOTKEY_API==1 and not mgr.view and dfhack.gui.matchFocusString('dwarfmode/Default'))
local function run(command) assert(dfhack.run_command(command)==0,command) end
if phase=='seed' or phase=='reload' then
    local a=aw.mod('aw_keys_storage')
    local r=a:hotkey('test','Ctrl+Alt+M',function() end)
    if phase=='seed' then
        assert(not r.custom and r.state=='active')
        run('anvilweave bind aw_keys_storage test Alt+Shift+F6')
        assert(a:hotkeys().entries[1].combo=='Alt-Shift-F6')
        print('PASS override staged. Save the QA clone, restart and test reload.')
    else
        assert(r.custom and r.combo=='Alt-Shift-F6' and r.state=='active')
        run('anvilweave bind aw_keys_storage test default')
        assert(a:hotkeys().entries[1].combo=='Ctrl-Alt-M')
        assert(not dfhack.persistent.getSiteData('anvilweave.hotkeys/aw_keys_storage/test'))
        print('PASS override survived restart, default restored and saved override removed')
    end
    a:clear()
    return
end
assert(not phase)
local function inventory()
    local keys={}
    for _,v in ipairs(h.listAllKeybinds()) do keys[#keys+1]=v.spec..' '..v.command end
    table.sort(keys)
    return table.concat(keys,'\n')
end
local before=inventory()
local function command_for(key)
    for _,v in ipairs(h.listActiveKeybinds()) do
        if v.spec==key..'@dwarfmode/Default' then return v.command end
    end
end
local primary,alternate='Ctrl-Alt-Shift-F9','Ctrl-Alt-Shift-F8'
local a,b=aw.mod('aw_keys_a'),aw.mod('aw_keys_b')
local one,two=0,0
local function first() one=one+1 end
local function second() two=two+1 end
assert(a:hotkey('test',primary,first).state=='active')
assert(b:hotkey('test',primary,second).state=='conflict')
local cmd=assert(command_for(primary))
run(cmd)
assert(one==1 and two==0)
local extra=b:hotkey('other',primary,second,{focus='dwarfmode/ViewSheets/UNIT'})
assert(extra.state=='active' and b:hotkeys().active==1)
assert(b:removeHotkey('other'))
local v=aw.show('diagnostics',b.id)
local w=v.subviews.manager
local function press(key) v:onInput{[key]=true} end
assert(w.item.action=='Hotkeys')
press('SELECT')
assert(w.pages[w.page].id=='hotkeys' and w.scope==b.id and w.item.hotkey.state=='conflict')
run(cmd)
assert(one==1,'map binding ran behind manager')
press('SELECT')
local box=assert(editor.active)
assert(box:isActive())
-- Exercise the actual dialog and native registry without desktop key events.
h.requestKeybindingInput(true)
box.combo=primary
box:onInput{SELECT=true}
assert(box:isActive() and box.subviews.problem.text_to_wrap:find(a.id,1,true))
box.combo=alternate
box:onInput{SELECT=true}
assert(not editor.active and w.item.hotkey.combo==alternate)
press('CUSTOM_CTRL_X')
assert(w.item.hotkey.state=='off')
press('CUSTOM_CTRL_D')
assert(w.item.hotkey.state=='conflict' and not w.item.hotkey.custom)
press('CUSTOM_CTRL_R')
press('SELECT')
editor.active:onInput{LEAVESCREEN=true}
assert(not editor.active)
press('LEAVESCREEN')
assert(not mgr.view)
a:clear()
assert(b:hotkeys().active==1)
run(cmd)
assert(one==1 and two==0,'stale command ran')
run(assert(command_for(primary)))
assert(one==1 and two==1)
b:clear()
assert(before==inventory(),'external DFHack bindings changed')
print('PASS native callbacks, scope, conflict, dialog, retry, disable, reset, handoff, stale command and intact external bindings')
