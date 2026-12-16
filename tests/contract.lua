-- API 1 is additive during 1.x. Existing method names, event names, and
-- client data paths are part of the public contract.
local loaded = false
local modules, store, output = {}, {}, {}
SC_MAP_LOADED, SC_MAP_UNLOADED, SC_WORLD_UNLOADED, SC_PAUSED, SC_UNPAUSED = 1,2,3,4,5
local function in_game() return loaded end
dfhack = {
    onStateChange={}, isMapLoaded=in_game, isSiteLoaded=in_game,
    world={isFortressMode=in_game}, printerr=error,
    getDFVersion=function() return 'mock-df' end,
    getDFHackVersion=function() return 'mock-dfhack' end,
    persistent={
        getSiteData=function(key, default) return store[key] or default end,
        saveSiteData=function(key, value) store[key] = value end,
        deleteSiteData=function(key) store[key] = nil end,
    },
}
local function load_script(name, as_module, ...)
    local env = setmetatable({
        dfhack_flags={module=as_module}, qerror=error,
        print=function(msg) output[#output+1] = msg end,
    }, {__index=_G})
    local path = 'mod/anvilweave/scripts_modinstalled/'..name..'.lua'
    assert(loadfile(path,'t',env))(...)
    return env
end
function reqscript(name)
    if not modules[name] then modules[name] = load_script(name,true) end
    return modules[name]
end
local function command(...) load_script('anvilweave',false,...) end
local aw = reqscript('anvilweave')
local function methods(object, list)
    for key in list:gmatch('%S+') do
        assert(type(object[key])=='function', 'Missing API 1 function '..key)
    end
end
assert(aw.VERSION:match('^1%.') and aw.API==1 and aw.BUFF_API==1
    and aw.REGISTRY_API==1 and aw.UI_API==1 and aw.INDUSTRY_API==1)
assert(aw.COOP_API==1 and aw.check('anvilweave','^1.1.0'))
assert(aw.CLAIM_API==1 and aw.check('anvilweave','^1.1.1'))
assert(aw.CLAIM_MANY_API==1)
assert(aw.SETTINGS_API==1 and aw.check('anvilweave','^1.2.0'))
assert(aw.DIAGNOSTICS_API==1 and aw.PERFORMANCE_API==1 and aw.WORK_API==1)
assert(aw.BEHAVIOR_API==1 and type(aw.behavior)=='function')
assert(aw.LIFE_API==1)
assert(aw.SOCIAL_API==1)
assert(aw.RELATIONSHIP_API==1 and aw.check('anvilweave','^1.3.0'))
assert(aw.MEMORY_API==1 and aw.check('anvilweave','^1.4.0') and not pcall(command,'memories','1'))
assert(aw.SPATIAL_API==1 and aw.check('anvilweave','^1.5.0') and not pcall(command,'nearby','1'))
assert(aw.NEEDS_API==1 and aw.check('anvilweave','^1.6.0') and not pcall(command,'needs','1'))
assert(aw.PERSONALITY_API==1 and aw.check('anvilweave','^1.7.0') and not pcall(command,'personality','1'))
assert(aw.SKILLS_API==1 and aw.check('anvilweave','^1.8.0') and not pcall(command,'skills','1'))
assert(aw.DISPATCH_API==1 and aw.check('anvilweave','^1.9.0') and not pcall(command,'events','1'))
assert(type(aw.dispatchStats)=='function' and not pcall(aw.dispatchStats))
assert(aw.TRIGGER_API==1 and aw.check('anvilweave','^1.10.0') and not pcall(command,'triggers','1'))
assert(aw.SAMPLING_API==1 and aw.check('anvilweave','^1.11.0'))
assert(aw.INTERACTION_API==1 and aw.check('anvilweave','^1.12.0') and not pcall(command,'interactions'))
assert(aw.NOTIFICATION_API==1 and aw.check('anvilweave','^1.16.0') and not pcall(aw.notifications))
assert(aw.HOTKEY_API==1 and aw.check('anvilweave','^1.17.0') and not pcall(aw.hotkeys))
assert(aw.LOCALIZATION_API==1 and aw.check('anvilweave','^1.18.0') and not pcall(aw.languages))
assert(aw.PANEL_API==1 and aw.check('anvilweave','^1.19.0') and not pcall(aw.panels))
assert(aw.DEBUG_API==1 and aw.check('anvilweave','^1.20.0') and not pcall(aw.debugSnapshot))
assert(aw.check('anvilweave','^1.21.0'))
assert(aw.WORLD_API==1 and aw.check('anvilweave','^1.22.0') and not pcall(aw.world))
assert(aw.INVENTORY_API==1 and aw.check('anvilweave','^1.23.0') and not pcall(aw.inventory))
assert(aw.BUILDING_API==1 and aw.check('anvilweave','^1.24.0') and not pcall(aw.buildingStatus))
assert(aw.JOB_API==1 and aw.check('anvilweave','^1.25.0') and not pcall(aw.jobStatus))
assert(aw.TERRAIN_API==1 and aw.check('anvilweave','^1.26.0') and not pcall(aw.terrainStatus))
assert(aw.AGRICULTURE_API==1 and aw.check('anvilweave','^1.27.0') and not pcall(aw.agriculture))
assert(aw.COMPAT_API==1 and aw.check('anvilweave','^1.28.0'))
methods(aw,'probe compatibility')
assert(aw.PACK_MANAGER_API==1 and aw.check('anvilweave','^1.41.0'))
assert(aw.check('anvilweave','^1.48.0') and aw.SCRIPT_INFO_API==1 and type(aw.scriptInfo)=='function')
assert(aw.check('anvilweave','^1.47.0') and aw.CARGO_API==1)
assert(aw.check('anvilweave','^1.46.0') and aw.DISCOVERY_API==1 and type(aw.discovery)=='function')
assert(aw.check('anvilweave','^1.45.0') and aw.REMOTE_API==1 and aw.MESSAGE_API==1)
assert(aw.check('anvilweave','^1.44.0'))
assert(aw.DELIVERY_API==1 and aw.check('anvilweave','^1.43.0') and type(aw.fortressIdentity)=='function')
assert(aw.INTEROP_API==1 and aw.check('anvilweave','^1.42.0'))
assert(aw.RESOURCE_API==1 and aw.check('anvilweave','^1.40.0'))
methods(aw,'resourceStatus')
assert(#aw.resourceStatus().entries==0)
assert(aw.AUDIO_API==1 and aw.check('anvilweave','^1.39.0'))
assert(aw.ANIMATION_API==1 and aw.check('anvilweave','^1.38.0'))
assert(aw.ASSET_API==1 and aw.check('anvilweave','^1.37.0'))
assert(aw.WINDOW_API==1 and aw.check('anvilweave','^1.36.0'))
assert(aw.HUD_API==1 and aw.check('anvilweave','^1.35.0'))
assert(aw.INPUT_API==1 and aw.check('anvilweave','^1.34.0'))
assert(aw.RENDER_API==1 and aw.check('anvilweave','^1.33.0'))
assert(aw.OBJECT_API==1 and aw.check('anvilweave','^1.32.0'))
assert(aw.HOST_API==1 and aw.COMPONENT_API==1 and aw.check('anvilweave','^1.30.0'))
methods(aw,'hostProfiles components isFortressLoaded mapSize smoothMovement')
assert(aw.LIFECYCLE_API==1 and aw.check('anvilweave','^1.29.0'))
methods(aw,'lifecycle restart stop')
methods(aw,'debugSnapshot debugReport setTrace')
assert(aw.language()=='en' and not pcall(aw.setLanguage,'zh'))
assert(type(aw.interactions)=='function' and not pcall(aw.interactions))
assert(type(aw.triggerStats)=='function' and not pcall(aw.triggerStats))
assert(not pcall(aw.behavior) and not pcall(command,'behavior'))
methods(aw, 'mod register unregister check diagnose diagnostics show tryMod profile performance claims workload invalidateCache')
assert(not pcall(aw.workload) and not pcall(aw.invalidateCache) and not pcall(command,'work'))
assert(not pcall(aw.performance) and not pcall(command,'performance'))
command('doctor')
assert(output[1]:find('mock%-dfhack') and not pcall(command,'buffs'))
command('diagnostics')
assert(output[#output]:find('No blocking',1,true) and not pcall(command,'diagnostics','id','extra'))
aw.register('contract_diag', {version='1.0.0',requires={unknown='*'}})
command('diagnostics','contract_diag')
assert(output[#output-1]:find('[ERROR] missing',1,true) and output[#output]:find('unknown',1,true))
aw.unregister('contract_diag')
assert(not pcall(aw.mod,'legacy',1))
assert(not modules['internal/anvilweave/manager'] and not modules['internal/anvilweave/stock'])
loaded = true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
local legacy = aw.mod('legacy',1)
assert(legacy==aw.mod('legacy') and not aw.check('legacy'))
methods(legacy, 'world clock weather onDate offDate')
methods(legacy, 'onItem watchStock offStock')
methods(legacy, 'onBuilding buildingState buildingContains buildingTiles buildingWorkerIds buildingItemIds')
methods(legacy, 'jobInfo jobs hauls jobIssues jobHistory onJob')
methods(legacy, [[log get set delete config configure resetConfig
    logAt watch unwatch
    notify notifications readNotification clearNotifications
    hotkey hotkeys removeHotkey
    slider toggle dropdown progress status list controlValue setControl resetControl removeControl showPanel
    t
    relationship relationships recentContacts hasRelationship
    remember memories lastMemory forgetMemories
    distance nearbyUnits nearbyBuildings zonesAt roomsAt sharedRoom watchRange unwatchRange
    needs need watchNeed unwatchNeed
    personality trait preferences interests likes dislikes
    profession skills skill bestSkill skillGap jobSkill workersFor
    post cancelPost pickEvent recordEvent
    trigger untrigger
    interact finishInteraction cancelInteraction interactionFor isInteracting
    tab removeTab button removeButton showTab openSettings window
    unit selected citizens unitState unitsWithState isMoving isWorking isSleeping isResting isDrinking isEating
    isTalking isSocializing stress latestEmotion stat preview buff buffMany unbuff clearBuffs
    item selectedItem material itemInfo items countItems
    cachedCountItems cachedBuildingIds cachedCitizenIds countItemsAsync task cancelTask
    building selectedBuilding buildingAt jobBuilding buildingInfo buildings
    on onProduction onReaction off after every cancel clear isListening
    inspectDelivery deliveryStock checkReceipt reserveItem cancelDelivery dispatchItem
    deliveryStatus verifyDelivery approveDelivery receiveDelivery
    cargoCapabilities cargoStock planCargo checkCargo preflightCargo bindRemoteCargo checkRemoteCargo importRemoteCargo
    shareData shareConfig unshare readShared sharedKeys onShared offShared
    feature removeFeature enabled setEnabled importConfig listen unlisten emit
    provide withdraw call claim release holder owns claimMany releaseMany ownsMany
    option optionValue setOption resetOption removeOption]])
for _, event in ipairs({'map.paused','map.unpaused','unit.death','job.completed',
        'production.completed','reaction.product','item.created','building.changed'}) do
    assert(legacy:off(event,'missing')==false)
end
store['anvilweave/legacy/saved'] = {value=false}
assert(legacy:get('saved',true)==false)
legacy:set('data',{items={4,5}})
assert(store['anvilweave/legacy/data'].value.items[2]==5)
local declaration = {version='1.0.0',requires={anvilweave='^1.0.0'},
                     config={enabled={default=true}}}
aw.register('current',declaration)
store['anvilweave.settings/current'] = {version=1,values={enabled=false}}
assert(aw.mod('current'):config('enabled')==false)
local pair={'layer','pose'}
assert(legacy:claimMany(pair,10))
assert(aw.mod('current'):claim('pose',20))
assert(not legacy:ownsMany(pair) and not legacy:holder('layer'))
command('claims')
assert(output[#output]:find('needs pose from current',1,true))
assert(aw.mod('current'):release('pose') and legacy:ownsMany(pair))
-- A waiting client can cancel only its own request. Releasing the
-- complete set in either order transfers every member to the next owner.
local current=aw.mod('current')
assert(not current:releaseMany(pair) and legacy:ownsMany(pair))
assert(not current:claimMany(pair,5))
assert(current:releaseMany(pair) and not current:releaseMany(pair))
assert(legacy:ownsMany(pair) and not legacy:releaseMany({'pose'}))
assert(not current:claimMany(pair,5))
assert(legacy:releaseMany({'pose','layer'}) and current:ownsMany(pair))
assert(not legacy:releaseMany(pair) and current:ownsMany(pair))
local fired = false
legacy:on('map.paused','keep',function() fired=true end)
assert(not pcall(command,'clear','legacy','extra'))
dfhack.onStateChange.anvilweave(SC_PAUSED)
assert(fired and not pcall(command,'purge','--all','extra'))
loaded = false
dfhack.onStateChange.anvilweave(SC_MAP_UNLOADED)
assert(not pcall(legacy.ownsMany,legacy,pair))
loaded = true
dfhack.onStateChange.anvilweave(SC_MAP_LOADED)
assert(not pcall(legacy.get,legacy,'data') and aw.mod('legacy'):get('data').items[1]==4)
local fresh=aw.mod('current')
assert(fresh:claimMany(pair,5))
assert(not pcall(current.releaseMany,current,pair) and fresh:ownsMany(pair))
assert(fresh:releaseMany(pair) and #aw.claims()==0)
print('AnvilWeave API 1 contract tests passed')
