-- Check package identity, registration and legacy clients independently.
local loaded,modules,reads,writes=false,{},0,0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=error,persistent={getSiteData=function(_,d) return d end,
        saveSiteData=function() writes=writes+1 end}}
local prefix='mod/anvilweave/scripts_modinstalled/'
function reqscript(key)
    assert(key=='anvilweave' or key:match('^internal/anvilweave/'),'foreign script '..key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(prefix..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local host=reqscript('internal/anvilweave/host-discovery')
local root='D:/private/installation/mods/'
local function pkg(name,entry,selected)
    local dir=root..name..'/scripts_modinstalled'
    return {id=name,active=false,version='1.0.0-preview',numeric_version=56,
            roots={dir},entries=entry and {{scope='installed',name=entry,selected=selected}} or {}}
end
local alias=pkg('alias','overlap',true)
local legacy=pkg('legacy','overlap',false)
local list={pkg('same'),legacy,alias,pkg('blocked','unknown'),{id='content',active=false,roots={},entries={}},
    {id='anvilweave',roots={prefix},entries={},active=false}}
host.snapshot=function()
    reads=reads+1
    return {available=true,packages=list,world=loaded}
end
local function register(origin,id,spec)
    assert(load('aw.register(id,spec)','@'..origin,'t',{aw=aw,id=id,spec=spec}))()
end
local function row(id)
    local out=aw.discovery(id)
    assert(out.available and not out.partial and #out.packages==1)
    return out.packages[1]
end
register('d:\\PRIVATE\\installation\\mods\\alias\\scripts_modinstalled\\internal\\lib.lua',
    'other_id',{version='1.0.0'})
register(root..'same/scripts_modinstalled-old/not-mine.lua','same',{version='2.0.0'})
register(root..'blocked/scripts_modinstalled/entry.lua','blocked',{version='1.0.0',unavailable='not supported'})
aw.register('dependent',{version='1.0.0',requires={legacy='*'},optional={content='*'}})
assert(not aw.check('legacy') and not aw.check('dependent') and aw.check('other_id'))
assert(aw.diagnostics('legacy').registered==0 and #aw.diagnose()==5)
assert(not modules['internal/anvilweave/discovery'] and reads==0)
local page=catalog.pages()[29]
assert(page.id=='discovery' and aw.DISCOVERY_API==1)
local r=aw.discovery()
assert(reads==1 and not r.world and #r.packages==6 and r.shadowed==1)
assert(r.registered==3 and r.external==1 and r.unlinked==1 and r.no_scripts==1)
assert(row('anvilweave').declarations[1].id=='anvilweave')
local match=row('alias')
assert(match.id=='alias' and match.version=='1.0.0-preview' and match.state=='registered')
assert(match.declarations[1].id=='other_id' and match.declarations[1].ok and not match.other_source)
assert(row('same').state=='unlinked' and row('same').other_source)
assert(row('blocked').blocked and not row('blocked').declarations[1].ok)
assert(not row('legacy').legacy and row('legacy').needed_by[1]=='dependent')
assert(#row('content').needed_by==0 and not row('content').mounted)
assert(row('legacy').entries[1].resolved_by=='alias')
assert(#aw.discovery('other_id').packages==0 and not pcall(aw.discovery,'../other_id'))
local items=catalog.content(page,'alias')
assert(items[1].action=='Diagnose' and items[1].owner=='other_id')
items=catalog.content(page,'legacy')
assert(not items[1].action and items[1].detail:find('shadowed by alias',1,true))
local function private(t)
    for _,v in pairs(t) do
        if type(v)=='table' then private(v)
        elseif type(v)=='string' then assert(not v:lower():find('private')) end
    end
end
private(r)
match.declarations[1].id='changed'
match.entries[1].name='changed'
assert(row('alias').declarations[1].id=='other_id' and row('alias').entries[1].name=='overlap')
local lines={}
local env=setmetatable({dfhack_flags={module=false},qerror=error,
    print=function(s) lines[#lines+1]=s end},{__index=_G})
local command=assert(loadfile(prefix..'anvilweave.lua','t',env))
command('discover','legacy')
assert(lines[1]:find('shadowed by alias',1,true) and not lines[1]:find('private'))
assert(not pcall(command,'discover','legacy','extra'))
print('PASS Discovery source aliases, ID-only matches, blocked providers, missing dependencies, filters and detached results')

loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local c=aw.mod('legacy')
local lost=0
assert(c:claim('fixture',5,function() lost=lost+1 end))
assert(not aw.mod('other_id'):claim('fixture',1))
local n=writes
local transient=pkg('in_world')
transient.roots={root..'in_world/scripts_modactive'}
transient.active=true
table.insert(list,transient)
register(transient.roots[1]..'/main.lua','active',{version='1.0.0'})
assert(row('in_world').active and row('in_world').declarations[1].id=='active')
for i=1,8 do
    local l=row('legacy')
    assert(l.legacy and l.state=='external' and not aw.check('legacy') and not aw.check('dependent'))
    assert(aw.mod('legacy')==c and not row('content').legacy)
end
local claims=aw.diagnostics('legacy').claims
assert(lost==0 and writes==n and claims[1].owner=='legacy' and claims[1].waiters[1].id=='other_id')
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
dfhack.onStateChange.anvilweave(SC_WORLD_UNLOADED)
transient.active=false
transient.roots={}
assert(not row('legacy').legacy and not aw.check('active') and row('in_world').state=='no_scripts')
assert(not aw.check('legacy') and not aw.check('dependent'))
print('PASS Discovery preserves unregistered claims, waiting clients, blocked dependencies and unload isolation')

list[#list+1]=pkg('name\nline')
list[#list+1]=pkg('duplicate')
list[#list+1]=pkg('duplicate')
local p=aw.discovery('duplicate')
assert(p.partial and p.reason=='invalid_metadata' and #p.packages==2 and p.packages[1].duplicate)
host.snapshot=function() error('D:/private/installation/file') end
local unknown=aw.discovery()
assert(not unknown.available and unknown.reason=='inventory_unavailable' and #unknown.packages==0)
assert(#catalog.content(page)==0 and aw.check('other_id'))
print('PASS Discovery malformed metadata, ambiguous roots and unavailable host without path disclosure')
