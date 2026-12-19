-- Declaration-only update and removal previews on the title screen and in a running fortress.
local loaded,modules,touches=false,{},0
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local function ready() return loaded end
local host,reads='53.18-r1',0
local function forbidden()
    touches=touches+1
    error('unexpected side effect during preview')
end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    getDFVersion=function() return '53.18' end,getDFHackVersion=function() reads=reads+1;return host end,
    getOSType=function() return 'windows' end,printerr=error,run_command_silent=forbidden,
    persistent={getSiteData=function(_,d) return d end,saveSiteData=forbidden,deleteSiteData=forbidden}}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
assert(aw.IMPACT_API==1)
local function add(id,spec)
    spec=spec or {}
    spec.version=spec.version or '1.0.0'
    aw.register(id,spec)
end
local function preview(changes)
    local r=assert(aw.updateImpact(changes))
    local rows,counts={},{}
    for _,m in ipairs(r.mods) do
        assert(not rows[m.id],'duplicate preview row '..m.id)
        rows[m.id]=m
        counts[m.action]=(counts[m.action] or 0)+1
    end
    for k,n in pairs(counts) do assert(r.counts[k]==n,k) end
    for k,n in pairs(r.counts) do assert((counts[k] or 0)==n,k) end
    return rows,r
end
local function expect(rows,id,action,before,after,chain)
    local row=assert(rows[id],id)
    assert(row.action==action,id..': expected '..action..', got '..tostring(row.action))
    assert(row.before==before and row.after==after,id..' status')
    if chain then assert(table.concat(row.chain,'/')==chain,id..' cause') end
end
local function reject(changes,code)
    local r,err=aw.updateImpact(changes)
    assert(r==nil and err==code,'expected '..code..', got '..tostring(err))
end

-- Reverse registration order, optional features, and unrelated pre-existing problems.
add('bakery',{requires={mill='*'}})
add('mill',{requires={orchard='^2.0.0'}})
add('label',{optional={mill='*'}})
add('fruit',{optional={orchard='~2.1.0'}})
add('new_menu',{optional={orchard='^3.0.0'}})
add('flex',{requires={orchard='>=2.0.0 <4.0.0'}})
add('future',{requires={orchard='^3.0.0'}})
add('orchard',{version='2.1.1',plugin_checks={eventful={dfhack='53.18-r1'}}})
add('unrelated')
add('missing',{requires={absent='*'}})
add('loop_a',{requires={loop_b='*'}})
add('loop_b',{requires={loop_a='*'}})
add('host_check',{compatibility={dfhack='53.18-r1'}})
add('api_user',{requires={anvilweave='^1.0.0'}})
local update={orchard='3.0.0'}
reads=0
local rows,r=preview(update)
assert(reads==1,'before and after must share one host observation')
expect(rows,'orchard','review','ready','ready')
expect(rows,'mill','blocked','ready','blocked','mill/orchard')
expect(rows,'bakery','blocked','ready','blocked','bakery/mill/orchard')
expect(rows,'future','restored','blocked','ready')
assert(rows.bakery.root.code=='version' and rows.bakery.root.range=='^2.0.0')
assert(rows.fruit.reason=='optional_lost' and rows.new_menu.reason=='optional_restored')
assert(rows.label.reason=='optional_lost' and rows.label.dependencies[1].after=='blocked')
expect(rows,'flex','compatible','ready','ready')
expect(rows,'unrelated','unaffected','ready','ready')
for _,id in ipairs{'label','fruit','new_menu'} do expect(rows,id,'optional','ready','ready') end
for _,id in ipairs{'missing','loop_a','loop_b'} do expect(rows,id,'still_blocked','blocked','blocked') end
assert(#r.changes==1 and update.orchard=='3.0.0')
-- Mutating the first snapshot must not edit the caller's plan or a later result.
rows.bakery.chain[1]='broken'
rows.mill.action='broken'
rows.mill.dependencies[1].range='broken'
rows.bakery.root.code='broken'
r.changes[1]=nil
r.counts.blocked=42
rows,r=preview(update)
expect(rows,'bakery','blocked','ready','blocked','bakery/mill/orchard')
assert(rows.mill.action=='blocked' and #r.changes==1 and update.orchard=='3.0.0')
assert(rows.mill.dependencies[1].range=='^2.0.0' and rows.bakery.root.code=='version')
assert(aw.check('orchard','2.1.1') and aw.check('bakery') and not aw.check('future'))
rows=preview({orchard=false})
expect(rows,'orchard','removed','ready','removed')
expect(rows,'fruit','optional','ready','ready')
assert(rows.fruit.dependencies[1].after=='absent' and rows.fruit.reason=='optional_lost')
expect(rows,'bakery','blocked','ready','blocked','bakery/mill/orchard')

-- Host rules come from this invocation, not a previous report or the proposed core.
host='53.17-r2'
rows=preview({anvilweave='2.0.0'})
expect(rows,'api_user','blocked','ready','blocked','api_user/anvilweave')
expect(rows,'host_check','still_blocked','blocked','blocked')
host='53.18-r1'
rows=preview({orchard='2.1.1'})
expect(rows,'host_check','unaffected','ready','ready')
assert(aw.check('api_user') and aw.check('anvilweave',aw.VERSION))

-- The same candidate can block both ends of a conflict. A simultaneous removal
-- must be applied before resolving the remaining graph.
add('veto',{conflicts={orchard='>=3.0.0'}})
add('one',{exclusive={'panel'}})
add('two',{exclusive={'panel'}})
add('ui',{requires={one='*'}})
rows=preview(update)
expect(rows,'veto','blocked','ready','blocked')
expect(rows,'orchard','blocked','ready','blocked')
rows,r=preview({orchard='3.0.0',veto=false,two=false})
assert(#r.changes==3)
expect(rows,'veto','removed','ready','removed')
expect(rows,'two','removed','blocked','removed')
expect(rows,'orchard','review','ready','ready')
expect(rows,'one','restored','blocked','ready')
expect(rows,'ui','restored','blocked','ready')
local function cli(...)
    local lines={}
    local env=setmetatable({dfhack_flags={},qerror=error,
        print=function(s) lines[#lines+1]=s end},{__index=_G})
    assert(loadfile('mod/anvilweave/scripts_modinstalled/anvilweave.lua','t',env))('impact',...)
    return table.concat(lines,'\n')
end
local text=cli('orchard','3.0.0','veto','remove','two','remove')
assert(text:find('bakery -> mill -> orchard',1,true) and text:find('^2.0.0',1,true))
assert(text:find('[removed] veto',1,true) and text:find('[restored] ui',1,true))
assert(not pcall(cli) and not pcall(cli,'orchard') and not pcall(cli,'orchard','3.0.0','two'))
assert(not pcall(cli,'orchard','remove','orchard','2.0.0') and not pcall(cli,'ghost','1.0.0'))
assert(not aw.check('ui') and aw.check('veto'))
add('veto',{conflicts={orchard='^2.0.0'}})
rows=preview({veto=false})
expect(rows,'orchard','restored','blocked','ready')
expect(rows,'bakery','restored','blocked','ready')
assert(not aw.check('orchard') and aw.unregister('veto') and aw.check('orchard'))

-- Even a bad entry in a batch must leave the current registrations untouched.
reject(nil,'invalid_request')
reject({},'invalid_request')
reject({['../bad']='1.0.0'},'invalid_request')
reject({orchard=true},'invalid_version')
reject(setmetatable({orchard=false},{__metatable=false,__pairs=forbidden,__index=forbidden}),'invalid_request')
reject({orchard='03.0.0'},'invalid_version')
reject({orchard='^2.0.0'},'invalid_version')
reject({orchard=false,ghost='1.0.0'},'unknown_mod')
reject({anvilweave=false},'core_required')
add('twice')
assert(load("aw.register('twice',{version='1.0.0'})",'@second.lua','t',{aw=aw}))()
reject({twice='2.0.0'},'ambiguous_mod')
assert(not pcall(aw.register,'bad',{version='invalid'}))
reject({bad='2.0.0'},'invalid_declaration')
assert(aw.check('orchard','2.1.1') and aw.check('bakery') and touches==0)

-- A running service must not observe a speculative dependency change.
local starts,stops=0,0
add('service',{requires={bakery='*'},lifecycle={
    start=function() starts=starts+1 end,stop=function() stops=stops+1 end}})
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(starts==1 and stops==0)
local registry=reqscript('internal/anvilweave/registry')
local plan=registry.lifecycle_plan()
rows=preview(update)
expect(rows,'service','blocked','ready','blocked','service/bakery/mill/orchard')
assert(registry.lifecycle_plan()==plan and aw.check('service'))
assert(starts==1 and stops==0 and touches==0)
loaded=false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(starts==1 and stops==1)
print('PASS update impact, indirect causes, optional features, conflicts, removals and registry isolation')
