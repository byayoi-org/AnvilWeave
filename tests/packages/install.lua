-- Run against files extracted from the actual ZIP, in a fresh process per install.
local root=assert(os.getenv('AW_TEST_COMPONENT_ROOT'))..'/'
local expected=assert(os.getenv('AW_TEST_COMPONENT_STATE'))
dfhack={findScript=function(name)
    assert(name=='anvilweave')
    return root..'anvilweave.lua'
end}
local modules={}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({},{__index=_G})
        assert(loadfile(root..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local profile='unit-renderer-v1'
local hosts=reqscript('internal/anvilweave/hosts')
local state=reqscript('internal/anvilweave/components').status(profile)
assert(state==expected,('expected %s, got %s'):format(expected,state))
local host={df='53.17',df_raw='53.17',platform='windows'}
assert(hosts.accepts(profile,host,'53.17-r2')==(expected=='verified'))
assert(hosts.accepts('fortress-lua',host,'53.17-r2'))
local audio=assert(os.getenv('AW_TEST_AUDIO_STATE'))
local components=reqscript('internal/anvilweave/components')
local sound=components.status('audio-v1')
assert(audio==sound,('expected audio %s, got %s'):format(audio,sound))
assert(hosts.accepts('audio-v1',host,'53.17-r2')==(audio=='verified'))
assert(hosts.accepts('audio-v1',host,'53.17-r1')==(audio=='verified'))
assert(not hosts.accepts('audio-v1',host,'53.17-r3'))
assert((components.audio_path()~=nil)==(audio=='verified'))
print('Component installation passed: '..state..', audio '..sound)
