# AnvilWeave SDK 0.6.39

[通用模拟数据 API 1](SIMULATION.md) · [只读示例](simulation-example.lua) · [库存增量](SIM-INVENTORY.md) · [工作订单](SIM-DIRECTIVE.md) · [本地观察器](LOCAL-OBSERVER.md)

从 AW 1.54.24 起支持。AW 1.54.25 新增库存过期原因、跨页容器复核、工单进度与分批查证。先检查 aw.SIMULATION_API 和实际宿主能力。原有 API 1 客户端可继续单独使用。

[联合修复 · Repair plans](PLANS.md) · 用 `aw.repairPlans()` 比较多个提供者的版本组合，旧核心先检查 `aw.REPAIR_PLANS_API == 1`。

[修复建议 · Repair advice](REPAIR.md) · 用 `aw.repairAdvice()` 查找共同版本范围、冲突与可能恢复的依赖。旧核心先检查 `aw.REPAIR_API == 1`。

[版本巡检 · Version watch](WATCH.md) · 用 `aw.compatibilityWatch()` 检查本要塞的版本、依赖变化和建议复验的模组。旧核心先检查 `aw.WATCH_API == 1`。

[更新影响预演 · Update impact](IMPACT.md) · 用 `aw.updateImpact({orchard='3.0.0'})` 查看必需依赖链、可选功能变化和可能恢复的模组。旧版 AW 先检查 `aw.IMPACT_API == 1`。

[命令别名 · Command aliases](ALIASES.md) · `./aw.ps1 new river_cellar stock -Aliases rc,cellar-quick` 为同一个模组添加短命令。主入口、登记 ID 和要塞数据保持不变。

[升级自动诊断 · Update diagnosis](UPDATE.md) 介绍如何用 `anvilweave compat` 查阻塞原因，并通过 `diagnose-update.ps1` 验证是否只升级 AW 就能继续使用原包。

**验证一个要塞设置** · 用 [new-upgrade-probe.ps1](new-upgrade-probe.ps1) 生成独立检查脚本，按[升级指南](UPGRADE.md)检查旧数据、新版重启和旧版回读。检查脚本保存在模组 ZIP 外。

**验证旧包能否继续运行** · 先用 [原包联测](CLIENT-TEST.md) 检查注册顺序、依赖和切档，再按[跨版本回放指南](UPGRADE.md)用同一份 ZIP 验证两个版本。独立 SDK 已含全部测试脚本，另备解压后的核心和 Lua 5.3 即可离线运行。

**Testing a frozen release** · Start with the [client checks](CLIENT-TEST.md#english), then [replay saved values](UPGRADE.md#english) in another process. Only the SDK, your ZIPs, the extracted cores and Lua 5.3 are needed.

运行 `./aw.ps1 audit ./my-mod` 可检查模组直接使用的宿主接口。现在也能识别 `pcall(require, 'plugins.eventful')` 和 `xpcall(require, debug.traceback, 'gui.widgets')` 等写法。动态拼接的模块名、加载器别名和匿名错误处理函数仍需人工复核。详见[兼容性指南](COMPATIBILITY.md)。

Run `./aw.ps1 audit ./my-mod` to review host dependencies, including literal imports wrapped in `pcall` or `xpcall` with a named error handler. Review dynamic names, aliases and anonymous error handlers manually.

## 只读小队查询 · AW 1.51+

在玩家打开或刷新界面时调用 `m:squadRoster()`，选中小队后用原快照上的 `id` 和 `revision` 调用 `m:planExpedition()`。结果只供展示，不授予派兵权限。详见[接口、能力检查和错误码](MILITARY.md)。在 SDK 根目录运行 `lua military/example.lua` 可离线试用无小队、空编、正常队与受限队的界面样本。

AW 1.52+ 增加[可选的本地观察](military/observe.lua)。仅在 `cap.observe == true` 时调用 `m:observeExpedition(squad_id, baseline)`，首次省略 `baseline`。结果可用于显示编制、装备和军令变化，无法证明实际出发、排他或返程。AW 1.51 的名册和预检仍能独立使用。

AW 1.53+ 可在原有名册中查看排班与当前值勤。若 `cap.ammunition == true`，还可分别展示小队分配、个人箭袋实携和匹配战斗要求的弹药。详见[字段示例与预检排查](MILITARY.md#排班与弹药诊断)。保留原有四个调用，旧版缺少的字段按不可用处理。

AW 1.54+ 在 `cap.batch_planning == true` 时支持 `m:planExpeditions(selected)`，一次读取名册即可复核 1 至 8 队。用 `cap.item_claims` 单独判断是否检查 AW 装备占用。[SDK 兼容示例](MILITARY.md#批量预检与旧版兼容)在旧版上只显示逐队结果。运行 `lua military/batch-example.lua` 可离线验证两种路径。

## 接入管理中心 · AW 1.50+

在已注册模组的 `lifecycle.start(m, ctx)` 中声明控件，玩家就能在 `gui/anvilweave` 的「模组设置」中找到本模组的 `General` 面板。

```lua
m:toggle('enabled', '启用模组', true)
m:slider('frequency', '触发频率', 1, 100, 50)
```

用 `m:controlValue('enabled')` 和 `m:controlValue('frequency')` 读取当前值。具体行为由模组实现。控件使用现有的要塞存储，与同名的 `m:config` 设置相互独立。可用 `m:showPanel('General')` 直接打开面板。

使用简写时声明 `requires={anvilweave='^1.50.0'}`。需要兼容较早的面板 API 时，最后一个参数分别传 `{default=true}`、`{default=50}`。已有模组无需改写控件。

On AW 1.50+, the last argument to a toggle or slider can be the default value. Declare the controls in your fortress start hook and read them with `m:controlValue(key)`. The options table remains supported. Use the table form for older versions of the panel API.

SDK、示例和生成项目中的 AW 模板代码采用 [CC BY-NC-SA 4.0](LICENSE)。分发改编版本时请保留署名、许可链接并标明修改，遵守非商业性使用和相同方式共享条款。仅调用公共 API 且未复制或改编 AW 代码的独立模组，作者可自行选择其原创代码的许可。

由[月之神社同人社区](https://byayoi.org/)开发维护 · [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) · [English](#english)

[用原始 ZIP 做离线接入测试](CLIENT-TEST.md)　两份可单独安装的[果园与库存看板示例](COMPATIBILITY.md#interop)演示可选依赖、共享配置和版本降级。生命周期启动、停止、迁移和校验函数需要同步返回，耗时任务请通过调度器分步完成。

[核对已选入口与独立适配器实验](SCRIPT-INFO.md)从 AW 1.48 起提供。SDK 的 `lab/` 包含两个无需 AW 的脚本包与一个独立兼容模组。检查 `aw.SCRIPT_INFO_API == 1` 后可用 `aw.scriptInfo(id,entry)` 读取已选脚本的摘要。

[AWX2 多货物与批量交付](CARGO.md)从 AW 1.47 起提供。检查 `aw.CARGO_API == 1` 后用 `m:cargoCapabilities()` 查询本要塞实际支持范围。SDK 中的 `cargo-stock` 示例可离线列出各类货物的库存和可出口数量，`relay-cargo` 演示两套独立测试安装的整批交付。AWX1 与旧存档仍走原有单件接口。

[更新前后对比](COMPARE-CONFLICTS.md) 支持冲突中心 Ctrl-D 直接对照，也可使用 `anvilweave review-export` 导出的两份快照，可查询未登记的模组包、入口和快捷键变化。

[冲突中心](CONFLICTS.md) 可在游戏内核对多种来源，`aw.CONFLICTS_API == 1` 时可调用 `aw.conflicts()`。可选的 [SDK 报告](CENTER-REPORT.md) 由 `PackageReview.ps1 -GameReport` 生成。

[RAW 同名定义](RAW-REVIEW.md)、[状态回调和按键重叠](BINDING-REVIEW.md)可用 `./PackageReview.ps1 -Path @('../mods/a','../mods/b') -Summary` 查看中文核对建议。运行时 `aw.discovery().shortcuts` 仅报告可归属的命令候选及重叠提示。

用 [PackageReview.ps1](PACKAGE-REVIEW.md) 对照多个本地模组目录，再用 `anvilweave conflicts` 核验游戏实际选择。新核心的 [只读发现报告](DISCOVERY.md) 增加 `analysis_api == 1`、同名候选和逐包判断依据，无需替其他模组登记。

[模组发现与脚本冲突排查](DISCOVERY.md)从 AW 1.46 起可用。按需对照 DF 包、脚本搜索路径和 AW 注册来源。

[可选异步消息](MESSAGING.md)与[跨安装交付协议](REMOTE.md)自 AW 1.45 起提供。玩家默认离线。

已编译 DFHack 原生 C++ 插件的作者请看[独立打包、安装与状态检查](NATIVE.md)。向玩家提供独立的插件 ZIP 和发布页 SHA-256。[玩家工具](PLUGINS.md)默认只预览，可独立下载。Lua 项目仍可单独发布。SDK 不含 DLL。

## 让 AW 处理 DFHack 升级

```powershell
./aw.ps1 new fortress_pulse portable
./aw.ps1 audit ./fortress-pulse
./aw.ps1 pack fortress_pulse
```

新项目把公民查询、启动和监听清理交给 AW。作者只需要修改 `update` 里的玩法逻辑。DFHack 更新后，AW 维护者可以更新已验证的版本和底层接口，作者可以继续使用原来的文件。见[迁移与验证指南](COMPATIBILITY.md)。

## 第一个模组

**物品交接**　AW 1.43 新增普通铁锭预检、跨要塞货单、软预留和保存后的交接确认。SDK 附带两个只执行检查与预留的示例，见[仓库调拨与任务交付](COMPATIBILITY.md#delivery)。

**跨模组共享**　AW 1.42 支持向其他模组公开只读数据和指定配置项。可选依赖安装后，订阅会自动接入。见[果园与库存看板示例](COMPATIBILITY.md#interop)。

**玩家管理**　AW 1.41 的 `anvilweave ui packs` 支持按要塞设置优先级、指定来源和预览。见[选择规则](COMPATIBILITY.md#pack-manager)。

**统一资源包**　AW 1.40 支持资源声明、独立替换和跨模组引用。见[资源包指南](COMPATIBILITY.md#packs)。

**短音效**　AW 1.39 可注册 WAV 并在事件发生时播放。实际播放需要 Windows x64 组件版。见[音效指南](COMPATIBILITY.md#audio)。

**界面动画**　AW 1.38 支持序列帧、位移、淡入淡出与事件回调。见[动画指南](COMPATIBILITY.md#animations)。

**PNG 素材**　AW 1.37 支持图片按钮、切图和跨模组缓存。见[素材指南](COMPATIBILITY.md#assets)。

**独立窗口**　AW 1.36 可以把已有页面组织为标签、分栏与上下分区。见[窗口指南](COMPATIBILITY.md#windows)。

**主界面面板**　AW 1.35 用 `m:showHud('General')` 自动排列已有的控件。见[自动布局指南](COMPATIBILITY.md#hud)。

**交互控件**　AW 1.34 可在绘制帧上直接声明按钮、悬浮提示和拖动区域，详见[输入指南](COMPATIBILITY.md#input)。

**共享绘制**　AW 1.33 新增 `m:onRender`、地图投影、图标和窗口清理接口。见[共享绘制指南](COMPATIBILITY.md#shared-rendering)。

**延迟查询**　AW 1.32 新增 `m:objectRef(kind, id)` 和 `m:resolveRef(ref)`。可在定时器和事件之间保留当前客户端的短期引用。用法和失效处理见[兼容性指南](COMPATIBILITY.md#delayed-object-reads-in-aw-132)。

**直接试玩**　SDK 压缩包的 `examples/` 内有九个生成模板的样本和九个独立示例，共 18 个项目。把其中的 `river-cellar` 目录复制到 `mods/`，按下文第 2、3 步操作即可。也可试用[只读任务看板](SIMULATION.md#工坊目录接入)。无需运行打包脚本。发布自己的作品前请生成带有唯一 ID 的新项目。

解压工具包，在 `anvilweave-sdk` 目录打开 PowerShell。用自己的唯一名称替换 `river_cellar`，执行第一行即可生成独立项目。后两行分别检查目录与版本、生成安装包。

```powershell
./aw.ps1 new river_cellar stock
./aw.ps1 check river_cellar
./aw.ps1 pack river_cellar
```

1. 把生成的 `river-cellar-0.1.0.zip` 解压到 DFHack 数据目录的 `mods/`，确认有 `mods/river-cellar/info.txt`。也可以直接复制生成的项目目录。只安装一份。
2. 安装适配游戏的 DFHack 和 [AnvilWeave 核心库](https://github.com/byayoi-org/AnvilWeave/releases)。库存、人口和生产模板支持 AW 1.2.0 起的 1.x 版本。其他模板有各自的最低版本，先用 `./aw.ps1 templates` 查看。所有示例均可独立使用。
3. 完整重启，在 DFHack 运行 `anvilweave doctor`，确认出现 `river_cellar`。进入要塞运行 `river-cellar`，将看到类似 `Drinks: 38 servings in 5 stacks.` 的报告。
4. 在源项目的 `scripts_modinstalled/river-cellar.lua` 找到 `Your mod starts here`。将最后两行改成下面的内容即可查询食物。测试修改时更新游戏中的项目副本并重启。

```lua
local servings, stacks = m:cachedCountItems{type='FOOD'}
m:log(('Food: %d servings in %d stacks.'):format(servings, stacks))
```

| 模板 | 生成后如何验证 | 公开接口 |
| --- | --- | --- |
| `stock`（默认） | `river-cellar` 查询场上的饮品份数和堆数 | `cachedCountItems` |
| `census` | 用 `new town_roster census` 生成。运行 `town-roster start` 立即报告人数，此后每个游戏日一次 | `cachedCitizenIds`、`every`、`cancel` |
| `production` | 用 `new hill_forge production` 生成。运行 `hill-forge start`，完成一项制造工作后运行 `hill-forge status` | `onProduction`、`get`、`set`、`off` |
| `notices`（1.18 起） | 运行 `hall-news`，在 `anvilweave ui notifications` 查看中英文人口报告 | `t`、`notify` |
| `panel`（1.19 起） | 运行 `cellar-panel` 调整饮品目标，点击 Refresh stock 更新库存，`cellar-panel off` 撤下控件 | `slider`、`progress`、`status`、`button` |
| `debug`（1.20 起） | 运行 `roster-watch start`，打开 `anvilweave ui debug roster_watch` 查看公民人数 | `watch`、`logAt`、`unwatch` |
| `compat`（1.28 起） | 运行 `map-reader status`，查看地图大小或功能暂不可用的原因 | `compatibility`、`withFeature` |
| `portable`（1.30 起） | 加载要塞和暂停时记录人口，由 AW 统一判断能否启动 | `profile`、`lifecycle`、`cachedCitizenIds` |
| `lifecycle`（1.29 起） | 读档即开始统计暂停次数，在 `anvilweave ui debug pause_counter` 查看 | `lifecycle`、`on`、`watch` |

普通模板的定时器和监听用 `stop` 停止。重复启动只保留一份。读档后需重新启动，生产次数随各要塞存档保留。可以同时运行两个不同 ID 的计数模组，并单独停止其中一个。

运行 `./aw.ps1 new pause_counter lifecycle` 创建自动启动的项目。在注册声明的 `lifecycle.start` 中挂接自己的监听。输入 `anvilweave lifecycle pause_counter stop` 可停到下次读档，`anvilweave lifecycle pause_counter restart` 会立即用新客户端启动。示例允许两次重试，间隔 120 个游戏刻，每次启动重新计数。会修改存档的初始化逻辑应先确保重复执行安全。

## 编辑器补全

运行 `./aw.ps1 new map_reader compat` 生成兼容性示例。输入 `aw.probe({df='53.17'}).` 查看结果字段。模板在 `compatibility.features.dimensions` 中使用 AW 维护的 `fortress-lua` 清单，并检查需要的 Lua 函数。AW 1.28 和 1.29 会回退到原来的版本范围。只有整个模组都无法运行时，才将版本限制放在 `compatibility` 顶层。执行 `anvilweave compat map_reader 53.17-r1` 可以对比 DFHack 升级前后的版本匹配结果。

在 AW 1.27 项目中使用 `m:onFarm('crop.mature', 'ripe', function(e) m:log(e.species) end)` 记录成熟的作物。输入 `m:watchPlants('grove', m:mapFocus(), function(e) m:log(e.species) end)` 试用野生植物变化。编辑器提供作物筛选、区域监听、季节和种植条件提示。使用这些接口时，将核心依赖下限设为 `^1.27.0`。

在 AW 1.26 项目中，`local t = m:tile(m:mapFocus())` 读取光标所在格或视野中心。确认 `t and t.visible` 后即可使用 `t.depth` 和 `t.material`。输入 `m:watchArea('gate', m:mapFocus(), function(e) m:log(e.tick) end)` 试用单格监听。编辑器会提示 `e.changes` 和 `e.crossings`。这些接口需要 `^1.26.0`。

在 AW 1.25 项目中输入 `m:onJob('haul.delivered', 'cargo', function(e) m:log(e.id) end)`，可以在确认交付后取得任务 ID。输入 `m:jobHistory{` 可查看历史筛选条件。用到这些接口时，把核心依赖设为 `^1.25.0`。

采用 AW 1.24 的项目可用 `m:onBuilding('workshop.idle', 'still', {subtype='Still'}, function(e) m:log(e.id) end)` 监听酿酒工坊进入空闲状态。输入 `m:buildingState(` 查看状态快照参数。使用这些接口时，将核心依赖下限设为 `^1.24.0`。

在 AW 1.23 项目里，`m:watchStock('drinks', {type='DRINK',rotten=false}, 50, function(e) m:log(e.direction) end)` 会在饮料库存跌破 50 份或恢复时记录日志。用 `m:onItem('item.stack', 'food', {type='FOOD'}, function(e) m:log(e.delta) end)` 观察每堆熟食的数量变化。使用这些接口时，将核心依赖下限设为 `^1.23.0`。

在 AW 1.22 项目中，输入 `m:onDate('morning', {hour=6}, function(c) m:log(c.month_name) end)` 可以试用每日晨报。输入 `m:on('weather.change', 'sky', function(w) m:log(w.kind) end)` 监听当地天气变化。编辑器会提示回调字段。采用这些接口时，把项目中的核心依赖下限提高到 `^1.22.0`。

1. 在使用 Lua Language Server（LuaLS）的编辑器中打开**生成的项目目录**，例如 `river-cellar/`。打开入口脚本，找到 `Your mod starts here`。
2. 在该行下方输入 `m:` 查看客户端方法。输入 `m:sl` 可缩小候选范围。输入 `m:slider(` 查看参数，输入 `m:on('` 查看事件名。核心函数用 `aw.`。LuaLS 只负责编辑提示，游戏运行时仍需要 AW。
3. 编辑器声明与配套核心的 API 1 一起验证。旧核心可能没有提示列表中的新接口，使用前先检查对应的能力标记。采用比模板要求更新的功能时，请同步提高 `requires` 中的版本下限并更新项目说明。编辑器声明不会改变游戏加载的版本。

```powershell
./aw.ps1 templates
./aw.ps1 new my_cellar panel -Version 0.2.0 -Build 1001
./aw.ps1 editor river_cellar
```

`editor` 给符合 SDK 目录规则的已有项目补装提示文件，保留已有内容。如果使用自己的 `.luarc.json`，请把 `.anvilweave` 合并到 `workspace.library` 中，保留其他设置。若同名 `api.lua` 已有修改，手动与 `sdk/editor/api.lua` 对比。无需提示文件时可用 `new river_cellar stock -NoEditor`。

旧项目用 `pcall` 获取核心库时，可在原来的错误检查后加上 `---@cast aw AW.Core`，在取得客户端并检查成功后加上 `---@cast m AW.Client`。常规 `local m = reqscript('anvilweave').mod('my_mod')` 也可直接推断。声明文件只供编辑器读取，请勿在脚本里加载。更多信息见 [LuaLS 注解](https://luals.github.io/wiki/annotations/)和[工作区配置](https://luals.github.io/wiki/configuration/)。

## 项目与打包

- 项目命令默认在当前工作目录下操作。追加 `-Root 'D:/My Mods'` 选择已存在的父目录。`new` 默认版本为 `0.1.0`、构建号为 `1000`。建议使用独立的开发目录。工具不会搜索游戏位置、安装或上传项目。
- 项目名由小写英文字母、数字和单个分隔符组成，以字母开头。下划线和连字符是同一名称的两种写法。注册 ID 用下划线，目录和 DFHack 命令用连字符。使用作者前缀可减少重名，发布后保留 ID。
- `check` 检查模板规定的目录、版本、ID、模块标记和依赖声明。它按模板文本检查，不执行 Lua。保留入口文件顶部声明的写法。若用了较新的 AW 功能，请同时提高依赖下限和说明中的版本，并在要塞内测试。
- 安装包包含 `info.txt`、`README.md`、`LICENSE` 和入口脚本。`pack` 会排除项目根目录的 `.luarc.json` 和 `.anvilweave/api.lua`。也可加入 `preview.png`，或在 `scripts_modinstalled/internal/river-cellar/` 下放 Lua 文件，子目录和文件名使用英文、数字、下划线和连字符。PNG 素材放在 `scripts_modinstalled/art/`，可建子目录，命名规则同 Lua 文件，扩展名用小写 `.png`。`check` 和 `pack` 检查文件头、512 KiB 上限和每边 1024 像素上限，游戏内注册时校验完整数据。短音效请放在 `scripts_modinstalled/sounds/` 或其子目录，按相同的命名规则使用小写 `.wav`，最多 1 MiB 和 5 秒。其他文件、链接和空文件会阻止打包。向玩家分发时请使用打好的 ZIP。
- 修改 `info.txt` 中的名称、作者、简介并更新项目说明。升级时增加 `NUMERIC_VERSION`，保持 `DISPLAYED_VERSION` 和 Lua 中的 `version` 相同。打包会显示 SHA-256。已有同名项目或内容不同的同名 ZIP 会保留在原处。

若 PowerShell 拒绝加载脚本，请先确认来源、检查本机脚本运行策略。安装已生成的模组无需执行 PowerShell。更多用法见 [API 文档](https://github.com/byayoi-org/AnvilWeave/blob/main/mod/anvilweave/README.md)。

## 发布前自测

装有 AW 1.13 或后续 1.x 时，在标题画面执行 `anvilweave audit town_roster`。进入要塞后运行 `anvilweave profile start` 和 `town-roster start`，推进至少一个游戏日，再运行 `anvilweave profile stop` 和 `anvilweave audit town_roster`。检查回调错误和耗时，最后运行 `town-roster stop`。`PARTIAL` 提示缺少样本或计时被合并。只做一次查询的模板可能没有 AW 回调可测。

## English

On AW 1.51+, use the [read-only squad API](MILITARY.md) for local rosters and whole-squad eligibility checks. Run `lua military/example.lua` from the SDK directory to try synthetic data offline. No sample or preflight result authorizes a departure.

AW 1.52+ adds [optional local observations](military/observe.lua). Check `cap.observe` first. Keep the baseline token for the same client, session and squad. Observations cannot verify departure, exclusive use or return. Roster and preflight calls still work independently on AW 1.51.

AW 1.53+ adds optional schedule and active duty details to existing roster entries. When `cap.ammunition == true`, show squad assignments, rounds in a worn quiver and combat-compatible rounds separately. See the [diagnostic fields and troubleshooting guide](MILITARY.md#排班与弹药诊断). All four methods remain compatible. Treat absent fields as unavailable.

On AW 1.54+, check `cap.batch_planning == true` before using `m:planExpeditions(selected)` to review 1 to 8 squads in one fresh roster read. Check `cap.item_claims` separately for AW equipment claims. The [SDK helper](military/batch.lua) falls back to individual checks on older hosts and omits the collective verdict in that mode. Run `lua military/batch-example.lua` offline to exercise both paths.

[Exercise your original ZIP files offline](CLIENT-TEST.md#english) in both registration orders. Try the [two independent sharing examples](COMPATIBILITY.md#interop) together and the board alone. In AW 1.44 use `anvilweave diagnostics stock_board` to see why a link is waiting. Lifecycle start, stop, migration and validation callbacks must return synchronously.

Run `./aw.ps1 templates` to list nine starters with their minimum AW version and sample command. The new `notices` starter sends bilingual population reports (AW 1.18+), `panel` builds a stock dashboard (1.19+) and `debug` watches the daily population (1.20+). The `compat` starter (1.28+) checks the managed fortress profile and a Lua function. On AW 1.28 and 1.29 it uses the original DFHack range. Run `map-reader status` and `anvilweave compat map_reader` to see the chosen path and all checks. The `lifecycle` starter (1.29+) starts a pause counter on each fortress load. See `anvilweave lifecycle pause_counter` and `anvilweave ui debug pause_counter`. The `portable` starter (1.30+) uses the managed fortress Lua profile. Run `./aw.ps1 audit ./fortress-pulse` to review direct host dependencies. See [migration and verification](COMPATIBILITY.md). All target the 1.x API.

Open the generated project folder in a LuaLS editor. Try `aw.`, `m:sl`, `m:slider(` and `m:on('`. The declarations track the matching API 1 core. Check capability flags and your minimum dependency before using newer methods. Use `./aw.ps1 editor river_cellar` to add missing editor files to an existing SDK project. Existing files are preserved. Merge `.anvilweave` into your own `workspace.library` if needed. The generator accepts `-Version 0.2.0 -Build 1001` and `-NoEditor`. Packaging excludes `.luarc.json` and `.anvilweave/api.lua`.

AW 1.48 adds [read-only entry identification and an adapter lab](SCRIPT-INFO.md). Check `aw.SCRIPT_INFO_API == 1` before calling `aw.scriptInfo(id, name)`. The optional lab contains two independent DFHack packages and a separate adapter. Never infer control or ownership from a package ID or file digest.

AW 1.47 adds [signed batch delivery](CARGO.md) with the separate `aw.CARGO_API == 1` capability. Use `cargo-stock` to inspect exportable stock locally. In disposable installations use `relay-cargo` for a confirmed AWX2 batch. Require explicit peer and service support before dispatching. Keep existing AWX1 deliveries on the original single-item path.

AW 1.43 adds [single-item delivery](COMPATIBILITY.md#delivery). Check `aw.DELIVERY_API == 1` and `aw.fortressIdentity()` before use. The two standalone examples `aw-depot` and `aw-quest` demonstrate competing soft reservations without dispatching or creating items. A manifest preview cannot authorize a receipt. Save, reload, and verify each side of a committed transfer.

AW 1.42 adds [read-only data and configuration sharing](COMPATIBILITY.md#interop). Declare the provider as a direct dependency. Its mod version and the shared value's interface version are checked separately. Use `m:onShared` to follow a provider even when it is initially missing and optional.

The [player utility](PLUGINS.md#english) can inspect AW native ZIPs without extracting or executing them. Installation is separate and requires an explicit request and typed confirmation.

See [native distribution](NATIVE.md#english) for Windows x64 DFHack plugins. Use `anvilweave audit town_roster` with AW 1.13+ to check registration and callback results. Run `anvilweave profile start` and exercise the mod in a fortress to collect timings.

To try the examples without PowerShell, copy a folder such as `examples/river-cellar` from the SDK ZIP to `mods/`. Install AnvilWeave, restart with DFHack, load a fortress and run `river-cellar`. Generate a uniquely named project before distributing your own mod.

Extract the SDK and open PowerShell in `anvilweave-sdk`. Use a unique lowercase project name beginning with a letter. The same name accepts single underscores or hyphens between words. Keep the registered ID stable across updates.

```powershell
./aw.ps1 new hill_forge production
./aw.ps1 check hill_forge
./aw.ps1 pack hill_forge
```

Extract `hill-forge-0.1.0.zip` into the DFHack `mods/` directory beside one copy of [AnvilWeave](https://github.com/byayoi-org/AnvilWeave/releases) 1.2.0 or later in 1.x. Restart with DFHack. Check `anvilweave doctor` for `hill_forge`. In a fortress, run `hill-forge start`, finish a manufacturing job, then run `hill-forge status`. Use `hill-forge stop` to stop tracking. Counts persist per fortress. Start tracking again after loading.

Choose `stock` for a one-time drink report or `census` for daily citizen counts. Each generated project has its own guide. Edit the code below `Your mod starts here`. The [API reference](https://github.com/byayoi-org/AnvilWeave/blob/main/mod/anvilweave/README.md#english-quick-start) covers additional features.

All commands accept `-Root <existing parent directory>`. The tool keeps existing projects and different ZIPs intact. Update the name, description, author credit and guide before release. Increase the numeric build number and match the display version to the Lua version. Raise the dependency when using newer APIs.

`check` validates the starter layout and declarations as text. Test Lua behavior in a fortress. Keep the four generated files, with an optional `preview.png` and extra Lua modules under `scripts_modinstalled/internal/hill-forge/`. Place PNGs in `scripts_modinstalled/art/` and its subdirectories. Use alphanumeric names, `_` or `-` and lowercase `.png`. The SDK checks the PNG header, 512 KiB limit and 1024-pixel edge limit. AW validates the stream at registration. Place 16-bit PCM WAV files under `scripts_modinstalled/sounds/` using the same naming rules and lowercase `.wav`. Other files, links and empty files are rejected. The ZIP and its printed SHA-256 are for local distribution. The SDK never publishes or installs a mod.
