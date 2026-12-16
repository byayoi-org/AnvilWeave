-- Public resource contracts, deterministic resolution and client isolation.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,modules,timers,reads,uploads=false,{},{},0,0
local function ready() return loaded end
df={global={world={frame_counter=0}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    getDFHackVersion=function() return '53.17-r2' end,getTickCount=function() return 0 end,
    printerr=function() end,persistent={getSiteData=function(_,v) return v end,saveSiteData=function() end},
    screen={inGraphicsMode=function() return true end,
        getWindowSize=function() return 80,30 end,paintTile=function() end},
    textures={createTileset=function(_,w,h,tw,th)
        uploads=uploads+1
        local handles={}
        for i=1,(w//tw)*(h//th) do handles[i]=uploads*100+i end
        return handles
    end,deleteHandle=function() end,getTexposByHandle=function(i) return i end},
    timeout=function(_,_,fn) timers[fn]=true return fn end,
    timeout_active=function(fn) timers[fn]=nil end}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local function declaration(id,s)
    local register=assert(load([[local aw,id,s=...
        if s then aw.register(id,s) else assert(aw.unregister(id)) end]],
        '@fixtures/'..id..'/main.lua'))
    register(aw,id,s)
end
local function get(path)
    local f=assert(io.open(path,'rb'))
    local b=f:read('a')
    f:close()
    return b
end
local wav=get('examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav')
local png=get('assets/logo.png')
local bytes={['library/logo.png']=png,['library/base.wav']=wav,['copper/cue.wav']=wav,
    ['copper/sheet.png']=png,['silver/cue.wav']=wav,['library/manual.wav']=wav}
local open=io.open
io.open=function(path,mode)
    local k=path:match('^fixtures/(.*)$')
    if not k then return open(path,mode) end
    reads=reads+1
    local b=bytes[k]
    if b then return {read=function(_,n) return b:sub(1,n) end,close=function() end} end
end
local function base()
    return {version='1.1.0',resources={
        images={badge={path='logo.png',tile_width=17,tile_height=17,tiles=4,fallback='03'}},
        sounds={ping={path='base.wav',volume=0.3}},
        animations={pulse={image='badge',duration=300,frames={1,4}}},
        translations={en={title='Hello {name}'}}}}
end
local function patch(data,version)
    return {version='1.0.0',requires={library=version or '^1.0.0'},resource_packs={library=data}}
end
local function copper()
    return patch{images={badge='sheet.png'},sounds={ping='cue.wav'},
        animations={pulse={duration=600}},translations={fr={title='Salut {name}'}}}
end
local function silver() return patch{sounds={ping='cue.wav'}} end
local definitions={library=base,copper=copper,silver=silver}
for _,order in ipairs{'library copper silver','library silver copper','silver copper library',
        'copper silver library','copper library silver','silver library copper'} do
    for id in order:gmatch('%w+') do declaration(id,definitions[id]()) end
    local report=aw.resourceStatus()
    assert(#report.entries==3 and #report.issues==1 and #report.bindings==0)
    local slot=report.entries[2]
    assert(slot.source=='library' and slot.reason=='resource_conflict')
    assert(table.concat(slot.candidates,',')=='copper,silver')
    slot.candidates[1]='stale'
    assert(aw.resourceStatus('copper').entries[2].candidates[1]=='copper')
    local d=aw.diagnostics('silver')
    assert(#d.issues==1 and d.issues[1].code=='resource_conflict' and d.issues[1].advice)
    assert(aw.check('silver') and aw.check('library'))
    for id in order:gmatch('%w+') do declaration(id) end
end
assert(reads==0 and uploads==0)
declaration('library',base())
declaration('silver',patch({sounds={ping='cue.wav'}},'>=2.0.0'))
assert(not aw.check('silver') and aw.resourceStatus().entries[2].source=='library')
local c=copper()
declaration('copper',c)
c.resource_packs.library.sounds.ping='bad.wav'
declaration('guest',{version='1.0.0',requires={library='^1.0.0'}})
loaded=true
local a,b=aw.mod('library'),aw.mod('guest')
assert(select(2,aw.mod('outsider'):useResources('library'))=='not_registered')
assert(select(2,a:useResources('guest'))=='not_required')
assert(not pcall(a.t,a,'title',nil,'en','guest'))
assert(a:t('title',{name='A'},'fr-ca')=='Salut A')
assert(b:t('title',{name='B'},'fr','library')=='Salut B')
assert(a:useResources().ready==3 and b:useResources('library').ready==3)
assert(aw.audioStatus().samples==1 and aw.audioStatus().bindings==2 and uploads==1)
assert(aw.audioStatus(a.id).entries[1].volume==0.3)
assert(a:playAnimation('pulse') and b:playAnimation('library.pulse',{x=5}))
assert(aw.animationStatus(a.id)[1].duration==600)
assert(aw.animationStatus(b.id)[1].image=='library.badge')
local r=aw.resourceStatus('copper')
assert(#r.bindings==6 and r.bindings[1].source=='copper')
r.bindings[1].source='changed'
assert(aw.resourceStatus('copper').bindings[1].source=='copper')
-- A manual track temporarily owns the key, not the preset. A preference
-- change still updates both presets. Only the affected client is blocked.
local function animation_binding(owner)
    for _,row in ipairs(aw.resourceStatus().bindings) do
        if row.owner==owner.id and row.kind=='animations' then return row end
    end
    error('missing animation binding')
end
local function occupied_warning()
    for _,issue in ipairs(aw.diagnostics('guest').issues) do
        if issue.code=='resource_binding' and issue.pack_path=='library/animations/pulse' then
            return issue.message:find('occupied',1,true)
        end
    end
end
assert(animation_binding(b).state=='ready' and b:playAnimation('library.pulse',{image='library.badge',duration=100}))
assert(animation_binding(b).reason=='occupied' and occupied_warning())
assert(animation_binding(a).state=='ready')
local busy=b:useResources('library')
assert(busy.ready==2 and busy.failed==1 and busy.entries[3].reason=='occupied')
assert(select(2,b:playAnimation('library.pulse'))=='occupied')
local runtime=reqscript('internal/anvilweave/runtime')
local ok,changes,failures=runtime.change_pack('choose','library/animations/pulse','library')
assert(ok and changes==2 and failures==1 and aw.animationStatus(b.id)[1].duration==100)
assert(b:stopAnimation('library.pulse'))
assert(animation_binding(b).state=='ready' and not occupied_warning())
assert(b:playAnimation('library.pulse') and aw.animationStatus(b.id)[1].duration==300)
assert(select(3,runtime.change_pack('choose','library/animations/pulse',nil))==0)
assert(b:playAnimation('library.pulse',{image='library.badge',duration=100,clock='ticks'}))
assert(occupied_warning())
df.global.world.frame_counter=100
reqscript('internal/anvilweave/render').draw()
assert(#aw.animationStatus(b.id)==0 and not occupied_warning())
assert(b:playAnimation('library.pulse') and aw.animationStatus(b.id)[1].duration==600)
assert(b:releaseResources('library') and not b:releaseResources('library'))
assert(#aw.animationStatus()==1 and aw.audioStatus().bindings==1)
assert(select(2,b:playAnimation('library.pulse'))=='not_registered')
-- Replacement files are opened relative to the add-on. A damaged overlay,
-- an incompatible preset or a conflict cannot discard unrelated resources.
bytes['copper/cue.wav']='damaged'
bytes['copper/sheet.png']=nil
local rep=a:useResources()
assert(rep.ready==3 and rep.fallbacks==2 and rep.failed==0)
assert(rep.entries[1].fallback=='missing' and rep.entries[2].fallback=='invalid_wav')
assert(aw.audioStatus().entries[1].path=='base.wav')
assert(#aw.resourceStatus('copper').bindings==3)
local warned=0
for _,f in ipairs(aw.diagnostics('copper').issues) do
    if f.code=='resource_binding' then warned=warned+1 end
end
assert(warned==2)
bytes['library/base.wav']=nil
local stale=a:useResources().entries[2]
assert(stale.retained and stale.reason=='missing' and aw.audioStatus().samples==1)
bytes['library/base.wav']=wav
declaration('copper',patch{animations={pulse={frames={5}}},sounds={ghost='x.wav'},
    translations={fr={title='Oops {wrong}'}}})
local s=aw.resourceStatus()
assert(#s.issues==3 and s.entries[3].reason=='resource_animation')
assert(a:t('title',{name='A'},'fr')=='Hello A')
assert(a:useResources().fallbacks==1 and a:playAnimation('pulse'))
assert(aw.animationStatus()[1].duration==300)
declaration('copper')
assert(a:registerSound('ping','manual.wav'))
assert(a:playAnimation('pulse',{image='badge',duration=100}))
local occupied=a:useResources()
assert(occupied.entries[2].reason=='occupied' and occupied.entries[3].reason=='occupied')
assert(occupied.ready==1 and occupied.failed==2 and animation_binding(a).state=='failed')
assert(a:releaseResources() and aw.audioStatus().bindings==1 and #aw.animationStatus()==1)
assert(a:removeSound('ping') and a:stopAnimation('pulse'))
local smaller=base()
smaller.resources.images.badge.tiles=1
smaller.resources.animations.pulse.frames={1}
declaration('library',smaller)
assert(a:useResources().entries[1].reason=='tile_count')
assert(a:playAnimation('pulse'))
assert(a:releaseResources())
for _,spec in ipairs{
    {version='1.0.0',resource_packs={library={sounds={x='a.wav'}}}},
    patch{sounds={ping='../escape.wav'}},patch{images={badge='C:/x.png'}},
    patch{animations={pulse={on_event=function() end}}},
    {version='1.0.0',resources={sounds={ping={path='x.wav',volume=2}}}},
    {version='1.0.0',resources={animations={jump={image='absent'}}}},
    {version='1.0.0',resources={images={x='x.png'},animations={a={image='x',frames={2}}}}},
} do
    assert(not pcall(declaration,'bad',spec) and not aw.check('bad'))
    declaration('bad')
end
declaration('library',base())
assert(b:useResources('library').ready==3 and b:playAnimation('library.pulse'))
declaration('library')
assert(not pcall(b.useResources,b,'library') and not aw.check('guest'))
assert(#aw.resourceStatus().bindings==0 and #aw.animationStatus()==0 and aw.audioStatus().bytes==0)
declaration('library',base())
a=aw.mod('library')
assert(a:useResources().ready==3)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#aw.resourceStatus().bindings==0 and not pcall(a.releaseResources,a))
io.open=open
print('PASS resource packs: six orders, dependencies, fallback, translations, collisions, sharing and cleanup')
