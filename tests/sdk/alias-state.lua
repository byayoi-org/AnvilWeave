-- Two releases of one client, in separate Lua processes.
local aw,ctx=...
if ctx.phase~='loaded' then return true end
local m=aw.mod('river_cellar',1)
local old=ctx.site=='A' and 17 or 23
local new=old+1
if ctx.stage=='baseline' then
    if ctx.index==3 then assert(m:get('counter')==old) else m:set('counter',old) end
elseif ctx.stage=='downgrade' then
    assert(m:get('counter')==new, 'old release cannot read updated data')
else
    local root='river-cellar/scripts_modinstalled/'
    local main='river-cellar'
    local target,imports=nil,0
    local env=setmetatable({
        dfhack_flags={}, qerror=error,
        dfhack={findScript=function(name) assert(name==main) return target end},
        reqscript=function(name)
            imports=imports+1
            assert(name==main)
            return reqscript(name)
        end,
    },{__index=_G})
    local function wrapper(name)
        return assert(loadfile(root..name..'.lua','t',env))
    end
    local a,b=wrapper('rc'),wrapper('cellar-quick')
    for _,other in ipairs{false,'unrelated/scripts_modinstalled/river-cellar.lua'} do
        target=other
        local ok,msg=pcall(a,'increment')
        assert(not ok and msg:match('missing or shadowed') and imports==0)
    end
    target=root..main..'.lua'
    local before=ctx.stage=='candidate' and ctx.index~=3 and old or new
    assert(a('read')==before and b('read')==before)
    assert(not pcall(a,'read','extra'), 'arguments lost')
    local ok,msg=pcall(b,'unknown')
    assert(not ok and msg:match('invalid_action'), 'command error lost')
    if before==old then assert(a('increment')==new) end
    assert(b('read')==new and m:get('counter')==new)
    assert(not aw.check('rc') and not aw.check('cellar_quick'), 'alias registered as a second client')
    assert(aw.check('river_cellar','0.2.0'))
end
return true,ctx.stage
