-- Check the extracted SDK against the core, including dynamically bound methods.
-- Never execute editor declarations. LuaLS completion itself is tested by luals.mjs.
SC_MAP_LOADED,SC_MAP_UNLOADED,SC_WORLD_UNLOADED,SC_PAUSED,SC_UNPAUSED=1,2,3,4,5
local loaded=false
local function ready() return loaded end
dfhack={onStateChange={},isMapLoaded=ready,isSiteLoaded=ready,world={isFortressMode=ready},
    persistent={getSiteData=function(_,fallback) return fallback end},printerr=error}
local modules={}
function reqscript(key)
    if not modules[key] then
        local env=setmetatable({dfhack_flags={module=true}}, {__index=_G})
        assert(loadfile('mods/anvilweave/scripts_modinstalled/'..key..'.lua','t',env))()
        modules[key]=env
    end
    return modules[key]
end
local aw=reqscript('anvilweave')
if not aw.check('anvilweave','^1.20.0') then return end
loaded=true
local client=getmetatable(aw.mod('sdk_test'))
local file=assert(io.open('anvilweave-sdk/editor/api.lua','rb'))
local text=file:read('a')
file:close()
if not aw.check('anvilweave','^1.54.0') then
    text=text:gsub('function Client:planExpeditions%([^)]*%) end','')
end
if not aw.check('anvilweave','^1.52.0') then
    text=text:gsub('function Client:observeExpedition%([^)]*%) end','')
end
if not aw.check('anvilweave','^1.51.0') then
    for _,name in ipairs{'militaryCapabilities','squadRoster','planExpedition'} do
        text=text:gsub('function Client:'..name..'%([^)]*%) end','')
    end
else
    assert(aw.MILITARY_API==1,'Expected military API 1')
end
assert(text:match('^%-%-%-@meta') and load(text,'api.lua','t',{}))
-- Earlier cores still have to match every declaration they support.
if not aw.check('anvilweave','^1.48.0') then
    text=text:gsub('function Core%.scriptInfo%([^)]*%) end','')
else
    assert(aw.SCRIPT_INFO_API==1,'Expected script info API 1')
end
if not aw.check('anvilweave','^1.47.0') then
    for _,name in ipairs{'cargoCapabilities','cargoStock','planCargo','checkCargo','preflightCargo',
            'bindRemoteCargo','checkRemoteCargo','importRemoteCargo'} do
        text=text:gsub('function Client:'..name..'%([^)]*%) end','')
    end
else
    assert(aw.CARGO_API==1,'Expected cargo API 1')
end
if not aw.REPAIR_PLANS_API then
    text=text:gsub('function Core%.repairPlans%([^)]*%) end','')
else
    assert(aw.REPAIR_PLANS_API==1,'Expected repair plans API 1')
end
if not aw.REPAIR_API then
    text=text:gsub('function Core%.repairAdvice%([^)]*%) end','')
else
    assert(aw.REPAIR_API==1,'Expected repair advice API 1')
end
if not aw.WATCH_API then
    text=text:gsub('function Core%.compatibilityWatch%([^)]*%) end','')
else
    assert(aw.WATCH_API==1,'Expected compatibility watch API 1')
end
if not aw.IMPACT_API then
    text=text:gsub('function Core%.updateImpact%([^)]*%) end','')
else
    assert(aw.IMPACT_API==1,'Expected impact API 1')
end
if not aw.CONFLICTS_API then
    text=text:gsub('function Core%.conflicts%([^)]*%) end','')
else
    assert(aw.CONFLICTS_API==1,'Expected conflict center API 1')
end
if not aw.check('anvilweave','^1.46.0') then
    text=text:gsub('function Core%.discovery%([^)]*%) end','')
else
    assert(aw.DISCOVERY_API==1,'Expected discovery API 1')
end
if not aw.check('anvilweave','^1.45.0') then
    for _,name in ipairs{'relayStatus','bindRemote','cancelRemote','dispatchRemote','verifyRemote',
            'remoteRequest','checkRemote','importRemote','approveRemote','receiveRemote','remoteStatus',
            'freezeRemote','sendMessage','messageStatus','cancelMessage','onMessage','offMessage','messagePump'} do
        text=text:gsub('function Client:'..name..'%([^)]*%) end','')
    end
else
    assert(aw.REMOTE_API==1 and aw.MESSAGE_API==1,'Expected remote and message API 1')
end
if not aw.check('anvilweave','^1.43.0') then
    for _,name in ipairs{'Core%.fortressIdentity','Client:inspectDelivery','Client:deliveryStock',
            'Client:checkReceipt','Client:reserveItem','Client:cancelDelivery','Client:dispatchItem',
            'Client:deliveryStatus','Client:verifyDelivery','Client:approveDelivery','Client:receiveDelivery'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
else
    assert(aw.DELIVERY_API==1,'Expected delivery API 1')
end
if not aw.check('anvilweave','^1.42.0') then
    for _,name in ipairs{'Client:shareData','Client:shareConfig','Client:unshare','Client:readShared',
            'Client:sharedKeys','Client:onShared','Client:offShared'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
else
    assert(aw.INTEROP_API==1,'Expected shared data API 1')
end
if not aw.check('anvilweave','^1.40.0') then
    for _,name in ipairs{'Core%.resourceStatus','Client:useResources','Client:releaseResources'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub('Client:t%(key, vars, tag, provider%)','Client:t(key, vars, tag)')
end
if not aw.check('anvilweave','^1.39.0') then
    for _,name in ipairs{'Core%.audioStatus','Client:registerSound','Client:playSound',
            'Client:stopSound','Client:setSoundVolume','Client:removeSound'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.38.0') then
    for _,name in ipairs{'Core%.animationStatus','Client:playAnimation','Client:pauseAnimation',
            'Client:seekAnimation','Client:resumeAnimation','Client:stopAnimation'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.37.0') then
    for _,name in ipairs{'Core%.assetStatus','Client:registerImage','Client:removeImage'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.36.0') then
    for _,name in ipairs{'Core%.windowStatus','Client:openWindow','Client:closeWindow','Client:focusWindow',
            'Client:selectWindowTab','Client:resetWindow'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.35.0') then
    for _,name in ipairs{'Core%.hudStatus','Client:showHud','Client:hideHud'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.34.0') then
    for _,name in ipairs{'Core%.inputStatus','Client:activateInput','Client:blurInput'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.33.0') then
    for _,name in ipairs{'Core%.renderStatus','Client:onRender','Client:offRender','Client:viewport',
            'Client:mapToScreen','Client:screenToMap','Client:closeWindows'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.32.0') then
    for _,name in ipairs{'Client:objectRef','Client:resolveRef'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.30.0') then
    for _,name in ipairs{'Core%.hostProfiles','Core%.components','Core%.isFortressLoaded','Core%.mapSize','Core%.smoothMovement'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.29.0') then
    for _,name in ipairs{'Core%.lifecycle','Core%.restart','Core%.stop'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.28.0') then
    for _,name in ipairs{'Core%.probe','Core%.compatibility','Client:canUse','Client:withFeature'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.27.0') then
    for _,name in ipairs{'Core%.agriculture','Client:farms','Client:farm','Client:crops','Client:onFarm',
            'Client:plantSpecies','Client:plantingInfo','Client:plantAt','Client:plants',
            'Client:watchPlants','Client:unwatchPlants','Client:plantStatus'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub("%-%-%-| 'crop%.[^']+'",""):gsub("%-%-%-| 'farm%.changed'","")
end
if not aw.check('anvilweave','^1.26.0') then
    for _,name in ipairs{'Core%.terrainStatus','Client:tile','Client:tiles','Client:mapFocus',
            'Client:areaAround','Client:watchArea','Client:unwatchArea','Client:areaStatus'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
end
if not aw.check('anvilweave','^1.25.0') then
    for _,name in ipairs{'Core%.jobStatus','Client:onJob','Client:jobInfo','Client:jobs',
            'Client:hauls','Client:jobIssues','Client:jobHistory'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub("%-%-%-| 'haul%.[^']+'",""):gsub("%-%-%-| 'job%.([^']+)'",function(key)
        return key=='completed' and "---| 'job.completed'" or ''
    end)
end
if not aw.check('anvilweave','^1.24.0') then
    for _,name in ipairs{'Core%.buildingStatus','Client:onBuilding','Client:buildingState','Client:buildingItemIds',
            'Client:buildingWorkerIds','Client:buildingTiles','Client:buildingContains'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub("%-%-%-| 'workshop%.[^']+'",""):gsub("%-%-%-| 'building%.([^']+)'",function(key)
        return key=='changed' and "---| 'building.changed'" or ''
    end)
end
if not aw.check('anvilweave','^1.23.0') then
    for _,name in ipairs{'Core%.inventory','Client:onItem','Client:watchStock','Client:offStock'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub("%-%-%-| 'item%.([^']+)'",function(key)
        return key=='created' and "---| 'item.created'" or ''
    end)
end
if not aw.check('anvilweave','^1.22.0') then
    for _,name in ipairs{'Core%.world','Client:world','Client:clock','Client:weather','Client:onDate','Client:offDate'} do
        text=text:gsub('function '..name..'%([^)]*%) end','')
    end
    text=text:gsub("%-%-%-| 'time%.[^']+'",""):gsub("%-%-%-| 'weather%.[^']+'","")
end
local function verify(prefix,mod,self)
    local names,count={},0
    for key,args in text:gmatch('function '..prefix..'(%w+)%(([^)]*)%) end') do
        local fn=rawget(mod,key)
        assert(type(fn)=='function' and not names[key],prefix..key)
        local info=debug.getinfo(fn,'u')
        local _,arity=args:gsub('%w+[_%w]*','')
        if not info.isvararg then
            assert(info.nparams==arity+self,'parameter count for '..prefix..key)
        end
        names[key]=true
        count=count+1
    end
    for k,v in pairs(mod) do
        if type(v)=='function' then assert(names[k],'Missing declaration for '..prefix..k) end
    end
    return count
end
local core=verify('Core%.',aw,0)
local methods=verify('Client:',client,1)
-- Function coverage alone cannot detect missing fields on a returned object.
if aw.check('anvilweave','^1.54.24') then
    local m=aw.mod('sdk_test')
    m:cancelInventoryChanges('never_started') -- initialize metrics without starting a scan
    local metrics=assert(m:scanMetrics().inventory)
    local block=assert(text:match('class AW%.InventoryScanMetrics\r?\n(.-)\r?\n\r?\n'))
    local fields={}
    for key,kind in block:gmatch('@field ([%w_]+)%?? ([^%s]+)') do
        assert(not fields[key],'Duplicate inventory metric '..key)
        fields[key]=kind
    end
    local count=0
    for key,value in pairs(metrics) do
        local kind=math.type(value) or type(value)
        if kind=='table' then kind='table<string,integer>' end
        assert(fields[key]==kind,('Inventory metric %s expected %s, got %s'):format(key,kind,tostring(fields[key])))
        count=count+1
    end
    assert(count>0 and fields.native_created=='boolean' and fields.proof_failures=='integer')
    local receipt=assert(text:match('class AW%.WorkOrderReceipt\r?\n(.-)\r?\n\r?\n'))
    assert(receipt:find('@field kind? ',1,true) and receipt:find('@field session_only? boolean',1,true))
    assert(not receipt:find('@field changes_world ',1,true) and not receipt:find('@field reversible ',1,true))
    local function result(name)
        return assert(text:match('@return ([^%s]+) result[^\n]*\n[^\n]*\nfunction Client:'..name..'%('))
    end
    assert(result('actionStatus'):find('AW.WorkOrderReceipt',1,true))
    assert(result('executeAction'):find('AW.WorkOrderReplay',1,true))
    print(('SDK inventory fields verified: %d metrics, receipt and replay result types.'):format(count))
end
for k,v in pairs(aw) do
    if k=='VERSION' or k:match('API$') then
        assert(text:find('---@field '..k..' '..(type(v)=='string' and 'string' or 'integer'),1,true),k)
    end
end
for event in text:gmatch("%-%-%-| '([^']+)'") do
    assert(not aw.mod('sdk_test'):isListening(event,'check'),event)
end
print(('SDK declarations verified: %d core functions, %d client methods.'):format(core,methods))
