-- Run from the project directory with stock Lua 5.3. No DF or renderer.
local enabled,graphics,ready,known,host=true,false,true,true,'53.18-r1'
local calls=0
local env=setmetatable({package={loadlib=function()calls=calls+1 end}},{__index=_G})
local modules={
    anvilweave={API=1,check=function()return known end},
    hosts={info=function()return {platform='windows',df='53.18',dfhack=host} end},
    runtime={ready=function()return ready end},
    render={attach_classic=function()end,reserve_classic=function()end},
    sha256={digest=function()return 'wrong' end},
    ['media-files']={},registry={}}
function env.reqscript(k) return assert(modules[k:match('[^/]+$')]) end
function env.require(k)
    assert(k=='plugins.overlay')
    return {isOverlayEnabled=function()return enabled end}
end
env.dfhack={screen={inGraphicsMode=function()return graphics end},findScript=function()return 'invalid/absent.lua' end}
assert(loadfile('anvilweave-ascii.lua','t',env))()
local function check(code)
    local cap,err=env.capability()
    assert(not cap and err==code and calls==0,tostring(err))
    print('PASS '..err)
end
host='future'
check('unsupported_host')
host='53.18-r1'
graphics=true
check('graphics_mode')
graphics=false
ready=false
check('no_fortress')
ready=true
enabled=false
check('overlay_disabled')
enabled=true
check('not_installed')
env.io={open=function()return {read=function()return 'different component' end,close=function()end} end}
check('invalid_component')
known=false
assert(select(2,env.open({id='test'}))=='not_registered')
assert(not env.viewport() and not env.stats() and calls==0)
print('PASS unregistered, view unavailable, zero native attempts')
