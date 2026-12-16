-- Lua 5.3, no GUI. Read-only dependency reports before and after map load.
local loaded,modules = false,{}
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    printerr=error,persistent={getSiteData=function(_,d) return d end}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
local catalog=reqscript('internal/anvilweave/catalog')
local function page(scope) return catalog.content({id='diagnostics'},scope) end
local function add(id,required)
    aw.register(id,{version='1.0.0',requires=required})
end
local function finding(id,code)
    local r=aw.diagnostics(id)
    assert(#r.issues==1 and r.issues[1].code==code,id..' '..code)
    assert(#r.issues[1].advice>0)
    return r.issues[1]
end
assert(aw.DIAGNOSTICS_API==1 and not aw.diagnostics().fortress)
assert(page()[1].id=='summary' and page('unknown')[1].state~='READY')
assert(not modules['internal/anvilweave/manager'])
add('consumer',{bridge='*'})
add('bridge',{engine='^2.0.0'})
aw.register('addon',{version='1.0.0',optional={consumer='*',absent='*'}})
local r=aw.diagnostics()
assert(r.registered==4 and r.blocked==2 and r.warnings==1 and #r.issues==3)
assert(r.issues[1].code=='missing' and r.issues[3].severity=='warning')
local f=finding('consumer','blocked')
assert(f.cause_owner=='bridge' and f.cause_code=='missing')
assert(table.concat(f.chain,'/')=='consumer/bridge/engine' and f.advice:find('^2.0.0',1,true))
assert(page('consumer')[1].owner=='bridge' and page('consumer')[1].action=='Cause')
assert(aw.diagnostics('bridge').dependencies[1].state=='missing')
assert(aw.diagnostics('consumer').dependencies[1].state=='blocked')
assert(finding('addon','optional_blocked').cause_code=='missing' and aw.check('addon'))
add('engine')
f=finding('bridge','version')
assert(f.range=='^2.0.0' and f.found=='1.0.0')
assert(finding('consumer','blocked').cause==f.message)
aw.register('engine',{version='2.1.0'})
assert(#aw.diagnostics().issues==0 and page('consumer')[1].state=='READY')
assert(page('bridge')[2].detail:find('2.1.0',1,true))
local links=aw.diagnostics('addon').dependencies
assert(links[1].target=='absent' and links[1].state=='absent' and links[1].optional)
assert(links[2].target=='consumer' and links[2].state=='ready')
assert(page('addon')[2].sub:match('Skipped'))
aw.register('addon',{version='1.0.0',optional={engine='^1.0.0'}})
assert(finding('addon','optional_version').found=='2.1.0' and aw.check('addon'))
assert(aw.diagnostics('addon').dependencies[1].state=='version')
aw.unregister('addon')

-- A single declaration can block several mods. Only direct participants
-- share a finding, and a cycle's internal edges do not duplicate the cycle.
add('a',{b='*'})
add('b',{c='*'})
add('c',{a='*'})
add('d',{a='*'})
assert(aw.diagnostics().blocked==4 and #aw.diagnostics().issues==2)
assert(aw.diagnostics('c').dependencies[1].state=='blocked')
assert(table.concat(finding('b','cycle').affected,',')=='a,b,c')
assert(finding('d','blocked').cause_code=='cycle')
add('c')
aw.register('one',{version='1.0.0',exclusive={'panel'}})
aw.register('two',{version='1.0.0',exclusive={'panel'}})
f=finding('two','exclusive')
assert(f.resource=='panel' and #f.affected==2 and #aw.diagnostics().issues==1)
f.affected[1]='edited'
assert(finding('one','exclusive').affected[1]=='one')
aw.register('two',{version='1.0.0',conflicts={one='^1.0.0'}})
f=finding('one','conflict')
assert(f.affected[1]=='two' and f.target=='one' and f.found=='1.0.0')
assert(#aw.diagnostics().issues==1 and aw.diagnostics().blocked==2)
aw.register('two',{version='1.0.0',conflicts={anvilweave='*'}})
assert(finding('two','conflict').target=='anvilweave' and aw.check('anvilweave'))
add('also_wrong',{two='^2.0.0'})
assert(aw.diagnostics('also_wrong').dependencies[1].state=='version')
assert(finding('also_wrong','version').found=='1.0.0')
aw.unregister('also_wrong')
add('two')

assert(not pcall(aw.register,'bad',{version='not-a-version'}))
assert(finding('bad','invalid_declaration').sources[1])
add('bad')
assert(load("aw.register('bad',{version='1.0.0'})",'@other.lua','t',{aw=aw}))()
assert(#finding('bad','duplicate_id').sources==2)
aw.unregister('bad')
assert(#aw.diagnostics().issues==0)

-- Resolve the nearest direct error even when the longest branch sorts first.
add('left',{middle='*'})
add('middle',{far='*'})
add('right',{near='*'})
add('split',{left='*',right='*'})
add('top',{split='*'})
assert(table.concat(finding('top','blocked').chain,'/')=='top/split/right/near')
add('near')
assert(finding('top','blocked').cause_owner=='middle')
add('far')

loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local owner=aw.mod('consumer')
local lost=0
assert(owner:claim('pose',20,function() lost=lost+1 end))
for _,id in ipairs({'legacy','two','one'}) do
    assert(not aw.mod(id):claim('pose',id=='legacy' and 0 or 10))
end
r=aw.diagnostics('legacy')
assert(r.fortress and #r.claims==1 and r.registered==0 and #r.issues==0)
local s=r.claims[1]
assert(s.owner=='consumer' and s.waiting==3 and s.waiters[1].id=='one')
assert(s.waiters[2].id=='two' and s.waiters[3].priority==0)
s.waiters[1].id='edited'
assert(aw.claims()[1].waiters[1].id=='one' and #aw.diagnostics('addon').claims==0)
assert(aw.diagnostics().blocked==0 and aw.diagnostics().warnings==0 and lost==0)
assert(page('two')[2].detail:find('one  (10)',1,true))
assert(owner:release('pose') and aw.diagnostics().claims[1].owner=='one' and lost==1)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(#aw.diagnostics().claims==0 and aw.diagnostics().registered>0)
print('AnvilWeave diagnostic causes, filters, recovery and live queues passed')
