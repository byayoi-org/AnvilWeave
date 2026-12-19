-- A read-only host can enumerate bindings but cannot run a command, add
-- or remove a key, register a script, or write state.
local modules,calls,unsafe={},0,0
local root='mod/anvilweave/scripts_modinstalled/'
local function forbidden()
    unsafe=unsafe+1
    error('unexpected write, dispatch, or third-party script')
end
local function off() return false end
local bindings={}
local function list() calls=calls+1;return bindings end
dfhack={onStateChange={},isMapLoaded=off,isSiteLoaded=off,world={isFortressMode=off},
    printerr=error,run_command=forbidden,persistent={saveSiteData=forbidden},
    hotkey={listAllKeybinds=list}}
function reqscript(name)
    if name~='anvilweave' and not name:match('^internal/anvilweave/') then return forbidden() end
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(root..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local host=reqscript('internal/anvilweave/host-discovery')
local view=reqscript('internal/anvilweave/discovery')
local function pkg(id,name,selected)
    return {id=id,active=false,roots={'/private/'..id..'/scripts_modinstalled'},
        entries={{name=name,scope='installed',selected=selected}}}
end
local left,right,shadow=pkg('mill','wheat',true),pkg('kitchen','cook',true),pkg('other','wheat',false)
local rows={left,right,shadow,pkg('anvilweave','anvilweave',true)}
local incomplete=false
host.snapshot=function() return {available=true,world=false,partial=incomplete,packages=rows} end
host.fingerprint=forbidden
local function bind(spec,cmd) bindings[#bindings+1]={spec=spec,command=cmd} end
bind('Ctrl-Shift-P@title|Dwarfmode','wheat --private C:/private/args')
bind('Shift-Ctrl-p@dwarfmode/Default','cook private')
bind('Ctrl-Shift-P@title','cook another')
bind('Ctrl-Shift-P','anvilweave _hotkey 1234')
bind('Ctrl-Shift-P','not-from-package private')
bind('Ctrl-K@dwarfmode/DefaultOther','wheat')
bind('Ctrl-K@dwarfmode/Default','cook')
assert(calls==0)
local r=aw.discovery()
local function find(report,id)
    for _,p in ipairs(report.packages) do
        if p.id==id then
            for _,f in ipairs(p.findings) do
                if f.code=='hotkey_overlap' then return f end
            end
        end
    end
end
assert(calls==1 and r.shortcuts.status=='observed' and r.shortcuts.matched==5)
assert(r.shortcuts.overlaps==1 and r.analysis.collisions==1)
assert(not find(r,'other') and not find(r,'anvilweave'))
local f=assert(find(r,'mill'))
assert(f.entry=='wheat' and f.peer=='kitchen' and f.peer_entry=='cook')
assert(f.combo=='Ctrl-Shift-P' and f.focus=='dwarfmode/default' and f.severity=='warning')
assert(not view.format(r,true):find('private'))
local function safe(t)
    for _,value in pairs(t) do
        if type(value)=='table' then safe(value)
        elseif type(value)=='string' then
            assert(not value:find('private') and not value:find('_hotkey') and not value:find('another'))
        end
    end
end
safe(r)
f.peer='tamper'
r=aw.discovery('kitchen')
assert(#r.packages==1 and r.shortcuts.overlaps==1 and r.shortcuts.matched==3)
assert(find(r,'kitchen').peer=='mill' and find(aw.discovery('mill'),'mill').peer=='kitchen')
assert(aw.discovery('other').shortcuts.overlaps==0)
assert(view.content('kitchen')[1].detail:find('Rebind one',1,true))
local n=calls
local _,why=aw.scriptInfo('other','wheat')
assert(why=='shadowed' and calls==n)
-- Losing the optional key service cannot suppress the entry analysis.
dfhack.hotkey=nil
r=aw.discovery()
assert(not r.partial and r.shortcuts.status=='unavailable' and r.analysis.collisions==1)
dfhack.hotkey={listAllKeybinds=function() error('/private/path') end}
r=aw.discovery()
assert(r.shortcuts.reason=='bindings_unavailable')
safe(r)
bindings={}
dfhack.hotkey={listAllKeybinds=list,addKeybind=forbidden,removeKeybind=forbidden,listActiveKeybinds=forbidden}
bind('F6','wheat')
bind('F6','cook')
assert(find(aw.discovery(),'mill').focus=='')
shadow.entries[1].selected=nil
assert(aw.discovery().shortcuts.overlaps==0)
shadow.entries[1].selected=false
bind('bad@/private','cook')
bindings[#bindings+1]={}
r=aw.discovery()
assert(not r.partial and r.shortcuts.status=='partial' and r.shortcuts.overlaps==1)
safe(r)
bindings={}
incomplete=true
assert(aw.discovery().shortcuts.reason=='inventory_partial')
incomplete=false
for i=1,4097 do bind('F6','wheat') end
r=aw.discovery()
assert(r.shortcuts.status=='partial' and r.shortcuts.reason=='truncated' and r.shortcuts.matched==4096)
bindings={}
assert(aw.discovery().shortcuts.overlaps==0 and not aw.check('mill') and unsafe==0)
print('PASS discovery hotkeys, context boundaries, deduplication, private args, stale state, missing/malformed APIs and budgets')
