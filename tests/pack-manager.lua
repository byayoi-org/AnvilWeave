-- Per-fortress resource choices, selective rebinding and stale providers.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,reads={},{}
local site,fail_write,writes=nil,false,0
local function ready() return site~=nil end
df={global={world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={
        getSiteData=function(k) return site[k] end,
        saveSiteData=function(k,v)
            if fail_write then return false end
            site[k]=v
            writes=writes+1
        end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local runtime=reqscript('internal/anvilweave/runtime')
local registry=reqscript('internal/anvilweave/registry')
local function load_site(s)
    site=s
    dfhack.onStateChange.anvilweave(s and SC_MAP_LOADED or SC_MAP_UNLOADED)
end
local function change(...) assert(runtime.change_pack(...)) end
local function reject(...)
    local before=writes
    assert(not pcall(runtime.change_pack,...),'expected rejected pack request')
    assert(writes==before,'invalid request changed persistent storage')
end
local function provider(id)
    local report=aw.resourceStatus('library')
    for _,row in ipairs(report.providers) do if row.id==id then return row end end
    error('missing provider '..id)
end
local function plan()
    for _,row in ipairs(aw.resourceStatus().entries) do
        if row.kind=='sounds' and row.key=='ping' then return row end
    end
    error('missing sound plan')
end
local function sound(owner,key)
    for _,row in ipairs(aw.audioStatus(owner.id).entries) do
        if row.key==key then return row.path end
    end
end
-- Use real WAV bytes and count file opens independently of the shared PCM cache.
local open,missing=io.open,nil
io.open=function(path,mode)
    local id=path:match('^tests/(%a+)%.wav$')
    if not id then return open(path,mode) end
    reads[id]=(reads[id] or 0)+1
    if id==missing then return nil end
    return open('examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav',mode)
end
local ping='library/sounds/ping'
local french='library/translations/fr/title'
local function add(id,word)
    aw.register(id,{version='1.0.0',requires={library='*'},resource_packs={
        library={sounds={ping=id..'.wav'},translations={fr={title=word..' {n}'}}}}})
end
aw.register('library',{version='1.0.0',resources={
    sounds={ping='base.wav',other='other.wav'},translations={en={title='Base {n}'}}}})
aw.register('guest',{version='1.0.0',requires={library='*'}})
add('silver','Silver')
add('copper','Copper')
aw.register('legacy',{version='1.0.0',language_packs={
    library={en={title='Legacy {n}'},fr={title='Ancien {n}'},es={title='Bad {wrong}'}}}})
local function title(lang) return aw.mod('library'):t('title',{n=3},lang or 'fr-CA') end
local function defaults()
    assert(plan().source=='library' and plan().reason=='resource_conflict' and not plan().choice)
    for _,id in ipairs{'legacy','copper','silver'} do
        local p=provider(id)
        assert(p.enabled and p.priority==0)
    end
end
defaults()
reject('disable','copper')
local first,second={},{}
load_site(first)
defaults()
assert(title()=='Base 3' and title('en')=='Base 3' and not next(first))
reject('disable','unknown')
reject('priority','silver',-1)
reject('priority','silver',0.25)
reject('priority','silver',1000)
reject('priority','silver','5')
reject('choose',ping,'legacy')
reject('choose','library/sounds/missing','silver')
reject('choose','library/translations/es/title','legacy')
assert(writes==0 and not next(reads))
local m,g=aw.mod('library'),aw.mod('guest')
assert(m:useResources().ready==2 and g:useResources('library').ready==2)
assert(sound(m,'ping')=='base.wav' and sound(g,'library.ping')=='base.wav')
local other=reads.other
local revision=registry.pack_index().revision
missing='copper'
local ok,changed,failed=runtime.change_pack('priority','copper',1)
assert(ok and changed==2 and failed==2 and plan().source=='copper')
assert(sound(m,'ping')=='base.wav' and sound(g,'library.ping')=='base.wav')
local warning=assert(aw.diagnostics('guest').issues[1])
assert(warning.code=='resource_binding' and warning.pack_path==ping)
missing=nil
change('priority','silver',999)
reject('disable','copper',nil,revision)
assert(plan().source=='silver' and not plan().reason and title()=='Silver 3')
assert(sound(m,'ping')=='silver.wav' and sound(g,'library.ping')=='silver.wav')
provider('silver').priority=0
assert(provider('silver').priority==999)
change('priority','copper',999)
assert(plan().reason=='resource_conflict' and title()=='Base 3')
change('priority','copper',0)
change('choose',ping,'copper')
assert(plan().choice=='copper' and plan().source=='copper' and title()=='Silver 3')
assert(sound(m,'ping')=='copper.wav' and reads.other==other)
local n=reads.copper
change('choose',french,'legacy')
assert(title()=='Ancien 3' and title('es')=='Base 3' and reads.copper==n)
change('choose','library/translations/en/title','legacy')
assert(title('en')=='Legacy 3')
change('choose','library/translations/en/title',nil)
assert(title('en')=='Base 3')
change('choose',french,'library')
assert(title()=='Base 3')
change('choose',french,nil)
assert(title()=='Silver 3')
-- A failed save must leave the selected source and live bindings untouched.
fail_write=true
reject('disable','copper')
reject('reset')
fail_write=false
assert(provider('copper').enabled and plan().source=='copper' and reads.copper==n)
assert(sound(g,'library.ping')=='copper.wav')
-- A stale pin is dormant, then works again when its provider returns.
change('disable','copper')
assert(not provider('copper').enabled and plan().source=='silver')
reject('choose',ping,'copper')
change('enable','copper')
assert(plan().source=='copper')
assert(aw.unregister('copper') and plan().source=='silver')
add('copper','Copper')
assert(plan().source=='copper')
-- A manual replacement remains owned by the client across pack changes.
assert(g:registerSound('library.ping','manual.wav'))
change('choose',ping,'library')
assert(sound(m,'ping')=='base.wav' and sound(g,'library.ping')=='manual.wav')
change('choose',ping,nil)
assert(sound(m,'ping')=='silver.wav' and sound(g,'library.ping')=='manual.wav')
assert(reads.other==other and g:releaseResources('library'))
assert(sound(g,'library.ping')=='manual.wav' and not sound(g,'library.other'))
change('choose',ping,'copper')
change('disable','legacy')
load_site(nil)
defaults()
assert(aw.audioStatus().bindings==0)
reject('reset')
load_site(second)
defaults()
assert(not next(second))
change('disable','silver')
assert(plan().source=='copper')
load_site(nil)
load_site(first)
assert(plan().choice=='copper' and plan().source=='copper')
assert(not provider('legacy').enabled and provider('silver').priority==999 and title()=='Silver 3')
change('reset')
defaults()
assert(title()=='Base 3')
load_site(nil)
load_site(second)
assert(not provider('silver').enabled)
load_site(nil)
load_site(first)
defaults()
load_site(nil)
-- Resolve preview fallbacks after the parent language's own election.
load_site({})
aw.register('regional',{version='1.0.0',resources={translations={
    en={hello='Hello'},fr={hello='Bonjour'}},
    images={badge='badge.png'},animations={wave={image='badge',duration=1200}}}})
local function extension(id,frame,word)
    aw.register(id,{version='1.0.0',requires={regional='*'},resource_packs={regional={
        animations={wave={frames={frame}}},translations={['fr-ca']={hello=word}}}}})
end
extension('blue',1,'Allo')
extension('green',1,'Salut')
local path='regional/translations/fr-ca/hello'
local wave='regional/animations/wave'
local function selected() return registry.pack_index().slots[wave].source end
local function sample()
    local preview=assert(runtime.preview_pack(path,'regional'))
    assert(preview.text=='Bonjour')
end
sample()
change('choose',path,'blue')
assert(aw.mod('regional'):t('hello',nil,'fr-CA')=='Allo')
sample()
change('choose',path,'regional')
assert(aw.mod('regional'):t('hello',nil,'fr-CA')=='Bonjour')
sample()
change('choose',wave,'blue')
assert(selected()=='blue')
aw.unregister('blue')
extension('blue',2,'Allo')
assert(selected()=='green' and registry.pack_index().prefs.choices[wave]=='blue')
aw.unregister('blue')
extension('blue',1,'Allo')
assert(selected()=='blue')
load_site(nil)
-- An unknown save format must survive even an attempted reset.
local path='anvilweave.packs/preferences'
local future={[path]={value={version=2}}}
load_site(future)
defaults()
assert(aw.resourceStatus().preference_error)
reject('reset')
reject('disable','silver')
assert(future[path].value.version==2)
load_site(nil)
io.open=open
print('PASS pack manager: priorities, pins, translations, live changes, site isolation and failed writes')
