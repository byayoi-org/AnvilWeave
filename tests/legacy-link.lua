-- Exercise the independent SDK adapter with the actual unregistered fixtures.
-- Only the host, public AW calls and injected failures are simulated.
local root='tests/fixtures/legacy/'
local link='sdk/lab/legacy-link/scripts_modinstalled/legacy-link.lua'
local function path(name)
    return root..name..'/scripts_modinstalled/'..name..'.lua'
end
local function backend(name,globals)
    local env=setmetatable(globals or {},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/internal/anvilweave/'..name..'.lua','t',env))()
    return env
end
local hash,claims=backend('sha256'),dofile('tests/fixtures/claims.lua')
local signatures={}
for _,name in ipairs{'legacy-lamp','legacy-bell'} do
    local f=assert(io.open(path(name),'rb'))
    signatures[name]=hash.digest(f:read('a'))
    f:close()
end

local function fixture()
    local f={version='1.0.0',numeric_version=1000,loaded=true,session=1,
        host={df_raw='v0.53.17 win64 STEAM',dfhack='53.17-r2',platform='windows'},
        imports=0,changes=0,claims=0,reads=0,registrations=0}
    local pool=claims.new(function(key) assert(type(key)=='string') end,error)
    local tool={id='competing_tool'}
    function f.slots() return pool:snapshot() end
    function f.take() return pool:claim(tool,'compat.legacy_lamp',100) end
    function f.refused_group()
        local other={id='zzz'}
        assert(pool:claim(other,'second',0,function() return false,'veto' end))
        local held,owner,why=pool:claimMany(tool,{'compat.legacy_lamp','second'},100)
        assert(not held and owner=='zzz' and why:find('veto',1,true))
        assert(pool:release(other,'second'))
    end
    function f.yield() return pool:release(tool,'compat.legacy_lamp') end
    local function loaded() return f.loaded end
    local dfhack={onStateChange={},isSiteLoaded=loaded,world={isFortressMode=loaded}}
    function dfhack.getDFVersion() return f.host.df_raw end
    function dfhack.getDFHackVersion() return f.host.dfhack end
    function dfhack.getOSType() return f.host.platform end
    local policies=backend('host-policies',{reqscript=function(name)
        assert(name=='internal/anvilweave/components')
        return {status=function() end}
    end})
    local hosts=backend('hosts',{dfhack=dfhack,reqscript=function(name)
        assert(name=='internal/anvilweave/host-policies')
        return policies
    end})
    local function env()
        return setmetatable({dfhack_flags={module=true},dfhack=dfhack,qerror=error,
            SC_MAP_UNLOADED=3,SC_WORLD_UNLOADED=1,SC_PAUSED=7},{__index=_G})
    end
    local lamp,adapter=env(),env()
    local target=assert(loadfile(path('legacy-lamp'),'t',lamp))
    local function execute(flags,...)
        lamp.dfhack_flags=flags
        target(...)
    end
    function f.manual(enabled) execute({enable=true,enable_state=enabled}) end
    function f.manager(command) execute({},command) end
    function f.switch()
        f.loaded=false
        local unload=dfhack.onStateChange[lamp]
        if unload then unload(lamp.SC_MAP_UNLOADED) end
        pool:clear_clients()
        f.session,f.loaded=f.session+1,true
    end
    local api={}
    function api.isEnabled()
        f.reads=f.reads+1
        if f.fault=='bad_state' then return 'yes' end
        if f.fault=='lost_read' and f.changes>0 then error('readback failed') end
        return lamp.isEnabled()
    end
    function api.getManager() return lamp.getManager() end
    f.lamp,f.api=lamp,api
    local function unexpected(name)
        f.unexpected=name
        error('unexpected script '..tostring(name))
    end
    function dfhack.enable_script(name,value)
        if name~='legacy-lamp' or type(value)~='boolean' then unexpected(name) end
        f.changes=f.changes+1
        f.reads_before_change=f.reads
        if f.fault=='no_effect' then return end
        if f.fault=='write_error' then error('change failed') end
        f.manual(value)
        if f.fault=='late_error' then error('change outcome unknown') end
    end
    local client={id='legacy_link'}
    function client:holder(key) return pool:holder(self,key) end
    function client:owns(key) return pool:owns(self,key) end
    function client:claim(key,priority,onLost)
        f.claims=f.claims+1
        local held,owner=pool:claim(self,key,priority,onLost)
        if f.after_claim then f.after_claim(f) end
        return held,owner
    end
    function client:release(key) return pool:release(self,key) end
    function client:after(key,delay,unit,callback)
        assert(delay>0 and unit=='frames')
        if f.fault=='timer' then error('unable to schedule timer') end
        f.deferred=callback
    end
    local aw={API=1,VERSION='1.48.0',SCRIPT_INFO_API=1,isFortressLoaded=loaded}
    function aw.register(id)
        if id~=client.id then unexpected(id) end
        f.registrations=f.registrations+1
        return true
    end
    function aw.check(id) return id==client.id end
    function aw.probe(rule)
        assert(rule.profile=='fortress-lua')
        local h=hosts.info()
        return {ok=hosts.accepts(rule.profile,h,h.dfhack),host=h}
    end
    function aw.lifecycle() return {session=f.session} end
    function aw.mod(id) assert(id==client.id);return client end
    function aw.scriptInfo(id,name)
        if not signatures[name] or id~=name:gsub('-','_') then unexpected(name) end
        if f.unavailable then return nil,f.unavailable end
        local info={id=id,name=name,version=f.version,numeric_version=f.numeric_version,
            sha256=signatures[name],scope='installed',state='external',world=f.loaded,
            legacy=false,other_source=false}
        for k,v in pairs(f.override or {}) do info[k]=v end
        return info
    end
    function adapter.reqscript(name)
        if name=='anvilweave' then return aw end
        if name~='legacy-lamp' then unexpected(name) end
        f.imports=f.imports+1
        if not lamp.isEnabled then execute({module=true}) end
        return api
    end
    assert(loadfile(link,'t',adapter))()
    assert(f.registrations==1 and f.imports==0 and f.changes==0 and not f.unexpected)
    function f.run(...)
        local row,reason=adapter.run(...)
        assert(not f.unexpected and f.registrations==1)
        if row==nil then assert(type(reason)=='string' and #reason>0)
        else assert(type(row)=='table') end
        return row,reason
    end
    function f.reject(action,confirmation)
        local before=f.changes
        local row=f.run('lamp',action,confirmation)
        assert(not row and f.changes==before,action)
    end
    return f
end

local f=fixture()
for _,action in ipairs{'inspect','status'} do
    local bell=assert(f.run('bell',action))
    assert(bell.id=='legacy_bell' and bell.name=='legacy-bell' and bell.control==false)
end
for _,action in ipairs{'enable','disable','restore'} do
    assert(not f.run('bell',action,'confirm'))
end
local info=assert(f.run('lamp','inspect'))
assert(info.id=='legacy_lamp' and info.name=='legacy-lamp' and info.sha256==signatures[info.name])
assert(f.imports==0 and f.changes==0 and f.claims==0)
print('PASS Legacy adapter registers only itself, inspection never imports either target, Bell remains command-only')

for _,patch in ipairs{
    {version='1.0.1'},{numeric_version=1001},{sha256=string.rep('1',64)},
    {scope='active'},{state='registered'},{legacy=true},{other_source=true},
    {name='another-script'},{id='other_package'},
} do
    f=fixture()
    f.override=patch
    f.reject('enable','confirm')
    assert(f.imports==0 and f.claims==0)
end
for _,code in ipairs{'shadowed','not_found','ambiguous'} do
    f=fixture()
    f.unavailable=code
    f.reject('enable','confirm')
    assert(f.imports==0)
end
f=fixture()
f.host.dfhack='53.17-r99'
f.reject('enable','confirm')
assert(f.imports==0)
f=fixture()
f.host.df_raw='v0.53.17 win64 EXPERIMENTAL'
f.reject('enable','confirm')
assert(f.imports==0 and f.claims==0)
f.host.df_raw='53.17'
f.host.dfhack='53.17-r1'
assert(f.run('lamp','status').enabled==false)
f=fixture()
f.loaded=false
f.reject('enable','confirm')
assert(f.imports==0)
print('PASS Legacy adapter denies unverified versions, builds, hashes, sources, host and inactive sessions')

for _,initial in ipairs{false,true} do
    f=fixture()
    if initial then f.manual(true) end
    local status=assert(f.run('lamp','status'))
    assert(status.enabled==initial and status.restorable==false and f.changes==0)
    local action=initial and 'disable' or 'enable'
    f.reject(action)
    f.reject(action,true)
    f.reject(action,'yes')
    local changed=assert(f.run('lamp',action,'confirm'))
    assert(changed.enabled~=initial and changed.restorable==true)
    assert(f.lamp.isEnabled()==not initial and f.changes==1 and f.reads>f.reads_before_change)
    assert(f.run('lamp',action,'confirm').restorable and f.changes==1)
    f.reject('restore')
    local restored=assert(f.run('lamp','restore','confirm'))
    assert(restored.enabled==initial and restored.restorable==false and f.lamp.isEnabled()==initial)
    assert(f.changes==2 and #f.slots()==0)
    f.reject('restore','confirm')
end
print('PASS Legacy adapter explicit enable and disable, readback and one-time restoration of either initial state')

f=fixture()
assert(f.take())
f.reject('enable','confirm')
assert(f.slots()[1].owner=='competing_tool' and f.claims==0)
f=fixture()
f.manager('external')
f.reject('enable','confirm')
assert(not f.lamp.isEnabled() and f.lamp.getManager()=='fixture_tool')
for _,interrupt in ipairs{
    function(t) t.override={sha256=string.rep('0',64)} end,
    function(t) t.unavailable='shadowed' end,
    function(t) t.manager('external') end,
    function(t) t.manual(false) end,
    function(t) t.switch();t.manual(true) end,
} do
    f=fixture()
    assert(f.run('lamp','enable','confirm'))
    interrupt(f)
    local before=f.lamp.isEnabled()
    f.reject('restore','confirm')
    assert(f.lamp.isEnabled()==before and #f.slots()==0)
end
print('PASS Legacy adapter respects competitors, manual changes, target drift and session boundaries')

-- A handoff can run callbacks between the first inspection and the write.
f=fixture()
f.after_claim=function(t) t.unavailable='shadowed' end
f.reject('enable','confirm')
assert(#f.slots()==0)
f=fixture()
f.after_claim=function(t) t.manager('external') end
f.reject('enable','confirm')
assert(#f.slots()==0)
f=fixture()
assert(f.run('lamp','enable','confirm'))
assert(f.take() and f.slots()[1].waiting==1)
assert(f.deferred)()
assert(f.slots()[1].waiting==0 and f.yield() and #f.slots()==0)
f.reject('restore','confirm')
assert(f.changes==1 and f.lamp.isEnabled())
print('PASS Legacy adapter rechecks after claim and withdraws its preempted request without a target write')

for _,failure in ipairs{'group','timer'} do
    f=fixture()
    assert(f.run('lamp','enable','confirm'))
    if failure=='group' then
        f.refused_group()
        assert(f.deferred)() -- withdrawal was scheduled before a later owner vetoed
    else
        f.fault='timer'
        local held,owner,why=f.take()
        assert(not held and owner=='legacy_link' and why:find('unable to schedule timer',1,true))
    end
    local slots=f.slots()
    assert(#slots==1 and slots[1].owner=='legacy_link' and slots[1].waiting==0)
    assert(f.run('lamp','status').restorable and f.changes==1 and f.lamp.isEnabled())
    assert(f.run('lamp','restore','confirm').enabled==false)
    assert(f.changes==2 and #f.slots()==0)
end
print('PASS Legacy adapter preserves the original switch and ownership on a grouped veto or timer failure')

f=fixture()
f.api.getManager=nil
f.reject('enable','confirm')
f=fixture()
f.fault='bad_state'
f.reject('enable','confirm')
for _,mode in ipairs{'no_effect','write_error','late_error','lost_read'} do
    f=fixture()
    f.fault=mode
    local row=f.run('lamp','enable','confirm')
    assert(not row and f.changes==1,mode)
    assert(f.reads>f.reads_before_change and #f.slots()==0)
    assert(f.lamp.isEnabled()==(mode=='late_error' or mode=='lost_read'))
end
print('PASS Legacy adapter rejects broken controls, missing effects and failed readback without automatic retries')
