-- Single-request integration test. No external files, snapshots or providers.
local modules,reads,scans,unsafe={},0,0,0
local root='mod/anvilweave/scripts_modinstalled/'
local function forbidden() unsafe=unsafe+1;error('unexpected dispatch, provider or write') end
local function off() return false end
local bindings={{spec='Ctrl-A@dwarfmode',command='mill --private'},
    {spec='Ctrl-A@dwarfmode/Default',command='press private'}}
dfhack={onStateChange={},world={isFortressMode=off},isMapLoaded=off,isSiteLoaded=off,
    printerr=error,run_command=forbidden,persistent={saveSiteData=forbidden},
    hotkey={listAllKeybinds=function() return bindings end}}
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
local file=reqscript('internal/anvilweave/host-review')
local catalog=reqscript('internal/anvilweave/catalog')
local function pkg(id,n,name,selected)
    return {id=id,numeric_version=n,active=false,roots={'/private/'..id..'/scripts_modinstalled'},
        entries={{name=name,scope='installed',selected=true},{name='shared',scope='installed',selected=selected}}}
end
local a,b=pkg('alpha',7,'mill',false),pkg('beta',15,'press',true)
local rows={b,a}
host.snapshot=function()
    scans=scans+1
    return {available=true,packages=rows,world=false}
end
host.fingerprint=forbidden
local sample=table.concat({
    'AWCR1\t20261213T121314Z\t0\t2\t3','P\t1\talpha\t7','P\t3\tbeta\t15',
    'F\traw_duplicate\tCREATURE:CREATURE:DWARF\tdifferent\t1,3\t1:objects/creature_alpha.txt:4,3:objects/test.txt:12',
    'F\tstate_callback_collision\tshared.state\t-\t1,3\t1:scripts_modinstalled/alpha.lua:2,3:scripts_modactive/beta.lua:8',
    'F\tkeybinding_overlap\tCtrl-A\tdwarfmode/Default\t1,3\t-',
},'\n')
local text=sample
file.read=function()
    reads=reads+1
    if text then return text end
    return nil,'absent','not_found'
end
assert(load("aw.register('client',{version='1.0.0',requires={absent='*'}})",
    '@'..a.roots[1]..'/client.lua','t',{aw=aw}))()
local lines={}
local command=assert(loadfile(root..'anvilweave.lua','t',setmetatable({
    dfhack_flags={module=false},print=function(s) lines[#lines+1]=s end,qerror=error},{__index=_G})))
local page=catalog.pages()[30]
assert(aw.CONFLICTS_API==1 and page.id=='conflicts')
aw.diagnostics()
aw.discovery()
command('conflicts','alpha')
assert(reads==0 and not aw.check('client'))
local n=scans
local r=aw.conflicts()
assert(scans==n+1 and reads==1)
assert(r.offline.status=='loaded' and r.offline.findings==3 and not r.partial and not r.truncated)
assert(r.inventory.packages==2 and r.inventory.related==2 and r.offline.related==2)
assert(r.counts.aw==1 and r.counts.live==2 and r.counts.offline==3 and #r.issues==6)
assert(r.counts.blocked==1 and r.counts.warning==5 and r.issues[1].code=='missing')
assert(r.issues[1].packages[1]=='alpha' and r.issues[1].owners[1]=='client')
local function issue(report,code)
    for _,f in ipairs(report.issues) do if f.code==code then return f end end
    error(code)
end
assert(r.assessments.blocked==1 and r.assessments.observed==1 and r.assessments.potential==4)
assert(r.assessments.informational==0 and r.assessments.unknown==0)
assert(r.issues[1].action=='install_dependency' and r.issues[1].classification=='blocked')
assert(issue(r,'entry_shadowed').action=='check_script_order')
assert(issue(r,'hotkey_overlap').classification=='potential')
local raw=issue(r,'raw_duplicate')
assert(raw.classification=='potential' and raw.action=='compare_raw' and #raw.advice>0)
assert(raw.match=='matched' and raw.locations[2].line==12 and raw.builds[2].ref==3)
assert(issue(r,'entry_shadowed').packages[2]=='beta')
assert(issue(r,'hotkey_overlap').context=='dwarfmode/default')
local function inspect(v)
    if type(v)=='table' then for _,x in pairs(v) do inspect(x) end
    elseif type(v)=='string' then assert(not v:find('private',1,true)) end
end
inspect(r)
raw.locations[2].line=17
r.issues[1].owners[1]='changed'
assert(aw.conflicts('alpha').issues[1].owners[1]=='client')
local q=aw.conflicts('beta')
assert(q.counts.live==2 and q.counts.aw==0 and q.counts.offline==3 and q.inventory.related==1)
assert(issue(q,'raw_duplicate').locations[2].line==12)
assert(#aw.conflicts('client').issues==0)
local before=reads
assert(not pcall(aw.conflicts,'../alpha') and not pcall(command,'review','alpha','extra') and before==reads)
command('review','alpha')
assert(lines[2]:find('Observed in game',1,true) and lines[2]:find('Needs verification',1,true))
assert(lines[2]:find('raw_duplicate') and lines[2]:find('objects/test.txt:12',1,true))
inspect(lines)
local offline=catalog.content(page,'beta',nil,'offline')
assert(#offline==4 and offline[4].summary)
for _,item in ipairs(offline) do assert(not item.action and not item.owner and item.source=='offline') end
local live=catalog.content(page,nil,nil,'live')
assert(#live==4 and live[1].action=='Diagnose' and live[2].action=='Locate')
assert(live[1].issue.action=='install_dependency' and live[1].detail:find('Blocked by AW',1,true))
assert(live[2].search:find('check_script_order',1,true))
b.numeric_version=16
r=aw.conflicts()
assert(r.assessments.unknown==3 and issue(r,'raw_duplicate').action=='rescan')
assert(r.counts.unknown==3 and issue(r,'raw_duplicate').match=='mismatch')
b.numeric_version=15
rows={a}
assert(issue(aw.conflicts(),'raw_duplicate').match=='missing')
rows={b,a}
text=sample:gsub('different','same')
assert(aw.conflicts().counts.info==1 and aw.conflicts().assessments.informational==1)
text=sample:gsub('objects/test.txt','../private')
r=aw.conflicts()
assert(r.offline.status=='invalid' and r.partial and #r.issues==3 and r.counts.live==2)
text=nil
r=aw.conflicts()
assert(r.offline.status=='absent' and not r.partial and r.counts.offline==0)
text=sample
host.snapshot=function() error('private') end
r=aw.conflicts()
assert(r.partial and not r.inventory.available and r.counts.aw==1 and r.counts.unknown==3)
inspect(r)
file.read=function() error('private') end
r=aw.conflicts()
assert(r.offline.status=='unavailable' and r.partial and #r.issues==1 and unsafe==0)
inspect(r)
print('PASS conflict center: three sources, one inventory, peer filters, isolation, CLI, UI and partial evidence')
