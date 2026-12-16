-- Run with the mod center closed on a paused, disposable fortress copy.
assert((...) == 'test-copy' and df.global.pause_state and dfhack.isSiteLoaded(), 'Use a paused test copy')
local aw = reqscript('anvilweave')
local manager = reqscript('internal/anvilweave/manager')
assert(not manager.view, 'Close the mod center first')
local a, b = 'aw_ui_probe_a', 'aw_ui_probe_b'
for _, row in ipairs(aw.diagnose()) do assert(row.id~=a and row.id~=b, 'Test ID in use') end
local path = 'anvilweave.settings/'..a
assert(not dfhack.persistent.getSiteDataString(path), 'Test data already exists')

local function test()
    local calls = 0
    aw.register(a, {version='1.0.0', config={enabled={default=true}}, ui={
        tools={title='Probe A', buttons={{label='Run', action=function(m)
            assert(m.id==a)
            calls=calls+1
            return 'Ran A'
        end}}},
    }})
    aw.register(b, {version='1.0.0', requires={[a]='^1.0.0'}})
    local first, second = aw.mod(a), aw.mod(b)
    second:tab('tools', {title='Probe B', buttons={{label='Run', action=function(m)
        assert(m.id==b)
        calls=calls+10
    end}}})
    local screen = aw.show('mods', a)
    local function window() return screen.subviews.manager end
    local function press(key) screen:onInput{[key]=true} end
    assert(window().item.id==a)
    press('SELECT')
    assert(window().item.setting=='enabled')
    press('SELECT')
    assert(first:config('enabled')==false)
    press('CUSTOM_CTRL_D')
    assert(first:config('enabled')==true)
    first:showTab('tools')
    press('SELECT')
    assert(calls==1 and window().subviews.message.text=='Ran A')
    second:showTab('tools')
    press('SELECT')
    assert(calls==11 and manager.view==screen)
    second:button('test', 'Quick action', function() calls=calls+100 end)
    second:showTab()
    press('SELECT')
    assert(calls==111 and manager.view==screen)
    second:clear()
    press('CUSTOM_CTRL_R')
    assert(window().page==1)
    assert(aw.show('buffs')==screen and window().page==3)
    press('CUSTOM_CTRL_Y')
    assert(window().page==2)
    press('LEAVESCREEN')
    print('PASS: shared screen, config edit/reset, same-key tabs, dynamic actions and cleanup')
end

local ok, err = xpcall(test, debug.traceback)
if manager.view then manager.view:dismiss() end
aw.unregister(b)
aw.unregister(a)
dfhack.persistent.deleteSiteData(path)
if not ok then error(err) end
