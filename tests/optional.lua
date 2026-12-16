-- Standalone consumer tests. Do not require an installed library.
local provider, loads = nil, 0
local env = setmetatable({dfhack_flags={module=true}, reqscript=function(name)
    loads = loads + 1
    assert(name=='anvilweave')
    if provider==nil then error('missing library') end
    return provider
end}, {__index=_G})
assert(loadfile('examples/optional/adapter.lua','t',env))()
assert(loads==0, 'adapter loaded the library during discovery')
local connect = env.connect
local function unavailable(reason, mode)
    local client, why = connect('my_mod',mode)
    assert(client==nil and type(why)=='string' and why:find(reason,1,true), tostring(why))
end

-- A failed probe never permanently disables the integration.
unavailable('missing library')
local registrations, opens = 0, 0
local function register() registrations = registrations+1 end
local loaded = false
local first, second = {id='my_mod'}, {id='my_mod'}
local function oldMod(id, api)
    opens = opens+1
    assert(id=='my_mod' and api==1)
    assert(loaded,'no fortress')
    return first
end
provider = {VERSION='0.5.0', API=1, mod=oldMod, register=register}
unavailable('1.x','base')
provider.VERSION = '1.0.0'
unavailable('cooperation')
assert(opens==0)
unavailable('no fortress','base')
loaded = true
assert(connect('my_mod','base')==first)
assert(opens==2)
provider = {VERSION='1.1.0', API=1, COOP_API=1, mod=oldMod, register=register}
provider.tryMod = function() return nil,'blocked dependency' end
unavailable('blocked dependency')
unavailable('blocked dependency','base')
assert(opens==2, 'adapter bypassed the blocked client')
provider.tryMod = function() error('module failed') end
unavailable('module failed')
provider.tryMod = function() return {id='other'} end
unavailable('client unavailable')
provider.tryMod = function(id, api)
    assert(id=='my_mod' and api==1)
    return second
end
assert(connect('my_mod')==second and connect('my_mod','base')==second)
unavailable('unknown adapter mode','invalid')
provider.COOP_API = 2
unavailable('cooperation')
assert(connect('my_mod','base')==second)
provider.API = 2
unavailable('1.x','base')
provider = nil
unavailable('missing library')
assert(registrations==0 and opens==2)

-- Exercise the real 1.1 library across title, dependency changes and a
-- second site. A failed connection must not cache the failure or old client.
local site, modules = nil, {}
local function in_site() return site~=nil end
SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
dfhack = {
    onStateChange={}, isMapLoaded=in_site, isSiteLoaded=in_site,
    world={isFortressMode=in_site}, printerr=function() end,
    persistent={
        getSiteData=function(k, fallback) return site[k] or fallback end,
        saveSiteData=function(k,v) site[k]=v end,
    },
}
function reqscript(name)
    if not modules[name] then
        local target = setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',target))()
        modules[name] = target
    end
    return modules[name]
end
provider = reqscript('anvilweave')
unavailable('load a fortress')
site = {}
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local unregistered = assert(connect('my_mod'))
assert(not provider.check('my_mod') and not pcall(unregistered.importConfig,unregistered,{}))
local declaration = {version='1.2.0',config={sound={default=true}}}
provider.register('my_mod',declaration)
local client = assert(connect('my_mod'))
local imported, values = client:importConfig{sound=false}
assert(imported and values.sound==false)
provider.register('conflict',{version='1.0.0',conflicts={my_mod='*'}})
unavailable('conflict')
assert(not pcall(client.importConfig,client,{sound=true}))
assert(provider.unregister('conflict'))
local replacement = assert(connect('my_mod'))
imported, values = replacement:importConfig{sound=true}
assert(not imported and values.sound==false and replacement~=client)
site = nil
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
unavailable('load a fortress')
site = {}
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local other = assert(connect('my_mod'))
assert(replacement~=other and other:importConfig{sound=true} and other:config('sound'))
assert(not pcall(replacement.importConfig,replacement,{sound=false}))
print('AnvilWeave optional adapter tests passed')
