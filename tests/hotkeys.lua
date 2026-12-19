-- Real AW interfaces with a deterministic in-memory native hotkey registry.
local modules,loaded,store,log,bindings={},false,{},{},{}
local focus='dwarfmode/Default'
local fail_add,fail_write=false,false
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local h={}
function h.addKeybind(spec,command)
    if fail_add then return false end
    bindings[#bindings+1]={spec=spec,command=command}
    return true
end
function h.removeKeybind(spec,exact,command)
    assert(exact and command:match('^anvilweave _hotkey %d+$'),'overbroad delete')
    for i,b in ipairs(bindings) do
        if b.spec==spec and b.command==command then table.remove(bindings,i);return true end
    end
    return false
end
function h.listAllKeybinds() return bindings end
function h.listActiveKeybinds()
    local active={}
    for _,b in ipairs(bindings) do
        local contexts=b.spec:match('@(.*)')
        if not contexts then active[#active+1]=b end
        for p in (contexts or ''):gmatch('[^|]+') do
            if (focus..'/'):sub(1,#p+1)==p..'/' then active[#active+1]=b;break end
        end
    end
    return active
end
dfhack={hotkey=h,onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,
    world={isFortressMode=ready},printerr=function(s) log[#log+1]=s end,
    persistent={getSiteData=function(k) return store[k] end,
        saveSiteData=function(k,v) if fail_write then return false end;store[k]=v end,
        deleteSiteData=function(k) if fail_write then return false end;store[k]=nil end}}
local function script(key,...)
    local env=setmetatable({dfhack_flags={module=select('#',...)==0},qerror=error,
        print=function(s) log[#log+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))(...)
    return env
end
function reqscript(key)
    modules[key]=modules[key] or script(key)
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local rt=reqscript('internal/anvilweave/runtime')
local function cmd(...) script('anvilweave',...) end
local function fire(b) cmd('_hotkey',assert(b.command:match(' (%d+)$'))) end
local function reject(...) assert(not pcall(...),'expected a rejection') end
local function map(value)
    loaded=value
    dfhack.onStateChange.anvilweave(value and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function page(id) return catalog.content({id='hotkeys'},id) end
local function noop() end
assert(aw.HOTKEY_API==1 and catalog.pages()[16].id=='hotkeys')
assert(#page()==0)
reject(aw.hotkeys)
map(true)
local a,b=aw.mod('alpha'),aw.mod('beta')
for _,key in ipairs({'A','Shift-A','Ctrl-','Ctrl+Ctrl+A','Ctrl+K@title','Ctrl-F13',
        'Ctrl+A;script','Ctrl+中','Ctrl-Shift-xx','Ctrl Alt F',{},false,1}) do
    reject(a.hotkey,a,'test',key,noop)
end
for _,opts in ipairs({false,{foo=1},{focus='title'},{focus='dwarfmode/'},
        {focus='dwarfmode//Other'},{focus='dwarfmode/X|title'},{label='A\nB'}}) do
    reject(a.hotkey,a,'test','Alt+C',noop,opts)
end
reject(a.hotkey,a,'a/b','Alt+C',noop)
reject(a.hotkey,a,'x','Alt+C','not a function')
reject(a.removeHotkey,a)
assert(#bindings==0)
-- Global, ancestor, multi-context and segment-boundary scopes.
h.addKeybind('Ctrl-Shift-P','gui/launcher --minimal')
h.addKeybind('Ctrl-J@dungeonmode|dwarfmode/ViewSheets','external')
h.addKeybind('Ctrl-J@dwarfmode/DefaultOther','external-two')
local n=#bindings
local r=a:hotkey('taken','Shift+CTRL+p',noop)
assert(r.state=='conflict' and r.reason:find('gui/launcher',1,true))
assert(not r.reason:find('minimal',1,true),'Do not expose native arguments')
assert(a:hotkey('nested','Ctrl+J',noop,{focus='dwarfmode/ViewSheets/UNIT'}).state=='conflict')
assert(a:hotkey('whole','Ctrl+J',noop,{focus='dwarfmode'}).state=='conflict')
assert(#bindings==n and aw.hotkeys().conflicts==3)
local report=aw.diagnostics('alpha')
assert(report.warnings==3 and report.blocked==0 and #report.issues==3)
assert(report.issues[1].code=='hotkey_conflict')
assert(catalog.content({id='diagnostics'},'alpha')[1].action=='Hotkeys')
cmd('hotkeys','alpha')
assert(log[#log]:find('external',1,true))
a:clear()
local calls=0
local function add() calls=calls+1 end
r=a:hotkey('panel','Ctrl+J',add,{label='A panel'})
assert(r.state=='active' and r.focus=='dwarfmode/Default' and r.combo=='Ctrl-J')
local first=bindings[n+1]
df={global={game={main_interface={entering_building_name=true}}}}
fire(first)
assert(calls==0)
df=nil
fire(first)
assert(calls==1)
focus='dwarfmode/DefaultOther'
fire(first)
assert(calls==1)
focus='dwarfmode/Default/Submenu'
fire(first)
assert(calls==2)
local other=b:hotkey('panel','ctrl-j',noop)
assert(other.state=='conflict' and other.reason:find('alpha/panel',1,true))
assert(b:hotkey('info','Ctrl-J',add,{focus='dwarfmode/Info'}).state=='active')
assert(#bindings==n+2 and #page('beta')==2)
focus='dwarfmode/Info'
fire(bindings[n+2])
assert(calls==3)
local row=a:hotkeys().entries[1]
row.combo='forged'
assert(a:hotkeys().entries[1].combo=='Ctrl-J' and not row.fn)
reject(cmd,'bind','alpha','panel','Ctrl+Shift+P')
reject(cmd,'bind','alpha','panel','X')
reject(cmd,'bind','alpha','panel','off','extra')
assert(not next(store) and bindings[n+1]==first)
fail_add=true
reject(cmd,'bind','alpha','panel','Alt+F8')
fail_add=false
fail_write=true
reject(cmd,'bind','alpha','panel','Alt+F8')
fail_write=false
assert(#bindings==n+2 and bindings[n+1]==first and not next(store))
cmd('bind','alpha','panel','Alt+F8')
assert(store['anvilweave.hotkeys/alpha/panel'].value=='Alt-F8')
assert(aw.hotkeys().active==3 and aw.hotkeys().conflicts==0)
reject(rt.set_hotkey,'alpha','panel','off',row.revision)
focus='dwarfmode/Default'
fire(first)
assert(calls==3)
assert(a:hotkeys().entries[1].combo=='Alt-F8')
local live
for _,item in ipairs(bindings) do if item.spec:find('Alt-F8',1,true) then live=item end end
fire(live)
assert(calls==4)
cmd('bind','alpha','panel','default')
assert(not next(store) and a:hotkeys().conflicts==1)
assert(b:removeHotkey('panel') and not b:removeHotkey('panel'))
assert(a:hotkeys().active==1)
cmd('bind','alpha','panel','off')
assert(a:hotkeys().off==1)
local fortress=store
map(false)
assert(#bindings==n)
reject(a.hotkey,a,'panel','Alt+J',noop)
store={}
map(true)
a=aw.mod('alpha')
assert(a:hotkey('panel','Alt+J',add).state=='active')
map(false)
store=fortress
map(true)
a=aw.mod('alpha')
assert(a:hotkey('panel','Alt+J',add).state=='off')
cmd('bind','alpha','panel','default')
assert(#bindings==n+1 and a:hotkeys().entries[1].combo=='Alt-J')
-- Refresh after external edits. Do not consume an unrelated command.
local active=bindings[n+1]
h.addKeybind('Alt-J@dwarfmode/Default','late change')
assert(a:hotkeys().conflicts==1 and bindings[n+1]==active)
fire(active)
assert(calls==4)
cmd('hotkeys','--refresh')
assert(#bindings==n+1 and bindings[n+1].command=='late change')
table.remove(bindings)
cmd('hotkeys','--refresh')
assert(a:hotkeys().active==1)
local stale=table.remove(bindings)
assert(a:hotkeys().unavailable==1 and #bindings==n)
cmd('hotkeys','--refresh')
fire(stale)
assert(calls==4)
-- Same action replaces its callback, without duplicating the binding.
local old=bindings[n+1]
a:hotkey('panel','Alt+J',function() error('callback failure') end)
fire(old)
assert(calls==4 and #bindings==n+1)
fire(bindings[n+1])
assert(log[#log]:find('callback failure',1,true))
a:hotkey('panel','Alt+J',function() add();a:removeHotkey('panel') end)
fire(bindings[n+1])
assert(calls==5 and #bindings==n and #aw.hotkeys().entries==0)
dfhack.hotkey=nil
assert(a:hotkey('missing','Ctrl+R',noop).state=='unavailable')
dfhack.hotkey=h
cmd('hotkeys','--refresh')
assert(#bindings==n+1)
aw.register('alpha',{version='1.0.0'})
assert(aw.unregister('alpha') and #bindings==n and #page()==0)
assert(bindings[1].command=='gui/launcher --minimal' and bindings[2].command=='external')
-- A crowd of consumers must produce one native binding and no duplicates
-- as each successive owner releases it.
local peers={}
for i=1,40 do
    local client=aw.mod('peer_'..i)
    peers[i]=client
    local result=client:hotkey('panel','Ctrl-Alt-Shift-Z',noop)
    assert(result.state==(i==1 and 'active' or 'conflict'))
end
assert(aw.hotkeys().active==1 and aw.hotkeys().conflicts==39 and aw.diagnostics().warnings==39)
for _,client in ipairs(peers) do
    assert(client:hotkeys().active==1 and #bindings==n+1)
    client:clear()
end
assert(#bindings==n and #aw.hotkeys().entries==0)
map(false)
print('AnvilWeave hotkeys, focus, ownership, persistence, rollback and stale command checks passed')
