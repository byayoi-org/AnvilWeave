# AnvilWeave API 1 功能索引

对应1.49.1 和 1.49.0，使用 SDK 0.6.3。两版的公开接口清单相同。[审校结论与适用范围](AUDIT-1.49.1.md) · [作者手册](mod/anvilweave/README.md) · [SDK](sdk/README.md)

下表按用途列出全部入口。点击功能分组可查看该组的参数和返回值声明。在已加载的要塞里，`aw` 是 `reqscript('anvilweave')` 的结果，`m` 是 `aw.mod('my_mod', 1)` 返回的客户端。前者用点号，后者用冒号。切档后须重新取得客户端。涉及受控写入的操作另有登记、宿主、授权和状态要求。

## 核心函数（57）

| 功能 | 入口 |
|---|---|
| [资源包、声音与绘制状态](sdk/editor/api.lua#L3113) | `aw.resourceStatus` `aw.audioStatus` `aw.animationStatus` `aw.assetStatus` `aw.windowStatus` `aw.hudStatus` `aw.inputStatus` `aw.renderStatus` |
| [登记、依赖、发现与诊断](sdk/editor/api.lua#L3154) | `aw.register` `aw.unregister` `aw.check` `aw.diagnose` `aw.discovery` `aw.scriptInfo` `aw.diagnostics` `aw.audit` |
| [存储、通知、语言、插件与面板](sdk/editor/api.lua#L3191) | `aw.storage` `aw.notifications` `aw.hotkeys` `aw.language` `aw.setLanguage` `aw.languages` `aw.pluginStatus` `aw.plugins` `aw.panels` |
| [世界、要塞身份与产业状态](sdk/editor/api.lua#L3228) | `aw.world` `aw.fortressIdentity` `aw.inventory` `aw.buildingStatus` `aw.jobStatus` `aw.terrainStatus` `aw.agriculture` |
| [宿主、组件与能力判断](sdk/editor/api.lua#L3259) | `aw.hostProfiles` `aw.components` `aw.isFortressLoaded` `aw.mapSize` `aw.smoothMovement` `aw.probe` `aw.compatibility` |
| [生命周期、调试与管理中心](sdk/editor/api.lua#L3293) | `aw.lifecycle` `aw.stop` `aw.restart` `aw.debugSnapshot` `aw.setTrace` `aw.debugReport` `aw.show` |
| [取得客户端、资源归属与性能观测](sdk/editor/api.lua#L3330) | `aw.mod` `aw.tryMod` `aw.claims` `aw.profile` `aw.performance` `aw.triggerStats` `aw.interactions` `aw.dispatchStats` `aw.workload` `aw.behavior` `aw.invalidateCache` |

## 客户端方法（269）

| 功能 | 入口 |
|---|---|
| [资源绑定、声音、动画与图片](sdk/editor/api.lua#L1501) | `m:useResources` `m:releaseResources` `m:registerSound` `m:playSound` `m:stopSound` `m:setSoundVolume` `m:removeSound` `m:playAnimation` `m:pauseAnimation` `m:resumeAnimation` `m:seekAnimation` `m:stopAnimation` `m:registerImage` `m:removeImage` |
| [窗口、HUD、输入和坐标](sdk/editor/api.lua#L1583) | `m:openWindow` `m:closeWindow` `m:focusWindow` `m:selectWindowTab` `m:resetWindow` `m:showHud` `m:hideHud` `m:activateInput` `m:blurInput` `m:onRender` `m:offRender` `m:viewport` `m:mapToScreen` `m:screenToMap` `m:closeWindows` |
| [日志、调试、翻译和通知](sdk/editor/api.lua#L1658) | `m:log` `m:logAt` `m:watch` `m:unwatch` `m:t` `m:notify` `m:notifications` `m:readNotification` `m:clearNotifications` |
| [持久数据、预览、恢复与配置](sdk/editor/api.lua#L1706) | `m:get` `m:set` `m:delete` `m:previewData` `m:recoverData` `m:previewConfig` `m:recoverConfig` `m:config` `m:configure` `m:resetConfig` `m:importConfig` |
| [功能开关与选项](sdk/editor/api.lua#L1754) | `m:feature` `m:option` `m:optionValue` `m:setOption` `m:resetOption` `m:removeOption` `m:enabled` `m:setEnabled` `m:removeFeature` |
| [标签、面板、控件和快捷键](sdk/editor/api.lua#L1794) | `m:tab` `m:removeTab` `m:button` `m:removeButton` `m:showTab` `m:openSettings` `m:window` `m:slider` `m:toggle` `m:dropdown` `m:progress` `m:status` `m:list` `m:controlValue` `m:setControl` `m:resetControl` `m:removeControl` `m:showPanel` `m:hotkey` `m:removeHotkey` `m:hotkeys` |
| [安全引用、居民、位置与房间](sdk/editor/api.lua#L1915) | `m:objectRef` `m:resolveRef` `m:unit` `m:selected` `m:citizens` `m:unitState` `m:unitsWithState` `m:distance` `m:nearbyUnits` `m:nearbyBuildings` `m:zonesAt` `m:roomsAt` `m:sharedRoom` |
| [社交关系和记忆](sdk/editor/api.lua#L1976) | `m:relationship` `m:hasRelationship` `m:relationships` `m:recentContacts` `m:remember` `m:memories` `m:lastMemory` `m:forgetMemories` |
| [压力、职业、技能、性格与需求](sdk/editor/api.lua#L2020) | `m:stress` `m:profession` `m:skills` `m:skill` `m:bestSkill` `m:skillGap` `m:jobSkill` `m:workersFor` `m:personality` `m:trait` `m:preferences` `m:interests` `m:likes` `m:dislikes` `m:needs` `m:need` `m:latestEmotion` |
| [行为状态、属性和临时效果](sdk/editor/api.lua#L2104) | `m:isMoving` `m:isWorking` `m:isTalking` `m:isSocializing` `m:isEating` `m:isDrinking` `m:isSleeping` `m:isResting` `m:stat` `m:preview` `m:buff` `m:buffMany` `m:unbuff` `m:clearBuffs` |
| [物品与材料](sdk/editor/api.lua#L2172) | `m:item` `m:selectedItem` `m:material` `m:itemInfo` |
| [本地单件交付](sdk/editor/api.lua#L2191) | `m:inspectDelivery` `m:deliveryStock` `m:checkReceipt` `m:reserveItem` `m:cancelDelivery` `m:dispatchItem` `m:deliveryStatus` `m:verifyDelivery` `m:approveDelivery` `m:receiveDelivery` |
| [批量清单、预检与授权导入](sdk/editor/api.lua#L2266) | `m:cargoCapabilities` `m:cargoStock` `m:planCargo` `m:checkCargo` `m:preflightCargo` `m:bindRemoteCargo` `m:checkRemoteCargo` `m:importRemoteCargo` |
| [远端授权与交付状态](sdk/editor/api.lua#L2335) | `m:relayStatus` `m:bindRemote` `m:cancelRemote` `m:dispatchRemote` `m:verifyRemote` `m:remoteRequest` `m:checkRemote` `m:importRemote` `m:approveRemote` `m:receiveRemote` `m:remoteStatus` `m:freezeRemote` |
| [可选异步消息](sdk/editor/api.lua#L2434) | `m:sendMessage` `m:messageStatus` `m:cancelMessage` `m:onMessage` `m:offMessage` `m:messagePump` |
| [物品清单、建筑和所属工坊](sdk/editor/api.lua#L2473) | `m:items` `m:countItems` `m:building` `m:selectedBuilding` `m:buildingAt` `m:buildingInfo` `m:buildingContains` `m:buildingTiles` `m:buildingItemIds` `m:buildingWorkerIds` `m:buildingState` `m:buildings` `m:jobBuilding` |
| [缓存、后台任务与异步统计](sdk/editor/api.lua#L2533) | `m:cachedCountItems` `m:cachedBuildingIds` `m:cachedCitizenIds` `m:task` `m:cancelTask` `m:countItemsAsync` |
| [只读共享及订阅](sdk/editor/api.lua#L2563) | `m:shareData` `m:shareConfig` `m:unshare` `m:readShared` `m:sharedKeys` `m:onShared` `m:offShared` |
| [跨模组消息、服务和调度](sdk/editor/api.lua#L2612) | `m:listen` `m:unlisten` `m:emit` `m:provide` `m:withdraw` `m:call` `m:post` `m:cancelPost` `m:recordEvent` `m:pickEvent` |
| [单项与多项资源申请](sdk/editor/api.lua#L2672) | `m:claim` `m:release` `m:owns` `m:holder` `m:claimMany` `m:releaseMany` `m:ownsMany` |
| [多单位互动](sdk/editor/api.lua#L2711) | `m:interact` `m:finishInteraction` `m:cancelInteraction` `m:interactionFor` `m:isInteracting` |
| [世界、时间、天气和对象监听](sdk/editor/api.lua#L2735) | `m:world` `m:clock` `m:weather` `m:onDate` `m:offDate` `m:onItem` `m:onBuilding` |
| [耕地、作物与植被](sdk/editor/api.lua#L2771) | `m:farms` `m:farm` `m:crops` `m:onFarm` `m:plantSpecies` `m:plantingInfo` `m:plantAt` `m:plants` `m:watchPlants` `m:unwatchPlants` `m:plantStatus` |
| [能力探测与降级](sdk/editor/api.lua#L2823) | `m:canUse` `m:withFeature` |
| [地图、地形及区域监听](sdk/editor/api.lua#L2834) | `m:mapFocus` `m:tile` `m:areaAround` `m:tiles` `m:watchArea` `m:unwatchArea` `m:areaStatus` |
| [任务、搬运、工作记录与库存](sdk/editor/api.lua#L2872) | `m:onJob` `m:jobInfo` `m:jobs` `m:hauls` `m:jobIssues` `m:jobHistory` `m:watchStock` `m:offStock` |
| [事件、生产、范围、需求与定时清理](sdk/editor/api.lua#L2915) | `m:on` `m:off` `m:isListening` `m:onProduction` `m:onReaction` `m:watchRange` `m:unwatchRange` `m:watchNeed` `m:unwatchNeed` `m:trigger` `m:untrigger` `m:after` `m:every` `m:cancel` `m:clear` |

## 标准事件（83）

涵盖内置事件及事件别名。自定义主题、通知回调和触发器单独管理。采样事件的时效和可用性取决于已加载的宿主与采样策略。

| 类别 | 事件名 |
|---|---|
| time | `time.hour` `time.day` `time.month` `time.season` `time.year` `time.dawn` `time.dusk` |
| weather | `weather.change` `weather.rain.start` `weather.rain.stop` `weather.snow.start` `weather.snow.stop` |
| item | `item.moved` `item.container` `item.stack` `item.wear` `item.rotten` `item.consumed` `item.destroyed` `item.created` |
| building | `building.created` `building.completed` `building.removed` `building.changed` |
| workshop | `workshop.start` `workshop.stop` `workshop.idle` `workshop.queue` `workshop.state` |
| job | `job.created` `job.assigned` `job.started` `job.waiting` `job.suspended` `job.resumed` `job.stalled` `job.finished` `job.cancelled` `job.ended` `job.completed` |
| haul | `haul.started` `haul.delivered` |
| map | `map.paused` `map.unpaused` |
| unit | `unit.death` `unit.move.start` `unit.move.step` `unit.move.stop` `unit.move.turn` `unit.move.zchange` `unit.job.change` `unit.work.start` `unit.work.change` `unit.work.stop` `unit.work.complete` `unit.eat.start` `unit.eat.stop` `unit.drink.start` `unit.drink.stop` `unit.sleep.start` `unit.sleep.stop` `unit.rest.start` `unit.rest.stop` `unit.talk.start` `unit.talk.stop` `unit.social.start` `unit.social.stop` `unit.social.change` `unit.stress.change` `unit.stress.category` `unit.emotion.new` `unit.skill.levelup` `unit.profession.change` |
| production | `production.completed` |
| reaction | `reaction.product` |
| interaction | `interaction.start` `interaction.end` |
| crop | `crop.sown` `crop.growth` `crop.mature` `crop.harvested` `crop.removed` |
| farm | `farm.changed` |

## 版本常量（63）

所有常量取值为 1，含总版本标识 `aw.API`。常量表示接口版本。可选组件和宿主的实际可用性应在运行时另行检查。

`aw.API` `aw.BUFF_API` `aw.REGISTRY_API` `aw.UI_API` `aw.INDUSTRY_API` `aw.COOP_API` `aw.CLAIM_API` `aw.CLAIM_MANY_API` `aw.HANDOFF_API` `aw.AVAILABILITY_API`

`aw.SETTINGS_API` `aw.DIAGNOSTICS_API` `aw.PERFORMANCE_API` `aw.WORK_API` `aw.BEHAVIOR_API` `aw.LIFE_API` `aw.SOCIAL_API` `aw.RELATIONSHIP_API` `aw.MEMORY_API` `aw.SPATIAL_API`

`aw.NEEDS_API` `aw.PERSONALITY_API` `aw.SKILLS_API` `aw.DISPATCH_API` `aw.TRIGGER_API` `aw.SAMPLING_API` `aw.INTERACTION_API` `aw.AUDIT_API` `aw.PLUGIN_API` `aw.PLUGIN_CENTER_API`

`aw.STORAGE_API` `aw.NOTIFICATION_API` `aw.HOTKEY_API` `aw.LOCALIZATION_API` `aw.PANEL_API` `aw.DEBUG_API` `aw.WORLD_API` `aw.INVENTORY_API` `aw.BUILDING_API` `aw.JOB_API`

`aw.TERRAIN_API` `aw.AGRICULTURE_API` `aw.COMPAT_API` `aw.LIFECYCLE_API` `aw.HOST_API` `aw.OBJECT_API` `aw.RENDER_API` `aw.INPUT_API` `aw.HUD_API` `aw.WINDOW_API`

`aw.ASSET_API` `aw.ANIMATION_API` `aw.AUDIO_API` `aw.RESOURCE_API` `aw.PACK_MANAGER_API` `aw.INTEROP_API` `aw.DELIVERY_API` `aw.REMOTE_API` `aw.MESSAGE_API` `aw.DISCOVERY_API`

`aw.SCRIPT_INFO_API` `aw.CARGO_API` `aw.COMPONENT_API`
