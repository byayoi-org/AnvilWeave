-- Exercise the public API with a controlled clock, game settings and driver.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded,ms,backend=true,0,'verified'
local pending,voices,modules={},{},{}
local incoming,opens,reads,closes,fail,schedule_fail=0,0,0,0
local function ready() return loaded end
local media={flag={SOUND_OFF=false},volume_master=255,volume_sfx_fort=204,volume_ui_fort=102}
df={global={world={frame_counter=0},init={media=media}}}
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    getDFHackVersion=function() return '53.17-r2' end,getDFVersion=function() return '53.17' end,
    getOSType=function() return 'windows' end,getTickCount=function() return ms end,
    persistent={getSiteData=function(_,fallback) return fallback end},printerr=print,
    timeout=function(n,unit,fn)
        assert(n==3 and unit=='frames')
        if schedule_fail then return end
        assert(not next(pending),'duplicate audio timers')
        pending[fn]=true
        return fn
    end,timeout_active=function(fn) pending[fn]=nil end}
local function advance(dt)
    ms=(ms+dt)&0xffffffff
    local queue=pending
    pending={}
    for fn in pairs(queue) do fn() end
end
local native={}
function native.play(i,pcm,rate,channels,volume)
    assert(i>=1 and i<=8 and not voices[i] and rate and channels and #pcm>0)
    if fail=='throw' then error('backend failure') end
    if fail then return false,fail end
    voices[i]={gain=volume,active=true}
    incoming=incoming+1
    return true
end
function native.active(i) return voices[i].active end
function native.volume(i,v) voices[i].gain=v return true end
function native.stop(i) voices[i]=nil return true end
function native.close() assert(not next(voices)) closes=closes+1 end
local fake={loadlib=function(path,name)
    assert(path=='fixed/audio-v1/aw-audio.dll' and name=='luaopen_anvilweave_audio')
    opens=opens+1
    return function() return native end
end}
modules['internal/anvilweave/components']={
    status=function(key) return key=='audio-v1' and backend or 'absent' end,
    audio_path=function() return 'fixed/audio-v1/aw-audio.dll' end}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        if name=='internal/anvilweave/host-audio' then env.package=fake end
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local hosts=reqscript('internal/anvilweave/hosts')
local newer={df='53.18',df_raw='53.18',platform='windows'}
assert(hosts.accepts('audio-v1',newer,'53.18-r1'))
assert(not hosts.accepts('audio-v1',newer,'53.18-r2'))
assert(not hosts.accepts('audio-v1',newer,'53.17-r2'))
local open=io.open
local file=assert(open('examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav','rb'))
local chime=file:read('a')
file:close()
local function chunk(tag,b) return tag..string.pack('<I4',#b)..b..(#b%2==1 and '\0' or '') end
local function wave(body) return 'RIFF'..string.pack('<I4',#body+4)..'WAVE'..body end
local function fmt(rate,channels,bits)
    return chunk('fmt ',string.pack('<I2I2I4I4I2I2',1,channels,rate,rate*channels*2,channels*2,bits))
end
local one=fmt(8000,1,16)
local pcm=chunk('data','\0\1\0\2')
local files={a=chime,b=chime,short=chime:sub(1,-2),empty='',bad='RIFF',
    long=wave(one..chunk('data',string.rep('\0',80002))),huge=string.rep('0',1048577),
    odd=wave(one..chunk('data','1')),wrong=wave(fmt(48000,1,8)..pcm),
    unsupported=wave(fmt(96000,1,16)..pcm),duplicate=wave(one..pcm..pcm),
    mono=wave(one..pcm),stereo=wave(fmt(48000,2,16)..pcm),
    reordered=wave(pcm..one),metadata=wave(chunk('JUNK','abc')..one..pcm),
    broken=wave(one..pcm..'data'..string.pack('<I4',4294967295))}
io.open=function(path,mode)
    local name=path:match('^tests/sounds/(%w+).wav$')
    if not name then return open(path,mode) end
    reads=reads+1
    local b=files[name]
    if b then return {read=function(_,n) return b:sub(1,n) end,close=function() end} end
end
assert(aw.AUDIO_API==1 and aw.audioStatus().backend=='ready' and opens==0)
aw.register('alpha',{version='1.0.0'})
local a,b,c=aw.mod('alpha'),aw.mod('beta'),aw.mod('gamma')
local function reg(owner,key,clip,opts)
    return owner:registerSound(key,'sounds/'..clip..'.wav',opts)
end
local function deny(owner,key,expected)
    local ok,reason=owner:playSound(key)
    assert(not ok and reason==expected,tostring(reason)..' expected '..expected)
end
local function entry(id) return assert(aw.audioStatus(id).entries[1]) end
for _,path in ipairs{'C:/a.wav','/a.wav','../a.wav','a/../../a.wav','a\\..\\b.wav','con.wav',
        'x\0.wav','a/b.mp3','a//b.wav','x:bad.wav','a./a.wav'} do
    assert(not pcall(a.registerSound,a,'cue',path))
end
for _,opt in ipairs{{volume=0/0},{bus='bad'},{cooldown=0.2},{volume=2},{other=1}} do
    assert(not pcall(a.registerSound,a,'cue','sounds/a.wav',opt))
end
assert(reads==0 and not pcall(a.setSoundVolume,a,-1))
for clip,why in pairs{missing='missing',empty='invalid_wav',short='invalid_wav',bad='invalid_wav',
        reordered='invalid_wav',long='too_long',huge='too_large',odd='invalid_wav',wrong='unsupported_format',
        unsupported='unsupported_format',duplicate='invalid_wav',broken='invalid_wav'} do
    local ok,reason=reg(a,'cue',clip)
    assert(not ok and reason==why,clip..' '..tostring(reason))
end
assert(aw.audioStatus().bindings==0)
assert(reg(c,'one','mono') and reg(c,'same','metadata') and reg(c,'stereo','stereo'))
assert(aw.audioStatus().samples==2 and aw.audioStatus().bytes==8 and entry(c.id).refs==2)
c:clear()
local helper=assert(load("return function(m) return m:registerSound('ping','sounds/a.wav',{volume=0.5,bus='ui'}) end",'@other/helper.lua'))()
assert(helper(a))
assert(b:registerSound('ping','sounds\\b.wav'))
assert(entry(a.id).duration==500 and entry(a.id).refs==2 and aw.audioStatus().samples==1)
entry(a.id).plays=51
assert(entry(a.id).plays==0 and entry(a.id).pcm==nil)
local calls=reads
backend='absent'
deny(a,'ping','absent')
backend='verified'
media.flag.SOUND_OFF=true
deny(a,'ping','muted')
media.flag.SOUND_OFF=false
media.volume_master=nil
deny(a,'ping','settings_unavailable')
media.volume_master=255
schedule_fail=true
deny(a,'ping','timer_failed')
schedule_fail=false
assert(opens==0)
assert(a:playSound('ping',{volume=0.5}) and b:playSound('ping'))
assert(opens==1 and reads==calls and voices[1].gain==0.1 and voices[2].gain==0.8)
deny(a,'ping','playing')
assert(a:setSoundVolume(0.5)==0.5 and voices[1].gain==0.05 and voices[2].gain==0.8)
assert(not reg(a,'ping','missing') and entry(a.id).reload_error=='missing' and voices[1])
media.volume_ui_fort=255
advance(10)
assert(voices[1].gain==0.125)
assert(a:stopSound('ping') and not a:stopSound('ping') and voices[2])
deny(a,'ping','cooldown')
assert(a:removeSound('ping') and entry(b.id).refs==1 and voices[2])
voices[2].active=false
advance(200)
assert(aw.audioStatus().active==0 and not next(pending) and closes==0)
assert(b:playSound('ping'))
media.flag.SOUND_OFF=true
advance(1)
assert(not next(voices) and not next(pending))
media.flag.SOUND_OFF=false
advance(1100)
fail='throw'
deny(b,'ping','play_failed')
fail='no_device'
deny(b,'ping','no_device')
fail=nil
assert(not next(pending))
assert(b:playSound('ping'))
schedule_fail=true
advance(10)
assert(not next(voices) and entry(b.id).last_error=='timer_failed')
schedule_fail=false
advance(1000)
assert(b:playSound('ping'))
advance(3000)
assert(not next(voices) and entry(b.id).last_error=='timeout')
b:clear()
a:clear()
-- Resource limits and cooldown across the millisecond counter rollover.
ms=0xfffffff0
assert(reg(a,'test','a') and a:playSound('test') and a:stopSound('test'))
advance(120)
deny(a,'test','cooldown')
advance(60)
assert(a:playSound('test'))
a:clear()
advance(1001)
for _,owner in ipairs{a,b,c} do
    for i=1,4 do assert(reg(owner,'s'..i,'a',{cooldown=0})) end
end
for i=1,3 do assert(a:playSound('s'..i) and b:playSound('s'..i)) end
deny(a,'s4','busy')
assert(c:playSound('s1') and c:playSound('s2'))
deny(c,'s3','busy')
assert(aw.audioStatus().active==8)
a:clear()
assert(aw.audioStatus().active==5 and c:playSound('s3'))
b:clear()
c:clear()
advance(1001)
for _,owner in ipairs{a,b,c} do
    assert(reg(owner,'repeat','a',{cooldown=0}))
    for j=1,(owner==c and 4 or 6) do assert(owner:playSound('repeat') and owner:stopSound('repeat')) end
    deny(owner,'repeat','rate_limit')
end
advance(1000)
a:on('map.paused','bell',function() assert(a:playSound('repeat')) end)
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(aw.audioStatus().active==1)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not next(pending) and not next(voices) and aw.audioStatus().samples==0)
assert(not pcall(a.playSound,a,'repeat'))
loaded=true
assert(closes>0)
local d=aw.mod('delta')
for i=1,32 do assert(reg(d,'t'..i,'a')) end
assert(select(2,reg(d,'t33','a'))=='binding_limit')
assert(reg(d,'t1','a'))
d:clear()
assert(aw.audioStatus().bytes==0 and aw.audioStatus().bindings==0)
-- Fill exactly 8 MiB. A replacement can reclaim a unique sample, but must
-- leave both bindings and any active voice intact while the sample is shared.
local function big(i,n)
    files.big=wave(fmt(48000,2,16)..chunk('data',string.rep(string.char(i),n)))
end
for i=1,8 do
    big(i,960000)
    assert(reg(d,'b'..i,'big'))
end
big(9,708608)
assert(reg(d,'b9','big') and aw.audioStatus().bytes==8*1024*1024)
assert(reg(d,'shared','big') and aw.audioStatus().samples==9)
assert(d:playSound('b9'))
big(10,708608)
assert(select(2,reg(d,'new','big'))=='cache_limit')
assert(select(2,reg(d,'b9','big'))=='cache_limit')
local full=aw.audioStatus()
assert(full.active==1 and full.bindings==10 and full.samples==9 and full.bytes==8*1024*1024)
assert(d:removeSound('shared') and reg(d,'b9','big'))
full=aw.audioStatus()
assert(full.active==0 and full.bindings==9 and full.samples==9 and full.bytes==8*1024*1024)
d:clear()
assert(aw.audioStatus().bytes==0 and not next(pending))
-- Auditioning a pack may share PCM, never the caller's playback slot.
advance(1001)
aw.register('bells',{version='1.0.0',resources={sounds={ping='sounds/a.wav'}}})
aw.register('echo',{version='1.0.0',requires={bells='*'},
    resource_packs={bells={sounds={ping='sounds/b.wav'}}}})
local bells=aw.mod('bells')
assert(bells:useResources().ready==1 and bells:playSound('ping'))
local runtime=reqscript('internal/anvilweave/runtime')
local path='bells/sounds/ping'
assert(runtime.preview_pack(path,'bells'))
assert(aw.audioStatus().active==2 and aw.audioStatus().samples==1)
assert(runtime.preview_pack(path,'echo'))
assert(aw.audioStatus().active==2 and aw.audioStatus().bindings==2)
runtime.close_pack_preview()
assert(aw.audioStatus().active==1 and aw.audioStatus().bindings==1)
deny(bells,'ping','playing')
assert(bells:stopSound('ping'))
media.flag.SOUND_OFF=true
assert(select(2,runtime.preview_pack(path,'echo'))=='muted')
assert(aw.audioStatus().bindings==1 and aw.audioStatus().active==0)
bells:releaseResources()
assert(aw.audioStatus().bytes==0 and not next(pending) and not next(voices))
io.open=open
print('PASS AW audio: RIFF, PCM sharing, clocks, mute, limits, events, isolation and cleanup')
