-- Real registry, launcher and search. Simulate DFHack and capture only the
-- handoff from the home screen to the detail manager.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local modules,loaded,calls={},false,0
local function ready() return loaded end
local function forbidden()
    calls=calls+1
    error('Launcher evaluated a control, ran an action or wrote a setting')
end
dfhack={isMapLoaded=ready,isSiteLoaded=ready,onStateChange={},printerr=error,
    world={isFortressMode=ready},persistent={
        getSiteData=function(_,default) return default end,
        saveSiteData=forbidden,deleteSiteData=forbidden}}
package.loaded['gui.widgets']={Window={onInput=function() return false end}}
function defclass(_,base) return {super=base,ATTRS=function() end} end
function reqscript(name)
    if not modules[name] then
        local env=setmetatable({dfhack_flags={module=true}},{__index=_G})
        assert(loadfile('mod/anvilweave/scripts_modinstalled/'..name..'.lua','t',env))()
        modules[name]=env
    end
    return modules[name]
end
local aw=reqscript('anvilweave')
local model=reqscript('internal/anvilweave/center-index')
local home=reqscript('internal/anvilweave/center-home')
local h=setmetatable({state={},frame_body={width=92,height=36},parent_view={}},
    {__index=home.Home})
local opened
function h.parent_view:refresh(page,owner,key)
    opened={page=page,owner=owner,key=key,group=h.state.route_group}
end
local function open(row,page,group,owner)
    opened=nil
    h:open(row)
    assert(opened and opened.page==page and opened.group==group and opened.owner==owner,page)
end
local function route(group,pages)
    assert(table.concat(model.route(group),' ')==pages,tostring(group))
end
route(nil,'')
route('unknown','')
route('overview','mods diagnostics')
route('configure','')
route('health','conflicts repair plans impact diagnostics discovery compat plugins lifecycle storage')
for i=22,1,-1 do
    aw.register(('mod_%02d'):format(i),{version='1.0.0',config={enabled={default=true}}})
end
aw.register('blocked',{version='1.0.0',requires={absent='*'},config={enabled={default=true}}})
loaded=true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local client=aw.mod('mod_01')
client:option('probe',{default=true},forbidden,forbidden)
client:toggle('enabled','Enabled',true)
client:tab('tools',{title='Toolkit',buttons={{label='Run',action=forbidden}}})
h:reload()
route('overview','mods diagnostics settings panels notifications buffs')
route('configure','settings panels features hotkeys languages')
route('health','conflicts repair plans impact watch diagnostics discovery compat plugins lifecycle storage')
route('resources','packs runtime performance')
route('developer','debug events triggers work performance runtime')
h:selectGroup(2)
assert(#h.rows==30 and h:geometry().count>=6)
for i,page in ipairs{'settings','panels','features','hotkeys','languages','launcher'} do
    assert(h.rows[i].page==page and not h.rows[i].owner)
end
assert(h.rows[1].label=='all_settings')
open(h.rows[1],'settings','configure')
open(h.rows[7],'settings',nil,'mod_01')
open(h.rows[8],'panels',nil,'mod_01')
assert(opened.key=='General')
open(h.rows[9],'mod_01/tools',nil)
for i=8,#h.rows do assert(h.rows[i-1].caption<h.rows[i].caption) end
h:select(#h.rows)
h:reload()
assert(h.rows[h.index].owner=='mod_22')
h:selectGroup(3)
open(h.rows[6],'diagnostics','health')
h:showStatus(2)
open(h.rows[1],'diagnostics',nil,'blocked')
h:selectGroup(1)
open(h.rows[2],'mods','overview')
open(h.rows[1],'diagnostics',nil,'blocked')
for q,page in pairs{['all mod settings']='settings',quanbumozushezhi='settings',
        ['jian rong jian cha']='conflicts',xiangrongjiancha='conflicts',
        banbenbufu='diagnostics',['que shao qian zhi']='diagnostics',
        ['version mismatch']='diagnostics',weizhucemozu='discovery'} do
    h:selectGroup(3)
    open(h.rows[1],'conflicts','health')
    assert(h:onInput{CUSTOM_CTRL_F=true})
    for i=1,#q do assert(h:onInput{_STRING=q:byte(i)}) end
    assert(#h.rows==1 and h.rows[1].page==page,q)
    open(h.rows[1],page,nil)
end
assert(calls==0)
print('PASS six fixed shortcuts, 22 mod settings, stable selection, compatibility search and group routing')
