<p align="center"><a href="https://byayoi.org/"><img src="mod/anvilweave/preview.png" width="136" height="136" alt="月之神社同人社区像素 Logo"></a></p>

<h1 align="center">AnvilWeave · 砧织</h1>

<p align="center">《矮人要塞》DFHack 前置依赖库 · Shared Lua library for Dwarf Fortress mods</p>
<p align="center"><strong>本模组由月之神社同人社区开发维护</strong> · <a href="https://byayoi.org/">社团官网</a> · <a href="https://github.com/byayoi-org">社团 GitHub</a></p>
<p align="center"><a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855339161">Steam 创意工坊订阅</a> · <a href="https://github.com/byayoi-org/AnvilWeave/releases/latest">手动下载</a> · <a href="mod/anvilweave/README.md">安装与 API</a> · <a href="examples/anvilweave-demo/README.md">示例 Mod</a> · <a href="LICENSE">CC BY-NC-SA 4.0</a></p>

**AnvilWeave（AW）面向整个《矮人要塞》创意工坊社区。** 我们希望让更多作者能把精力花在自己的玩法和创意上。AW 把多个模组反复需要的底层逻辑封装成简单、稳定的公开接口，让不同作者的作品更容易一起运行。

开发优先考虑能跨模组复用、减少冲突、降低入门门槛的功能。我们的目标是让作者只靠公开文档和独立示例，就能用一两行代码完成常见操作。具体玩法由各个模组决定。

AnvilWeave 让多个 Mod 共用事件监听、定时器、配置界面和存档数据。作者也可以用它叠加单位属性效果、查询物品与建筑、追踪工坊生产。

Windows 上历次验证覆盖 DF 53.17 与 DFHack 53.17-r1 或 r2，以及 DF 53.18 与 DFHack 53.18-r1。详见[兼容范围与测试结果](HOST-53.18.md)。

**[下载 1.54.26（9132）](https://github.com/byayoi-org/AnvilWeave/releases/tag/v1.54.26)** · [安装与升级](#下载安装-15426) · [English quick start](mod/anvilweave/README.md#english-quick-start)

**升级到 1.54.26**　先备份存档并关闭游戏。工坊订阅者等 Steam 下载完成后重启。手动安装时替换旧核心，只保留一份。运行 `anvilweave doctor` 确认版本和依赖。API 1 保持兼容，普通模组可离线使用，联网默认关闭。

**1.54.26 for players**　Back up your saves and restart after updating. Keep one copy of AW. Left-click the anvil next to DFHack or run `gui/anvilweave` to open the manager. Right-click for shortcuts and icon settings. Press Ctrl-L to switch the home screen language. API 1 is retained. Networking is opt-in.

## 1.54.26 · 共享数据与异常恢复

本轮修正跨页搬运、复核期间物品离场和任务队列饱和时的库存观察行为。遇到工单首次落盘失败，请保留请求号并先查证。本机观察器的增量结果带有过期标记和游戏刻年龄。SDK 补充了工坊目录接入示例与类型声明。

Inventory clients can distinguish uncertain results and interrupted subscriptions. Check the original request ID after a failed order journal write. The SDK reports the age of local observer updates and includes a Workshop-compatible example.

## 1.54.25 · 库存同步与工单追踪

当工人取走箱中的物品，或把它转到另一个箱子时，AW 会复核涉及的容器和物品。大型库存中少量物品消失时，优先核对缺失项。模组可以区分超龄、预留变化和新物品生成引起的快照过期，及时撤下不可靠的估算。

模组可以按原请求号查询工作订单进度。读档后，较长的历史记录可分批核验。证据不足时保留未知，不自动重发订单。

Mods can track production against the original work order receipt and check long journals in batches. Inventory readers recheck container moves across pages and expose the causes of stale samples. [Inventory](sdk/SIM-INVENTORY.md) · [Work orders](sdk/SIM-DIRECTIVE.md)

## 1.54.24 · 共享要塞数据与受控工单

[开发总结、实机与离线验收结果及已知限制](AUDIT-1.54.24.md)

模组可以共用居民、物品、任务、地图和生产信息。大型库存按批次读取，局部变化先供预览，再与完整扫描核对。使用这些功能的模组会在自己界面里展示结果。

在受支持的宿主上，玩家可以在暂停时逐次确认指定操作，包括创建一次性床铺订单或修改已确认且未开工订单的一项物品条件阈值。读档后只能查证旧请求，证据不全时停止并提示人工核查。普通玩家无需启用任何写入。

Mods can share fortress data and track changes without rescan loops of their own. Native edits require explicit local approval. The new one-time bed order and item threshold operations record receipts for read-only checks after a reload. [Simulation API](sdk/SIMULATION.md) · [Work orders](sdk/SIM-DIRECTIVE.md)

## 1.54.23 · 减少后台开销

减少铁砧按钮空闲时的界面查询，修复状态标记过期后仍显示的问题。多个模组可以共享行为采样结果。计时器和观察任务结束后，AW 会及时释放相关记录。

The launcher makes fewer idle UI queries and clears stale badges. Mods can share behavior samples, and AW releases completed timer and watch records sooner. See the [paired performance test guide](tools/idle-pairs.md) for a reproducible comparison.

## 1.54.22 · 在经典字符地图上绘制建筑

创意工坊版与 Windows x64 版包含可选的 Classic ASCII 0.53.0。更新后重启游戏，只保留一份 AW。使用 Windows x64、DF 53.18 和 DFHack 53.18-r1 时，保持 Classic ASCII 开启，进入要塞地图并在 DFHack 控制台输入以下命令。

| 我想做什么 | 命令 |
| --- | --- |
| 选择独立 PNG 图包，按回车启用 | `aw-art` |
| 扫描实际建筑布置，供离线制作器使用 | `aw-art scan` |
| 在中文画室内分层绘制，一笔跨过多个分区 | `aw-art edit zh` |
| 浏览保存内容和恢复稿，找回选定的 8×8 区域 | `aw-art region zh` |

[美术工具包](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/AW-Classic-ASCII-0.53.0-artist-kit.zip) · [美术作者指南](classic/ARTIST.md) · [Lua 接口](classic/README.md)

解压后打开 `开始制作.html`，可用内置示例试画。游戏画室支持 8 层、4,096 个手绘位置和 32 MiB 工程。请保留分层原稿，网页端另存合成图。大型工程的备份和完整恢复可能短暂停顿。地图图包默认关闭。标准版继续只提供 Lua 核心。

**Classic ASCII 0.53.0** is opt-in in the Workshop and Windows x64 editions for DF 53.18 with DFHack 53.18-r1. Load a fortress in Classic ASCII and use `aw-art` to select a pack, `aw-art edit` to paint or `aw-art region` to browse saved regions. The [offline art kit](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/AW-Classic-ASCII-0.53.0-artist-kit.zip) includes a Chinese editor and examples. Keep your layered original when saving a flattened copy in the browser.

## 1.54.20 · 自动兼容性巡检

更新模组后，AW 会提示哪些模组新增受阻、哪些可选功能降级，以及哪些组合值得复验。右键铁砧，在快捷菜单按 Ctrl-W 打开[版本巡检](sdk/WATCH.md)，按 Ctrl-B 只看受影响的模组。巡检不会停用模组或替换文件。

**想在更新后对比前后差异？** 在更新前打开巡检摘要，按 Enter 选择「记为基准」，确认后保存游戏。下次载入同一要塞时即可比较。没有基准时，只能查看本次载入后的变化。

在「兼容检查 → [冲突中心](sdk/COMPARE-CONFLICTS.md)」按 Ctrl-E 可确认导出完整的游戏内记录，按 Ctrl-D 对比两次检查结果。报告保存在本机，不会自动上传。

Right-click the anvil and press Ctrl-W to review compatibility. Press Ctrl-B to focus on affected mods. Before updating, record a baseline in Version watch and save the fortress to compare across sessions. Without a saved baseline, AW tracks changes during the current session only.

### 兼容性检查与更新预演

当一个前置变动导致多个模组受阻时，点击铁砧或运行 `gui/anvilweave`，打开「兼容检查」。先在[版本巡检](sdk/WATCH.md)查看改动，再用[更新预演](sdk/IMPACT.md)比较受影响的模组。[修复建议](sdk/REPAIR.md)会优先定位必需依赖，[联合修复](sdk/PLANS.md)可以比较多个前置一起调整的结果。预演只修改草稿，不会安装、替换或停用模组。

[SDK 0.6.39](sdk/README.md) 提供[只读包检查](sdk/PACKAGE-REVIEW.md)、[更新诊断](sdk/UPDATE.md)和[跨版本回放](sdk/UPGRADE.md)。已有模组可以继续使用 API 1。新接口请先检查相应的能力标志。

Open Compatibility in the manager to review version changes, trace blocked dependencies and compare changes to several mods at once. Previews use the current declarations and leave installed files untouched. Verify the target packages before updating. SDK 0.6.39 includes read-only package checks and replay tools for mod authors.

**诊断入口**　[升级自动诊断 · Update diagnosis](sdk/UPDATE.md) 介绍如何用 `anvilweave compat` 查阻塞原因，并通过 `diagnose-update.ps1` 验证是否只升级 AW 就能继续使用原包。

## 1.54.4 · 模组启停与兼容诊断

手动停用的模组在同一要塞会话中会保持停用，即使另一个同名模组临时出现又被移除。需要恢复受管服务时，可按「模组运行状态」页的提示运行 `anvilweave lifecycle <id> restart`。遇到互相矛盾的插件状态，AW 会将该插件标为未知。SDK 0.6.13 还可识别更多通过 `pcall` 和 `xpcall` 引入的依赖。

Stopped mods stay stopped across temporary ID conflicts in the same fortress session. Conflicting plugin reports now show an unknown state. SDK 0.6.13 detects more dependencies in protected Lua imports.

## 1.54.3 · 共享渲染组件

工坊版与 Windows x64 组件包均提供可选的短音效和单位渲染。Dwarf Actions 0.8.3 与 Dwarf Walking 0.2.16 可以直接使用 AW 中的渲染器。完整动画需要 SDL 2D 和 DFHack 的 smooth-movement 插件。点击铁砧或运行 `gui/anvilweave` 检查兼容性。依赖 AW 的纯脚本模组无需调用原生组件。

The Workshop download and the Windows x64 package include optional audio and unit renderers. Full animation requires SDL 2D and DFHack’s smooth-movement plugin. For a Lua-only installation, choose the standard ZIP on GitHub. Keep a single copy of AW.

## 1.54.1 · 工具栏与管理中心

在 DFHack 中运行 `gui/anvilweave`。进入要塞后，也可左键点击 DFHack 右侧的铁砧打开管理中心，右键调整图标和受阻红点。点顶栏的「受阻」排查依赖，或从「模组设置」进入各模组提供的面板。点击放大镜或按 Ctrl-F 搜索模组 ID、英文页面名和常用拼音，按 Esc 返回原列表。首页支持英文、简体中文和繁体中文。模组作者可用两行代码添加开关和滑块。见[管理中心使用与接入说明](UI-1.50.0.md)。

## 给模组作者 · 小队名册与战备检查

- 查询要塞现有小队的成员、值勤、装备缺口、弹药分配与实际携带情况，观察本次要塞会话内编制和军令的变化。
- 通过 `m:planExpeditions(selections)` 一次复核 1 至 8 支小队的状态和资源占用，逐队查看阻断原因。预检不会派兵，也不会阻止玩家使用原版命令。
- [SDK 接入说明](sdk/MILITARY.md) · [批量预检示例](sdk/military/batch-example.lua) · [验证范围和限制](MILITARY-1.54.0.md)

## 1.49.1 · 模组协作与切档稳定性

切换要塞后，旧回调不会再阻塞新要塞的事件和互动。修复了模组停止后仍占用资源的问题，统一了手动动画的占用提示，完善了订单续签和冲突记录隔离。API 1 保持兼容，联网仍默认关闭。查看[审校报告与待验证项](AUDIT-1.49.1.md)和[完整接口索引](API-1.49.1.md)。

## 1.49.0 · 扩展材料与旧凭据兼容

AWX2 现在可识别 30 种普通材料。每批仍限 5 行、8 件，实际支持范围取决于两端世界和签发服务。修复了旧预览版凭据可能引起的误冻结，保留 API 1。详见[升级说明与测试范围](CARGO-1.49.0.md)和[接口文档](sdk/CARGO.md)。

**使用过跨安装交付的玩家请先备份双方存档和对应账本。** 使用扩展材料后请勿降级。已冻结的交付不会自动解冻，请保留双方记录并核对，避免重复发货。

本版的原创代码、文档及 SDK 模板采用 [CC BY-NC-SA 4.0](LICENSE)。第三方组件遵循各自的许可。

## 1.48.1 · 资源交接与回档恢复

修复资源交接挂起干扰切档、成组抢占被否决后丢失恢复记录，以及旧版单件交付的回档预留、冻结与过期校验问题。保留 API 1，普通模组继续离线使用。详见[自查、复现与验证范围](AUDIT-1.48.1.md)。

后续验证已固定 1.48.1 原包，并复测单件、批量交付、回档冻结、保存前中断和两个示例仅升级 AW 的行为。查看[发布与实机记录](RELIABILITY-1.48.1.md)、[原包跨宿主验证](PORTABILITY.md)及[独立作者试用任务](AUTHOR-TRIAL.md)。

## 跨模组冲突核对

冲突中心会区分 AW 阻塞、可观测的入口和版本变化、需验证的线索、参考信息与证据不足。用 `anvilweave review-export` 将一次游戏内检查导出为新文件，再通过 [SDK](sdk/COMPARE-CONFLICTS.md) 比较更新前后的变化。

`anvilweave ui conflicts` 打开[冲突中心](sdk/CONFLICTS.md)，统一查看 AW 声明、当前脚本和快捷键、可选的离线样本。`anvilweave review [package_id]` 按包输出同样的证据。无需安装 SDK 即可查看游戏内诊断。

运行 `anvilweave conflicts` 查看未登记模组间的潜在快捷键重叠，核对命令和适用界面。用 SDK [离线对照](sdk/PACKAGE-REVIEW.md) 的 `-Summary` 检查多个模组的 [RAW 定义](sdk/RAW-REVIEW.md)、[状态回调键和按键声明](sdk/BINDING-REVIEW.md)，按文件和行号复核。游戏内扫描不会读取脚本正文，离线工具也不会执行待查脚本。

## 未登记模组的只读诊断

`anvilweave conflicts [package_id]` 查看跨包同名命令、遮蔽方向和版本差异。`anvilweave ui discovery` 可从依赖诊断跳转，按实际挂载来源判断。检查不执行第三方脚本，不主动修改加载顺序或存档。详见[接口与判据](sdk/DISCOVERY.md)及[离线多目录对照](sdk/PACKAGE-REVIEW.md)。

## 1.48.0 · 未登记模组的兼容适配

用 `anvilweave script-info 包ID 入口名` 查看 DFHack 实际选中的顶层脚本版本、挂载范围、字节数与 SHA-256。核心只做读取。SDK 的 `lab/` 提供一个独立适配器与两个无需 AW 的示例。经过审阅且能读回状态的脚本可在玩家确认后启停和恢复。没有控制接口的命令只能查看诊断。

[只读接口与实验步骤](sdk/SCRIPT-INFO.md) · [兼容范围与验收记录](LEGACY-1.48.0.md)

## 1.47.0 · 多货物与批量交付

已登记的模组可使用 `m:cargoStock()` 查询可用库存，使用 `m:planCargo(lines)` 选取本地物品。AWX2 为一整份规范货单签发授权，每件分别记录进度。首次支持 5 种规格，每批上限 8 件。跨安装操作需要主动启用可选组件。旧版 AWX1 仍可处理单铁锭。

[SDK 与迁移说明](sdk/CARGO.md) · [参考签发协议](relay/CARGO.md) · [测试范围](CARGO-1.47.0.md)

## 1.46.0 · 模组发现与脚本冲突排查

使用 `anvilweave ui discovery` 或 `anvilweave discover [package_id]` 查看 DFHack 选中的模组包、已挂载的顶层 Lua 脚本与当前世界启用状态。AW 按实际脚本来源匹配声明，提示同名入口被遮蔽、同名包未满足依赖等情况。仅在查询时读取，不修改模组或注册状态。

[SDK 0.6.39 接入说明](sdk/DISCOVERY.md) · [验证范围与接管边界](DISCOVERY-1.46.0.md)

## 1.45.0 · 跨安装交付与可选消息

[AWX1](sdk/REMOTE.md) 为不同安装目录中的模组提供单向交付、授权预检、唯一领取和回执核对。首版仅接受一块普通铁锭。[AWM1](sdk/MESSAGING.md) 独立支持异步普通消息。API 1 和本地交付入口保持兼容，标准包离线运行。联网默认关闭，需要玩家选择受信服务并单独授权。当前只提供[隔离测试适配器与模拟签发服务](relay/README.md)。

[17 项任务与 8 组验收记录](REMOTE-1.45.0.md)包含双目录实机结果、故障恢复和未测范围。

## 1.44.0 · 可靠性与独立接入

[离线接入指南](sdk/CLIENT-TEST.md)介绍如何用同一份模组 ZIP 检查正反向加载、可选依赖和切档。SDK 增加两个能独立安装的[共享示例](sdk/COMPATIBILITY.md#interop)。在游戏里用 `anvilweave diagnostics stock_board` 查看等待原因、版本差异和近期监听故障。已有 API 1 和存档格式保持兼容。

[本轮验证记录](RELIABILITY-1.44.0.md)区分实机、模拟宿主和外部作者验证。

## 1.43.0 · 单件物品交接

面向仓库、任务等模组提供库存可交付性检查、货单预检、软预留和受控交接。首个标准物品为普通铁锭。主包保持离线，跨世界确认依赖同一安装目录内独立于存档的记录。模组自行决定业务规则和本地确认流程。请参阅 [SDK 0.6.39 调用示例及失败原因](sdk/COMPATIBILITY.md#delivery)、[物品交接说明](mod/anvilweave/README.md#143-单件物品交接)及[验收范围](DELIVERY-1.43.0.md)。

## 1.42.0 · 跨模组只读数据与配置订阅

果园用 `m:shareConfig('target')` 公开一个采收目标。看板把果园列为可选依赖，调用 `m:onShared('orchard','target','display',fn,'^1.0.0')` 就能跟随玩家调整目标。果园缺席时，看板可独立运行，恢复后自动收到新值。普通数据也能以副本共享。

[跨模组验证记录](INTEROP-1.42.0.md)涵盖读取与订阅。接入新功能请检查 `aw.INTEROP_API == 1`。参见 [SDK 的两个模组示例](sdk/COMPATIBILITY.md#interop)和[接口说明](mod/anvilweave/README.md#142-跨模组只读数据与配置订阅)。

## 1.41.0 · 玩家资源包管理中心

进入要塞后运行 `anvilweave ui packs`。选中资源包按 Enter 开关，Ctrl-H 调整优先级，Ctrl-E 查看包内条目。选中单项后按 Ctrl-P 对比不同来源，按 Enter 选择自动、原版或指定的包。Ctrl-D 经确认后恢复本要塞全部资源包的默认设置。**保存游戏后，选择随要塞保留。**

例如，想保留[月铃](examples/luna-chimes/README.md)的动画和西语译文，同时使用演示模组原来的提示音，在 `anvilweave_demo/sounds/notice` 上选择 `Original / anvilweave_demo` 即可。两个包互相冲突时，也可以从 Diagnostics 直接进入 Packs 处理。

已按 1.40 资源清单接入的包可以直接参与管理。作者可用 `aw.PACK_MANAGER_API == 1` 检测管理功能，调用 `aw.resourceStatus(id)` 查看来源、优先级与单项选择。详见[操作指南](mod/anvilweave/README.md#141-玩家资源包管理中心)和[验证记录](PACK-MANAGER-1.41.0.md)。

## 1.40.0 · 统一资源包

作者在 `aw.register` 中声明一次图片、动画、音效与翻译，再由模组在要塞启动时调用 `m:useResources()`。其他作者可以分发独立替换包，或通过直接依赖引用现成资源。例如，在 `requires` 中声明 `anvilweave_demo='^1.40.0'` 后就能复用演示包的 03 动画。

```lua
m:useResources('anvilweave_demo')
m:playAnimation('anvilweave_demo.wave')
```

[月铃](examples/luna-chimes/README.md)示范如何在独立模组中更换提示音、调整动画速度和添加西班牙语译文。将它与 [Demo](examples/anvilweave-demo/README.md) 一起安装，运行 `anvilweave-demo pack`，用 `anvilweave packs` 查看资源来源。自动模式下，多个可用包以相同最高优先级替换同一媒体键时，该项使用原版。缺少音频组件仍可显示动画和翻译。

参见[作者指南](mod/anvilweave/README.md#140-统一资源包)、[SDK 接入](sdk/COMPATIBILITY.md#packs)和[验证记录](PACKS-1.40.0.md)。

## 1.39.0 · 自定义短音效

把 [chime.wav](examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav) 放进模组入口脚本旁的 `sounds` 目录。要塞启动时，在已有客户端 `m` 上注册提示音并订阅暂停事件。

```lua
m:registerSound('pause','sounds/chime.wav',{bus='ui',volume=0.45,cooldown=350})
m:on('map.paused','chime',function() m:playSound('pause') end)
```

AW 会跟随游戏静音和音量，合并相同的 PCM 样本，限制单个模组及全局的同时播放数。标准包能注册和检查 WAV。实际播放需要 Windows x64 组件包、DF 53.17、DFHack 53.17-r1 或 r2、系统 XAudio2 2.9 和可用的音频设备。

安装示例后运行 `anvilweave-demo sound` 试听，或运行 `anvilweave audio` 查看播放失败的原因。详见[作者指南](mod/anvilweave/README.md#139-自定义短音效)和[验证记录](AUDIO-1.39.0.md)。

## 1.38.0 · 界面动画与时间轴

作者可以用两行代码播放循环图集。将四帧横排的 64×16 PNG 放在入口脚本旁的 `art` 子目录，在要塞启动时调用已有客户端 `m`。

```lua
m:registerImage('wheel','art/wheel.png',{tile_width=16,tile_height=16,fallback='*'})
m:playAnimation('turn',{image='wheel',x=8,y=4,frames={1,2,3,4},duration=600,loop=true})
```

时间轴支持毫秒与游戏刻、移动、淡入淡出、暂停、跳转和完成回调。运行 `anvilweave-demo animation` 试用 03 图标，`anvilweave animations` 查看进度。详见[作者指南](mod/anvilweave/README.md#138-界面动画与时间轴)与[验证记录](ANIMATION-1.38.0.md)。

**DFHack 53.17-r1 的素材兼容性修复**　回归时在原生纹理释放函数中复现崩溃。r1 与未验证宿主将空闲纹理留在有总量限制的进程缓存中，r2 继续使用延迟释放。

## 1.37.0 · PNG 素材与图片按钮

作者可以在要塞启动时注册 PNG，并在界面上画出图标。以下两行使用演示包里的 03 原图，变量 `m` 是当前模组的 AW 客户端。

```lua
m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})
m:onRender('brand',function(f) f:image(-1,-1,'logo') end)
```

多个模组可以用同名键，文件内容与切图尺寸一致时共用纹理。用 `f:imageButton` 接收点击和键盘事件，图片缺失时可继续操作替代文字。运行 `anvilweave-demo image` 查看示例，`anvilweave assets` 查看共享缓存。详见[作者指南](mod/anvilweave/README.md#137-png-素材与图片按钮)和[验证记录](ASSETS-1.37.0.md)。

## 1.36.0 · 独立窗口与嵌套布局

把管理中心和主界面的控件放进可拖动、可缩放的独立窗口。已有 General 页时，调用 `m:openWindow('main')` 即可。多个控件页可以分成标签。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:slider('limit', 'Limit', 0, 100, {page='Rules', default=20, step=5})
m:openWindow('stock', {title='Stock', tabs={'General','Rules'}})
```

窗口按要塞、模组和窗口键分别记住位置与尺寸。点击窗口可切换前后顺序，用 `anvilweave windows` 检查布局和保存状态。详见[作者指南](mod/anvilweave/README.md#136-独立窗口与嵌套布局)和[验证记录](WINDOWS-1.36.0.md)。

## 1.35.0 · 主界面控件与自动布局

已有管理中心控件的模组只需在要塞启动时调用 `m:showHud('General')`，即可在主界面操作同一页。新模组也可以用两行代码添加一个带复选框的面板。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:showHud('General', {title='Stock'})
```

面板支持按钮组、复选框、滑条、下拉框、长列表、进度和状态。默认避开其他 AW 自动布局面板。用 `anvilweave hud` 查看位置与可见行。详见[作者指南](mod/anvilweave/README.md#135-主界面控件与自动布局)与[实机验证记录](HUD-1.35.0.md)。

## 1.34.0 · 按钮、拖拽与输入焦点

为已有客户端 `m` 添加一个按钮，只需注册一行绘制代码。这里的 `open` 是作者提供的点击回调。

```lua
m:onRender('hud', function(f) f:button('open', -2, 3, 'Stock', open) end)
```

按钮跟随文字的实际显示范围，支持悬浮提示和可选键盘焦点。自绘控件可通过 `f:region` 声明拖动区域。叠在一起的多个模组按绘制顺序接收输入，最上层先处理。用 `anvilweave input` 检查区域状态，详见[接入示例](mod/anvilweave/README.md#134-按钮拖拽与输入焦点)和[验证记录](INPUT-1.34.0.md)。

## 1.33.0 · 共享绘制与窗口管理

模组作者可以在要塞启动时用一行代码注册常驻标签。已有客户端 `m` 需要 AW 1.33 及以上版本。

```lua
m:onRender('stock', function(f) f:text(-2, 2, '库存', 14, 'Stock') end)
```

AW 负责界面定位、地图格投影、字形与图标、按层绘制和清理。多个模组共用一个区域时，可把绘制与资源申请绑定。用 `anvilweave render` 查看运行状态和错误。详见[接入示例](mod/anvilweave/README.md#133-共享绘制与窗口管理)和[实机验证](RENDER-1.33.0.md)。

## 1.32.0 · 游戏对象访问

需要在计时器里再次检查一个对象时，用 `local ref = m:objectRef('item', id)` 保留本局引用，稍后通过 `local item, reason = m:resolveRef(ref)` 读取。此接口覆盖单位、物品、建筑和任务，并在客户端清理和地图卸载时失效。用前检查 `aw.OBJECT_API == 1`。

见[代码示例与适用范围](mod/anvilweave/README.md#132-延迟任务中的对象引用)和[1.32.0 验证记录](OBJECTS-1.32.0.md)。

## 1.31.0 · 宿主适配

AW 将居民与地图查询、计时器、站点数据、插件状态和原生事件接入集中到内部适配模块。现有 API 1 模组沿用原有写法和版本范围。重复计时器再次调度失败时会记录错误。读取记录后通过 `m:set` 保存修改。

两个 Windows 测试副本分别使用 DFHack 53.17-r1 和 r2，均运行未改动的旧客户端。范围、例外与复现步骤见[宿主适配验证记录](HOST-ADAPTERS-1.31.0.md)。要塞运行时仍依赖 DFHack。

## 1.30.1 · 基础架构与可靠性

这一轮保留 API 1。属性恢复记录损坏时会保留原始内容，临时效果会先确认到期检查能运行。模组可通过 `unavailable` 上报启动失败原因，也可给 `claim` 或 `claimMany` 传入预检、释放和恢复回调。旧版回调继续可用。示例和限制见[作者参考](mod/anvilweave/README.md#1301-故障恢复与资源交接)。

标准包和 Windows 组件包使用不同的组件标记。切回标准包并重启后，残留渲染器会显示为 `disabled`。每次只安装一个主包。详见[整套构建和覆盖安装测试](PLATFORM.md#从源码构建)与[1.30.1 验证记录](RELIABILITY-1.30.1.md)。

## 1.30.0 开发版 · 由 AW 维护 DFHack 兼容性

新增可选的 Windows 原生渲染组件包。标准包继续使用 Lua。另有独立的 [Worldgen 世界生成实验](experimental/worldgen/README.md)，可在原版 DF 53.17 中协调多个模组的语言定义，无需 DFHack。详见[社区平台方向、验证结果和构建方法](PLATFORM.md)。

[SDK 0.4.9](sdk/README.md) 新增 `portable` 模板。仅使用 AW 公开接口的模组可以在注册时声明 `compatibility={profile='fortress-lua'}`，由 AW 维护验证过的版本组合。DFHack 升级后，AW 可以单独更新适配代码和清单，原模组继续沿用。直接使用游戏数据结构、GUI 或原生插件的功能仍需独立验证。

```powershell
./sdk/aw.ps1 new fortress_pulse portable
./sdk/aw.ps1 audit ./fortress-pulse
./sdk/aw.ps1 pack fortress_pulse
```

可在标题界面或要塞运行 `anvilweave ui compat` 检查。详见[接口和升级边界](mod/anvilweave/README.md#130-由-aw-维护-dfhack-兼容性)、[迁移指南](sdk/COMPATIBILITY.md)与[模拟升级测试](tests/hosts.lua)。

## 1.29.0 · 模组生命周期与自动恢复

希望模组每次进入要塞都自行启动时，在 `aw.register` 的声明中加入这一行。`start` 是作者自己的启动函数，接收本次要塞的客户端和启动信息。

```lua
lifecycle={start=start},
```

AW 会先启动必要的服务，再启动依赖它们的模组。卸载时反向停止并回收客户端。启动失败时 AW 清理本次挂接的监听、计时器和资源。作者可按需启用有限重试和回调异常恢复。已有模组的启动方式保持不变。

运行 `anvilweave ui lifecycle` 查看状态。使用 [SDK 0.4.8](sdk/README.md) 的 `./sdk/aw.ps1 new pause_counter lifecycle` 创建示例，载入要塞后打开 `anvilweave ui debug pause_counter` 查看暂停次数。沿用 API 1，新增 `LIFECYCLE_API`。[生命周期接口和恢复条件](mod/anvilweave/README.md#129-模组生命周期与自动恢复)

## 1.28.0 · 兼容性与功能降级

更新 DFHack 后，运行 `anvilweave compat * 53.17-r1`，把最后一个参数换成升级前的版本。AW 会列出当前已注册模组中哪些 DFHack 版本条件刚刚满足、哪些已不再满足。运行 `anvilweave ui compat` 逐项查看当前的游戏版本、Lua 函数和原生插件检查结果。

作者可以给某个功能单独声明使用条件。下面这行代码在地图接口可用时调用 `readMap`，缺少条件时调用 `showSummary`，其余功能可以继续运行。

```lua
m:withFeature('dimensions', readMap, showSummary)
```

保留 API 1，新增 `COMPAT_API`。完整声明见[兼容性与功能降级](mod/anvilweave/README.md#128-兼容性与功能降级)。运行 `./sdk/aw.ps1 new map_reader compat` 可用 [SDK 0.4.8](sdk/README.md) 创建可运行的示例。

## 1.27.0 · 农业与植物

进入要塞后运行 `anvilweave ui farms` 查看各块农田的四季计划、施肥、在田作物和生长进度。`anvilweave farms 8` 按建筑 ID 查询单块农田。安装示例后，`anvilweave-demo farms start` 同时监听全要塞的作物和光标附近的树木，`anvilweave-demo farms stop` 停止记录。

以下两行各自独立。`m` 是当前要塞的模组客户端。成熟和收获分别报告，单纯消失的作物不会计入确认收获。

```lua
m:onFarm('crop.mature', 'ripe', function(e) m:log(e.species) end)
m:onFarm('crop.harvested', 'picked', function(e) m:log(e.plot_id) end)
```

沿用 API 1，新增 `AGRICULTURE_API`。野生植物与地形共用分段扫描计时器。详见[农业与植物接口](mod/anvilweave/README.md#127-农业与植物)及 [SDK 0.4.8](sdk/README.md)。

## 1.26.0 · 地图与环境

在要塞中执行 `anvilweave terrain`，查看光标所在格或视野中心的地形、材质类别、液体深度、温度、光照和挖掘指令。`anvilweave ui terrain` 可查看各模组监听的区域。安装示例后，用 `anvilweave-demo terrain start` 观察附近的水位、岩浆和开挖变化，用 `anvilweave-demo terrain stop` 停止。

作者可用两行代码监听闸门周围的水位。下例在任一格水深达到 4/7 和回落时，分别记录 `rise` 和 `fall`。`m` 是当前要塞的模组客户端。

```lua
local area = m:areaAround(m:mapFocus(), 4)
m:watchArea('gate', area, function(e) m:log(e.crossings.flood) end, {changes={'flood'}})
```

本版沿用 API 1，新增 `TERRAIN_API`。相同范围的监听共用分段扫描，未探索格仅返回坐标与可见性。详见[地图与环境接口](mod/anvilweave/README.md#126-地图与环境)和 [SDK 0.4.8](sdk/README.md)。

## 1.25.0 · 任务与物流

用 `anvilweave ui jobs` 查看要塞里的任务、经手人、货物去向和最近的结束记录。用 `anvilweave jobs 71591` 按任务 ID 查详情。要开始积累记录，可安装示例并执行 `anvilweave-demo jobs start`。停止记录用 `anvilweave-demo jobs stop`。

作者可以分别监听交付和停滞，也能按工人、建筑或物品筛选任务。以下两行各自独立，`m` 是当前要塞的模组客户端。

```lua
m:onJob('haul.delivered', 'cargo', function(e) m:log(table.concat(e.delivered_ids, ', ')) end)
m:onJob('job.stalled', 'queue', {state='waiting', after=1200}, function(e) m:log(e.id) end)
```

本版沿用 API 1，新增 `JOB_API`。任务从列表消失后，AW 会等待完成通知并核对交付位置。无法判定原因时保留 `unknown`。诊断只列出值得复查的任务。详见[任务与物流接口](mod/anvilweave/README.md#125-任务与物流)和 [SDK 0.4.8](sdk/README.md)。

## 1.24.0 · 建筑与工坊

`anvilweave ui buildings` 展示工坊和熔炉的任务队列、进度、工人和状态。`anvilweave buildings` 提供相同的控制台视图。安装示例后，用 `anvilweave-demo buildings start` 开始记录完工、开工和闲置情况，用 `anvilweave-demo buildings stop` 停止。

模组作者可监听建筑创建、完工和移除，也可筛选工坊的开工、停工、空闲和队列变化。以下两行分别监听床铺完工和酿酒工坊空闲。

```lua
m:onBuilding('building.completed', 'beds', {type='Bed'}, function(e) m:log('Built '..e.id) end)
m:onBuilding('workshop.idle', 'still', {subtype='Still'}, function(e) m:log('Idle '..e.id) end)
```

沿用 API 1，新增 `BUILDING_API`。建筑查询支持不规则占地、工人和关联物品 ID，状态快照由各模组共享缓存。见[建筑与工坊接口](mod/anvilweave/README.md#124-建筑与工坊)和 [SDK 0.4.8](sdk/README.md)。

## 1.23.0 · 物品生命周期与库存预警

用 `anvilweave ui inventory` 查看物品监听和库存阈值。安装示例后运行 `anvilweave-demo inventory start` 记录饮酒、熟食腐烂和饮料库存预警。用 `anvilweave-demo inventory stop` 停止。

模组作者可用一行代码监听阈值变化。以下示例统计尚未腐烂的饮料，低于 50 份或恢复到 50 份时各通知一次。

```lua
m:watchStock('drinks', {type='DRINK',rotten=false}, 50, function(e) m:log(e.direction..' '..e.units) end)
```

沿用 API 1，新增 `INVENTORY_API`。多个模组共享分段扫描，支持物品创建、移动、换容器、堆叠量、磨损、腐烂、消失和公民进食饮酒事件。详见[事件说明与采样边界](mod/anvilweave/README.md#123-物品生命周期与库存预警)和 [SDK 0.4.8](sdk/README.md)。

## 1.22.0 · 世界、日历与天气

在要塞里运行 `anvilweave world` 或 `anvilweave ui world` 查看日期、季节、当地天气和要塞所在区域。安装示例后，`anvilweave-demo world start` 可试用晨报、换季和天气日志。用 `anvilweave-demo world stop` 停止。

模组作者在取得客户端 `m` 后即可订阅。所有模组共享一个计时器，无订阅时停止。日历按游戏刻推进，天气变化按采样结果通知。

```lua
m:onDate('morning', {hour=6}, function(c) m:log(c.month_name..' '..c.day) end)
m:on('weather.change', 'sky', function(w) m:log(w.previous..' -> '..w.kind) end)
```

沿用 API 1，新增 `WORLD_API`。详见[日期规则和事件字段](mod/anvilweave/README.md#122-世界日历与天气)与 [SDK 0.4.8](sdk/README.md)。

## 1.21.0 · Lua 编辑器支持与项目模板

使用 [SDK 0.4.8](sdk/README.md) 生成项目，在运行 LuaLS 的编辑器中打开项目目录。输入 `m:` 补全客户端方法，输入 `m:on('` 查看可监听的事件，输入 `m:slider(` 查看参数。现有 SDK 项目可用 `./sdk/aw.ps1 editor river_cellar` 补装提示，将 `river_cellar` 换成自己的项目 ID。生成的模组 ZIP 会排除两个编辑器文件。

本阶段沿用 API 1。新增的双语通知、库存面板和调试监视模板分别要求 AW 1.18、1.19 和 1.20 起的 1.x 核心。已有三个模板继续支持 1.2 起的 1.x 核心。[从项目到安装包](#开发第一个-mod--sdk-048)

## 1.20.0 · 调试与日志中心

在要塞中打开 `anvilweave ui debug`，可查看已接入模组的分级日志、监视值和回调错误。作者可以在自己的代码中添加两行记录。

```lua
m:watch('pending_jobs', pending)
m:logAt('warn', 'Queue is nearly full')
```

要排查跨模组问题，先运行 `anvilweave trace on my_mod`，复现后运行 `anvilweave trace off`，再用 `anvilweave report my_mod` 导出本地文本。把 `my_mod` 替换为实际 ID。分享前请检查模组写入的内容。[调试接口和数据范围](mod/anvilweave/README.md#120-调试与日志中心) · [库存示例](examples/anvilweave-demo/README.md#试用调试中心)

## 1.19.0 · 共享模组面板

在要塞内运行 `anvilweave ui panels`，即可按模组和分区查看设置、状态与列表。安装示例后可用 `anvilweave-demo panel` 试用库存面板和公民名单。

```lua
local m = reqscript('anvilweave').mod('my_mod')
m:slider('volume', 'Volume', 0, 100)
m:toggle('enabled', 'Enable Mod')
```

每次加载要塞后声明一次。AW 负责显示控件并按要塞保存选择，作者可以用 `m:controlValue('volume')` 读取当前值。[组件接口与快捷键](mod/anvilweave/README.md#119-共享模组面板) · [可运行示例](examples/anvilweave-demo/README.md#试用库存面板)

## 1.18.0 · 多语言与独立翻译包

模组声明翻译表后可用 `m:notify(m:t('food_low', {count=12}))` 发送多语言通知。玩家在 `anvilweave ui languages` 统一切换本要塞的模组语言。作者可以检查覆盖率、翻译冲突和变量名。示例内含英文、中文和可单独安装的[法语扩展](examples/anvilweave-demo-fr/README.md)。详见[接入和显示规则](mod/anvilweave/README.md#118-多语言与独立翻译包)。

图形界面按需使用 GNU Unifont 16.0.04。字体采用 [SIL Open Font License 1.1](mod/anvilweave/FONT-LICENSE.txt)，AW 原创代码与文档采用 [CC BY-NC-SA 4.0](LICENSE)。

## 1.17.0 · 快捷键注册与冲突管理

在要塞内用 `m:hotkey('open_panel', 'Ctrl+Shift+Y', open_panel)` 登记动作。玩家通过 `anvilweave ui hotkeys` 改键、禁用或恢复默认。AW 检查已登记的 DFHack 组合键及生效界面，保留已有绑定，并在 Diagnostics 中提供冲突来源和改键入口。保存游戏后，本要塞会保留玩家设置。详见[快捷键 API 与操作](mod/anvilweave/README.md#117-快捷键注册与冲突管理)。

## 1.16.0 · 游戏通知与消息中心

进入要塞后，作者用 `m:notify('Stock is low')` 就能发送游戏通知。多个模组共享公告间隔，重复消息合并计数。玩家可在 `anvilweave ui notifications` 中按来源、分类和未读状态查看本次要塞会话的消息，静音选中的模组，或双击消息定位矮人和建筑。详见[通知接口与快捷键](mod/anvilweave/README.md#116-游戏通知与消息中心)。

## 1.15.0 · 要塞数据与存档迁移中心

`anvilweave ui storage` 集中显示各模组的配置和数据版本。预演升级、检查缺失步骤或从上次升级前的快照重新构建一条记录。普通数据可以按键声明版本，现有 `m:get` 和 `m:set` 调用方式不变。作者可用 `aw.storage(id)` 查看迁移状态。升级前请另外备份存档。详见[接入与恢复说明](mod/anvilweave/README.md#115-要塞数据与存档迁移中心)。

## 1.14.0 · 原生扩展管理中心

`anvilweave ui plugins` 集中显示插件状态、使用它的模组和 DFHack 版本要求。按 Ctrl-F 搜索，Ctrl-R 刷新。在标题画面或要塞中，运行 `anvilweave ui plugins anvilweave_demo` 可以查看示例使用的 `eventful`。作者可调用 `aw.plugins(id)` 获取同一份清单。详见[管理中心](mod/anvilweave/README.md#114-原生扩展管理中心)。

独立的 [Windows 玩家工具](sdk/PLUGINS.md)可离线检查 AW 原生 ZIP、清单、目标版本、文件哈希及同名冲突。默认只预览。确认安装时只新增目标文件，不替换原件。游戏内的 AW 保持只读。安装 Lua 模组无需使用此工具。

## 1.13.0 · 发布前自测与原生插件支持

1.13.0 新增 `anvilweave audit [id]` 和 `aw.audit(id)`，一次检查已登记的依赖、重复 ID、冲突、插件、回调错误和慢调用。要验证实际耗时，在要塞运行 `anvilweave profile start`，触发玩法后再审计。详见[自测步骤](mod/anvilweave/README.md#113-模组兼容性自测)。

`aw.pluginStatus('eventful')` 查询 DFHack 的加载状态。SDK 支持将作者自己的 Windows x64 `.plug.dll` 打成带 SHA-256 清单的独立压缩包。玩家手动安装，DFHack 负责加载。详见[原生插件指南](sdk/NATIVE.md)。

## 开发第一个 Mod · SDK 0.6.39

SDK 0.6.39 支持[为设置项生成升级测试](sdk/UPGRADE.md)。保留原模组 ZIP，检查两个模拟要塞在升级、重启和旧版回读后的值。

在源码目录打开 PowerShell，用下面的命令创建一个饮品库存查询模组。只运行第一行就能得到独立目录。运行第二行会检查文件和版本，生成可解压到 `mods/` 的 ZIP。

```powershell
./sdk/aw.ps1 new river_cellar stock
./sdk/aw.ps1 pack river_cellar
```

运行 `./sdk/aw.ps1 templates` 查看 `stock`（库存查询）、`census`（每日人口报告）、`production`（生产计数）、`notices`（双语通知）、`panel`（库存面板）、`debug`（调试监视）、`compat`（兼容性检查）、`lifecycle`（自动启动）和 `portable`（版本托管）的版本要求及命令。开发工具单独分发。[中文教程](sdk/README.md) · [English SDK guide](sdk/README.md#english)

SDK 0.6.39 压缩包内的 `examples/` 提供可运行的模板和独立示例。想先看到运行效果时，复制 `river-cellar` 到 `mods/`，重启后运行 `anvilweave doctor`，载入要塞后运行 `river-cellar`。玩家只需安装所选模组与前置库。

## 1.12.0 · 公民互动协调

从 1.2.0 升级后，模组可以查询公民的关系、记忆、需求、性格、技能与周围环境，按条件触发事件，并协调 2 至 16 名公民共同参与的互动。事件队列、分批采样和耗时统计可帮助作者控制每个游戏刻的工作量。

让同一场互动中的所有参与者一起加入或一起让步。下面的例子在好友保持邻近时发起问候，其他模组可监听 `interaction.start` 与 `interaction.end`。

```lua
local m = reqscript('anvilweave').mod('my_social')
m:trigger('meet', {near={radius=4, relation='friend'}, hold=30, spread=true},
    function(e) m:interact('greeting', e) end)
```

安装示例包后运行 `anvilweave-demo interactions`，推进游戏，再用 `anvilweave ui interactions` 查看参与者和冲突。运行 `anvilweave-demo uninteract` 停止。这个示例只需要核心库和 DFHack。详见[公民互动协调](mod/anvilweave/README.md#112-公民互动协调)。

## 1.11.0 · 分批采样与触发器性能分析

多个模组在同一轮检查相同条件时，共用人物匹配结果。各自保留计时、冷却、伙伴选择和回调。全要塞规则可以用 `spread=true` 将检查分摊到 30 个游戏刻内的多个批次。

```lua
local m = reqscript('anvilweave').mod('my_social')
m:trigger('company', {near={radius=4, relation='friend'}, hold=30, spread=true},
    function(e) m:log(e.unit_id..' near '..e.partner_id) end)
```

运行 `anvilweave profile start`，推进游戏后打开 `anvilweave ui triggers` 查看每条规则的复用次数、耗时和优化建议。用 `anvilweave profile stop` 停止计时。详见[分批采样与规则耗时](mod/anvilweave/README.md#111-分批采样与规则耗时)。

## 1.10.0 · 公民条件触发器

用一条规则监测多项条件。下面的示例在同一位公民连续 60 刻满足工作与疲劳条件时提醒一次。条件持续成立时不会反复提醒，重新成立也要满足冷却。

```lua
local m = reqscript('anvilweave').mod('my_fort')
m:trigger('rest', {working=true, fatigue={min=10000}, hold=60, cooldown=1200},
    function(e) m:log('Rest hint for #'..e.unit_id) end)
```

试用 `anvilweave-demo triggers`，运行 `anvilweave ui triggers` 查看状态，`anvilweave-demo untrigger` 停止。详见[条件、计时和双人规则](mod/anvilweave/README.md#110-公民条件触发器)。示例不会替矮人取消任务。

## 1.9.0 · 事件优先级与调度

模组可用 `post` 将消息放进共享队列，指定优先级和等待期限。接收端继续使用 `listen`。下面两次提交会合并为一条数值为 5 的消息。

```lua
local m = reqscript('anvilweave').mod('my_mill')
local opts = {key='today', mode='sum', priority=2, ttl=120}
m:post('flour', 2, opts)
m:post('flour', 3, opts)
```

打开 `anvilweave ui events` 查看跨模组投递结果。Ctrl-F 搜索，Ctrl-R 刷新。使用 DwarfTalk 0.78 时可运行 `anvilweave ui events dwarf_talk` 搜索 `practice`、`interest` 或 `condition`。安装示例包后可运行 `anvilweave-demo events`，推进一刻后查看 `anvilweave events anvilweave_demo`。详见[调度接口与诊断字段](mod/anvilweave/README.md#19-事件优先级与调度)。

## 1.8.0 · 技能、职业与经验

打开 `anvilweave ui behavior`，选中公民按 Ctrl-S 查看职业与技能。Ctrl-F 搜索，Ctrl-R 刷新，Ctrl-G 返回。控制台命令为 `anvilweave skills <单位 ID>`。有示例包时可以运行 `anvilweave-demo skills`。

```lua
local m = reqscript('anvilweave').mod('my_story')
local cooks = m:workersFor('COOK', 3)
m:on('unit.skill.levelup', 'progress', function(e) print(e.unit_id, e.skill, e.level) end)
```

可按有效等级比较有经验的工作人选，也可以订阅原始等级提升和主职业改变。详见[技能、职业与经验 API](mod/anvilweave/README.md#18-技能职业与经验)。

## 1.7.0 · 性格与偏好

打开 `anvilweave ui behavior` 选中公民，按 Ctrl-K 查看可见偏好和性格。Ctrl-F 可搜索物品、材料、动物、艺术形式或性格名。Ctrl-R 刷新，Ctrl-G 返回。命令行可运行 `anvilweave personality <单位 ID>`。安装示例包后还可选中公民运行 `anvilweave-demo personality`。

```lua
local m = reqscript('anvilweave').mod('my_story')
local curiosity = m:trait(unit_id, 'CURIOUS')
local food = m:preferences(unit_id, 'food')
local interests = m:interests(unit_id)
```

完整性格表保留基础值和临时修正。有效值超出 0 到 100 时返回 nil。查询喜恶时分别使用 `m:likes(id,'creature','CAT')` 和 `m:dislikes(id,'creature','CAT')`。只有明确可见的记录才能匹配。读数按需取得，不增加定时器。详见[性格、喜恶与兴趣 API](mod/anvilweave/README.md#17-性格喜恶与兴趣)。

## 1.6.0 · 人物需求与阈值事件

运行 `anvilweave ui behavior`，选中公民按 Ctrl-N 查看饥饿、口渴、困倦、体力消耗、压力、社交和娱乐读数。列表下方可以查看原始心理需求与专注值。按 Ctrl-R 刷新，Ctrl-G 返回。控制台命令为 `anvilweave needs <单位 ID>`。

```lua
local m = reqscript('anvilweave').mod('my_rest')
local state = m:needs(unit_id)
```

以下示例监听本要塞所有公民。困倦读数达到 50000 时提醒一次，降到 30000 时报告恢复。

```lua
m:watchNeed('rest', 'fatigue', 50000, function(e)
    m:log(e.event..' #'..e.unit_id..' '..e.value)
end, {reset=30000})
```

首次读取只建立基准。模组可以分别设定自己的提醒和恢复条件，调用 `m:unwatchNeed('rest')` 停止。监听复用行为采样器，约每 30 游戏刻检查一次。只查询不会启动定时器。DwarfTalk 0.75 可读取同一份心理需求，并在已确认的闲聊中让公民提到自己的状态。[需求接口、字段和事件说明](mod/anvilweave/README.md#16-人物需求与阈值事件)

## 1.5.0 · 空间感知

运行 `anvilweave ui behavior`，选中公民按 Ctrl-P 查看脚下的区域、同层五格内的公民和最近的建筑。按 Ctrl-R 刷新，Ctrl-G 返回。控制台也可以运行 `anvilweave nearby 2039 5`，把 2039 换成公民的单位 ID。

```lua
local m = reqscript('anvilweave').mod('my_social')
local closest = m:nearbyUnits(unit_id, 5, {limit=1})[1]
```

固定位置和移动中的公民都可以作为监听中心。以下示例在有公民进入或离开目标周围三格时写入日志。

```lua
m:watchRange('escort', unit_id, 3, function(e) m:log(e.event..' #'..e.unit_id) end)
```

范围默认限同层，包含边界。每 3 刻采样一次，短暂穿过可能被漏掉。只查询不会增加定时器。DwarfTalk 0.74 通过 `sharedRoom` 为已经确认的交谈选取场所话题。[距离、房间、建筑与进出事件 API](mod/anvilweave/README.md#15-空间查询与范围事件)

## 1.4.0 · 人物记忆

模组可共享人物经历。双人事件写一次，双方都能查询，记录跟随要塞存档。每个来源独立保留最近 128 条。运行 `anvilweave ui behavior`，选中公民后按 Ctrl-M 查看记忆，Ctrl-G 返回。也可以运行 `anvilweave memories <unit_id>`。

```lua
local m = reqscript('anvilweave').mod('my_social')
m:remember(listener, 'support', {other=speaker})
local last = m:lastMemory(speaker, 'support', {role='target',source='my_social'})
```

DwarfTalk 0.73 会在正式入册后记录离线闲聊、倾诉和抱怨。下一次确认会面时可以参考上次经历。[记忆接口、时间与来源筛选](mod/anvilweave/README.md#14-人物记忆)

## 1.3.0 · 公民关系与近期接触

运行 `anvilweave ui behavior`，选中公民按 Enter 查看关系。选中对方再按 Enter 跳到对方的状态页，Ctrl-G 返回原公民，Ctrl-F 可以按姓名或关系过滤。也可运行 `anvilweave relations 8250 friend`，将 8250 换成要查询的单位 ID。

```lua
local m = reqscript('anvilweave').mod('my_dialogue')
local friends = m:relationships(unit_id, 'friend')
```

也可查亲属、配偶、恋人、仇敌和近期见过的公民。一个人可以同时拥有多个标签。仅在调用时读取，同一游戏刻内共用数据。见[接口与判定规则](mod/anvilweave/README.md#13-公民关系与近期接触)。

### 公民状态查询与采样计时

- `isMoving`、`isWorking`、`isTalking`、`isSocializing`、四种生活状态查询和 `stress` 直接从同一刻的公民记录取值。调用方式不变。需要位置、任务和成员名单时仍可取独立的 `unitState` 快照。
- 运行 `anvilweave profile start`，让要塞运行一段时间后用 `anvilweave profile stop` 停止计时。`anvilweave performance anvilweave` 会列出共享公民采样器的 `behavior.sample`。只有模组订阅了采样事件时才有这项开销。

### 交谈、社交、情绪和压力

在 `anvilweave ui behavior` 选中公民可查看说话动作、社交活动、压力等级和最近情绪。输入 `anvilweave behavior <ID>` 查看完整社交名单。安装示例后，`anvilweave-demo watch <ID>` 跟踪这位公民的变化，`anvilweave-demo unwatch` 停止。

```lua
local m = reqscript('anvilweave').mod('my_dialogue')
m:on('unit.stress.category', 'mood', function(e) m:log(e.unit_id..' level '..e.stress_category) end)
```

`unit.talk.start` 包括独白。只有 `mode == 'direct'` 时才提供已确认的对方 ID。同场社交的成员可通过 `unit.social.change` 跟踪。`unit.emotion.new` 按批次检查新记录，跳过回忆。详见[事件与查询](mod/anvilweave/README.md#交谈社交情绪和压力)。

### 同时申请多项资源

```lua
local m = reqscript('anvilweave').mod('my_animation')
local held, owner, err, blocked = m:claimMany({'dwarf.pose', 'scene.layer'}, 20)
```

两项都到手后 `held` 才为 true。任意一项被占用时，整组排队，其他模组仍可使用空闲项。等待期间用 `m:ownsMany` 检查，结束时用 `m:releaseMany` 撤回整组。`anvilweave claims` 和 Diagnostics 显示当前在等哪项资源和哪个模组。详见[同时申请多项资源](mod/anvilweave/README.md#同时申请多项资源)。

### 公民移动、工作与生活

在要塞里打开 `anvilweave ui behavior` 查看每位公民的位置、动作和任务。按 Ctrl-R 刷新。安装示例后，选中一名公民，输入 `anvilweave-demo watch`，解除暂停观察日志。用 `anvilweave-demo unwatch` 停止。

`anvilweave behavior` 可查看进食、饮酒、睡眠和休息人数。`m:isSleeping(id)` 检查是否已经入睡，`m:on('unit.sleep.start', 'sleep', onSleep)` 监听入睡。参见[生活状态与事件](mod/anvilweave/README.md#进食饮酒睡眠和休息)。

```lua
local m = reqscript('anvilweave').mod('my_animation')
m:on('unit.work.start', 'pose', function(e) m:log(e.unit_id..' '..e.job) end)
```

矮人接到播种任务，仍在赶路时可以同时满足 `assigned` 和 `moving`。到达农田并观察到工作动作后才触发 `unit.work.start`。要统计做完的任务，监听 `unit.work.complete`。多个模组共用一次采样，各自收到独立数据。详见[公民行为与状态](mod/anvilweave/README.md#12-公民行为与状态)。

### 共享缓存与分帧任务

在要塞里输入 `anvilweave-demo stock-async` 分批统计饮品，再输入 `anvilweave ui work` 查看任务、缓存命中和合并扫描次数。Ctrl-R 刷新。`anvilweave work` 可直接输出文字报告。

```lua
local m = reqscript('anvilweave').mod('my_report')
local drinks, stacks = m:cachedCountItems{type='DRINK'}
```

默认复用同一游戏刻的查询。`m:cachedBuildingIds`、`m:cachedCitizenIds` 返回独立的 ID 数组。`m:countItemsAsync` 让多个模组共用一次分帧扫描，跨游戏刻的结果只用于分段统计。自定义任务用 `m:task` 提交，每步返回 `true` 即可继续。详见[共享缓存与分帧任务](mod/anvilweave/README.md#12-共享缓存与分帧任务)。

### 性能监控与异常诊断

在要塞里打开 `anvilweave ui performance`，按 Enter 开始计时。关闭面板后正常游玩，复现卡顿再打开面板停止计时。按自身耗时选中一个模组，按 Enter 查看具体回调，Ctrl-G 返回总榜。可用 `anvilweave performance dwarf_talk` 在控制台查看单个模组。

自身耗时扣除了嵌套回调的时间。单次自身耗时达到 10 ms 时记为慢调用。计时默认关闭，最近 32 个出错回调的摘要在关闭计时后仍然可查。卸载地图时清空。统计范围包括共享公民采样器，以及 AnvilWeave 调度的事件、计时器、消息、服务和分帧任务。作者接口见[性能监控与异常诊断](mod/anvilweave/README.md#12-性能监控与异常诊断)。

### 依赖检测与冲突诊断

| 目的 | DFHack 命令 |
| --- | --- |
| 标题界面或要塞中查看依赖和冲突 | `anvilweave ui diagnostics` |
| 只看 Walking 的依赖与资源 | `anvilweave ui diagnostics dwarf_step` |
| 在控制台查看 Actions 的诊断报告 | `anvilweave diagnostics dwarf_actions_playtest` |

在 Mods 里选中模组按 Ctrl-G 查看诊断，再按一次查看全部。Ctrl-R 刷新。遇到连带阻塞时，沿箭头查看最先要处理的前置。标题页能检查已注册的模组，进入要塞后还能看到实时资源持有者和排队顺序。原有诊断只检查登记项。用 Discovery 查看清单，两个页面都不会改写加载顺序或 RAW。

作者可用 `reqscript('anvilweave').diagnostics('my_mod')` 获取结构化结果。旧版 `aw.diagnose()` 和 `anvilweave doctor` 仍可用。详见[依赖检测与冲突诊断](mod/anvilweave/README.md#12-依赖检测与冲突诊断)。

### 设置编辑器

- `anvilweave-demo settings` 打开设置页。拖动滑块、用上下键微调，或直接输入数值。Enter 应用，Esc 取消。选择 Report contents 可切换报告内容。
- `anvilweave-demo talk` 需要 DwarfTalk 0.70。可调气泡秒数和交谈节奏。两项沿用 DwarfTalk 原设置，会影响其他要塞。默认不启用这个示例。
- `m:openSettings('days')` 可直接定位某一项。`m:option` 让已有设置的模组复用自己的读取和保存函数。要塞配置与模组自管选项各自独立。见[接入文档](mod/anvilweave/README.md#12-设置编辑器)。

### 1.12.0 公民互动验证

32 组 AnvilWeave 离线测试、79 组 DwarfTalk 离线测试和 19 项发布包检查通过。使用 Windows DF 53.17、DFHack 53.17-r1 和 143 人隔离存档，加载前置库、示例、DwarfTalk 0.79、Dwarf Actions 及 Dwarf Walking。三人组占用其中一人时，另一模组的两人申请失败，第四人保持空闲。第一组提前释放后第二组可立即申请。互动状态及按模组筛选、搜索、刷新和返回验证通过。

12,000 刻内记录 124,949 次回调，零错误。扣除开始前的两组占用探针，联测记录 221 次互动开始、221 次结束，其中 113 次完成，108 次因分开提前结束。示例发起好友问候 186 次、酒馆多人互动 30 次。19 条自然对白中有 5 次建立了现场互动。34 条排队对白曾因参与者忙碌而等待。关怀和烹饪指导在可控的离线场景中通过，本轮未自然触发。停止示例后无残留占用，两个绘制资源仍由 Dwarf Actions 持有。

仅在全新、暂停的便携 `QA_` 存档副本中复测。要塞需有四名相邻且清醒的公民、附近有好友的公民及自然对白。将下列路径换成仓库的 tests 目录。执行前两行，解除暂停并等脚本自动暂停，再执行后两行。测试不会插入对白或移动公民。

```text
lua -f "<tests>/fortress-interactions.lua" test-copy setup
lua -f "<tests>/fortress-soak.lua" test-copy start 12000
lua -f "<tests>/fortress-soak.lua" test-copy check
lua -f "<tests>/fortress-interactions.lua" test-copy check
```

### 1.11.0 分批采样验证

31 组离线测试通过。包含 143 人分批、人口减少和回升、相同条件下的独立冷却与不同伙伴、延迟采样、时钟回退、撤销分批后原有规则的到期时间、性能计时与重置。

Windows DF 53.17，DFHack 53.17-r1。同一 143 人存档的独立便携副本，加载核心、示例、DwarfTalk、Dwarf Actions 与 Dwarf Walking。分别运行 12,000 刻，使用疲劳、好友、独处压力和双人烹饪四条规则。1.11 的四条规则开启分批。两次均有 4,000 次行为采样。表中计时为行为采样自身耗时，排除模组回调。

| 版本 | 达到 10 毫秒的次数 | 峰值 | 累计 |
|---|---:|---:|---:|
| 1.10.0 | 125 | 24 ms | 9,650 ms |
| 1.11.0 | 5 | 11 ms | 9,913 ms |

1.11 实机联测共 119,399 次回调，无错误。每条规则检查 57,200 人次，397 条跨模组通知全部收到。达到 10 毫秒的采样次数减少 96%，累计采样时间增加约 2.7%。两轮游戏中的活动和采样时点有差异，不能从这两次测量推算其他存档的帧率。

独立的 3,600 刻复用测试另加一个消费模组，登记相同的好友规则。两条规则分别触发 146 次，一条完成 17,160 次匹配，另一条复用全部结果。146 条消息全部送达。先计算方承担共享查询时间。最终包另跑 1,800 刻复测，两个模组各触发 72 次，8,580 次匹配全部复用，72 条消息全部送达。

复测使用全新、暂停的便携 `QA_` 副本，按下节 1.10 的顺序运行。将 fortress-triggers.lua 的 `test-copy setup` 和 `test-copy check` 末尾都加上 `spread`。另起副本改用 `mirror` 可检查跨模组复用。fortress-soak.lua 和 compare 的调用方式不变。

### 1.10.0 触发器验证

30 组离线测试通过。Windows DF 53.17 与 DFHack 53.17-r1，独立的 143 人便携要塞副本，加载核心、示例、DwarfTalk、Dwarf Actions 和 Dwarf Walking。四条规则共同运行 12,000 刻，120,979 次回调无错误。持续工作且疲劳的提醒触发 35 次，独处期间压力净增的候选提示 74 次，附近好友条件 417 次。好友消息经 post 跨模组投递，417 条全部收到，待发 0。4,000 次行为采样中 143 次自身耗时达到 10 毫秒，峰值 24 毫秒。未自然遇到两位满足技能等级要求且同时烹饪的公民。完整的双人工作条件通过离线测试，实机单独验证技能和距离时匹配两组，两个回调均通过。

单独启用 4 格内好友规则的两次 1,800 刻测试中，每轮采样 600 次。按需读取候选人的关系后，采样自身耗时达到 10 毫秒的次数从 60 降到 4，峰值从 39 毫秒降到 16 毫秒。不同运行的居民活动会有差异。另在同一游戏刻用完整关系结果逐对核验，688 个有方向的邻近组合全部一致。

复测需全新、暂停的便携 `QA_` 副本。脚本在本仓库 tests 目录。先运行前两行，解除暂停并等自动暂停后运行余下三行。规则以通知为主，support 用压力净增 1 演练，不代表游戏推荐阈值。好友按主体计数，双方都满足时可分别报告。

```text
lua -f "<tests>/fortress-triggers.lua" test-copy setup
lua -f "<tests>/fortress-soak.lua" test-copy start 12000
lua -f "<tests>/fortress-soak.lua" test-copy check
lua -f "<tests>/fortress-triggers.lua" test-copy check
lua -f "<tests>/fortress-triggers.lua" test-copy compare
```

### 1.9.0 事件调度验证

29 组离线测试通过。Windows DF 53.17 与 DFHack 53.17-r1 的 143 人隔离要塞同时加载 AnvilWeave、DwarfTalk、Dwarf Actions 和 Dwarf Walking。在 12,000 个游戏刻内采样 4,000 次，共执行 120,580 次回调，未记录回调错误。三个同键事件的值 1、2、3 合并为 6，另三个事件的值分别为 7、8、9，接收方按优先级依次收到 7、9、6、8。最终包另跑 6,000 个游戏刻，58,962 次回调零错误。临时停用 DwarfTalk 后，23 条待发对白全部记为取消，面板待发数归零，9 条历史对白及自动启动设置保持不变。

复测时仅使用一次性的便携安装和以 `QA_` 开头的存档副本。保留上述模组默认配置，从尚无对白日志、未开始采样的暂停状态开始。把下面的 `<tests>` 换成此仓库的 `tests` 目录。执行前两行后手动解除暂停，等脚本自动暂停后执行后两行。

```text
lua -f "<tests>/fortress-dispatch.lua" test-copy setup
lua -f "<tests>/fortress-soak.lua" test-copy start 12000
lua -f "<tests>/fortress-soak.lua" test-copy check
lua -f "<tests>/fortress-dispatch.lua" test-copy check
```

继续运行后可在暂停时用 `fortress-dispatch.lua test-copy journal` 再次核对自然对白和待发统计。最后可在队列非空时用 `fortress-dispatch.lua test-copy stop` 检查停用清理。此操作会清空待发对白并在本次会话停用 DwarfTalk，保留既有日志和自动启动设置。

### 1.8.0 技能与职业验证

28 组离线测试通过。Windows DF 53.17 与 DFHack 53.17-r1 的隔离存档有 143 名公民，开局核对 3,010 条技能读数，其中 558 条存在生疏惩罚。最高原始等级为 29，超出等级名称表的范围。示例命令从 30 名有经验的烹饪候选人中列出前三名，有效等级分别为 9、6、2。

最终四模组联测 12,000 刻，4,000 次共享采样、118,100 次回调无错误。核对 44 次原始等级提升和 3 次主职业变化。首轮集中采样有 5 次达到慢调用阈值，峰值 13 毫秒。改为分组轮询后，最终一轮没有达到 10 毫秒阈值的采样，峰值 6 毫秒。两次游戏进程中的事件数量不同，耗时仅供参考。

联测需要同时安装 AnvilWeave、Actions、Walking 与 DwarfTalk 0.77。仅在新建的可丢弃便携 `QA_` 存档副本中操作。暂停并确认日志为空，通过 DFHack 的 `lua -f` 依次运行 [fortress-skills.lua](tests/fortress-skills.lua) 的 `test-copy compare` 和 `test-copy watch`，然后按 [fortress-soak.lua](tests/fortress-soak.lua) 说明启动并检查联测。自动暂停后运行技能脚本的 `test-copy check`，再用 `test-copy compare` 对照当前读数。受控会面只在内存中生成和回读，未加入实际的游戏发言队列。

### 1.7.0 性格与偏好验证

27 组离线测试通过。Windows DF 53.17、DFHack 53.17-r1 的 143 人隔离副本中，逐项核实 7,150 个性格读数和 1,912 条可见偏好。偏好涵盖游戏中 12 种原始类型，包括 143 条明确厌恶和 201 条艺术兴趣。开局时 45 个性格值叠加临时修正后越界，12,000 刻时为 38 个。两次都保留基础值和修正，未返回越界有效值。

AnvilWeave、DwarfTalk 0.76、Actions 和 Walking 共运行 12,000 刻。4,000 次共享采样，122,134 次回调无错误。所有公民通过 DwarfTalk 原生与共享路径取得的七项语气特征、材料和饮品依据一致。Ctrl-K、筛选、刷新、返回与示例命令通过实机检查。19 条自然日志全部通过压缩回读，含 1 条可追溯到发言者本人偏好的舞蹈对白。诗歌与音乐通过受控会面验证。

在可丢弃的便携 `QA_` 存档中暂停，通过 DFHack 的 `lua -f` 运行 [fortress-personality.lua](tests/fortress-personality.lua)，参数为 `test-copy compare`。附加 `dwarf-talk` 会核对两条采集路径并在内存中模拟会面，需要至少一对具备艺术兴趣且适合轻松交谈的人物。从空白日志开始四模组联测，按 [fortress-soak.lua](tests/fortress-soak.lua) 的说明运行并检查结果。最后使用 `test-copy journal` 核对本次自然日志，重复 compare 核对新的读数。

### 1.6.0 需求验证

26 组离线测试通过。Windows DF 53.17、DFHack 53.17-r1 隔离副本，143 位公民共 3,205 条原生心理需求。七项指标共 1,001 个位置，其中 979 个有值，22 个缺少对应心理需求。逐位核对原生字段、DwarfTalk 的原生与共享采集结果，均一致。

同一存档分别在优化前后运行 12,000 刻，启用 Actions、Walking 和 DwarfTalk，监测全部七项指标，另一个模组同时监听口渴。最终版本完成 4,000 次共享采样，120,009 次回调无报错，七项合计 202 次达到提醒线、152 次恢复，两个口渴监听各收到 147 次变化。减少批量监听时的表分配后，这两次测试中采样器自身耗时达到 10 毫秒的次数从 39 次降到 3 次。两轮要塞活动略有不同，结果仅供参考。

复测只使用可丢弃的便携 `QA_` 副本。暂停时通过 DFHack 的 `lua -f` 运行 [fortress-needs.lua](tests/fortress-needs.lua)，依次传入 `test-copy compare dwarf-talk` 和 `test-copy start`。按 [fortress-soak.lua](tests/fortress-soak.lua) 的说明运行联测。自动暂停后检查联测，再传入 `test-copy finish dwarf-talk`，最后重复 compare。DwarfTalk 检查要求开始时日志为空。只核对需求时可省略末尾的 `dwarf-talk`。

### 1.5.0 空间验证

25 组离线测试通过。Windows DF 53.17 和 DFHack 53.17-r1 的隔离副本有 143 名公民。初次暂停时，10,153 组两两距离和同房判断均通过比对。同层五格内共查到 1,192 条其他公民记录、2,125 条建筑记录，另有 148 条脚下区域记录。建筑距离用原生占地逐格核对。放宽到相邻楼层后，公民记录增至 1,210 条。这里按每位查询者分别计数。

AnvilWeave、DwarfTalk 0.74、Actions 和 Walking 联测 12,000 刻。4,000 次共享采样，125,934 次回调，零回调错误。两个客户端同时监听相同的固定范围，各收到 499 次进入和 505 次离开。移动范围共触发 1,312 次。结束时再次比对 10,153 组距离和同房判断，逐格核对 2,034 条建筑结果，均通过。

复测只使用可丢弃的便携 `QA_` 副本。暂停后用 DFHack 的 `lua -f` 运行 [fortress-spatial.lua](tests/fortress-spatial.lua)，传入 `test-copy compare`。需要验证 DwarfTalk 时追加 `dwarf-talk`，要求有符合条件的同室公民。再传入 `test-copy start` 注册监听，按 [fortress-soak.lua](tests/fortress-soak.lua) 的说明运行四模组联测。自动暂停后先检查联测，再给空间测试传入 `test-copy finish`。使用空白日志起测时可追加 `dwarf-talk` 核对本次的场所对白和日志回读。

### 1.4.0 记忆验证

24 组离线测试通过。Windows DF 53.17、DFHack 53.17-r1 的 143 人隔离副本与 DwarfTalk 0.73、Actions、Walking 联测 12,000 刻，4,000 次共享采样、88,984 条采样变化，回调和记忆接口均无报错。15 条正式入册的双人事件保存后，在新进程和独立测试槽中恢复了全部 30 个参与者视角。Ctrl-M、刷新、返回和命令行均已验证。

在可丢弃的便携 `QA_` 存档中等待首次自然闲聊后暂停，运行 [fortress-memory.lua](tests/fortress-memory.lua) 并传入 `test-copy record`。保存、关闭、重开该测试存档，暂停时传入 `test-copy verify`。脚本写入测试专用检查点。构造的重逢只用于检验先前事件与发言者归属，不会进入真实日志。实测重逢样本来自 6,572 刻前的倾诉和 7,762 刻前的闲聊，联测时未自然触发重逢。

### 1.3.0 关系验证

使用 Windows x64、DF 53.17、DFHack 53.17-r1、143 名公民的便携要塞副本。在暂停状态运行 [fortress-relationships.lua](tests/fortress-relationships.lua)，参数为 `test-copy`。同时安装 DwarfTalk 0.71.0-alpha.1 时，可追加 `dwarf-talk` 参数，按其配偶优先的规则校对全部公民组合。此测试读取全体公民并检查界面跳转，运行时请关闭管理窗口。

- 第一次对照 10,153 对人物，朋友和配偶判定与 DwarfTalk 一致。识别出 166 对朋友、17 对配偶、3 对恋人、84 对兄弟姐妹和 70 对亲子关系。不同类别可能重叠。
- 联合 Walking 0.2.13、Actions 0.8.0 和 DwarfTalk 再运行 12,000 刻，4,000 次采样，无回调错误。之后 169 对朋友、23 对近期接触，第二次对照仍然一致。测试存档里没有双向仇敌，仇怨判定及跨年、单向、重复、冲突、缓存失效等边界见 [relationships.lua](tests/relationships.lua)。
- 这里使用 DwarfTalk 的现有逻辑作对照。DwarfTalk 0.71 尚未调用新的关系接口。

### 1.2.1 性能与联测

在 Windows x64、DF 53.17、DFHack 53.17-r1 的便携测试副本中，使用同一个有 143 名公民的要塞。配套模组为 DwarfTalk 0.71.0-alpha.1（离线文字气泡）、Walking 0.2.13 和 Actions 0.8.0。

| 任务 | 1.2.0 | 1.2.1 |
| --- | ---: | ---: |
| 重新读取全体公民并获取首位公民快照 | 1.057 ms | 0.943 ms |
| 遍历 143 人，每人取一次完整快照 | 0.292 ms | 0.292 ms |
| 遍历 143 人，每人分别查询移动、工作和压力 | 0.825 ms | 0.425 ms |

数据来自同一暂停时刻的九组交替计时，每组分别重复 35、65、40 轮，表中为单轮均值的中位数。后两项已预热同刻缓存。最后一项减少约 48% 耗时。需要同时读取多个字段时，一份快照仍然更快。数据仅代表这个存档的 Lua 查询，无法据此推算游戏帧率。

两版从相同存档各运行 12,000 游戏刻，各采样 4,000 次，无回调错误。两次独立模拟中居民的行为会不同。将两套采样器放在同一进程、同一游戏刻对照，连续 300 轮共 42,900 份快照、7,079 条采样事件逐字段一致。

在居民密集区另跑 1.2.1 共 12,000 刻。4,000 次 `behavior.sample` 分发了 91,300 次有监听者的变化，平均自身耗时 1.830 ms，峰值 7 ms，慢调用和错误均为零。Actions 记录 19,842 次步进，DwarfTalk 日志新增 20 条。未覆盖大型要塞、所有种族及长期存档。

复测请使用可丢弃的便携 `QA_` 存档，按默认设置启用四个模组。仅把要运行的版本放在 `mods/`，另将可信的 1.2.0 核心 ZIP 解压到测试游戏目录的 `qa-reference/` 作为对照。暂停时在 DFHack 中使用 `lua -f <脚本路径> <参数>`。

1. [fortress-soak.lua](tests/fortress-soak.lua) 使用 `test-copy start`，手动解除暂停。运行 12,000 刻后自动暂停，再用 `test-copy check` 核对采样、两个资源的持有者、事件监听和回调错误。每次开始前都要停止并清空计时数据。
2. [fortress-compare.lua](tests/fortress-compare.lua) 使用 `test-copy start`，手动解除暂停，900 刻后自动暂停。用 `test-copy check` 检查两版公民快照和事件。此阶段的额外测试负载应与计时分开。
3. [fortress-sampling.lua](tests/fortress-sampling.lua) 使用 `test-copy`，全程暂停，比较九种状态查询的返回值及表中三项耗时。

### 1.2.0 本地验证

在 Windows x64 的 DF 53.17 和 DFHack 53.17-r1 独立副本中，用暂停的 `QA_` 测试存档运行 [fortress-settings.lua](tests/fortress-settings.lua)。只在可丢弃副本中运行，测试会更改示例配置和 DwarfTalk 偏好。

| 阶段 | 已验证的行为 |
| --- | --- |
| `test-copy core` | 滑块端点、上下键、精确输入、越界拦截、取消、选择列表、布尔开关和整组重置确认。 |
| `test-copy talk` | 用默认配置的 DwarfTalk 0.70，把气泡时长改为 9 秒，节奏改为 quiet。重置要塞设置后两项保留。 |
| 重启后 `test-copy restore` | 重新读出 9 秒和 quiet，逐项恢复到 3 秒和 balanced，再解除两个控件的绑定。 |

[fortress-diagnostics.lua](tests/fortress-diagnostics.lua) 使用 `test-copy` 参数，在暂停的便携测试副本中临时注册三个模组。覆盖多层依赖、补装前置、版本修复、双向跳转、可选警告、声明冲突和排队接手。脚本结束时移除测试声明。另在已接入的 Actions 0.7.1、Walking 0.2.12 和 DwarfTalk 0.70 环境复测，`dwarf.pose` 在 Actions 与 Walking 间交接时没有触发冲突。

[fortress-performance.lua](tests/fortress-performance.lua) 使用 `test-copy` 参数，在全新测试会话中检查嵌套计时、慢回调标记、按模组查看和清空记录。测试会主动触发两次 `QA expected performance error`。另使用 Actions、Walking 和 DwarfTalk 的 `status` 服务各调用 25 次，逐项核对归属与次数。

用 [fortress-coop.lua](tests/fortress-coop.lua) 和测试客户端复测实际生产任务。构建 9011 的一次采样记录了 854 次回调、1 次生产通知、0 次回调错误。Actions 的快照任务执行 422 次，单次峰值 2 ms。示例的库存查询执行 2 次，单次峰值 20 ms。耗时取决于机器、存档和采样区间，不能据此推断整个游戏或任一模组的全部开销。

[fortress-work.lua](tests/fortress-work.lua) 在空闲的暂停副本中运行 `test-copy start`，等待队列排空后运行 `test-copy check`。构建 9012 在有 10,377 件物品、24 座已建成工坊的同一存档上，让两个客户端交替获取 10 次库存报告。每轮先清缓存，五轮总耗时的中位数为实时查询 47 ms、共享查询 5 ms，包含首次完整扫描。另测两个异步请求合并成一次扫描，分 21 批完成，均返回 134 份饮品、17 个堆叠。测试仅反映同一游戏刻内重复查询的开销。

[fortress-behavior.lua](tests/fortress-behavior.lua) 在暂停的测试副本中运行 `test-copy start`，解除暂停等到有公民移动、换任务和开始工作，再暂停运行 `test-copy check`。脚本比对游戏位置和任务，检查面板刷新、两个模组各自拿到的坐标，以及取消订阅前后同一游戏刻的状态。可与生产联测一起运行。`unit.work.change` 等低频事件另用[离线测试](tests/behavior.lua)构造确定的转换顺序。

构建 9013 在 143 名公民的测试要塞运行了 309 个游戏刻。两个测试模组共用 103 次采样，记录到 1,232 次相邻移动、12 次换层、27 次任务变更和 11 次开始工作，另收到 2 次有执行者的工作完成通知。关闭最后一个监听器前后，同一刻均为 35 人移动、4 人工作。该次生产联测无回调错误。

[claim-many.lua](tests/claim-many.lua) 测试成组申请、不同到达顺序、部分资源不可用、拒绝交接、批量清理和回调重入。暂停便携副本后用 [fortress-claim-many.lua](tests/fortress-claim-many.lua) 参数 `test-copy` 验证整组接手、诊断详情和释放。测试使用独立资源名。

[life.lua](tests/life.lua) 检查前往目的地、任务计时、短暂缺少动作、连续换任务、四种生活状态的进入与退出。[social.lua](tests/social.lua) 检查说话目标核验、独白、社交成员去重、压力分级和情绪分批扫描。22 组离线测试通过。未在其他游戏版本或操作系统上复测。

构建 9015 在 143 名公民的测试副本中验证了整组申请和退让、拒绝交接、诊断详情及 Actions 和 Walking 的单项交接。单独订阅生活事件后运行 2,780 个游戏刻，采样 463 次。观察到 9 次开始进食、20 次开始饮用和 13 次入睡。此期间未自然出现 Rest 任务，休息事件只做了离线测试。带着一组已持有申请、另一组等待申请和活动监听返回标题，再次读档后均已清空。

在暂停的便携测试副本中运行 [fortress-social.lua](tests/fortress-social.lua) 并传入 `test-copy start`，解除暂停，等待数百刻后暂停并运行 `test-copy check`。测试同时检查两个订阅者是否各自持有独立数据。

构建 9016 在 143 名公民的隔离副本中运行 3,133 个游戏刻，两个测试模组共用 1,044 次采样。记录到 91 次开始说话、108 次公民加入社交活动、368 次社交成员变动通知、833 次压力数值变化、4 次压力等级变化、1,816 条新情绪。91 次说话均为独白，明确目标的双人交谈只通过离线测试。实机验证 42 人的社交活动在面板中以人数显示，重新读档后监听、历史扫描和采样统计已清空。

## 1.1.1 跨模组协作

1.1.1 增加[绘制权交接回调](mod/anvilweave/README.md#交接前停止原生绘制)。启用前检查 `aw.CLAIM_API == 1`。旧持有者可以在新持有者接管之前同步停止绘制，停止失败时拒绝抢占。无需回调的 Mod 可以继续使用原来的两参数调用。

1.1 系列新增跨 Mod 消息、服务查询、帧计时、资源协调、功能开关和回调耗时统计。旧 Mod 可以通过[可选适配器和配置导入示例](examples/optional/README.md)逐步接入。没装核心库的玩家仍可使用原 Mod 的功能，具体回退逻辑由原 Mod 提供。

安装下方已发布的核心库和配套示例。请只保留一份核心库。读档后运行 `anvilweave-demo link`，用 `gui/anvilweave` 查看 Features 与 Runtime。另一个 Mod 可以用两行订阅生产通知。

```lua
local m = reqscript('anvilweave').mod('my_report', 1)
m:listen('anvilweave_demo', 'produced', 'log', function(e) m:log(e.job) end)
```

使用消息、服务或基本资源申请时声明 `requires={anvilweave='^1.1.0'}`。依赖同步交接回调时使用 `requires={anvilweave='^1.1.1'}`。参见[协作接口参考](mod/anvilweave/README.md#11-跨-mod-协作)和[示例操作](examples/anvilweave-demo/README.md)。使用 1.0.0 的玩家请更新前置库后再启用联动。

## 下载安装 1.54.26

**[在 Steam 创意工坊订阅核心库](https://steamcommunity.com/sharedfiles/filedetails/?id=3855339161)**，安装与游戏版本匹配的 DFHack，下载完成后重启游戏。已有手动安装版本时先备份，避免同时加载两份核心库。下方 ZIP 用于手动安装，示例模组独立分发。

[标准版 1.54.26](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-1.54.26.zip) · [可选示例 1.54.26](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-demo-1.54.26.zip) · [SHA-256 清单](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/SHA256SUMS.txt)

[示例法语包](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-demo-fr-1.54.26.zip) · [作者 SDK 0.6.39](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-sdk-0.6.39.zip) · [可选原生插件管理工具 0.3.0](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-plugins-0.3.0.zip)

[Windows x64 组件版](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-1.54.26-windows-x64.zip) 包含核心库、短音效和可选渲染器。工坊订阅已包含这些组件。手动安装时仅保留一份 AW。纯 Lua 标准版适合无需原生渲染和音效的玩家。[Worldgen 0.1.3](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-worldgen-0.1.3.zip) 是用于新世界语言生成的独立实验，普通玩家无需安装。

[作者试用包](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/AnvilWeave-1.54.26-author-trial.zip)包含标准核心、SDK、示例与[独立接入任务](AUTHOR-TRIAL.md)。[通信联调包](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.26/anvilweave-relay-test-kit-1.54.26.zip)只供开发者在隔离环境中测试，普通玩家无需安装。请勿将[模拟签发服务](relay/README.md)或本地测试目录暴露到公网。

**从 0.5 升级请先备份。** 关闭游戏，替换核心库和已安装的示例。执行 `anvilweave doctor` 检查依赖，进入要塞后再检查一次。旧版示例的依赖上限是 `<1.0.0`，只换核心库会使示例被阻止。第三方 Mod 也需要符合各自声明的范围。

将核心库解压到 DFHack 数据目录的 `mods` 文件夹，确认存在 `mods/anvilweave/info.txt`。重启游戏后运行 `gui/anvilweave`。在标题页查看依赖，读档后编辑配置、检查 Buff 或打开扩展页。安装可选示例后，用 `anvilweave-demo industry` 打开库存和生产面板，或用 `anvilweave-demo ui` 打开 Workshop。界面使用英文原生控件。

作者在要塞加载后用两行查询饮品总份数和堆数。

```lua
local m = reqscript('anvilweave').mod('cellar', 1)
local servings, stacks = m:countItems{type='DRINK'}
```

继续用 `m:onProduction('brew', {reaction='BREW_DRINK_FROM_PLANT'}, fn)` 按工作计数，或用 `m:onReaction('outputs', 'BREW_DRINK_FROM_PLANT', fn)` 接收各次产出的新增物品 ID。详情见作者参考。查询接口只读，库不替换 RAW 配方。

**实际属性会随存档保存。** 移除或降级前，在每个受影响的要塞里先停止施加效果的 Mod，运行 `anvilweave purge --all`，确认 `anvilweave buffs` 显示无记录后保存退出。清理细节与兼容性边界见安装说明。

- [安装说明与 API 1 参考](mod/anvilweave/README.md)
- [可选示例说明](examples/anvilweave-demo/README.md) · [库存报告、生产统计与限时效果源码](examples/anvilweave-demo/scripts_modinstalled/anvilweave-demo.lua)
- 本地构建的发布文件在 `dist/` 下。核心库和示例各自解压到同一 `mods` 目录。示例需要核心库，核心库可独立使用。

## 许可与署名

本模组由月之神社同人社区开发维护。访问[社团官网](https://byayoi.org/)或浏览[社团的其他开源项目](https://github.com/orgs/byayoi-org/repositories)。

本项目原创代码与文档采用 [CC BY-NC-SA 4.0](LICENSE)（署名—非商业性使用—相同方式共享）。社团名称与像素 Logo 不在授权范围内。 原始图标见 [assets/logo.png](assets/logo.png)。

Developed and maintained by [月之神社同人社区](https://github.com/byayoi-org) · [Website](https://byayoi.org/). Original code, documentation, examples and SDK templates are licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). The group name and pixel logo are excluded.

分享原作或改编作品时，请保留署名和许可链接，标明修改，并遵守非商业性使用与相同方式共享条款。署名示例为「[AnvilWeave · 砧织](https://github.com/byayoi-org/AnvilWeave)，[月之神社同人社区](https://byayoi.org/)，[CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)」。使用此前已按 MIT 分发的副本时，可继续遵循该副本所附的 MIT 许可。

## 构建和测试

在项目根目录运行。离线测试使用 Lua 5.3，每个脚本在独立进程执行。打包与校验使用 PowerShell。

```powershell
pwsh -File tools/test.ps1 -Lua lua
pwsh -File tools/build.ps1
pwsh -File tools/build.ps1 -VerifyOnly
pwsh -File tools/build-sdk.ps1
```


## 联合修复 · Repair plans

在「兼容检查 → 联合修复」或 `anvilweave ui plans` 中比较多个前置的组合。从「修复建议」按 Ctrl-P 可直达。若没有巡检基准，先在「更新预演」输入候选版本，再按 Ctrl-P 比较。再次按 Ctrl-P 可返回手填草稿，按 Enter 则把选中的整份方案带回预演。

命令 `anvilweave plans orchard 2.0.0 mill 2.0.0` 会按当前声明分别试算单项与组合。先看新增受阻和可选损失。搜索最多计算 64 种组合并显示最多 8 项有恢复效果的方案。AW 不会联网查版本、写入基准或更改模组。

Run `anvilweave ui plans` or press Ctrl-P in Update preview to compare version inputs together. Press Ctrl-P again to return to the draft, or Enter to preview the selected plan. Check the search limit, new blocks and optional losses. Release availability and gameplay require separate verification.

## 修复建议 · Repair advice

运行 `anvilweave ui repair`，或在「版本巡检」「依赖诊断」按 Ctrl-H。AW 会合并同一前置的要求，提示查找较新或较旧的版本。若无共同范围，先核对依赖方的兼容版本。预演里可看到预计恢复、新增受阻和可选功能变化。按 Enter 查看单项预演或诊断。

`anvilweave repair` 仅查看已登记模组。`anvilweave repair orchard 2.0.0` 可单独试算一个假设版本。结果基于当前声明，实际发布版本及玩法须另行核对。不会安装、降级或禁用任何模组。

Open `anvilweave ui repair` or press Ctrl-H from Version watch or Diagnostics. Check the shared ranges and review one alternative with Enter. The read-only preview uses current declarations. Check actual releases and test changes on a copy.

## 版本巡检 · Version watch

在要塞打开「兼容检查 → 版本巡检」或 `anvilweave ui watch`。默认只在本次载入期间比较 DF、DFHack、AW 和已登记模组的版本及依赖状态。出现变化时，工具栏显示琥珀色标记，有受阻模组时红点优先。总览合并显示一条提醒。Ctrl-J 暂时忽略提醒，仍可查看变化。

更新前在巡检首页按 Enter 选择「记为基准」并确认，或执行 `anvilweave version-watch accept`，随后保存游戏。下次载入同一要塞时用 `anvilweave version-watch` 查看变化。Ctrl-D 可确认移除已保存的基准。自动巡检不写入存档，不扫描外部包，也不运行模组的测试代码。符合声明的模组仍需验证实际功能。

Open **Compatibility → Version watch** in a fortress. Choose **Remember** before an update, confirm and save the game to compare across reloads. Without a saved baseline, the comparison is session-only. The watch checks registered dependencies and host versions. Amber marks changes and red takes priority for blocked mods. Use `anvilweave version-watch` to inspect the report.

## 更新前检查依赖 · Preview dependency changes

在管理中心打开「兼容检查 → 更新预演」，或运行 `anvilweave ui impact [模组 ID]`。从「已登记模组」按 Ctrl-P 可直接预演选中的模组。按 Enter 或双击输入目标版本，Ctrl-X 模拟移除，Ctrl-D 撤销选中项，Ctrl-J 清空全部。可以连续调整多个模组。星号标明计划项，选中受影响模组即可查看依赖链。Ctrl-R 重新核对，离开页面即清空计划。

Open **Compatibility → Update preview**, run `anvilweave ui impact [mod_id]`, or press Ctrl-P on a registered mod. Press Enter or double-click to try a version, Ctrl-X to simulate removal, Ctrl-D to undo that entry, or Ctrl-J to clear the plan. Combine edits and select a dependent to inspect its chain. Ctrl-R rechecks the plan. Leaving the page discards it.

在 DFHack 控制台运行 `anvilweave impact orchard 3.0.0`，把示例 ID 和版本换成计划更新的模组。`anvilweave impact orchard 3.0.0 addon remove` 同时预演升级和移除。`blocked` 是预计新增的阻断，`still_blocked` 是原先已受阻，`optional` 表示可选功能的可用性变化。箭头沿依赖指向原因。核对作者的新版本要求后再在测试副本中验证。

The read-only `anvilweave impact <id> <x.y.z|remove>` command checks currently registered declarations on the current host. Repeat the ID and version pair for a combined plan. It never installs or removes anything. New or changed declarations in replacement packages, unregistered scripts and actual gameplay still require separate checks.

[命令别名 · Command aliases](sdk/ALIASES.md) · `./sdk/aw.ps1 new river_cellar stock -Aliases rc,cellar-quick` 为同一个模组添加短命令。主入口、登记 ID 和要塞数据保持不变。

`tools/build-sdk.ps1` 生成含示例、LuaLS 声明和原生打包工具的 `dist/anvilweave-sdk-0.6.39.zip`，同时生成独立的 `dist/anvilweave-plugins-0.3.0.zip` 玩家工具。`tools/test.ps1` 在核心库离线测试后运行 SDK 测试，解压 SDK 并在临时目录联测九个示例和两个额外生成的项目。可用 `tools/test-sdk.ps1 -Lua lua -CoreDirectory <核心库目录>` 单独检查其他版本。

也可指定 DFHack 的 Lua 5.3 运行库与兼容的测试器。该测试器按顺序接收 DLL 路径和脚本路径，脚本错误时需返回非零退出码。

```powershell
pwsh -File tools/test.ps1 -Runner D:/Tools/lua-test-runner.exe -LuaDll 'D:/Steam/steamapps/common/DFHack/hack/lua53.dll' -DFHackVersion 53.17-r2
```

`test.ps1` 自动发现 tests 目录中名称不以 fortress 开头的 Lua 文件。`build.ps1` 检查核心库、示例和法语包的版本、依赖、入口和文件清单，检查字体散列，逐项核对 ZIP 内容并生成 SHA-256 清单。新增发布模块时同步更新构建工具中的模块列表。`-VerifyOnly` 对照当前源码和清单复核发布包，不会覆盖产物。同一 PowerShell 和 .NET 工具链重复构建可以得到相同散列，不同压缩运行时的 ZIP 字节可能不同。

在本机 DFHack 53.17-r1 的共存测试中，脚本加载器按字符串比较 `NUMERIC_VERSION`，旧版 `8` 会排在 `10` 前面。1.2.0 核心和示例从 `9010` 起使用四位构建号，已验证与工坊 1.1.1（8）共存时会选中本地包。后续打包请同时确认数值与字符串排序，并用 `anvilweave doctor` 核对实际加载版本。

离线套件模拟 DFHack 接口，检查版本与地图限制、命名冲突、回调中的取消和替换、报错隔离、持久化值校验、重载及卸载。它不验证原生事件触发和实际磁盘读写。

在临时测试要塞进行实机检查时，先暂停，运行 `lua -f D:/AnvilWeave/tests/fortress.lua`，按实际路径调整。解除暂停并等到至少一项工作完成且经过至少 10 个游戏 tick，再暂停并运行同一命令。测试会主动抛出一次带有 `intentional isolation test` 的回调异常，验证另一个客户端依然能工作。成功时输出 PASS 并清理两个测试客户端的数据。中途退出时丢弃测试副本即可。

### 1.30.0 与 SDK 0.4.9 验证记录

Windows DF 53.17、DFHack 53.17-r1 和 r2 的便携测试副本各通过 49 组离线测试以及 [9 个 SDK 示例的要塞检查](tests/fortress-sdk.lua)。两个环境都读到 143 名公民和 192 × 192 × 86 的地图尺寸。LuaLS 补全测试通过，SDK 声明与 45 个核心函数、195 个客户端方法逐项核对。11 个项目在 1.30.0 均通过，1.29.0 运行 10 个，1.28.0 运行 9 个，1.20.0 至 1.27.0 各运行 8 个，1.12.0 运行 5 个。其余项目按最低版本要求阻止启动。

在 r2 上另做一次对照。用只列 r1 的测试清单启动，示例和两个外部模组都被阻止。关闭测试副本，只替换 AW 的 [host-policies.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-policies.lua)，再启动并进入同一测试档。三个客户端全部启动，57 个客户端文件的 SHA-256 没有变化。原生功能仍按自己的要求禁用。

#### 下一次 DFHack 升级如何复测

1. 仅在独立测试环境安装 AW 和 SDK 的 `examples/fortress-pulse`。保留旧客户端原文件，入口脚本与[固定样本](tests/fixtures/fortress-pulse-1.30.0.lua)相同。先运行离线测试。[升级模拟](tests/hosts.lua)在隔离的 Lua 环境中改变公民查询和地图尺寸接口，检查旧客户端在更新 AW 适配器后仍能工作。
2. 在未列入清单的目标版本用 `lua -f <路径>/tests/fortress-hosts.lua test-copy blocked title` 验证。载入已暂停、目录以 `QA_` 开头的专用测试档，再把最后一个参数换成 `fortress`。全程保留原生组件约束。
3. 检查依赖的接口与返回值。必要时更新 [hosts.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/hosts.lua) 和各领域的实现。在候选 AW 中仅给待验证的清单增加精确组合，并完整重启。对两个阶段执行相同命令，把 `blocked` 换成 `ready`。检查诊断、重载和卸载，运行领域测试。任何一项失败都要先修正或撤下该组合。
4. `smooth-movement` 需要另测状态解析、缺少插件时的降级、资源移交和恢复。Lua 功能验证不能替代这些检查。记录测试范围和未验证项后再发布。

### 1.29.0 与 SDK 0.4.8 验证记录

在 DF 53.17 Windows 的两个便携副本上分别使用 DFHack 53.17-r1、53.17-r2 运行[生命周期联测](tests/fortress-lifecycle.lua)。标题界面先登记使用方，再登记服务方。两者等到 `QA_panels` 载入才启动，使用方成功调用服务。故意让服务的第一个计时器抛出异常后，AW 回收资源并按三刻延迟重新启动服务，依赖方也随之恢复。手动停止、重启、旧客户端失效、成组资源和界面刷新均通过。r1 副本在第一个游戏刻暂停，确认重试处于等待状态后用 `resume` 恢复，至第 12 刻验证通过。两个副本均未保存。

运行方法为 `lua -f <路径>/tests/fortress-lifecycle.lua test-copy title`，载入暂停的专用测试档后将末尾参数换为 `check`。等测试副本自动暂停后用 `verify`。若提前暂停且服务状态仍为 `retrying`，先用 `resume`，等游戏刻推进后再验证。该测试会故意触发一条回调错误，只在可丢弃的便携测试副本中运行。

r2 副本还运行了[八个 SDK 示例](tests/fortress-sdk.lua)。暂停计数器无需手动启动，执行状态命令也没有产生第二个监听。完成联测并移除临时登记后，r1 登记 6 个模组，含 8 个 SDK 示例的 r2 登记 12 个。两边 `doctor` 均为 0 阻止、0 警告。

两套环境各通过 48 组离线测试。[生命周期测试](tests/lifecycle.lua)覆盖切换要塞、清理部分初始化、停止回调报错、运行中变更托管关系和重试上限。SDK 公开声明核对 41 个核心函数及 195 个客户端方法。LuaLS 3.19.4 检查八个模板和补全提示。10 个测试项目在 AW 1.29.0 全部通过，1.28.0 通过 9 个，1.20.0 至 1.27.0 各通过 8 个，1.12.0 通过 5 个，其余均按声明的最低版本拦截。

### 1.28.0 与 SDK 0.4.7 验证记录

DF 53.17 Windows 隔离副本分别搭配 DFHack 53.17-r1、53.17-r2，在标题界面和暂停的 `QA_panels` 测试档运行[兼容性联测](tests/fortress-compat.lua)。两次均读到 192 × 192 × 86 的地图，缺失的 Lua 函数只进入备用路径。将 `eventful` 分别声明为要求 r1 和 r2 后，恰好只有对应版本的功能可用。硬性版本不符同时阻止了测试模组及其依赖方。界面刷新、关闭和临时登记清理均通过。测试没有安装或切换原生插件，没有保存测试档。

未加入 SDK 示例时，r1 登记 6 个模组，r2 登记 4 个。两个版本的 `doctor` 都没有阻止或警告已登记的模组。r2 缺少 `dwarf_step` 与 `dwarf_talk` 的登记，不能据此认定这两个模组支持 r2。将 SDK 的七个示例一起装入 r2 副本后，[实机测试](tests/fortress-sdk.lua)核对了地图、143 名公民、134 份饮品、双语通知、面板控件和监听清理。

两套环境分别通过 47 组离线测试，包括[版本比较、插件合并查询与功能降级](tests/compat.lua)。SDK 声明对照运行时核实 38 个核心函数和 195 个客户端方法。LuaLS 3.19.4 检查七个模板和补全结果。9 个项目在 AW 1.28.0 全部通过。在 1.20.0 至 1.27.0 的八个版本中，各有 8 个通过，兼容性示例按最低依赖版本被阻止。在 1.12.0 上有 5 个通过，4 个按版本要求被阻止。

### 1.27.0 与 SDK 0.4.6 验证记录

Windows x64、DF 53.17，核心库、示例与法语包构建号 9042。分别用 DFHack 53.17-r1 与 53.17-r2 的 Lua 运行时完成 46 组离线测试。两个版本的 8 个 SDK 项目全部通过。[农业用例](tests/agriculture.lua)覆盖种子转化、同格歧义、收获证据、季节边界、单格泥层、树木成长与死亡、未探索格、回调隔离和换档清理。

[要塞实测](tests/fortress-agriculture.lua)使用两个独立的便携测试副本，每次推进 3,201 刻。初始 4 块农田、41 件在田作物。分别核对了一份作物从 284/300 到成熟物品再到收获的过程，并标记一棵可见树木供工人砍伐。两次都确认了一次成熟、一次收获、一次伐木，并通过 Farms 页刷新、回调隔离、监听清理。未保存测试进度。

| DFHack | 播种 | 每个客户端的生长通知 | 农田采样 | 地图与植物采样 | 采样错误 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 53.17-r1 | 9 | 1,479 | 128 | 640 | 0 |
| 53.17-r2 | 10 | 1,481 | 128 | 640 | 0 |

两次测试的三层 1,875 格范围各完成 10 轮植物扫描。性能分析器记录的单次农田采样自身耗时最高 3 毫秒，地图与植物采样最高 1 毫秒。游戏状态与机器负载会影响这些数字。另在 r2 上完成了 1,400 刻的任务与物流回归，两个客户端各收到 15 次交付。`anvilweave plugin eventful 53.17-r2` 通过，指定旧版 r1 时返回 `plugin_version`。此结果仅适用于实际检查的宿主和插件，原生扩展仍需逐一核对目标版本。

SDK 声明对照运行时核实 36 个核心函数与 193 个客户端方法。LuaLS 3.19.4 检查六个模板、农业方法、事件和回调字段。八个独立项目在 AW 1.20.0 至 1.27.0 的八个版本均通过。1.12.0 上五个通过，三个按最低依赖版本被拦截。

### 1.26.0 与 SDK 0.4.5 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9041。45 组离线测试通过。[地图用例](tests/terrain.lua)用模拟地图验证坐标、遮蔽、跨层筛选、岩浆、温度预警、挖掘阶段、取消指令、未分配区块、不同订阅时间、共享扫描、限时让出、回调隔离和换档清理。

[实机测试](tests/fortress-terrain.lua)在一次性便携要塞副本中执行。六个模组通过依赖检查。初始地图 192 × 192 × 86 格。水区 81 格中有 20 格可见水面。五个监听共用三个范围。推进 2,001 刻，两个客户端各收到 1,989 次液体变化。以 2/7 为水深阈值，观察到 280 次上升越线、283 次回落。开挖一格可见石墙，观察到一次指令和一次推测完成，最终格为石地板。测试副本未保存。

三层共 2,883 格的范围完成四轮扫描。AW 性能分析器记录了 400 次采样，单次自身耗时最高 3 毫秒，未记录采样错误。耗时和观测次数取决于机器负载、范围与游戏进程。已检查 Terrain 页刷新、按坐标查询和移除全部监听后的清理。

SDK 声明对照运行时核实 35 个核心函数与 182 个客户端方法。LuaLS 3.19.4 检查六个模板、地图方法和回调补全。八个独立项目在 AW 1.20.0 至 1.26.0 的七个版本上均通过。1.12.0 上五个通过，三个按最低版本要求被拦截。

### 1.25.0 与 SDK 0.4.4 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9040。44 组离线测试通过。[任务用例](tests/jobs.lua)覆盖分配与开工、动作中断、重复生产、延迟通知、部分交付、订阅隔离、停滞阈值、诊断分组、监听回滚和换档清理。

[实机测试](tests/fortress-jobs.lua)在隔离的便携要塞副本中执行，未保存。六个模组均通过依赖检查。初始 188 个任务中有 13 个搬运任务。测试查询了工人、物品、建筑、桶、箱和车辆，随后创建并移除一个无人认领的暂停订单，用来核实取消推断。推进 1,400 刻，共 140 次采样。性能分析器记录的单次采样自身耗时最高 7 毫秒，采样错误为零。耗时取决于要塞规模和机器负载。

本轮观察到 74 次创建、75 次分配、47 次开工、15 次开始搬运和 7 次停滞。63 次结束包括 43 次完成、1 次推测取消和 19 次原因未知。两个独立客户端各收到 16 次交付。初始任务可能已经在途，各事件数量无需相等。Jobs 页面刷新、最近 32 条结束记录和最后一个监听解除后的清理均通过检查。

SDK 对照运行时核实 34 个核心函数和 175 个客户端方法。LuaLS 3.19.4 检查六个模板以及任务方法、事件名和回调字段补全。八个独立项目在 AW 1.20.0 至 1.25.0 的六个版本上均通过。1.12.0 上五个通过，三个按最低依赖版本被拦截。

### 1.24.0 与 SDK 0.4.3 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9039。43 组离线测试通过。[建筑用例](tests/workshops.lua)覆盖占地缺口、工人到岗、队列重排、暂停和重复标记、缓存隔离、跨刻插入与移除、回调报错和换档清理。

[实机测试](tests/fortress-workshops.lua)仅在一次性便携副本中运行。六个模组通过依赖检查。起始 1,234 栋建筑、24 间工坊、3 座熔炉。逐一核对建筑状态和关联物品查询后推进 1,400 刻。创建并移除一个缺角的 2×2 活动区，实际占地为 3 格。观察到 2 次完工、5 次开工、3 次停工、5 次队列变化、10 次状态变化和 1 次进入空闲。两个客户端各收到 5 次开工通知。

本次共完成 47 轮建筑扫描、471 个分段和 140 次工坊采样。AW 性能分析器记录的单次采样自身耗时最高 3 毫秒，无采样错误。耗时随要塞规模、任务数量和本机负载变化。清除全部监听后两个观察器均已关闭。

SDK 对照运行时验证 33 个核心函数与 169 个客户端方法。LuaLS 3.19.4 检查六个模板及建筑回调补全。八个独立测试项目在 AW 1.20.0 到 1.24.0 的五个版本均通过。在 1.12.0 上五个通过，三个因最低版本要求被阻止加载。

### 1.23.0 与 SDK 0.4.2 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9038。[离线测试](tests/inventory.lua)覆盖阈值两向穿越、材料与品质筛选、腐烂、磨损、容器、堆叠变化、移出列表与待回收的区分、扫描跨刻变动、回调隔离和卸载清理。

在装有六个模组的[独立要塞副本](tests/fortress-inventory.lua)中，起始在场物品 10,377 个。一次 840 刻联测完成 14 轮扫描，记录到 7 次进食或饮酒，两个模组分别收到一次同阈值预警。饮料由 134 份降至 127 份，其中与单一饮酒任务关联的有 6 次。原始创建通知和新快照事件各 5 次。此次联测没有观察到自然腐烂和磨损变化，这两项由离线测试验证。

最终安装包通过 42 组离线测试。上述 840 刻联测中完成 527 次分段扫描，AW 性能分析器记录的库存采样单次最大耗时为 4 毫秒。这个结果取决于要塞规模、订阅数量和本机负载。SDK 对照当前运行时检查 32 个核心函数和 163 个客户端方法。六个模板均通过 LuaLS 检查。八个 SDK 测试项目在 1.20.0 至 1.23.0 的四个版本上全部通过，在 1.12.0 上五个通过，三个按最低版本要求阻止加载。

### 1.22.0 与 SDK 0.4.1 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心、示例与法语包构建号 9037。[离线用例](tests/world.lua)覆盖跨年、日期重复、倒退和跳时、未知天气、订阅时机、回调异常隔离与卸载清理。

[要塞联测](tests/fortress-world.lua)仅用于一次性便携副本，会临时切换天气。六个模组通过依赖检查。推进 1,205 个游戏刻，确认 24 次整点、一次换日、一次黎明、一次黄昏，两条日历规则各触发一次。两个客户端分别收到晴转雨、雨转雪、雪转晴三个变化，四个降水开始和停止事件各触发一次。命令行、World 页面、示例启停和独立事件副本通过检查。

41 组离线测试通过。SDK 0.4.1 对照运行时检查 31 个核心函数和 160 个客户端方法。八个 SDK 测试项目在 AW 1.20.0、1.21.0 和 1.22.0 上均通过，在 AW 1.12.0 上五个可用，三个按各自的最低版本要求阻止加载。LuaLS 3.19.4 检查六个模板，并测试日历与天气回调的字段补全。

### 1.21.0 与 SDK 0.4.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库与配套示例构建号 9036。联测 SDK 生成的八个模组。核心版本 1.2.0、1.12.0、1.18.0、1.19.0、1.20.0 和 1.21.0 分别允许 5、5、6、7、8 和 8 个项目运行。未满足版本要求的项目会被依赖检查阻止。测试还检查版本参数、已有配置保护和 ZIP 文件清单。

[声明测试](tests/sdk/types.lua)比对运行时的 30 个核心函数与 155 个客户端方法，核对方法名称和固定参数数量。用 LuaLS 3.19.4 检查六个生成的项目。用 Node.js 执行 `node tests/sdk/luals.mjs <LuaLS可执行文件> <生成的项目目录>` 可复查核心与客户端补全、直接获取客户端、事件名、时间单位和滑块参数提示。该测试用内存中的临时编辑内容，不改项目脚本。

将 SDK 包内六个示例安装到便携 QA 副本，重启并载入暂停的测试档，在 DFHack 执行 `lua -f D:/AnvilWeave/tests/fortress-sdk.lua test-copy`，路径按本机调整。实测 12 个登记模组无阻断或警告，统计到 143 名公民和 134 份饮品，中文通知合并、面板设置与监视清理通过。另开启采样并运行 1,210 个游戏刻，人口定时器、生产监听、库存面板和调试监视共记录 6 次回调，无错误或慢调用。库存查询和双语通知示例没有作者回调，审计计时显示 `PARTIAL`。

### 1.20.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9035。40 组离线测试、5 个 SDK 示例及三个安装包校验通过。[调试中心测试](tests/journal.lua)覆盖日志级别、容量限制、监视值、调用关联、递归拦截、队列、协程隔离、存档切换、导出重名及写入失败。

[实机脚本](tests/fortress-journal.lua)只在暂停的便携 QA 存档副本中运行。执行 `lua -f D:/AnvilWeave/tests/fortress-journal.lua test-copy start`，按本机调整路径，随后将末尾参数依次改为 `live`、`frozen`、`export`，各步间隔至少一秒。最后一步会故意让测试服务报错一次并在测试副本中生成报告。

实测按模组追踪保留了三方嵌套调用，400 次无关调用未挤掉目标记录。核对了中文贴图、冻结与恢复、搜索、手动刷新、取消导出、错误定位和报告范围。示例读取到 143 名公民和 134 份饮品。共享面板、快捷键及多语言实机回归通过。

### 1.19.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9034。39 组离线测试和 5 个 SDK 示例通过。[面板测试](tests/controls.lua)覆盖同名设置隔离、过期操作、写入失败、回调异常、旧值兼容、分页筛选和存档切换。

[实机回归脚本](tests/fortress-panels.lua)仅用于暂停的便携 QA 存档副本。安装核心库和示例，在 DFHack 执行 `lua -f D:/AnvilWeave/tests/fortress-panels.lua test-copy open`，路径按本机调整。等待至少一帧后将末尾参数改为 `tiles`。实测最小窗口中的中文贴图、面板编辑、跨模组占用处理、143 名公民的 12 页名单、分组、搜索、选中回调及清理。另用 `seed` 设置目标 57、按堆计数和种子，保存测试副本、重启并读档后用 `reload` 检查三项值并恢复默认。快捷键与多语言实机回归也已通过。

### 1.18.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库、示例和法语包构建号 9033。38 组离线测试及 5 个 SDK 示例通过。[多语言测试](tests/localization.lua)覆盖地区标签回退、扩展包顺序、内容冲突、模板变量、异常输入、存档切换、写入失败和字形缓存。

[实机回归脚本](tests/fortress-localization.lua)使用暂停的便携 QA 要塞、默认横幅位置及上述三个包。在 DFHack 执行 `lua -f D:/AnvilWeave/tests/fortress-localization.lua test-copy send`，路径按本机调整。推进几个游戏刻后暂停，在 6 秒内运行同一命令并把末尾参数改为 `banner`。随后依次运行 `history`、`window`，每步至少让界面绘制一帧。测试核对中文横幅、消息详情与弹窗中各 52 个图块，确认原生公告保留可读文本，并检查独立法语包和语言切换。另在保存副本后重启读档，验证 `zh-cn` 设置保留并命中 `zh` 表。

### 1.17.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库与示例构建号 9032。37 组离线测试与 5 个 SDK 示例通过。[快捷键测试](tests/hotkeys.lua)覆盖路径重叠、占用检测、撤销、写入失败回滚、跨要塞隔离、旧命令失效和异常回调。

在暂停的便携 QA 要塞运行 `lua -f D:/AnvilWeave/tests/fortress-hotkeys.lua test-copy`，按本机路径调整。另可加 `seed` 保存一条自定义键，手动保存测试副本，重启并载入该 QA 副本后加 `reload` 检查持久化与恢复默认。[实机脚本](tests/fortress-hotkeys.lua)核对外部绑定、焦点隔离、冲突跳转、改键窗口和按键释放。另向隔离游戏窗口发送模拟组合键，验证 Ctrl+Shift+Y 改为 Ctrl+Shift+N 后，旧键失效，新键打开示例面板。尝试 Ctrl+Shift+P 时正确提示已有的 DFHack 启动器绑定，禁用和恢复默认均通过。

另在同一要塞中让 40 个模拟模组申请同一快捷键。实测 1 个动作生效、39 个动作报告冲突。逐个注销时，等待中的模组按登记顺序接手，最后保留原有的 25 条 DFHack 绑定。

### 1.16.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库与示例构建号 9031。[离线测试](tests/notifications.lua)覆盖分类和来源隔离、合并窗口、来源轮换、公告间隔、目标失效、已读与静音、容量限制、发送失败、卸载地图和过期计时器。

在暂停的便携 QA 副本运行 `lua -f D:/AnvilWeave/tests/fortress-notifications.lua test-copy send`，按本机路径调整。推进几个游戏刻后暂停，用 `test-copy check` 再运行同一脚本。[实机测试](tests/fortress-notifications.lua)验证 8 次发送合并为 3 条历史和 1 条游戏公告，最高优先级消息关联工作坊。实际检查了搜索、刷新、静音和未读筛选，以及工作坊和矮人的定位。另用 5 个模拟来源各更新同一键 500 次，保留 5 条各计数 500 的记录，游戏生成 1 条汇总公告。

### 1.15.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，核心库与示例构建号 9030。[离线测试](tests/storage.lua)覆盖旧数据、跨版本升级、默认值、缺步、递归读写、写入失败、快照恢复、过新记录保护和不同要塞隔离。

在暂停的便携 QA 要塞中执行 [三阶段实机测试](tests/fortress-storage.lua)。用 AW 1.14.0 和对应示例运行 `lua -f D:/AnvilWeave/tests/fortress-storage.lua test-copy prepare`，路径按本机调整。保存并重启，切到 1.15.0 两个包，用同一测试存档运行 `test-copy upgrade`，再次保存并重启后运行 `test-copy verify`。每次均使用 `QA_` 开头的独立副本。

测试中首次预演没有改写原记录，故意抛错的第 3 步也保留了原记录。修正后普通数据从 1 升到 3，配置从 1 升到 2。升级后更改数值与开关，存档重启后仍为 35 和 true。用保留的第 1 版快照重建后为 21 和 false。示例另有独立的生产记录，升级后仍为 29 次、BrewDrink、建筑编号 87。旧版设置界面测试和原生插件管理页回归测试通过。

### 1.14.0 与 SDK 0.3.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1，构建号 9029。34 组离线 Lua 测试通过。[管理中心实机测试](tests/fortress-plugins.lua)在便携副本的标题画面和暂停的 QA 要塞中均通过，共识别 78 个插件。临时登记两个要求不同宿主版本的模组，按其中一个 ID 筛选时仍可看到共用者。撤回冲突声明后，Ctrl-R 刷新恢复正常。Ctrl-G 和搜索均可用。

在另一个未复制 `export-world-map.plug.dll` 的空白副本中，首次启动识别 77 个插件，目标状态为 `missing`。用 SDK 0.2 和 0.3 分别打包 DFHack 自带的相同文件，两个包均通过预检。关闭测试游戏，用独立玩家工具对 0.3 生成的包模拟输入完整名称确认安装，文件哈希与原件一致，再次预检为 `PRESENT`。重启识别 78 个插件，目标状态为 `loaded`。测试用包只保存在本地，未测试第三方作者的 DLL。

[玩家工具测试](tests/sdk/plugins.ps1)在 Windows PowerShell 5.1 和 PowerShell 7 下通过，覆盖仅预览、空输入与名称大小写不符、同名冲突、确认期间出现新文件、宿主版本不匹配、ZIP 和 DLL 哈希校验、重复清单或字段、异常目录及无效 PE 文件。用 `tools/test.ps1 -Runner ... -LuaDll ...` 时，如 Lua 运行库旁的 `plugins/` 含 `eventful.plug.dll`，会用它执行这些独立安装测试。普通 Lua 测试不会加载任何新插件。

### 1.13.0 与 SDK 0.2.0 验证记录

Windows x64、DF 53.17、DFHack 53.17-r1。核心库与示例构建号均为 9028。33 组离线 Lua 测试通过，其中[自测套件](tests/audit.lua)覆盖错误归并、采样范围、可选插件、缺失与版本不符、命令不可用和资源排队。SDK 在 PowerShell 7 和 Windows PowerShell 5.1 下生成、验证了五个示例项目。用本机 `eventful.plug.dll` 在临时目录验证了原生包的清单和文件哈希，普通 Lua DLL 改名后被拒绝。SDK 不附带插件。

在暂停的便携测试副本中运行 `lua -f D:/AnvilWeave/tests/fortress-audit.lua test-copy`（按实际路径调整）。[实机脚本](tests/fortress-audit.lua)要求存档目录以 `QA_` 开头，检查真实插件状态、依赖恢复、可选与必需插件的区别及资源交接。另在该副本手动卸载、加载 DFHack 自带的 `export-world-map`，两次状态变化均可由 AW 检出。未测试第三方作者的二进制文件或工坊传输 DLL。

本轮共 10 个登记项、9 条依赖、1 项插件检查。推进至 3,100 刻后有 7 个登记项采到回调。再启动示例工作计数，执行两个库存查询并推进至 3,700 刻，合计 39,753 次计时回调，未发现错误或慢调用警告。`anvilweave_demo` 有 5 次计时回调并通过单项检查。`river_cellar` 和 `lake_cellar` 均返回 111 份饮品、14 堆物品，两个即时查询都没有计时回调，因此全局保持 `PARTIAL`。这些数值来自单个测试存档。

### SDK 0.1.0 验证记录

[SDK 离线测试](tools/test-sdk.ps1)从 ZIP 生成五个项目，并将打包结果交给[模拟 DFHack 环境](tests/sdk/projects.lua)加载。单独使用 AW 1.2.0 和 1.12.0 均通过，覆盖前置缺失、重复登记、跨模组缓存、重复启动、独立停止和跨要塞数据隔离。Windows PowerShell 5.1 与 PowerShell 7.6 均通过工具测试。

在 Windows、DF 53.17、DFHack 53.17-r1、AW 1.12.0 的便携副本中，复制三个 SDK 示例，另外用相同模板生成 `lake_cellar` 和 `sand_forge`。Steam 自动加载了已订阅模组，包括 DwarfTalk、Dwarf Actions 和 Dwarf Walking。本轮验证了共存。首次启动同时包含手动版和工坊版 AW，游戏选用了工坊版。重启复查时只保留工坊版 AW。

1. 标题和要塞内的 `anvilweave doctor` 均显示 9 个登记项，阻断与警告均为零。初始 143 名公民，两个库存模组都报告 134 份饮品、17 堆。
2. 人口报告、两个生产计数器各启动两次。在随后 3,100 刻内，人口定时器触发两次，两个计数器各记录 6 项工作。
3. 停止人口报告和 `hill-forge`，再运行 3,100 刻。`hill-forge` 保持 6，`sand-forge` 增至 12。全程 AW 记录 66,862 次回调、零回调错误。
4. 停止剩余监听，保存并重启。读档后两个计数器分别恢复 6 和 12，均未自动启动，人口定时器也未重启。两个库存模组均显示 102 份饮品、11 堆。不同要塞的实际产量和人口会不同。

## 1.1.0 验证记录

2026-12-13 在 Windows 的 DF 53.17、DFHack 53.17-r1 独立副本上测试。14 组 Lua 5.3 离线测试全部通过。

| 检查 | 结果 |
| --- | --- |
| 1.0.0 存档升级 | 保存退出，换用 1.1.0 核心库和示例后重新启动。18 次普通工作、5 次生产、3 次产出通知、配置 85 / 7 / false、嵌套数据和到期时间保留。撤销后力量从 1287 恢复到 1202。 |
| 首次配置导入 | 能导入 0 和字符串，再次导入时忽略新的值。已配置的示例保持玩家设置。 |
| 跨包消息与服务 | 在服务启动前先订阅，服务缺失时返回原因。连续两次连接后，6 次生产对应 6 条通知。远程库存与本地查询一致。断开后服务不可用。 |
| 暂停与资源交接 | 暂停期间帧任务触发 3 次，游戏时间任务等解除暂停后执行。优先级 20 的客户端释放资源后，由优先级 10 的客户端接手。 |
| 管理中心 | Features 可切换并恢复设置，Runtime 可控制统计，6 组回调记录均无错误。原有设置、依赖冲突与 19 项属性测试通过。 |
| 切换地图 | 带运行中的帧任务、服务和资源申请退出要塞再读档，旧客户端和资源清空，旧服务不可用，统计停止且无记录。 |
| 旧版回退 | 工坊 1.0.0 可通过 `base` 模式连接，默认模式报告协作接口不可用。完全缺少前置的情形通过离线测试和模拟查找失败验证。 |

### 实机复测 1.1

在独立测试副本中安装 1.1 核心库和示例，另将 `tests/fixtures/anvilweave-check` 复制到 `mods`。读入可以完成生产工作的测试档，保持暂停并关闭管理中心。按实际路径运行第一行，暂停等待至少一秒后运行第二行。恢复游戏，等至少一项工坊生产完成，再暂停执行第三行。测试会启停监听、切换设置并写入测试数据，完成后丢弃副本。

```text
lua -f D:/AnvilWeave/tests/fortress-coop.lua test-copy start
lua -f D:/AnvilWeave/tests/fortress-coop.lua test-copy paused
lua -f D:/AnvilWeave/tests/fortress-coop.lua test-copy check
```

升级检查沿用下方 `fortress-upgrade.lua` 的三个阶段。用 1.0.0 两包执行 `prepare` 和 `record`，保存并重启后用 1.1.0 两包执行 `verify`。以上测试使用独立客户端。

### DwarfTalk 接入试点

DwarfTalk 0.71.0-alpha.1 可用构建 9016 的 `SOCIAL_API=1`。输入 `dwarf-talk status`，`anvilweave.social` 显示 `active` 表示正在接收事件。交谈、社交成员、情绪和压力等级变化会提示 DwarfTalk 复查相关居民。DwarfTalk 仍会逐轮核对情绪、原生交谈参与者和双方接触记录。连续 60 轮实机对照中，事件辅助采集与同一游戏刻的全量快照逐字段一致。测试保留了 DFHack 53.17-r1 的文字气泡。

DwarfTalk 0.70.0-alpha.1 可选用 AnvilWeave 1.1。执行 `anvilweave ui features dwarf_talk` 即可管理本次采集、读档自启、对话气泡和自言自语显示。它沿用原来的配置文件。未安装本库或仍使用 1.0 的玩家可以继续独立运行 DwarfTalk。

```lua
local m = reqscript('anvilweave').mod('my_overlay', 1)
m:listen('dwarf_talk', 'dialogue.delivered', 'watch', function(e) print(e.kind, e.speaker_id) end)
```

`m:call('dwarf_talk', 'status')` 可查询功能状态与日志数量。实测从 DwarfTalk 0.69 升级后，3 条旧记录和未读标记保留，没有重发历史。随后 6 条新对白对应 6 条通知。消息不携带对白正文、姓名或 AI 设置。联测使用文字气泡版，原贴图气泡的崩溃仍待排查。

### Actions 与 Walking 的绘制权

Actions 0.8.0 和独立 Walking 0.2.13 可选接入 1.2.0（9016）。两者通过 `claimMany` 一起申请 `dwarf.pose` 和 `dwarf.smooth_movement`，优先级分别为 20 和 10。1.1.1 下保留原先的单项申请。Actions 自带步态。使用 `dwarf-actions walk off` 仅切换到原版移动，使用 `dwarf-actions off` 则把绘制权交还给已启用的独立 Walking。

运行 `dwarf-actions status` 或 `dwarf-walking status`，查看 `anvilweave.behavior`。只有当前绘制者监听移动事件。Actions 也会核对劳动、进食、饮酒、睡眠和休息状态。吃喝动作归工作开关管理。移除任一监听后恢复原采集，使用 `dwarf-actions anvilweave` 或 `dwarf-walking anvilweave` 重试。

执行 `anvilweave ui features dwarf_actions_playtest` 管理总开关、内置步态、工作、战斗和说话动作。说话动作默认关闭。安装 DwarfTalk 0.70 后可执行 `dwarf-actions talk on`，让可见且站定的说话者短暂侧身。设置仍由 Actions 保存。

```lua
local m = reqscript('anvilweave').mod('my_overlay', 1)
local ok, state = m:call('dwarf_actions_playtest', 'status')
if ok then print(state.mode, state.owner) end
```

在已加载的要塞中，把 `my_overlay` 换成自己的 Mod ID。两种步态提供者都支持 `status`、`gait` 查询和 `movement` 移动汇总事件。订阅时分别使用 `dwarf_actions_playtest` 和 `dwarf_step`。Actions 还会在开关变化后发出 `animation.changed`，包含 `key` 和 `enabled`。

## 1.0.0 发布记录

### 接口与改动

- 发布版本升为 1.0.0，五个 API 版本标志保持为 1。1.x 保留公开接口和既有返回字段含义。新 Mod 可声明 `requires={anvilweave='^1.0.0'}`。内部模块、控制台输出文本与 UI 控件层级不属于稳定接口。
- 修复多来源属性在单位暂时不可用时部分到期的问题，兼容 0.5 遗留记录。高频刷新不再推迟其他 Mod 已排定的检查。单独热重载属性模块后恢复计时。遇到损坏的属性记录时保留原数据并报错，其他接口仍可运行。
- 配置迁移前复制更新参数，阻止迁移函数递归读写同一 Mod 的配置。修复以相对路径登记的世界声明在卸载后残留的问题。
- 按物品类型筛选时先排除无关对象。生产事件只为匹配项复制快照。在生产回调中替换通用工作监听时，新监听从下一次通知开始执行。
- `doctor` 显示核心库、游戏、DFHack 版本与运行环境。`clear`、`purge` 遇到多余参数直接拒绝，避免误操作。

### 2026-12-13 验证记录

实机使用独立便携副本、DF 53.17 和 DFHack 53.17-r1。全部 10 套离线测试通过，覆盖 API 1、数据路径、版本范围、依赖冲突、配置迁移、事件隔离、属性恢复和查询。

| 检查 | 实测结果 |
| --- | --- |
| 版本边界 | 1.0 核心与 0.5 示例混装时正确报告 BLOCKED。更新示例后，核心、示例和独立测试包均为 OK。 |
| 旧档升级 | 用 0.5.0 两包写入测试档，重启后用 1.0.0 加载。18 次工作、6 次生产、3 次产出通知、嵌套数组、false、配置 85 / 7 / false 全部保留。客户端与监听未跨地图残留。 |
| 限时效果 | 加成剩余 5,300 个游戏刻，主动撤销后力量从 1,287 恢复到 1,202。再次使用解压后的正式包加载同一测试档，到期前 30 刻仍有加成，过期 10 刻时已回到 1,202，效果列表为空。 |
| 查询性能 | 同一暂停存档内有 10,377 个物品对象。统计 134 份饮品从 13.6 ms 降至 4.1 ms，统计全部 12,918 份物品从 13.0 ms 降至 9.4 ms。24 座已建工坊查询保持 0.5 ms。每项取五组单次平均耗时的中位数，仅代表本机测试存档。 |
| 事件 | 另一轮实机测试通过回调异常隔离、定时任务及双客户端检查，观察到 10 次生产、5 次产出、48 次新物品通知。离线模拟 100 个不匹配监听和 1 个匹配监听时只创建 1 份回调快照。 |
| 界面和数据 | 复测共享窗口、独立按钮、配置重置、迁移失败回滚、19 项属性、143 名公民批量修改与恢复。人工构造的依赖图报告 9 个阻止项和 1 条可选警告，撤回后恢复正常。 |
| 发布包 | 同一工具链重复构建，两个 SHA-256 均不变。首次实机验证时核心 18 个文件，示例 3 个文件。GitHub 分发包另附两份许可证和核心库预览图。发布包逐项与源码一致，解压后重启实测。 |

### 实机复测

请用一次性副本，以下路径需按实际环境调整。升级测试会修改示例配置和首名公民的力量，需要未使用过示例、至少一名力量尚有 85 点余量的公民。使用两个 0.5.0 包加载并暂停，先执行第一行。恢复游戏，等待生产与 RAW 物品产出，七个游戏日内暂停并执行第二行。保持暂停保存，关闭游戏并将两个包升级至 1.0.0，读档后在暂停状态执行第三行。验证后丢弃副本。

```text
lua -f D:/AnvilWeave/tests/fortress-upgrade.lua test-copy prepare
lua -f D:/AnvilWeave/tests/fortress-upgrade.lua test-copy record
lua -f D:/AnvilWeave/tests/fortress-upgrade.lua test-copy verify
```

查询基准可用 `lua -f D:/AnvilWeave/tests/fortress-benchmark.lua test-copy` 在两个版本加载同一暂停存档后分别运行。未验证其他操作系统、不同 DF 或 DFHack 版本及长期大规模第三方 Mod 组合。

## 0.5.0 验证记录

2026-12-13，Windows 便携 DF 53.17 和 DFHack 53.17-r1 的独立副本。九套 Lua 5.3 离线测试通过。下列数值取自同一测试要塞的不同运行轮次。

| 检查 | 实测结果 |
| --- | --- |
| 物品和材料 | 读取 10,377 个物品对象的详情，总量 12,918。饮品 134 份，分成 17 堆。按首堆的 PLANT:RYE:DRINK 令牌筛选得到 14 份、2 堆。 |
| 建筑 | 读取 1,234 座建筑，找到 24 座已建成的工坊。木工坊通过中心坐标查回相同 ID。临时创建和拆除一个单格堆场，收到两次通知，拆除后按 ID 查询返回 nil。 |
| 查询耗时 | 同一暂停画面逐栋读取建筑详情，优化前约 3.20 秒。延迟加载并复用模块后，读取详情和按 ID 复查合计约 0.12 秒。逐件读取物品详情约 0.57 秒。使用 Lua os.clock，仅代表本机该存档。 |
| 事件隔离 | 两个同键客户端与重复启动的示例分别记录 12 次生产工作、5 次产出通知。测试客户端改写自己的工作 ID 和输出数组，另一方数据保持原值。同一轮还收到了 50 次新物品通知。 |
| 多次产出 | 同一酿酒工作收到 4 次产出通知。每次只有本次新增的 ID，4 个 ID 无重复。另一条反应一次通知包含两个 ID。 |
| 独立启停与存档 | 停止全部工作统计后该值保持 31，生产工作从 12 增至 15，产出通知从 5 增至 9。保存、回标题页再读档，31、15、9 均保留，监听没有自行重启。验证了 Industry 库存弹窗、启停按钮和 reset。 |
| 回归 | 复测共享窗口、依赖冲突、配置迁移、回调异常隔离、定时器、19 项属性及 143 名公民的批量属性恢复。 |

复测时在带有饮品和已建工坊的暂停测试副本中运行以下命令。第一行之后解除暂停，等工坊完成生产和一次指定反应，暂停后运行第二行。按实际路径调整。省略最后的反应代码可跳过指定代码检查，仍需观察到一次 RAW 物品产出。测试通过后会清理两名测试客户端的数据。中途退出请丢弃测试副本。

```text
lua -f D:/AnvilWeave/tests/fortress-industry.lua test-copy start BREW_DRINK_FROM_PLANT
lua -f D:/AnvilWeave/tests/fortress-industry.lua test-copy check
```

建筑变动在单独的临时堆场测试中验证。测试脚本本身不创建或移除建筑。选中物品和建筑的非空分支由离线套件模拟。未验证其他版本、其他系统或第三方直接改写反应输出向量的情况。

## 0.4.0 验证记录

2026-12-12，Windows 便携 DF 53.17 和 DFHack 53.17-r1 的独立测试副本。六套 Lua 5.3 离线测试通过。实机使用 150×66 字符网格，另将管理窗口缩至 70×22 检查快捷键文字。测试通过 DFHack 输入接口、视图状态及屏幕字符读取验证。

| 检查 | 实测结果 |
| --- | --- |
| 模块状态 | 标题页可查看注册模块。缺少依赖的模块显示阻止原因，不提供设置入口。关闭窗口后恢复原暂停状态。 |
| 配置 | 测试了数值越界重试、字符串、选项列表、布尔切换、重置单项、确认和取消全部重置。界面编辑 bonus=247 和 dailyReport=false，保存并读档后两项均保留，预览力量由 1202 变为 1449。 |
| 共享界面 | 两个独立安装包使用相同的 tools 键，可在同一窗口分别打开 Workshop 和 Test bench。动态按钮被移除后不执行过期动作。测试按钮报错后仍能切换并使用其他标签。 |
| 效果和检索 | 显示单位、属性、施加者、基础值、最近写入值和剩余时间。按 day 查找，六个设置项过滤到 days 一项。 |
| 回归 | 重新验证 19 项身体和精神属性、143 名公民的批量修改与恢复，以及依赖阻止、配置迁移与失败回滚。 |

窗口关闭时在暂停的临时要塞内运行 `lua -f D:/AnvilWeave/tests/fortress-ui.lua test-copy`，按实际路径调整。脚本会注册两个测试客户端，验证同键隔离、共享窗口、修改和重置配置，随后撤回声明。跨包测试客户端在 tests/fixtures 目录中，不随玩家包发布。尚未验证其他系统、非标准字体和不同语言包的显示效果。

## 0.3.0 验证记录

2026-12-12，独立 Windows 便携 DF 53.17 和 DFHack 53.17-r1。五套 Lua 5.3 离线测试通过。实机复测事件与计时器、19 项属性和 143 名公民的批量属性恢复。

| 检查 | 实测结果 |
| --- | --- |
| 跨包发现 | 标题页自动识别核心与示例。缺少示例时，依赖它的测试包报告 missing，装回并重启后三包均显示 OK。 |
| 依赖图 | 测试声明产生 9 个受阻模块和 1 条可选警告。覆盖版本不符、缺失依赖、循环、上游阻止、显式互斥和独占资源冲突。撤回后恢复。 |
| 运行时 | 新冲突使相关客户端及其下游句柄失效。本库的持久化属性效果独立保留。 |
| 存档往返 | bonus=185、days=3、dailyReport=false 经完整重启和读档后保持一致。独立测试 Mod 的 bonus 仍为 5。 |
| 配置校验 | 900 点加成被拒绝，原来的 185 保留。重置 days 后其他设置不变。迁移故意报错时原记录字节不变，修复后将旧字段 46 转为新字段 92，并保留 false。 |

在一次性测试要塞里执行 `lua -f D:/AnvilWeave/tests/fortress-registry.lua test-copy` 可复查诊断、依赖撤销和迁移。脚本会短暂登记测试模块并主动触发报错，结束后清除测试声明与测试配置。跨包发现测试可将 `tests/fixtures/anvilweave-check` 复制到测试环境的 mods 目录，分别在有无示例包时重启检查。测试包不随发布包分发。

## 0.2.0 验证记录

2026-12-12，在 Windows 便携 DF 53.17 和 DFHack 53.17-r1 的独立副本中测试。下面的属性数值来自同一份测试要塞。正式游戏和用户存档没有安装本库。

| 检查 | 实测结果 |
| --- | --- |
| 单位属性 | 同一单位的 6 项身体属性与 13 项精神属性逐项预览、修改、撤销。恢复后字段值、上限和 DFHack 有效值与初始值一致。 |
| 多来源 | 力量 1202 加 100 再乘 1.5 得到 1953。重复同键不叠加。模拟外部增加 6 点后全部移除，结果为 1208。 |
| 重启游戏 | 保留常驻加值与两个不同到期时间的效果。完全重启后没有手动调用前置库，专注在第 61 tick 检查时已从 2431 恢复为 2341，力量在第 121 tick 检查时从 1953 回到 1302。移除常驻来源后为 1202。 |
| 批量应用 | 143 人的同一组加成，三轮逐人应用耗时 479、511、476 毫秒，批量为 10、7、8 毫秒。使用 Lua os.clock，测量应用阶段，结果仅代表此机器与测试存档。 |
| 批量读档 | 143 人均带 +5 力量保存并读回。复测时，从第 29 tick 到第 31 tick 全部恰好减 5，其中 3 人在到期前已各增加 1 点并保留。效果记录清空。 |
| 异常处理 | 批量输入混入无效 ID 时没有改动前面的有效单位。离线模拟跨年、存档写入失败、灵魂暂离、身份变化与旧客户端访问均通过。 |

在没有其他属性效果的暂停测试副本里，运行 `lua -f D:/AnvilWeave/tests/fortress-attributes.lua test-copy`，按实际路径调整。脚本会真实修改并撤销属性，需有至少一名属性未满的正常公民。它覆盖 19 项属性、叠加与批量写入。手动复测跨存档行为时，给同一单位设置两个不同到期时间的效果，保存并重启，核对到期前后的数值和 `anvilweave buffs` 列表。

未验证其他游戏版本、跨要塞退休与回归、长期运行或同时写属性的第三方脚本。原版属性的绝对覆盖与自然增减无法可靠区分。若存在待恢复记录，请保留前置库并检查存档。

## 0.1.0 验证记录

2026-12-12，在 Windows 独立便携副本中使用 DF 53.17、DFHack 53.17-r1 和一份已有要塞的测试副本。

| 检查 | 实测结果 |
| --- | --- |
| 无 RAW 加载 | 标题界面识别库和 API 版本，已有要塞可直接启动示例 |
| 重复启动和独立订阅 | 示例连续启动两次，与独立测试脚本各记录 17 个工作完成事件 |
| 定时任务 | 同名替换生效，另一个客户端的同名任务运行 3 次后自行取消 |
| 回调异常 | 故意报错的监听停止，另一个客户端仍收到暂停和恢复事件 |
| 存档往返 | 计数 3、布尔 false、嵌套数组、同名独立记录均成功读回。保存后的未保存修改没有带入读档 |
| 卸载 | 返回标题后客户端数归零，旧客户端读写被拒绝 |
| 发布包 | 两包内所有 Lua 与 info.txt 文件的 SHA-256 和实测文件一致 |

单位死亡事件已验证原生钩子的注册与释放，派发参数由离线套件模拟。尚未在实机触发单位死亡。未测试其他系统、其他版本、冒险模式或大规模 Mod 组合。

## 后续维护

1.x 的兼容性检查以 `tests/contract.lua` 和安装包内的 API 文档为准。发布前复跑离线测试和存档升级检查，并在目标游戏版本上复核共享事件、属性恢复与界面。
