--@ module=true
-- Client-local names, shared immutable PCM and one bounded playback service.
local host=reqscript('internal/anvilweave/host-audio')
local time=reqscript('internal/anvilweave/host-time')
local files=reqscript('internal/anvilweave/media-files')
local Mixer={}
Mixer.__index=Mixer
local VOICES,PER_CLIENT=8,3
local CACHE_BYTES,BINDINGS,PER_OWNER=8*1024*1024,256,32

function new(name)
    return setmetatable({name=name,owners={},formats={},voices={},starts={},bytes=0,
        samples=0,bindings=0,plays=0,rejected=0,reuses=0},Mixer)
end

-- Accept uncompressed, little-endian, 16-bit PCM only. Walk the RIFF chunks
-- instead of assuming the sample always begins at byte 45.
local function decode(b)
    if #b<44 or b:sub(1,4)~='RIFF' or b:sub(9,12)~='WAVE' or
            string.unpack('<I4',b,5)~=#b-8 then return nil,'invalid_wav' end
    local pos,rate,channels,pcm=13
    while pos<=#b do
        if pos+7>#b then return nil,'invalid_wav' end
        local kind,n,first=string.unpack('<c4I4',b,pos)
        pos=first+n+(n%2)
        if pos>#b+1 then return nil,'invalid_wav' end
        if kind=='fmt ' then
            if rate or n<16 then return nil,'invalid_wav' end
            local tag,ch,hz,per_sec,align,bits=string.unpack('<I2I2I4I4I2I2',b,first)
            if tag~=1 or bits~=16 or ch<1 or ch>2 or hz<8000 or hz>48000 then
                return nil,'unsupported_format'
            end
            if align~=ch*2 or per_sec~=hz*align then return nil,'invalid_wav' end
            rate,channels=hz,ch
        elseif kind=='data' then
            if pcm or not rate or n==0 or n%(channels*2)~=0 then return nil,'invalid_wav' end
            if n>rate*channels*10 then return nil,'too_long' end
            pcm=b:sub(first,first+n-1)
        end
    end
    if not pcm then return nil,'invalid_wav' end
    return {pcm=pcm,channels=channels,rate=rate,format=rate*4+channels,
        duration=math.ceil(#pcm*1000/(rate*channels*2)),refs=0}
end

local function gain(value)
    if value==nil then return 1 end
    assert(type(value)=='number' and value>=0 and value<=1,'expected volume from 0 to 1')
    return value
end

local function options(opts,declaring)
    if opts==nil then opts={} end
    assert(type(opts)=='table' and not getmetatable(opts),'expected plain sound options')
    for k in pairs(opts) do
        assert(k=='volume' or (declaring and (k=='bus' or k=='cooldown')),
            'unknown sound option '..tostring(k))
    end
    local bus=opts.bus
    if bus==nil then bus='sfx' end
    assert(bus=='ui' or bus=='sfx','expected ui or sfx')
    local delay=opts.cooldown
    if delay==nil then delay=150 end
    assert(type(delay)=='number' and math.tointeger(delay) and delay>=0 and delay<=60000,
        'expected sound cooldown in 0..60000 ms')
    return gain(opts.volume),bus,delay
end

function sound_options(opts)
    return options(opts,true)
end

function Mixer:binding(owner,key)
    local state=self.owners[owner]
    return state and state.entries[key]
end

local function owner_state(self,owner)
    local state=self.owners[owner]
    if not state then
        state={owner=owner,entries={},volume=1,starts={},count=0}
        self.owners[owner]=state
    end
    return state
end

local function release(self,s)
    s.refs=s.refs-1
    if s.refs~=0 then return end
    local group=self.formats[s.format]
    group[s.pcm]=nil
    if not next(group) then self.formats[s.format]=nil end
    self.samples,self.bytes=self.samples-1,self.bytes-#s.pcm
end

local function stop(self,r,why)
    if not r.slot then return false end
    if not host.stop(r.slot) then why='stop_failed' end
    self.voices[r.slot],r.slot,r.gain=nil,nil,nil
    if why then r.last_error=why end
    return true
end

local function cancel_idle(self)
    if next(self.voices) then return end
    if self.timer then time.cancel(self.timer) self.timer=nil end
    -- Reopening the device for each UI click can block the game for tens
    -- of milliseconds. Keep it warm only while a client owns a binding.
    if self.open and self.bindings==0 then host.close() self.open=nil end
end

local function sweep(self,now)
    for i,r in pairs(self.voices) do
        local playing=host.active(i)
        if not playing then
            stop(self,r,playing==nil and 'play_failed' or nil)
        elseif ((now-r.started)&0xffffffff)>r.sample.duration+2000 then
            stop(self,r,'timeout')
        else
            local v,why=host.gain(r.bus)
            local level=v and v*r.base*r.state.volume
            if not level or level==0 then stop(self,r,why or 'muted')
            elseif level~=r.gain then
                if host.volume(i,level) then r.gain=level else stop(self,r,'volume_failed') end
            end
        end
    end
end

-- Single one-shot timer, active only while playing. Schedule before handing
-- data to the native engine, so a failed host timer cannot strand a voice.
local function arm(self)
    if self.timer then return true end
    local ok,timer=pcall(time.after,3,'frames',function()
        self.timer=nil
        local ran=pcall(function() sweep(self,time.milliseconds()) end)
        if next(self.voices) and (not ran or not arm(self)) then
            for _,r in pairs(self.voices) do stop(self,r,'timer_failed') end
        end
        cancel_idle(self)
    end)
    if ok and timer then self.timer=timer return true end
    return false
end

function Mixer:register(owner,origin,key,path,opts)
    self.name(key)
    path=files.relative(path,'.wav')
    local volume,bus,cooldown=options(opts,true)
    local state=owner_state(self,owner)
    local old=state.entries[key]
    if not old and (state.count>=PER_OWNER or self.bindings>=BINDINGS) then return false,'binding_limit' end
    local function fail(why)
        if old then old.reload_error=why end
        return false,why
    end
    local bytes,why=files.read_file(origin,path,1048576,'invalid_wav')
    if not bytes then return fail(why) end
    local decoded,err=decode(bytes)
    if not decoded then return fail(err) end
    local group=self.formats[decoded.format]
    local sample=group and group[decoded.pcm]
    if sample then
        self.reuses=self.reuses+1
    else
        local reclaim=old and old.sample.refs==1 and #old.sample.pcm or 0
        if self.bytes+#decoded.pcm-reclaim>CACHE_BYTES then return fail('cache_limit') end
        sample=decoded
        group=group or {}
        self.formats[sample.format]=group
        group[sample.pcm]=sample
        self.samples,self.bytes=self.samples+1,self.bytes+#sample.pcm
    end
    sample.refs=sample.refs+1
    if old then
        stop(self,old)
        release(self,old.sample)
        cancel_idle(self)
    else
        state.count,self.bindings=state.count+1,self.bindings+1
    end
    state.entries[key]={key=key,path=path,volume=volume,bus=bus,cooldown=cooldown,
        state=state,sample=sample,plays=0,rejected=0,started=old and old.started}
    return true
end

local function trim(list,now)
    while list[1] and ((now-list[1])&0xffffffff)>=1000 do table.remove(list,1) end
end

function Mixer:play(owner,key,opts)
    self.name(key)
    local factor=options(opts,false)
    local state=self.owners[owner]
    local r=state and state.entries[key]
    if not r then return false,'not_registered' end
    local function reject(why)
        self.rejected,r.rejected,r.last_error=self.rejected+1,r.rejected+1,why
        cancel_idle(self)
        return false,why
    end
    local backend=host.status()
    if backend~='ready' then return reject(backend) end
    local now=time.milliseconds()
    sweep(self,now)
    if r.slot then return reject('playing') end
    if r.started and ((now-r.started)&0xffffffff)<r.cooldown then return reject('cooldown') end
    local v,why=host.gain(r.bus)
    if not v then return reject(why) end
    local base=factor*r.volume
    local level=v*base*state.volume
    if level==0 then return reject('muted') end
    local free,count=nil,0
    for i=1,VOICES do
        local other=self.voices[i]
        if not other then free=free or i
        elseif other.state==state then count=count+1 end
    end
    if not free or count>=PER_CLIENT then return reject('busy') end
    trim(self.starts,now)
    trim(state.starts,now)
    if #self.starts>=16 or #state.starts>=6 then return reject('rate_limit') end
    if not arm(self) then return reject('timer_failed') end
    local ok,reason=host.play(free,r.sample,level)
    self.open=true
    if not ok then
        if not next(self.voices) then host.close() self.open=nil end
        return reject(reason or 'play_failed')
    end
    r.slot,r.started,r.gain,r.base,r.last_error=free,now,level,base,nil
    self.voices[free]=r
    state.starts[#state.starts+1],self.starts[#self.starts+1]=now,now
    self.plays,r.plays=self.plays+1,r.plays+1
    return true
end

function Mixer:volume(owner,value)
    assert(value~=nil,'expected a volume')
    local v=gain(value)
    owner_state(self,owner).volume=v
    if next(self.voices) then sweep(self,time.milliseconds()) cancel_idle(self) end
    return v
end

function Mixer:stop(owner,key)
    self.name(key)
    local state=self.owners[owner]
    local r=state and state.entries[key]
    if not r or not stop(self,r) then return false end
    cancel_idle(self)
    return true
end

function Mixer:remove(owner,key)
    self.name(key)
    local state=self.owners[owner]
    local r=state and state.entries[key]
    if not r then return false end
    stop(self,r)
    release(self,r.sample)
    state.entries[key]=nil
    state.count,self.bindings=state.count-1,self.bindings-1
    cancel_idle(self)
    return true
end

function Mixer:clear(owner)
    local state=self.owners[owner]
    if not state then return end
    for key in pairs(state.entries) do self:remove(owner,key) end
    self.owners[owner]=nil
end

function Mixer:shutdown()
    for owner in pairs(self.owners) do self:clear(owner) end
    self.starts={}
    cancel_idle(self)
end

function Mixer:report(id)
    if id~=nil then self.name(id) end
    local rows={}
    local active=0
    for _ in pairs(self.voices) do active=active+1 end
    for owner,state in pairs(self.owners) do
        if not id or owner.id==id then
            for key,r in pairs(state.entries) do
                local s=r.sample
                rows[#rows+1]={owner=owner.id,key=key,path=r.path,bus=r.bus,volume=r.volume,
                    client_volume=state.volume,gain=r.gain or 0,cooldown=r.cooldown,
                    state=r.slot and 'playing' or 'idle',duration=s.duration,rate=s.rate,
                    channels=s.channels,refs=s.refs,plays=r.plays,rejected=r.rejected,
                    last_error=r.last_error,reload_error=r.reload_error}
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.owner~=b.owner then return a.owner<b.owner end
        return a.key<b.key
    end)
    return {entries=rows,backend=host.status(),active=active,samples=self.samples,bytes=self.bytes,
        bindings=self.bindings,reuses=self.reuses,plays=self.plays,rejected=self.rejected}
end
