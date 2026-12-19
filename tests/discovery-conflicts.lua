-- Analyze an observable command collision independently of mod registration.
local modules,scans,writes={ },0,0
local root='mod/anvilweave/scripts_modinstalled/'
local function unloaded() return false end
dfhack={onStateChange={},isMapLoaded=unloaded,isSiteLoaded=unloaded,world={isFortressMode=unloaded},
    printerr=error,persistent={saveSiteData=function() writes=writes+1 end}}
function reqscript(name)
    assert(name=='anvilweave' or name:match('^internal/anvilweave/'),name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile(root..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local host=reqscript('internal/anvilweave/host-discovery')
local function pkg(id,name,selected,suffix)
    local path='/local/private/'..id..(suffix or '')..'/scripts_modinstalled'
    return {id=id,active=false,roots={path},entries=name and {
        {name=name,scope='installed',selected=selected,file=path..'/'..name..'.lua'}} or {}}
end
local raw={id='raw',roots={},entries={},active=false}
local loser,second,winner=pkg('blue','run',false),pkg('red','run',false),pkg('yellow','run',true)
local only=pkg('alone','solo',true)
local rows={winner,second,raw,loser,only}
host.snapshot=function()
    scans=scans+1
    return {available=true,world=false,packages=rows}
end
host.fingerprint=function() error('should not open files') end
aw.register('client',{version='1.0.0',requires={blue='^2.0.0'},optional={alone='*'}})
local diagnostics={id='diagnostics'}
local hint=catalog.content(diagnostics,'client')[1]
assert(hint.action=='Inspect' and hint.package_hint=='blue')
assert(catalog.content(diagnostics,'blue')[1].package_hint=='blue')
assert(not pcall(catalog.content,diagnostics,'../blue'))
assert(scans==0 and not aw.check('client') and not aw.check('blue'))
local r=aw.discovery()
local a=r.analysis
assert(r.analysis_api==1 and a.status=='observed' and a.entries==4 and a.collisions==1)
assert(a.warnings==4 and a.affected==3 and a.unknown==0 and #r.collisions[1].candidates==3)
local f=aw.discovery('blue').packages[1].findings
assert(f[1].code=='missing_provider' and f[1].peer=='client' and f[1].range=='^2.0.0')
assert(f[2].code=='entry_shadowed' and f[2].peer=='yellow')
local selected=aw.discovery('yellow')
local w=selected.packages[1].findings[1]
assert(w.code=='entry_shadows' and w.count==2 and w.peer=='blue')
assert(selected.analysis.warnings==1 and selected.analysis.affected==1 and #selected.collisions[1].candidates==3)
assert(aw.discovery('raw').analysis.status=='no_entries')
assert(aw.discovery('none').analysis.status=='not_found')
local neutral=aw.discovery('alone')
assert(#neutral.packages[1].findings==0 and #neutral.collisions==0 and neutral.analysis.warnings==0)
local row=catalog.content({id='discovery'},'yellow')[1]
assert(row.state=='WARNING' and not row.action and row.detail:find('blue',1,true))
local lines={}
local command=assert(loadfile(root..'anvilweave.lua','t',setmetatable({
    dfhack_flags={module=false},print=function(s) lines[#lines+1]=s end,qerror=error},{__index=_G})))
command('conflicts','yellow')
assert(lines[1]:find('entry_shadows') and lines[1]:find('red/installed/run',1,true))
command('conflicts','alone')
assert(lines[2]:find('No findings') and lines[2]:find('unknown'))
assert(not pcall(command,'conflicts','blue','extra') and not pcall(command,'conflicts','../blue'))
local function inspect(v)
    if type(v)=='table' then
        for _,field in pairs(v) do inspect(field) end
    elseif type(v)=='string' then assert(not v:find('private',1,true)) end
end
inspect(r)
inspect(lines)
w.peer='tampered'
selected.collisions[1].winner.id='tampered'
selected.collisions[1].candidates[1].name='tampered'
r=aw.discovery('yellow')
assert(r.packages[1].findings[1].peer=='blue' and r.collisions[1].winner.id=='yellow')
assert(r.collisions[1].candidates[1].name=='run')
rows={raw,second,winner,loser,only}
assert(aw.discovery('yellow').packages[1].findings[1].peer=='blue')
rows={pkg('copy','first',true,'1'),pkg('copy','other',true,'2')}
r=aw.discovery('copy')
assert(r.analysis.affected==2 and r.analysis.collisions==0 and r.packages[1].findings[1].code=='duplicate_id')
rows={only}
assert(aw.discovery().analysis.warnings==0)
host.snapshot=function() error('private') end
assert(aw.discovery().analysis.status=='unavailable')
assert(not aw.check('client') and not aw.check('blue') and writes==0)
print('PASS discovery scoped and detached findings, missing-provider hints, multi-owner CLI, neutral status and stale evidence removal')
