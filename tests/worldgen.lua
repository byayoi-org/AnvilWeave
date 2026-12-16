-- Execute the generated worldgen API in a plain Lua environment with only
-- the three vanilla tables it needs. No DFHack emulation or script loader.
local function read(path)
    local f=assert(io.open(path,'rb'))
    local text=f:read('*a')
    f:close()
    return text
end
local packed=os.getenv('AW_WORLDGEN_TEST_INIT')
local source
if packed then source=read(packed)
else
    source=read('experimental/worldgen/init.lua.in')
    source=source:gsub('%-%- INSERT (%a+)',function(name)
        assert(name=='versions' or name=='claims')
        return read('mod/anvilweave/scripts_modinstalled/internal/anvilweave/'..name..'.lua')
    end)
end
local function boot()
    local lines={}
    local env={languages={},do_once={},world={language={word={{token='MOON'},{token='BOOK'}}}},
        log=function(...) lines[#lines+1]=table.concat({...},' ') end}
    for _,k in ipairs{'assert','error','pcall','type','pairs','ipairs','getmetatable','setmetatable',
            'next','string','table','math','tostring'} do env[k]=_G[k] end
    local init=assert(load(source,'@scripts/init.lua','t',env))
    init()
    assert(not env.new and not env.matches and not env.validate and not env.check_range)
    assert(not pcall(init))
    return env.anvilweave_worldgen,env.languages,env.do_once.anvilweave_worldgen,lines
end

for _,order in ipairs{'abc','acb','bac','bca','cab','cba'} do
    local api,langs,run,lines=boot()
    local function winner() return 'solo' end
    local function blocked() error('should never run') end
    local register={
        a=function() return api.languages('group',{A=blocked,B=blocked},{priority=2}) end,
        b=function() return api.languages('luna',{A=winner},{priority=3}) end,
        c=function() return api.languages('rune',{B=function() return 'rune' end}) end,
    }
    for name in order:gmatch('.') do assert(register[name]()) end
    assert(not next(langs) and not pcall(register.a))
    run()
    assert(langs.A().MOON=='solo' and langs.B().BOOK=='rune')
    assert(lines[1]:find('group blocked A luna',1,true))
    assert(not pcall(api.languages,'late',{Z=winner}))
    run()
    assert(langs.A().BOOK=='solo' and langs.B().MOON=='rune')
    langs.B=winner
    run()
    assert(langs.B==winner)
end

local api,langs,run,lines=boot()
assert(api.API==1 and api.VERSION=='0.1.2')
local function good() return 'moon' end
assert(not api.languages('x',{X=good},{requires='^1.0.0'}))
assert(not pcall(api.languages,'x',{['X:BAD']=good}))
assert(not pcall(api.languages,'x',{X=good},{priority=1.5}))
assert(not pcall(api.languages,'x',{}))
assert(api.languages('x',{X=good,Y=good},{requires='^0.1.0',priority=999}))
langs.Y=good
assert(api.languages('z',{X=good}))
assert(api.languages('c',{Z=function() return 'last' end}))
assert(api.languages('b',{Z=function(_,i) if i==2 then error('bad word') end return 'first' end}))
assert(api.languages('d',{W=function() return 'invalid]' end}))
run()
assert(langs.Y==good and langs.X().MOON=='moon')
local result=langs.Z()
assert(result.MOON=='first' and result.BOOK=='ava')
assert(langs.W().MOON=='ava' and lines[#lines]:match('fallbacks 2'))
print('PASS vanilla Lua worldgen, all six registration orders, atomic claims, ID and version checks, per-word fallback')
