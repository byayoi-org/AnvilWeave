-- Offline API fixtures only. No real map, command, or unit is used here.
local x=91234
local messages,queries={},0
local registered,change,leak,hidden_reads=false,false,false,0
local save='test/save/QA_terrain'
local bridge={id=78965,getType=function() return 3 end}
local function bridge_at(p)
    if p.x==x then hidden_reads=hidden_reads+1;error('hidden terrain read') end
    return bridge
end
local function flags(p)
    if p.x==x then return {hidden=true} end
    return {hidden=false,whole=0,traffic=3,dig=0,flow_size=2}
end
local world={frame_counter=0,map={map_blocks={}},buildings={all={
    {centerx=x,centery=10,z=2},{centerx=x+1,centery=10,z=2}}},event={constructions={}}}
local g={pause_state=true,world=world,plotinfo={main={custom_difficulty={flags={}}}}}
local m={}
function m:squadRoster() return {squads={}} end
function m:tile(p)
    if p.x==x then return {visible=false,pos=p,material=leak and 'secret' or nil} end
    queries=queries+1
    if change then g.world.frame_counter=g.world.frame_counter+1 end
    return {visible=true,pos=p,material='AIR',shape='FLOOR',depth=2,dig='No'}
end
function m:buildingAt(p) return bridge_at(p) end
function m:buildingContains(b,p) return b==bridge and p.x==x+1 end
function m:buildingInfo() return {type='Bridge',id=bridge.id,stage=1,complete=true} end
local aw={
    check=function()return true end,TERRAIN_API=1,BUILDING_API=1,
    diagnose=function()return {}end,claims=function() return {} end,
    register=function() assert(not registered);registered=true end,
    unregister=function() assert(registered);registered=false end,
    mod=function()assert(registered);return m end,
}
local sandbox=setmetatable({
    reqscript=function(k)assert(k=='anvilweave');return aw end,
    df={global=g,tiletype={attrs={[1]={shape=1,material=1}}},tiletype_shape={'FLOOR'},
        tiletype_material={'AIR'},tile_dig_designation={[0]='No'},tile_traffic={Restricted=3},
        building_type={Door=2,Bridge=3,[3]='Bridge'}},
    dfhack={isSiteLoaded=function()return true end,world={isFortressMode=function()return true end},
        getSavePath=function() return save end,units={getCitizens=function()return {} end},
        buildings={findAtTile=bridge_at},maps={isValidTilePos=function() return true end,
            getTileFlags=flags,getTileType=function(p) bridge_at(p);return 1 end,
            getWalkableGroup=function(p)bridge_at(p);return 0 end,isTileAquifer=function()return false end},
        matinfo={decode=function()return nil end}},
    print=function(msg) messages[#messages+1]=msg end,
},{__index=_G})
local function run(...)
    local result,code=assert(loadfile('tests/fortress-obstacle-survey.lua','t',sandbox))(...)
    assert(not registered and hidden_reads==0)
    return result or code
end
local guard='test-copy'
assert(run()=='invalid_argument' and run(guard,{x=x})=='invalid_argument')
g.pause_state=false
assert(run(guard)=='paused_test_copy_required')
g.pause_state=true
save='test/save/region1'
assert(run(guard)=='paused_test_copy_required')
save='test/save/QA_terrain'
assert(queries==0)
change=true
assert(run(guard)=='unverified_or_changed' and #messages==0)
change,leak=false,true
assert(run(guard)=='unverified_or_changed' and #messages==0)
leak=false
assert(run(guard)==true)
local report=table.concat(messages,' ')
for _,v in ipairs{'hidden redacted','bridge checked material=unknown','restricted=true',
    'liquid=present','permission=false','route=unknown','collapse=unknown'} do assert(report:find(v,1,true)) end
for _,v in ipairs{tostring(x),tostring(bridge.id),save,'secret'} do assert(not report:find(v,1,true)) end
print('PASS offline obstacle survey guards, hidden access, stale snapshot, unknown material and output redaction')
