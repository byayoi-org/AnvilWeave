-- Title-screen update previews use the real catalog, launcher index and registry.
-- Only the DFHack host and the rich text sink are simulated.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
COLOR_WHITE,COLOR_GREY,COLOR_YELLOW,COLOR_LIGHTRED,COLOR_LIGHTGREEN,COLOR_LIGHTCYAN=15,7,14,12,10,11
local modules,calls={},0
local function off() return false end
local function forbidden()
    calls=calls+1
    error('unexpected registration, callback, plugin scan or write')
end
dfhack={onStateChange={},isMapLoaded=off,isSiteLoaded=off,world={isFortressMode=off},
    printerr=error,run_command_silent=forbidden,
    persistent={saveSiteData=forbidden,deleteSiteData=forbidden}}
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local registry=reqscript('internal/anvilweave/registry')
local catalog=reqscript('internal/anvilweave/catalog')
local model=reqscript('internal/anvilweave/center-index')
local clean=catalog.content({id='repair'})
assert(#clean==1 and not clean[1].issue and not clean[1].action)
aw.register('bakery',{version='1.0.0',requires={mill='*'},lifecycle={start=forbidden}})
aw.register('mill',{version='1.0.0',requires={orchard='^2.0.0'}})
aw.register('fruit',{version='1.0.0',optional={orchard='^2.0.0'}})
aw.register('flex',{version='1.0.0',requires={orchard='>=2.0.0'}})
aw.register('future',{version='1.0.0',requires={orchard='^3.0.0'}})
aw.register('missing',{version='1.0.0',requires={absent='*'}})
aw.register('addon',{version='1.0.0'})
aw.register('orchard',{version='2.1.1',plugin_checks={eventful={dfhack='53.18-r1'}}})
local original=aw.diagnose()
local graph=registry.lifecycle_plan()
registry.declare,registry.forget=forbidden,forbidden

local pages=catalog.pages()
local page=pages[31]
assert(page.id=='impact' and pages[30].id=='conflicts' and pages[32].id=='watch' and pages[33].id=='repair')
local navigation=model.snapshot()
assert(not navigation.loaded)
local links,advice,plans=0,0,0
for _,g in ipairs(navigation.groups) do
    for _,r in ipairs(g.rows) do
        if r.page=='impact' then
            assert(g.id=='health' and not r.locked)
            links=links+1
        elseif r.page=='repair' then
            assert(g.id=='health' and not r.locked)
            advice=advice+1
        elseif r.page=='plans' then
            assert(g.id=='health' and not r.locked)
            plans=plans+1
        end
    end
end
assert(links==1 and #catalog.content(page)==#original)
local issues=catalog.content(pages[33])
assert(advice==1 and #issues==2)
local by_target={}
for _,row in ipairs(issues) do
    assert(row.action=='Diagnose' and not row.preview)
    by_target[row.issue.target]=row
end
assert(by_target.orchard.issue.code=='incompatible')
assert(by_target.orchard.detail:find('Required  mill  ^2.0.0',1,true))
assert(by_target.orchard.detail:find('Required  future  ^3.0.0',1,true))
assert(by_target.absent.issue.code=='missing' and by_target.absent.owner=='missing')
assert(plans==1 and pages[34].id=='plans' and not modules['internal/anvilweave/plans-view'])
local empty=catalog.content(pages[34])
assert(#empty==1 and not empty[1].action and empty[1].detail:find('No candidates',1,true))
local unchanged=catalog.content(pages[34],nil,nil,nil,nil,nil,nil,{addon='2.0.0'})
assert(not unchanged[1].action and unchanged[1].detail:find('No recovery found',1,true))
local view=reqscript('internal/anvilweave/impact-view')

-- The ASCII detail and graphical renderer should expose the same evidence.
local function render(item)
    local lines={}
    local renderer=(item.plans or item.failure) and reqscript('internal/anvilweave/plans-view') or view
    renderer.draw(item,function(label,value)
        lines[#lines+1]=label..' '..(value or '')
    end)
    assert(#lines>0)
    return table.concat(lines,'\n')
end
local function text(item,...)
    for _,s in ipairs{item.detail,render(item)} do
        for _,word in ipairs{...} do assert(s:find(word,1,true),item.id..' missing '..word..' in '..s) end
    end
end
do
    local draft={orchard='3.0.0',addon=false}
    local rows=catalog.content(pages[34],nil,nil,nil,nil,nil,nil,draft)
    local row=assert(rows[1])
    assert(#rows==1 and row.action=='Preview' and row.plan.status=='risk')
    assert(row.plan.changes.orchard==draft.orchard and row.plan.changes.addon==nil and draft.addon==false)
    text(row,'New issues','Preview input','2.1.1 -> 3.0.0','Newly blocked','bakery','mill','fruit',
        'Restored','future','No loss-free plan','Manual removals were ignored.')
    local many={orchard='3.0.0'}
    for _,id in ipairs{'addon','bakery','flex','fruit','future','mill','missing'} do many[id]='2.0.0' end
    local partial=catalog.content(pages[34],nil,nil,nil,nil,nil,nil,many)
    assert(#partial==8 and partial[1].plans.truncated and partial[1].plans.omitted>0)
    assert(partial[1].plans.evaluated==partial[1].plans.limit)
    text(partial[1],'Search incomplete.','Other useful plans not shown')
    local stale=catalog.content(pages[34],nil,nil,nil,nil,nil,nil,{ghost='2.0.0'})
    assert(not stale[1].action and not stale[1].plan)
    text(stale[1],'unknown_mod','ghost','Ctrl-P')
end
local function read(plan)
    local items,heading=view.content(plan)
    assert(#items==#original and type(heading)=='string' and #heading>0)
    local rows,pos={},{}
    for i,item in ipairs(items) do
        local id=assert(item.owner)
        assert(item.id and not rows[id] and item.action=='Version')
        assert(#item.title>0 and #item.sub>0 and item.state and #item.detail>0)
        if plan and next(plan) then
            assert(item.impact.id==id and item.target==plan[id])
        else
            assert(item.impact==nil and item.target==nil)
        end
        rows[id],pos[id]=item,i
    end
    for _,m in ipairs(original) do assert(rows[m.id],m.id) end
    return rows,pos
end
local rows,pos=read()
text(rows.orchard,'2.1.1')
read({})
local plan={orchard='3.0.0'}
rows,pos=read(plan)
assert(pos.orchard==1 and rows.orchard.target=='3.0.0')
local routed=catalog.content(page,nil,nil,nil,nil,nil,nil,plan)
assert(#routed==#original and routed[1].owner=='orchard' and routed[1].target=='3.0.0')
assert(routed[pos.bakery].impact.action=='blocked')
assert(pos.mill<pos.fruit and pos.bakery<pos.fruit and pos.fruit<pos.addon)
assert(pos.flex<pos.addon and pos.future<pos.addon)
for id,action in pairs{orchard='review',mill='blocked',bakery='blocked',fruit='optional',
        future='restored',missing='still_blocked',addon='unaffected',flex='compatible'} do
    assert(rows[id].impact.action==action,id)
end
text(rows.orchard,'2.1.1','3.0.0')
text(rows.bakery,'bakery','mill','orchard','^2.0.0')
rows.bakery.impact.chain[1]='edited'
rows.orchard.target=false
assert(plan.orchard=='3.0.0' and read(plan).bakery.impact.chain[1]=='bakery')

rows,pos=read({orchard=false})
assert(pos.orchard==1 and rows.orchard.target==false and rows.orchard.impact.action=='removed')
assert(rows.fruit.impact.reason=='optional_lost' and rows.mill.impact.action=='blocked')
rows,pos=read({addon=false,orchard='3.0.0'})
assert(pos.addon<=2 and pos.orchard<=2 and rows.addon.target==false and rows.orchard.target=='3.0.0')
assert(rows.future.impact.action=='restored' and rows.bakery.impact.action=='blocked')
for code,invalid in pairs{unknown_mod={ghost=false,orchard='3.0.0'},
        invalid_version={orchard='^3.0.0'},core_required={anvilweave=false}} do
    local items,heading,empty=view.content(invalid)
    assert(#items==0 and #heading>0 and empty:find(code,1,true),code)
end
read({})
assert(aw.check('orchard','2.1.1') and aw.check('bakery') and aw.check('addon'))
assert(not aw.check('future') and not aw.check('missing'))
assert(registry.lifecycle_plan()==graph and calls==0)
print('PASS impact view navigation, ordering, version changes, removals, detail evidence and read-only refresh')
