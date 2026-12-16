-- Lua 5.3, no GUI. Exercise both persistence models and changes between
-- rendering the settings list and committing a player's selection.
local loaded,store,writes=false,{},0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=function() end,persistent={
        getSiteData=function(k,d) return store[k] or d end,
        saveSiteData=function(k,v) store[k]=v;writes=writes+1 end}}
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local rt=reqscript('internal/anvilweave/runtime')
local catalog=reqscript('internal/anvilweave/catalog')
local function rejects(fn,...) assert(not pcall(fn,...),'expected error') end
local function entries(page)
    local items={}
    for _,item in ipairs(catalog.content{id=page or 'settings'}) do items[item.id]=item end
    return items
end
aw.register('alpha',{version='1.0.0',config={
    speed={default=3,min=1,max=5,integer=true,label='Speed',help='Test help'},
    flag={default=false},style={default='a',choices={'a','b'}}}})
aw.register('beta',{version='1.0.0'})
assert(not next(entries()))
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local a,b=aw.mod('alpha'),aw.mod('beta')
local pace,updates='slow',0
local field={default='fast',choices={'slow','fast'},label='Pace'}
local function reader(c) assert(c==a);return pace end
local function writer(c,value) assert(c==a);pace=value;updates=updates+1 end
rejects(a.option,a,'speed',nil,reader,writer)
rejects(a.option,a,'speed',{default=0,step=1},reader,writer)
rejects(a.option,a,'speed',field,nil,writer)
a:option('speed',field,reader,writer)
field.choices[1]='mutated'
field.label='Other'
assert(a:optionValue('speed')=='slow')
rejects(a.setOption,a,'speed','mutated')
rejects(a.setOption,a,'speed',nil)
assert(a:setOption('speed','slow')=='slow' and updates==0)
b:option('speed',{default=false},function() return 'wrong type' end,writer)
local rows=entries()
assert(rows['alpha/speed'].action=='Adjust' and rows['alpha/speed'].detail:find('Test help'))
assert(rows['alpha/flag'].action=='Toggle' and rows['alpha/style'].action=='Choose')
assert(rows['option/alpha/speed'].title=='Pace = slow')
assert(rows['option/beta/speed'].state=='BLOCKED' and not rows['option/beta/speed'].action)
assert(entries('mods').beta.action=='Settings' and writes==0 and updates==0)
local snapshot=rows['option/alpha/speed'].option
assert(rt.set_option(snapshot,'fast')=='fast' and updates==1 and writes==0)
rejects(rt.set_option,snapshot,'slow') -- changed in another UI
assert(a:config('speed')==3)
a:configure{speed=4}
a:resetConfig()
assert(writes==2 and updates==1 and pace=='fast' and a:config('speed')==3)
snapshot=entries()['option/alpha/speed'].option
a:option('speed',{default='fast'},reader,writer)
rejects(rt.set_option,snapshot,'slow') -- replaced after panel opened
assert(a:removeOption('speed') and not a:removeOption('speed'))
local toggle=false
b:option('speed',{default=true},function() return toggle end,
    function(_,value) toggle=value end)
assert(b:setOption('speed',true) and b:setOption('speed',false)==false)
assert(b:resetOption('speed')==true and toggle)
local function command(...)
    local env=setmetatable({dfhack_flags={},qerror=error,print=function() end},{__index=_G})
    return assert(loadfile('mod/anvilweave/scripts_modinstalled/anvilweave.lua','t',env))(...)
end
command('option','beta','speed','false')
assert(toggle==false)
rejects(command,'option','beta','speed','no')
rejects(command,'reset-option','beta')
command('reset-option','beta','speed')
assert(toggle)
local delta=1
b:option('delta',{default=0,step=.25,min=-1,max=1},function() return delta end,
    function(_,target) delta=target end)
command('option','beta','delta','0.75')
assert(delta==.75)
rejects(command,'option','beta','delta','2')
assert(delta==.75)
b:option('recursion',{default=true},function(c) return c:optionValue('recursion') end,writer)
rejects(b.optionValue,b,'recursion')
b:option('refuse',{default=true},function() return false end,function() end)
rejects(b.setOption,b,'refuse',true)
assert(b:optionValue('refuse')==false)
b:option('bad',{default=true},function() error('read failed') end,writer)
assert(entries()['option/beta/bad'].state=='BLOCKED')
snapshot=entries()['option/beta/speed'].option
b:clear()
rejects(rt.set_option,snapshot,true)
assert(not entries('mods').beta.action and not next(rt.option_list()))
a:option('pace',{default='fast'},reader,writer)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
rejects(a.optionValue,a,'pace')
assert(not next(entries()) and not package.loaded.gui)
print('AnvilWeave live options, stale edits and storage isolation passed')
