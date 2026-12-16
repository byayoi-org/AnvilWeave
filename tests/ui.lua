-- From the project root: lua tests/ui.lua (Lua 5.3, no GUI or game required).
local site, modules = nil, {}
SC_WORLD_UNLOADED, SC_MAP_LOADED, SC_MAP_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1, 2, 3, 7, 8
local function loaded() return site ~= nil end
dfhack = {
    onStateChange={}, isMapLoaded=loaded, isSiteLoaded=loaded, world={isFortressMode=loaded},
    printerr=function() end,
    persistent={
        getSiteData=function(k, fallback) return site[k] or fallback end,
        saveSiteData=function(k, v) site[k] = v end,
        deleteSiteData=function(k) site[k] = nil end,
    },
}
function reqscript(name)
    if not modules[name] then
        local env = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua', 't', env))()
        modules[name] = env
    end
    return modules[name]
end

local aw = reqscript('anvilweave')
local runtime = reqscript('internal/anvilweave/runtime')
assert(aw.UI_API == 1)
local function rejects(fn, ...)
    assert(type(fn) == 'function' and not pcall(fn, ...), 'expected rejection')
end
local function map(active)
    site = active and {} or nil
    dfhack.onStateChange.anvilweave(active and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function tabs(...)
    local list, index = runtime.tabs(), {}
    assert(#list == select('#', ...), 'unexpected tab count: '..#list)
    for i, tab in ipairs(list) do
        assert(tab.id == select(i, ...) and tab.id == tab.owner..'/'..tab.key, tab.id)
        index[tab.id] = tab
    end
    return index
end

-- Declaration and inspection should not open a client, render, or call actions.
local calls, last = 0, nil
local function run(m) calls, last = calls + 1, m end
local tools = {title='Toolkit', body='Hi', buttons={{label='Run', action=run}}}
aw.register('alpha', {version='1.0.0', ui={tools=tools}, config={count={default=1},enabled={default=true}}})
aw.register('beta', {version='1.0.0', ui={tools=tools}})
tools.title, tools.buttons[1].label = 'changed', 'changed'
tabs()
rejects(runtime.activate, 'alpha/tools', 1)
map(true)
local a,b = aw.mod('alpha'), aw.mod('beta')
local snapshot = tabs('alpha/tools', 'beta/tools')['alpha/tools']
assert(snapshot.title == 'Toolkit' and snapshot.buttons[1].label == 'Run' and calls == 0)
snapshot.buttons[1].action = function() error('mutated snapshot') end
runtime.activate('alpha/tools', 1)
assert(calls == 1 and last == a)
runtime.activate('beta/tools', 1)
assert(calls == 2 and last == b)
rejects(runtime.activate, 'alpha/tools', 2)

-- A dynamic tab shadows its owner's declaration. Old selections cannot fire
-- a replacement or a different action that moved to the same list index.
local function fail() error('deliberate action error') end
a:tab('tools', {title='Local', buttons={{label='Fail', action=fail}}})
local t = tabs('alpha/tools', 'beta/tools')
assert(t['alpha/tools'].title == 'Local' and t['beta/tools'].title == 'Toolkit')
rejects(runtime.activate, 'alpha/tools', 1, run)
rejects(runtime.activate, 'alpha/tools', 1)
runtime.activate('beta/tools', 1)
assert(calls == 3 and last == b)
assert(a:removeTab('tools') and not a:removeTab('tools'))
assert(tabs('alpha/tools', 'beta/tools')['alpha/tools'].title == 'Toolkit')

a:button('z', 'Old', fail)
a:button('a', 'First', fail)
a:button('z', 'New', run, 'Help')
b:button('z', 'Other', run)
local group = tabs('alpha/@actions', 'alpha/tools', 'beta/@actions', 'beta/tools')['alpha/@actions']
assert(#group.buttons == 2 and group.buttons[1].label == 'First')
assert(group.buttons[2].label == 'New' and group.buttons[2].help == 'Help')
assert(a:removeButton('a') and not a:removeButton('a'))
rejects(runtime.activate, group.id, 1, fail)
runtime.activate(group.id, 1, run)
assert(last == a and calls == 4)
a:tab('extra', {title='Extra', body='One'})
a:tab('extra', {title='Extra', body='Two'})
local extra = tabs('alpha/@actions', 'alpha/extra', 'alpha/tools', 'beta/@actions', 'beta/tools')
assert(extra['alpha/extra'].body == 'Two')
a:clear()
tabs('alpha/tools', 'beta/@actions', 'beta/tools')
rejects(runtime.activate, group.id, 1)

-- Malformed definitions fail without replacing another valid action.
for _, spec in ipairs({
    {title=' '}, {title='Bad\nTitle'}, {title='Bad', body=42},
    {title='Bad', buttons={{label='Bad'}}},
    {title='Bad', buttons={[2]={label='Gap', action=run}}},
}) do rejects(b.tab, b, 'bad', spec) end
rejects(b.tab, b, '@actions', {title='Reserved'})
rejects(b.button, b, 'z', 'Invalid', 1)
runtime.activate('beta/@actions', 1)
assert(last == b and calls == 5)
rejects(function() aw.register('broken', {version='1.0.0', ui={bad={title=false}}}) end)
assert(not aw.check('broken'))

aw.register('rival', {version='1.0.0', conflicts={beta='*'}})
tabs('alpha/tools')
rejects(runtime.activate, 'beta/tools', 1)
rejects(b.button, b, 'z', 'Expired', run)
assert(aw.unregister('rival'))
tabs('alpha/tools', 'beta/tools')
a:button('z', 'Temporary', run)
a:tab('temp', {title='Temporary'})
map(false)
tabs()
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
map(true)
tabs('alpha/tools', 'beta/tools')
rejects(a.tab, a, 'temp', {title='Expired'})
rejects(a.removeButton, a, 'z')
runtime.activate('alpha/tools', 1)
assert(last == aw.mod('alpha') and last ~= a and calls == 6)
rejects(a.showTab, a, 'tools')
rejects(a.openSettings, a, 'enabled')
rejects(a.showPanel, a, 'Playback')
assert(not modules['internal/anvilweave/manager'] and not package.loaded.gui)

-- Run AW's real manager, tab catalog, selection and busy checks. Stand in
-- for DFHack's screen and widgets only, without painting or invoking actions.
local screen = {}
function screen:show() return self end
function screen:raise() return self end
function screen:updateLayout() end
function screen:dismiss() self:onDismiss() end
function screen:addviews(views)
    for _, child in ipairs(views) do self.subviews[child.view_id] = child end
end
local function setText(widget, text) widget.text = text end
function defclass(_, base)
    local class = {ATTRS=function() end}
    class.__index = class
    return setmetatable(class, {__index=base, __call=function(cls, obj)
        obj.subviews = {}
        if base == screen then return setmetatable(obj, cls) end
        obj.frame_body = {width=92}
        obj.subviews = {
            tabs={scrollTabIntoView=function() end}, heading={setText=setText},
            message={setText=setText}, nearby={visible=false},
            list={setChoices=function(_, choices, pos)
                obj.item = choices[pos] and choices[pos].item
            end},
        }
        return setmetatable(obj, cls)
    end})
end
package.loaded.gui = {ZScreen=screen}
package.loaded['gui.widgets'], package.loaded['gui.dialogs'] = {}, {}
local first, second = aw.mod('alpha'), aw.mod('beta')
first:button('go', 'Go', run)
first:toggle('sound', 'Sound', {page='Playback'})
second:toggle('sound', 'Sound')
local v = assert(aw.show('mods', 'beta'))
local function window() return v.subviews.manager end
local function page() return window().pages[window().page].id end
assert(page()=='mods' and window().item.id=='beta')
assert(first:showTab('tools')==v and page()=='alpha/tools')
assert(second:showTab('tools')==v and page()=='beta/tools')
local denied, reason = first:showPanel('Playback')
assert(denied==nil and reason=='busy' and page()=='beta/tools')
assert(first:showTab()==v and page()=='alpha/@actions' and calls==6)
assert(first:openSettings('enabled')==v and page()=='settings')
assert(window().item.owner=='alpha' and window().item.setting=='enabled')
assert(first:showPanel('Playback')==v and page()=='panels')
assert(window().scope=='alpha' and window().item.key=='sound' and window().panel.page=='Playback')
denied, reason = second:showPanel()
assert(denied==nil and reason=='busy' and window().scope=='alpha')
assert(aw.show('panels','beta','General')==v and window().scope=='beta')
rejects(first.openSettings, first, 'bad/key')
rejects(first.showPanel, first, 'bad/page')
assert(first:showTab('missing')==v and page()=='mods')
assert(window().subviews.message.text:find('Page unavailable',1,true))
map(false)
dfhack.onStateChange.anvilweave_ui(SC_MAP_UNLOADED)
assert(not modules['internal/anvilweave/manager'].view and calls==6)
rejects(first.showTab, first)
rejects(first.openSettings, first)
rejects(first.showPanel, first)
print('AnvilWeave UI tests passed')
