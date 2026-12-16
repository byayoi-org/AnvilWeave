-- Disposable, paused portable QA only. Both copies are configured SOUND:NO.
-- Native tests always substitute digital silence before opening XAudio2.
local guard,phase=...
local root=dfhack.getDFPath():gsub('\\','/'):gsub('/+$','')
assert(guard=='test-copy' and dfhack.isSiteLoaded() and df.global.pause_state)
assert(root==dfhack.filesystem.getBaseDir():gsub('\\','/'):gsub('/+$',''))
assert(dfhack.getSavePath():gsub('\\','/'):find(root..'/save/QA_',1,true)==1)
assert(df.global.init.media.flag.SOUND_OFF,'expected a muted QA copy')
local aw=reqscript('anvilweave')
local host=reqscript('internal/anvilweave/host-audio')
local m,a=aw.mod('anvilweave_demo'),aw.mod('aw_audio_qa')
local function report() return aw.audioStatus() end
local function row(client) return assert(aw.audioStatus(client.id).entries[1]) end
local function clean()
    dfhack.run_command('anvilweave-demo sound off')
    a:clear()
    assert(report().bytes==0 and report().active==0 and report().bindings==0)
end
local function bind()
    local f=assert(load([[
        return function(a)
            assert(a:registerSound('chime','sounds/chime.wav',{bus='sfx',cooldown=0}))
        end]],'@'..assert(dfhack.findScript('anvilweave-demo'))))()
    f(a)
end

local function restore(t)
    if t then host.gain,host.play=t.gain,t.play end
    host.audio_test=nil
end
local function silent()
    assert(not host.audio_test and report().backend=='ready')
    local t={gain=host.gain,play=host.play,native=0}
    host.audio_test=t
    host.play=function(slot,sample,level)
        assert(level>0 and level<=1)
        local copy={rate=sample.rate,channels=sample.channels,pcm=string.rep('\0',#sample.pcm)}
        local ok,err=t.play(slot,copy,level)
        if ok then t.native=t.native+1 end
        return ok,err
    end
    host.gain=function(bus) return bus=='ui' and 0.25 or 0.5 end
    return t
end

if phase=='standard' then
    assert(report().backend=='absent' and not aw.probe{profile='audio-v1'}.ok)
    dfhack.run_command('anvilweave-demo sound')
    assert(row(m).last_error=='absent' and row(m).plays==0)
    bind()
    assert(report().samples==1 and report().active==0)
    clean()
    print('PASS audio standard: native component absent, WAV registration and graceful refusal')
elseif phase=='mute' then
    assert(aw.AUDIO_API==1 and aw.probe{profile='audio-v1'}.ok and report().backend=='ready')
    dfhack.run_command('anvilweave-demo sound')
    assert(row(m).last_error=='muted' and row(m).plays==0)
    bind()
    assert(report().samples==1 and report().bytes==22050 and report().bindings==2)
    assert(row(m).refs==2 and row(a).refs==2)
    assert(select(2,a:playSound('chime'))=='muted' and report().active==0)
    print('PASS audio mute: two clients share 22050 bytes, zero voices, game settings unchanged')
elseif phase=='start' then
    local t=silent()
    local ok,err=pcall(function()
        assert(a:playSound('chime'))
        assert(m:playSound('chime'))
        assert(report().active==2 and host.active(1) and host.active(2))
        assert(row(a).gain==0.5 and math.abs(row(m).gain-0.1125)<0.0001)
        assert(select(2,m:playSound('chime'))=='playing')
        assert(m:setSoundVolume(0.5)==0.5 and row(a).gain==0.5)
        assert(math.abs(row(m).gain-0.05625)<0.0001)
        assert(m:stopSound('chime') and report().active==1 and host.active(1))
        assert(select(2,m:playSound('chime'))=='cooldown')
        assert(not m:registerSound('chime','sounds/missing.wav'))
        assert(row(m).reload_error=='missing' and row(m).duration==500)
        assert(a:playSound('chime')==false)
        assert(t.native==2)
    end)
    if not ok then restore(t) clean() error(err) end
    print('PASS audio device: XAudio2 silent playback, two live voices, gain, per-owner stop, cooldown and reload')
elseif phase=='complete' then
    local t=assert(host.audio_test)
    restore(t)
    assert(not host.active(1) and report().active==0 and row(a).last_error=='playing')
    assert(row(a).state=='idle' and row(a).plays==1)
    clean()
    print('PASS audio completion: native queue drained, all client bindings and PCM reclaimed')
elseif phase=='soak' then
    assert(report().active==0 and report().bindings==0)
    dfhack.run_command('anvilweave-demo sound pause')
    bind()
    local t=silent()
    t.started=df.global.world.frame_counter
    t.rounds=0
    t.before=report()
    a:every('pulse',600,'ticks',function()
        local ok,why=a:playSound('chime')
        if not ok then t.failure=why end
        t.rounds=t.rounds+1
    end)
elseif phase=='soakend' then
    local t=assert(host.audio_test)
    restore(t)
    local r=report()
    local rounds=t.rounds
    local pauses=row(m).plays
    assert(df.global.world.frame_counter-t.started==12000)
    assert(not t.failure and rounds>=19 and rounds<=20 and row(a).plays==rounds)
    assert(pauses>=1 and t.native==rounds+pauses)
    assert(r.samples==1 and r.bindings==2 and r.bytes==22050)
    assert(not row(a).last_error and not row(m).last_error)
    assert(df.global.init.media.flag.SOUND_OFF)
    print(('PASS audio soak: timers=%d pause_events=%d native_starts=%d shared_samples=%d bytes=%d')
        :format(rounds,pauses,t.native,r.samples,r.bytes))
    clean()
    print('PASS audio cleanup: no voices, bindings or cached PCM')
elseif phase=='abort' then
    restore(host.audio_test)
    clean()
else error('unknown audio test phase') end
