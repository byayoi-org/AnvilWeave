-- Portable QA only. Start at a paused fortress with both demo packages.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(df.global.init.media.flag.SOUND_OFF)
local aw=reqscript('anvilweave')
local demo,guest='anvilweave_demo','aw_pack_guest'
local copper,silver='aw_pack_copper','aw_pack_silver'
local m=aw.mod(demo)
local function add(id,patch)
    aw.register(id,{version='1.0.0',requires={[demo]='^1.40.0'},
        resource_packs=patch and {[demo]=patch}})
end
local function check_bound()
    assert(#aw.resourceStatus(guest).bindings==3)
    local anim=assert(aw.animationStatus(guest)[1])
    assert(anim.draws>0 and not anim.last_error and anim.fallbacks==0)
    return anim
end
local function assert_empty()
    assert(#aw.resourceStatus().bindings==0 and #aw.animationStatus()==0)
    assert(#aw.assetStatus().entries==0 and aw.audioStatus().bytes==0)
end
if phase=='luna' then
    assert_empty()
    local s=aw.resourceStatus('luna_chimes')
    assert(aw.check('luna_chimes') and #s.entries==2 and #s.issues==0)
    assert(m:t('target',nil,'es-mx')=='Objetivo de existencias')
    assert(m:t('target',nil,'fr')=='Objectif de stock')
    dfhack.run_command('anvilweave-demo pack')
    local audio=aw.audioStatus(demo)
    assert(audio.backend=='absent' and audio.entries[1].path=='sounds/luna.wav')
    assert(audio.entries[1].duration==751 and audio.entries[1].last_error=='absent')
    assert(#aw.resourceStatus('luna_chimes').bindings==2)
    assert(aw.assetStatus(demo).entries[1].state=='ready')
elseif phase=='lunaend' then
    local r=aw.animationStatus(demo)[1]
    assert(r.duration==3600 and r.draws>0 and r.fallbacks==0)
    dfhack.run_command('anvilweave-demo pack off')
    assert_empty()
    print('PASS Luna Chimes: standalone SDK ZIP, alternate WAV, 3600 ms, Spanish and French, standard edition')
elseif phase=='start' then
    assert(aw.RESOURCE_API==1 and aw.check(demo,'^1.40.0'))
    assert_empty()
    dfhack.run_command('anvilweave-demo pack')
    add(guest)
    local g=aw.mod(guest)
    assert(g:t('target',nil,'fr-ca',demo)=='Objectif de stock')
    assert(g:useResources(demo).ready==3)
    assert(g:playAnimation(demo..'.wave',{x=24,y=15}))
    assert(aw.assetStatus(demo).entries[1].refs==2 and aw.audioStatus(demo).entries[1].refs==2)
    assert(#aw.resourceStatus(demo).bindings==6)
    assert(aw.audioStatus().active==0)
elseif phase=='share' then
    assert(check_bound().duration==2400 and aw.animationStatus(demo)[1].draws>0)
    dfhack.run_command('anvilweave-demo pack off')
    assert(#aw.animationStatus()==1 and aw.assetStatus(guest).entries[1].refs==1)
    assert(aw.audioStatus(guest).entries[1].refs==1 and #aw.resourceStatus().bindings==3)
    print('PASS packs sharing: two clients, one atlas, one PCM sample, independent release and French lookup')
    local g=aw.mod(guest)
    add(copper,{images={badge='art/absent.png'},sounds={notice='sounds/absent.wav'},
        animations={wave={duration=1200}}})
    local r=g:useResources(demo)
    assert(r.ready==3 and r.fallbacks==2 and r.failed==0)
    assert(g:playAnimation(demo..'.wave'))
    local issues=aw.diagnostics(copper).issues
    local n=0
    for _,i in ipairs(issues) do if i.code=='resource_binding' then n=n+1 end end
    assert(n==2)
    print('PASS packs fallback: missing PNG and WAV, both originals ready and two scoped findings')
elseif phase=='conflict' then
    assert(check_bound().duration==1200)
    add(silver,{animations={wave={duration=1800}}})
    local status=aw.resourceStatus(silver)
    assert(#status.issues==1 and status.issues[1].code=='resource_conflict')
    assert(status.entries[1].source==demo and check_bound().duration==1200)
    local g=aw.mod(guest)
    local r=g:useResources(demo)
    assert(r.ready==3 and r.fallbacks==3)
    assert(g:playAnimation(demo..'.wave'))
    print('PASS packs conflict: new declaration leaves running animation intact, rebind selects original')
elseif phase=='finish' then
    assert(check_bound().duration==2400)
    assert(aw.unregister(silver) and aw.unregister(copper))
    assert(aw.mod(guest):releaseResources(demo))
    assert(aw.unregister(guest))
    assert_empty()
    print('PASS packs cleanup: no attached media, tracks or pack bindings')
elseif phase=='soak' then
    add(guest)
    local g=aw.mod(guest)
    assert(g:useResources(demo).ready==3)
    assert(g:playAnimation(demo..'.wave',{x=42,y=18,clock='ticks',duration=480,fade_in=80,fade_out=80}))
    assert(aw.audioStatus().samples==1 and aw.audioStatus().bindings==3)
    assert(aw.assetStatus().cache.tiles==32)
elseif phase=='soakend' then
    local a=check_bound()
    assert(a.cycle==25 and a.elapsed==0 and aw.assetStatus().cache.tiles==32)
    assert(aw.audioStatus().samples==1 and aw.audioStatus().bindings==3)
    assert(aw.mod(guest):releaseResources(demo) and aw.unregister(guest))
    assert(#aw.resourceStatus().bindings==0 and #aw.animationStatus()==0)
    print(('PASS packs soak: cycles=%d draws=%d fallbacks=%d shared PCM bindings=3'):format(
        a.cycle,a.draws,a.fallbacks))
elseif phase=='retired' then
    local c=aw.assetStatus().cache
    assert_empty()
    assert(c.tiles==0 and c.release_errors==0)
    print('PASS packs retirement: active tiles and release errors zero')
else error('Unknown phase') end
