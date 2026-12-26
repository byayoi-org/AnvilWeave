# AnvilWeave · 砧织

本模组由月之神社同人社区开发维护。 [GitHub 源码](https://github.com/byayoi-org/AnvilWeave) · [社团官网](https://byayoi.org/)

本项目原创代码与文档采用 [CC BY-NC-SA 4.0](LICENSE)（署名—非商业性使用—相同方式共享）。社团名称与像素 Logo 不在授权范围内。

随包提供的 [GNU Unifont 16.0.04](https://unifoundry.com/pub/unifont/unifont-16.0.04/font-builds/) 点阵字体采用 [SIL Open Font License 1.1](FONT-LICENSE.txt)。保留该字体文件时请同时保留字体许可与署名。

DFHack Lua 前置库，1.54.21。多个 Mod 可以交换消息、调用服务、协调绘制权限，共用计时器、要塞数据、配置界面、属性效果、物品、建筑、任务、地图格和农业查询。项目在 Windows 上的历史实测覆盖 DF 53.17 搭配 DFHack 53.17-r1 或 r2，以及 DF 53.18 搭配 DFHack 53.18-r1。各版本的实测项目以对应验收记录为准。

## Classic ASCII · 0.14.0

工坊版与 Windows x64 完整包提供可选的地图图包功能，适用于 DF 53.18 和 DFHack 53.18-r1。保持 Classic ASCII 开启，将图包解压到 `mods`，在要塞中运行 `aw-art`，选中图包后按回车启用。新图包默认关闭。每个图包至少包含 `tiles.png` 和 `aw-ascii.txt`，支持格式 1～9。

The Workshop and Windows x64 builds include optional map art for Classic ASCII on DF 53.18 with DFHack 53.18-r1. Extract a pack into `mods`, open `aw-art` in a fortress, select the pack and press Enter. New packs start disabled. The standard Lua package does not include this renderer.

## DF 53.18 与 DFHack 53.18-r1

Windows 版已验证普通 Lua 模组、平滑移动状态读取、军队名册只读查询、受控物品操作与可选音效。工坊版与 Windows x64 组件包可按需启用单位渲染，须通过宿主、组件和插件校验。标准包仅提供脚本能力。模组自行声明的版本限制会继续生效。重启游戏后运行 `anvilweave ui compat` 查看各项状态。

On Windows with DF 53.18 and DFHack 53.18-r1, AW supports the fortress Lua profile, movement status queries, read-only military rosters, controlled item operations and optional audio. The Workshop and Windows x64 packages enable optional native unit rendering after host, component and plugin checks. The standard package remains Lua-only. API 1 keeps legacy plant and creature material tokens in snapshots.

## 1.54.0 · 批量战备预检

面向所有模组的可选只读接口。先查 `m:militaryCapabilities().batch_planning`，再用 `m:planExpeditions(selections)` 一次复核 1 至 8 支本地小队。每项传入选队时的 `squad_id` 和 `revision`。任一队受阻，整批不通过。已分配与携带装备的 `military.item.<id>` 占用也会影响资格。可见证据无法确认派兵、独占或安全返程。详见 SDK 0.6.8 的 `MILITARY.md`。

## 1.53.0 · 排班与弹药诊断

名册区分当月排班与个人值勤。远程队可核对原版弹药目标、分配量和士兵实穿箭袋内的数量。已分配的物品可能还在仓库。个人需求或实物去向缺少证据时，预检仍会阻断。保留 API 1，详见 SDK 0.6.7 的 `MILITARY.md`。

## 1.52.0 · 小队观察

通过 `m:observeExpedition(squad_id[, baseline])` 比较本次要塞会话内的小队编制、装备和军令。切换要塞或重新建立客户端后需重新读取。军团关联只代表本地观察结果，无法证明全员出发、装备排他或真实返程。派遣和召回保持关闭。详见 SDK 0.6.6 的 `MILITARY.md`。

## 1.51.0 · 真实小队与只读预检

已登记模组在玩家打开或刷新界面时调用 `m:militaryCapabilities()`、`m:squadRoster()` 和 `m:planExpedition(id, revision)`。仅查询本端要塞原有编制。名册分开统计在编、在场和符合条件的人数。没有小队时返回空列表，证据不足时说明阻断原因。旧会话、换人、军令、健康、装备或占用证据变化会使预检失效。

本版不派兵、不召回、不签发授权。预检不改变军令、物品、存档或网络队列。普通功能可离线使用，保留 API 1 与原有交付协议。接口示例见 SDK 0.6.5 的 `MILITARY.md`。

## 管理中心首页

载入要塞后，左键点击 DFHack 右侧的铁砧，或运行 `gui/anvilweave`、`anvilweave ui`。在首页按 Ctrl-L 切换简体中文、繁体中文和英文，按 Ctrl-D 恢复跟随 AW 的语言。这个选择只影响管理中心，随当前要塞存档保存。在标题界面切换语言只对本次窗口有效。

右键点击铁砧、在首页按 Ctrl-I 或运行 `anvilweave icon` 打开快捷菜单。红点表示有模组受阻。图标与红点可以独立开关，偏好随要塞保存。隐藏后也可用 `anvilweave icon show` 恢复。AW 会把同一位置上的小型 DFHack 工具栏按钮临时移到下方空位，保留原配置。

左侧选择分组，右侧点选入口。点击顶部「已登记」「受阻」「警告」或按 Ctrl-1、Ctrl-2、Ctrl-3 查看对应模组，再点一次或按 Esc 返回。左右键切换分组，上下键选择，Enter 打开。在详情页按 Esc 或右键先清除当前页的文字筛选，再逐级返回。Ctrl-O 直接回到首页上次的选择，红叉直接关闭。从命令直接打开的页面没有上级时，Esc 关闭窗口。原有页面命令仍可用，例如 `anvilweave ui mods`。

首页、已登记列表和全局依赖诊断的登记数均不含 AW 自身。警告包含快捷键、翻译和服务等运行问题，按模组汇总。按 Ctrl-R 刷新。诊断或版本巡检中按 Ctrl-H 可定位相关修复建议。

点击右上角放大镜或按 Ctrl-F、/ 展开搜索框，看到闪烁的光标即可输入模组 ID、英文页面名或常用拼音，例如 `lianhexiufu`、`chongtuzhongxin`。输入限可打印 ASCII 字符。可点选插入位置，用左右键移动光标，退格逐字删除，再点放大镜、按 Esc 或右键即可收起搜索框，恢复原来的列表。从分类的固定入口进入后，Ctrl-Y、Ctrl-T 和页码箭头按当前分类的顺序循环翻页。标题界面跳过需要载档的入口。搜索结果、状态筛选、模组快捷入口和直接命令保留全局页序。Ctrl-F 在详情中只搜索当前页。排查兼容问题时也可以在首页搜索 `banbenbufu`、`queshaoqianzhi` 或 `version mismatch`。

要塞内打开「模组设置」，固定入口排在各模组快捷方式之前。选择模组 ID 时只读取这个模组的配置和选项。按 Ctrl-G 切换到全部模组，选中一行再按 Ctrl-G 便只看该模组。切换范围时保留搜索词和选中项。调用 `m:openSettings(key)` 仍可直接定位。指定的模组或设置失效时显示提示。

图形模式下，管理中心使用 AW 自绘的细金边、功能图标和游戏原有的滚动条。首页三项统计平分顶栏可用空间，展开搜索框时自动收窄。小窗口自动切换为紧凑布局。原版图块不可用时保留文字导航。点击首页右上角的红叉或在普通分组中按 Esc 退出。

## 1.49.1 · 模组协作和切档

切换要塞后，旧事件、服务和互动回调不再阻塞新的要塞。模组停止时，其他模组无法再借用正在退出的客户端重新占用资源。手动播放的动画占用同名资源时，管理中心会提示占用，并在播放结束后恢复预设。

本版保留 API 1。普通模组可离线使用。先运行 `anvilweave doctor` 检查依赖，读档后用 `gui/anvilweave` 查看设置、属性效果和运行状态。

## 1.49 原材料目录与历史账本

AWX2 增至 30 种普通材料，支持范围以双方和签发方的交集为准。API 1、AWX1、原有货单与签名格式不变。旧版五种材料见下方 1.47 记录。

使用过无标记扩展材料预览版的要塞，请使用 1.49.0 构建 9067 或更新的兼容版本。构建 9066 可能误判已生效的旧凭据。升级不会自动解冻已冻结的交付。请保留双方完整存档、日志、tip 和服务记录，由双方核对后处理，切勿单边回档、删除账本或重发。

**使用扩展材料前请备份双方存档、安装目录和独立账本。之后请勿降级。** 遇到 ledger_catalog_newer 时停止写入，保留原件，恢复支持相关材料的版本后重启。1.48.1 不认识扩展行，可能显示 ledger_corrupt。该错误也可能表示真实损坏，不要清空记录或换单重发。

## 1.48 核对未登记的脚本

`anvilweave discover` 列出当前包。用 `anvilweave script-info legacy_lamp legacy-lamp` 可核对一个顶层入口的版本、挂载范围、文件大小与 SHA-256。请替换为所需包 ID 和不含 .lua 的入口名。文件最多 64 KiB。检查不会执行脚本或写入存档。摘要只能核对磁盘文件，不证明作者身份或运行状态。主包不含实验适配器，未登记的模组不会自动受 AW 管理。

## 1.47 多件交付

普通模组可离线查询合格库存。跨安装交付需要双方启用可信中继、为调用模组授权并协商 AWX2。原有单铁锭 AWX1 继续可用。新版每批至多 5 行、8 件，支持普通铁锭、铜锭、花岗岩石块、橡木原木和未切割红宝石。操作前备份，按提示各自保存重载。遇到冻结用 `anvilweave remote 模组ID` 核对各行已处理、未知、剩余和当前证据不符的数量。保留安装根目录和 `dfhack-config` 内的两套交付记录以及存档，不要换单补发。玩家离线使用无需安装中继。

## 安装与检查

1. 安装与游戏匹配的 DFHack。在 DFHack 控制台运行 `lua ~dfhack.filesystem.getBaseDir()`，查看实际数据目录。
2. 把核心包解压到该目录的 `mods` 下，确认文件为 `mods/anvilweave/info.txt`，重启游戏。
3. 在标题界面运行 `anvilweave doctor` 检查游戏、DFHack、核心库版本和已登记的依赖。核心库应显示 `[OK] anvilweave 1.54.21`。进入要塞后可用 `gui/anvilweave` 打开管理中心，或用 `anvilweave status` 检查运行中的监听和任务。

本库使用 `scripts_modinstalled`。无需新建世界，也无需把它加入世界的 RAW 加载列表。更新时关闭游戏，替换旧版同名目录，避免同时保留多份。没有活跃效果时，核心库不会自行修改单位。

### 从旧版 1.x 或 0.5.0 升级

1. 备份存档和正在使用的 Mod。若安装了示例，同步替换核心库和示例。只使用核心库的玩家可以继续单独安装。
2. 启动后执行 `anvilweave doctor`。声明了 `^1.0.0` 或 `^1.2.0` 的 Mod 仍满足版本要求。声明 `^0.5.0`、`<1.0.0` 或精确限定为 `1.2.0` 的 Mod 会显示 BLOCKED。请检查该 Mod 是否已有支持 1.54.21 的版本。
3. 在备份副本中读档并再次检查依赖。普通要塞数据、配置和已保存的属性效果沿用原记录。用 `anvilweave buffs` 核对剩余时间。示例需要重新执行 `anvilweave-demo start` 或 `anvilweave-demo monitor` 才会继续统计。

若日志出现 `cannot initialize saved buffs`，说明属性记录未能载入。库会保留原记录并报告错误，其他模块可继续使用。请保留备份与错误日志，检查版本和存档，避免覆盖原存档或手动删除恢复记录。

**移除或降级前务必清理效果。** 属性修改会随游戏存档写入。先备份，停止会重新施加效果的脚本。在每个用过效果且要保留的要塞中运行 `anvilweave purge --all`，再通过 `anvilweave buffs` 确认显示 `No tracked attributes.`，然后正常保存退出。未清理的存档在缺少前置库时无法自动还原。旧备份也要带着前置库加载。普通 `m:set` 记录不受清理影响。

## 1.46 模组发现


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

右键 AW 铁砧或在首页按 Ctrl-I，点击快捷菜单底栏的「版本巡检」或按 Ctrl-W。总览优先提示新增受阻，其次提示可选功能降级，再提示建议复验。进入巡检后按 Ctrl-B 只看受影响的模组。按 Enter 查依赖诊断，相关前置仍在时按 Ctrl-P 预演调整版本，按 Esc 返回。Ctrl-F 支持 `fuyan`、`shouzu` 和模组 ID。

「建议复验」表示模组仍符合声明，但相关的 DF、DFHack、平台条件或上游依赖有变化。巡检展示一条相关路径，最多 16 个节点。前置变化本身无法证明实际故障。首次使用时无法追溯已发生的更新。未登记的模组请在冲突中心用 Ctrl-D 对照本地报告。

更新前在巡检首页按 Enter 选择「记为基准」并确认，或执行 `anvilweave version-watch accept`，随后保存游戏。下次载入同一要塞时用 `anvilweave version-watch` 查看变化。Ctrl-D 可确认移除已保存的基准。自动巡检不写入存档，不扫描外部包，也不运行模组的测试代码。符合声明的模组仍需验证实际功能。

Open **Compatibility → Version watch** in a fortress. Choose **Remember** before an update, confirm and save the game to compare across reloads. Without a saved baseline, the comparison is session-only. The watch checks registered dependencies and host versions. Amber marks changes and red takes priority for blocked mods. Use `anvilweave version-watch` to inspect the report.

Right-click the AW anvil and press Ctrl-W. Press Ctrl-B in Version watch to focus on affected mods. Enter opens Diagnostics and Ctrl-P previews an available upstream provider. Retest means the mod remains available but a declared host requirement or an upstream dependency warrants a check. No baseline is saved automatically.

## 更新前检查依赖 · Preview dependency changes

在管理中心打开「兼容检查 → 更新预演」，或运行 `anvilweave ui impact [模组 ID]`。从「已登记模组」按 Ctrl-P 可直接预演选中的模组。按 Enter 或双击输入目标版本，Ctrl-X 模拟移除，Ctrl-D 撤销选中项，Ctrl-J 清空全部。可以连续调整多个模组。星号标明计划项，选中受影响模组即可查看依赖链。Ctrl-R 重新核对。切页或回首页时，草稿保存在本次窗口内，返回预演会按当前登记重新核对。Ctrl-J 清空草稿，关闭窗口或切换存档时自动丢弃，不会写入存档。

Open **Compatibility → Update preview**, run `anvilweave ui impact [mod_id]`, or press Ctrl-P on a registered mod. Press Enter or double-click to try a version, Ctrl-X to simulate removal, Ctrl-D to undo that entry, or Ctrl-J to clear the plan. Combine edits and select a dependent to inspect its chain. Ctrl-R rechecks the plan. The draft survives page changes and Home within this window. Returning rechecks current declarations. Ctrl-J, closing the window or switching saves clears it.

在 DFHack 控制台运行 `anvilweave impact orchard 3.0.0`，把示例 ID 和版本换成计划更新的模组。`anvilweave impact orchard 3.0.0 addon remove` 同时预演升级和移除。`blocked` 是预计新增的阻断，`still_blocked` 是原先已受阻，`optional` 表示可选功能的可用性变化。箭头沿依赖指向原因。核对作者的新版本要求后再在测试副本中验证。

The read-only `anvilweave impact <id> <x.y.z|remove>` command checks currently registered declarations on the current host. Repeat the ID and version pair for a combined plan. It never installs or removes anything. New or changed declarations in replacement packages, unregistered scripts and actual gameplay still require separate checks.

**查看并导出冲突报告**　打开 `gui/anvilweave`，选择「兼容检查 → 冲突中心」。先看判断和下一步建议，再核对原因和证据。标为「可能冲突」或「证据不足」时，仍需在游戏内复验。选中 AW 声明按 Enter 可定位原依赖，再按 Ctrl-H 查看相关建议。离线样本仅供核对。Ctrl-F 支持模组 ID、错误码和 `shouzu`、`banbenbufu`、`kuaijiejian` 等拼音。

在冲突中心点击「导出报告」或按 Ctrl-E。确认框显示包数和记录数。无论搜索、包范围或 Ctrl-J 如何筛选，导出的都是打开确认框时采集的全部 AW 声明问题和游戏内证据，排除 SDK 离线样本。按 Esc 取消不会写文件。确认后，界面显示游戏根目录下的新文件名。若标为部分报告，说明有检查未完成或内容受限。文件包含包与模组 ID、版本、快捷键或命令名等信息，分享前请先查看内容。AW 不会上传文件，也不会自动修改模组。

**在游戏内对照报告**　更新前用 Ctrl-E 保存基准。更新后在冲突中心按 Ctrl-D，选旧报告并按 Enter。再按 Enter 即可和当前游戏对照，也可选择另一份报告作对照。选择顺序决定前后。Ctrl-J 仅看已确认新增的记录，Ctrl-F 搜索对象，Ctrl-R 重新核对，Esc 逐级返回。对照本身不写文件，也不会修改模组或存档。

先看新增和判断变化，再看证据不足的原因。报告中缺少一项不代表已修复。标题与世界、包版本或启用状态不一致时，请在同一测试存档和界面复验。只有实时核对到的 AW 声明可以按 Enter 打开依赖诊断，或按 Ctrl-P 预演版本调整。历史文件中的名称不能触发操作。

只在可信的本机游戏目录中使用。列表按文件名 UTC 时间列出最近 100 份原名报告，每份上限 512 KiB。遇到同秒报告可用末尾编号区分。需要比较更早的报告时可以改用 SDK。请避免目录链接和并发替换文件。

In Conflict center, save a baseline with Ctrl-E. Press Ctrl-D, choose the earlier report, then select Current game or a second report. Ctrl-J shows confirmed additions. Ctrl-R refreshes and Esc steps back. Only current AW findings can open Diagnostics or Update preview (Ctrl-P). A missing finding does not prove a fix. Use a trusted local game folder without links. The list shows the latest 100 exports by UTC filename, up to 512 KiB each.

需要对比更新前后的记录时，可以在冲突中心分别导出，也可以在两次测试中分别执行 `anvilweave review-export`。每次在游戏根目录生成新的 TSV 文件，仅包含游戏内证据，不含离线样本。用 SDK 的 `Compare-Conflicts.ps1 -Before 旧文件 -After 新文件 -Summary` 查看变化。请先核对测试世界和模组列表，新增提示不等于模组失效。

In Compatibility → Conflict center, press Ctrl-E or click Export TSV to preview package and finding counts. Press Esc to cancel or confirm to write one file in the game folder. The snapshot covers all in-game evidence regardless of page filters, and excludes offline samples. Partial coverage means some checks or records are missing. Review IDs, versions, command names and hotkeys before sharing. Nothing is uploaded.

Export before and after an update, or run `anvilweave review-export` for each snapshot, then compare both local snapshots with the SDK's `Compare-Conflicts.ps1`. Only in-game evidence is exported. Check actual behavior before attributing changes to an update.

`anvilweave ui conflicts` 打开「兼容检查 → 冲突中心」，标题页和要塞都可用。Ctrl-J 切换全部、游戏内和离线报告，Ctrl-F 搜索，Ctrl-R 重新读取，按包筛选时 Ctrl-G 返回全部。`anvilweave review [package_id]` 输出同一份只读结果。可选的 `dfhack-config/anvilweave-review.tsv` 由 SDK 的 `PackageReview.ps1 -GameReport` 生成。只在主动打开冲突中心或查询 `aw.conflicts()` 时读取。报告来自离线文件，版本相符也不代表冲突已在游戏发生。未安装 SDK 不影响游戏内检查。

`anvilweave ui conflicts` opens the Conflict center. Ctrl-J switches between all, game and offline sources. Ctrl-R refreshes. The SDK report is optional. Static findings do not prove that two mods are loaded together.

`anvilweave conflicts [package_id]` 可只看检查结果。两个不同包的已选中命令共用快捷键且适用界面有交集时，提示 `hotkey_overlap`。这只说明存在潜在重叠，请在对应界面核对两个操作，再决定是否改键。检查不尝试执行命令或改键。`aw.discovery().shortcuts` 单独说明本次按键检查范围。RAW 与事件回调冲突可用 SDK 的 `PackageReview.ps1 -Summary` 离线对照。在 `anvilweave ui discovery` 查看被选中和被遮蔽的入口，或从缺失前置诊断选择 Inspect 查同名包。未登记本身不产生警告。包内同名覆盖单独提示。装载记录与磁盘数字版本不符时请核对安装。查询不读取第三方脚本正文。`aw.discovery()` 的返回值带 `analysis_api == 1` 时，可读取 `analysis`、`collisions` 和各包的 `findings`。

在标题页或要塞里用 `anvilweave discover` 或 `anvilweave ui discovery` 查看 DFHack 选中的模组包。后面可加一个 DF 包 ID。界面可用 Ctrl-F 搜索，Ctrl-R 重新查询。仅按需读取宿主清单和顶层脚本名，不加载其他模组入口。遇到同名脚本时，查看哪一份被选中。单个 AW 声明可以跳转到原有依赖诊断。

公开接口 `aw.DISCOVERY_API == 1` 和 `aw.discovery(id?)` 返回脱敏快照。按脚本来源匹配声明，包 ID、AW ID 和命令名可以不同。无声明不说明模组失效。仅有同名包不能满足 AW 依赖。没有挂载脚本的包可能只提供内容，也可能要等特定世界启用。信息不全时请查看 partial 和 reason。检查不会改写加载顺序、替人注册、触发脚本或授予权限。

## 1.45 可选通信和跨安装交付

核心默认离线。玩家另外安装并显式授权可选组件后，模组可以通过 MESSAGE_API 1 发送普通消息。REMOTE_API 1 增加独立的跨安装交付入口，仅支持一块标准铁锭。使用 SDK 的 REMOTE.md 和 MESSAGING.md 核对签发方、端点、协议及安装方式。测试签发方只用于隔离演练，公开服务尚未上线。

运行 “anvilweave remote 模组ID” 查看权限、阶段、原因和下一步。来源确认发货后需要存盘、重载及核实。目标必须由玩家确认落点，在取得唯一领取许可后入库并再次存盘重载核实。普通消息、本地票据和查询结果均不能生成物品。冻结后保留两端记录，等待人工处理。不要复制、删除或合并交付日志。

## 1.43 单件物品交接

本地离线能力。检测 `aw.DELIVERY_API == 1`，用 `aw.fortressIdentity()` 获取当前世界和站点的标识。普通模组无需运行交接命令。只读查询使用已注册模组的要塞客户端。

```lua
local stock, code, why = m:deliveryStock()
if stock then print(stock.available, stock.total) else print(code, why) end
```

`m:inspectDelivery(id, true)` 在通用条件之外检查出口禁令。仅支持一件完整、普通、无磨损、无装饰的铁锭，堆叠数量为 1，耗材量为 150。货单不包含本地 ID 或位置。接收端用 `m:checkReceipt(manifest, pos)` 预检当地原料和地面，成功仍须另行确认。未知宿主禁止物品写入。

- 来源方用 `m:reserveItem(op,id,target,true)` 软预留。其他 AW 模组无法再预留同一锭，原版作业仍可搬走它。停用和读档不会悄悄释放。提交前可用 `m:cancelDelivery(op)` 取消。扣货调用 `m:dispatchItem(op)`，AW 会复检身份、位置和状态。
- 看到 `debited` 后，在暂停状态下保存、重新载入并用 `m:verifyDelivery(op)` 验证。只有 `released` 返回的凭证可转交给本机另一要塞。两端使用相同模组 ID 和全局唯一的操作号，重试沿用原号。
- 目标模组确认本地意图和位置后调用 `m:approveDelivery(ticket,pos)`，再将返回的当前会话句柄传给 `m:receiveDelivery(approval)`。看到 `credited` 后保持暂停并保存、重载，再用 `m:verifyDelivery(op)` 确认 `complete`。不要在确认前使用新物品。
- `m:deliveryStatus(op)` 和 `anvilweave delivery [mod [operation]]` 查看进度。失败返回 `nil, code, explanation`。未决意图、回滚或结果无法确认时停止，保留两个存档和外部记录供核对。不可通过换号、单方退款或重复创建补偿。已确认的重试复用原结果。
- 此功能面向同一安装目录、单个游戏进程中的可信模组。游戏根目录的 `anvilweave-delivery-v1.log` 是独立的追加记录，备份时与两边存档一起保留。达到 8 MiB 或校验失败即停止追加。不要删除、截断或与旧存档一起回退此记录。副本共享身份，独立记录同时回滚或人为修改无法可靠检测。未内置网络服务、认证或自动仲裁。

## 1.42 跨模组只读数据与配置订阅

果园模组可以把库存和采收目标公开给其他作者。看板只声明 `optional={orchard='^2.0.0'}` 就能在果园缺席时保留自己的功能。两边都需要先登记，下面的 `m` 分别是两个模组的客户端，代码放在各自的 `lifecycle.start` 中。

```lua
-- orchard 2.x 已在 config 中声明 target
m:shareConfig('target')
m:shareData('stock', {apples=12}, '1.0.0')

-- stock_board 已直接声明依赖 orchard
m:onShared('orchard', 'target', 'display', function(e)
    if e.available then m:watch('target', e.value) else m:unwatch('target') end
end, '^1.0.0')
```

- **声明与发现**　通过 `requires={anvilweave='^1.42.0'}` 指定前置版本，兼容旧核心时先检查 `aw.INTEROP_API == 1`。读取自己或直接声明的 `requires`、`optional` 模组，传递依赖没有读取权。模组版本与公开接口版本分开检查。用 `m:sharedKeys(provider, range)` 获取可用条目的 `provider/key/kind/version`，两个参数均可省略，按提供者和键排序。
- **发布**　`m:shareData(key, value, version)` 复制普通数据，`m:shareConfig(key, version)` 只公开已声明的单项配置。接口版本默认 `1.0.0`，两者共用键名，返回 `true, changed`。重复的同类型同版本标量不会再次通知，表每次发布都视作新快照。配置批量写入成功后再通知，预览和失败写入不触发通知。用 `m:unshare(key)` 撤回。
- **读取**　`local ok, value, version = m:readShared('orchard','stock','^1.0.0')` 成功后可修改本地副本。失败时返回 `false, reason`。原因包括 `not_registered`、`undeclared`、`missing`、`blocked`、`mod_version`、`not_shared` 和 `interface_version`。布尔值 `false` 是合法数据，请检查第一个返回值。
- **订阅**　`onShared(provider, key, listener, fn, range)` 先发送当前状态，之后在新快照或可用性变化时通知。状态含 `provider/key/available`，可用时带 `value/version/kind`，不可用时带 `reason`。连续不可用时只发一次。可选依赖恢复后自动接续。同名监听覆盖，`m:offShared(provider, key, listener)` 取消。托管启动完成后统一通知，切档自动清理。运行 `anvilweave status` 可查看公开项和监听。
- **边界**　只传字符串、有限数字、布尔值、字符串键的普通表或从 1 开始的连续数组，最多 32 层和 4096 个展开值。避免在回调中循环改写来源，同一提供者的同一键每轮派发最多重算 16 次，连续新增键或监听也受 256 轮总上限约束。公开项和监听不会随游戏保存，原配置仍遵守各自的存档规则。托管启动期间只有提供者可以读到自己的待发布数据。配置迁移与校验期间不可改动共享项或订阅。非托管模组热替换时请先用原脚本调用 `aw.unregister(id)`，再重新登记，避免复用旧句柄和监听。依赖声明用于协调合作，不能隔离同一 DFHack 进程中的任意 Lua 脚本。

### 联动排查 · AW 1.44

运行 `anvilweave diagnostics stock_board` 或在模组中心的 Diagnostics 中选择接收方。缺少可选模组时，基础功能可继续使用。若提供者停用或启动失败，执行 `anvilweave lifecycle orchard`。模组版本不符时检查安装包，接口版本不符时核对发布键的版本和订阅版本范围。

`aw.diagnostics(id).shared` 按接收方列出等待的监听及故障。旧版核心可以用 `aw.diagnostics(id).shared or {}`。每行有 `id/provider/key/listener/reason/advice`，版本不匹配时还有 `expected/actual`。监听失败和通知受限会产生警告，最近 32 条故障摘要仅保留元数据。重新订阅、成功恢复对应通知或切档后清理。完整报告可能包含其他模组写的日志，分享前请检查。

生命周期的启动、停止、存档迁移和校验回调必须同步返回。在这些函数中挂起协程会导致本次操作失败。需要分步处理时，请在启动时登记任务，让调度器在后续帧推进。

## 1.41 玩家资源包管理中心

进入要塞后运行 `anvilweave ui packs` 打开 Packs 页。只看一个模组可用 `anvilweave ui packs anvilweave_demo`。标题界面的 `anvilweave packs` 只展示默认方案。保存游戏后，偏好跟随当前要塞。切换存档会重新读取。

| 玩家操作 | 效果 |
|---|---|
| 选中资源包，按 Enter | 开关该包的替换和译文。原模组、依赖关系和模组自己的功能不受影响。 |
| Ctrl-H | 以滑块或数字设置 0 到 999 的优先级。越高越优先，默认 0。 |
| Ctrl-E / Ctrl-G | 只看选中包的内容 / 回到全部。Ctrl-F 可搜索键、路径或模组 ID。 |
| 选中资源，按 Enter | 指定来源、固定原版或恢复自动选择。 |
| 选中资源，按 Ctrl-P | 预览当前方案，再按一次可在其他来源间切换，含已关闭的包。试听遵循游戏静音和音量。 |
| Ctrl-D | 确认后恢复本要塞**所有包**的默认设置，包括当前筛选范围外的选择。 |

预览使用临时资源，不改变已保存的来源。切换选中项、切换标签或关闭窗口会停止预览。动画在预览区内居中，游戏刻动画按每秒 100 刻演示。译文显示原始模板，保留占位符。图片预览需要图形模式，试听需要 Windows x64 组件版与可用的声音设备。

**选择规则**　首先采用单项指定的可用来源。来源被关闭或暂时缺失时保留选择，自动从其余启用的包中选取。自动模式只比较最高优先级。同分的多个媒体替换使用原版，互相矛盾的译文按语言目录规则回退。作者自带的文字默认优先，玩家可显式指定通过占位符校验的译文。选中的文件损坏或缺失时回退原文件。冲突可以从 Diagnostics 进入 Packs 处理。

修改立即更新相关图片、提示音和语言目录，正在播放的被替换音效会停止。已启动的动画保持原时间轴，下次播放时采用新预设。其他媒体和手动注册的同名项不受影响。旧版接口仍可使用，只有采用 AW 清单的替换项参与管理。读取到损坏或未知版本的偏好记录时，界面按默认规则只读展示并保留原数据。

### 控制台操作

下例使用额外安装的月铃资源包。可用 `anvilweave packs [id]` 查看计划、实际绑定与失败原因。

```text
anvilweave pack disable luna_chimes
anvilweave pack enable luna_chimes
anvilweave pack priority luna_chimes 20
anvilweave pack choose anvilweave_demo/sounds/notice anvilweave_demo
anvilweave pack choose anvilweave_demo/sounds/notice --auto
anvilweave pack choose anvilweave_demo/translations/es/target luna_chimes
```

命令 `anvilweave pack reset` 直接清除当前要塞的全部资源包偏好。图形界面会先请求确认。模组作者可用 `aw.PACK_MANAGER_API == 1` 检测支持，读取 `aw.resourceStatus().providers` 了解当前启用状态和优先级。

## 1.40 统一资源包

AW 在登记阶段检查依赖和声明，进入要塞后再按需读取图片与声音。演示命令为 `anvilweave-demo pack`、`anvilweave packs anvilweave_demo`、`anvilweave-demo pack off`。实际播放音效仍需要 Windows x64 组件包。图片、动画与翻译可在标准包使用。

### 作者声明

```lua
local aw=reqscript('anvilweave')
aw.register('bells',{
    version='1.0.0',requires={anvilweave='^1.40.0'},
    resources={
        images={bell={path='art/bell.png',fallback='!'}},
        sounds={ping={path='sounds/ping.wav',bus='ui',volume=0.4}},
        animations={ring={image='bell',duration=600,dy=-2,fade_out=200}},
        translations={en={alert='New arrivals'},zh={alert='新移民抵达'}},
    },
})
```

在要塞启动回调里调用 `local report,why=m:useResources()`。事件发生时可用 `m:playAnimation('ring')`、`m:playSound('ping')` 和 `m:t('alert')`。只需要默认设置的图片或音效可以写成 `bell='art/bell.png'` 或 `ping='sounds/ping.wav'`。资源文件路径以登记该文件的脚本为起点。

- PNG 与 WAV 沿用下文的格式和缓存上限。图集声明须给出 `tile_width`、`tile_height` 和总格数 `tiles`，默认总格数 1，上限 256。替换图片必须满足同一切图规则和格数。
- 动画的 `image` 指向本清单中的图片键。帧号从 1 开始。声明不允许 `on_event` 或 `resource`，可由使用者播放时传入。传入 `image` 的调用仍直接播放指定图片。释放后，手动创建的同名动画会保留。
- 每个模组最多声明 256 个媒体项，含它向其他模组提供的替换。键最长 128 个字符。翻译沿用语言目录规则。可继续在顶层使用 `translations`、`default_language` 和 `language_packs`，同一目录只声明一次。
- `useResources` 返回 `ready`、`failed`、`fallbacks` 和逐项的 `entries`。没有声明、缺少直接依赖或目标未提供清单时返回 `nil` 和原因。逐项失败不撤销其他成功项。失败图片可以显示文字，失败声音不会启动。旧绑定能继续用时标记 `retained`。声音注册成功只表示文件可用。
- `m:releaseResources()` 解除本次会话中本模组的清单绑定。已被手动替换的项不会被误删。旧接口创建的同名绑定优先，清单报告 `occupied`。卸载存档和清理客户端也会释放。已载入的媒体按快照使用，重新调用 `useResources` 可重新读取并替换，声音会停止，下一次播放动画时采用新预设。请在绘制回调外操作，避免每帧重新加载。

### 独立资源包

另一个模组可以只声明数据，无需打开自己的要塞客户端。

```lua
local aw=reqscript('anvilweave')
aw.register('copper_bells',{
    version='1.0.0',requires={anvilweave='^1.40.0',bells='^1.0.0'},
    resource_packs={bells={
        images={bell='art/copper.png'}, sounds={ping='sounds/soft.wav'},
        animations={ring={duration=900,fade_out=300}},
        translations={fr={alert='Nouveaux arrivants'}},
    }},
})
```

只有依赖就绪的包会参与选择。替换项只写路径，保留原模组的音量、切图和冷却。动画只允许修改 `frames`、`duration`、`easing`、`fade_in` 和 `fade_out`。自动选择时，最高优先级的多个扩展争用相同媒体键会回退至原版并列出来源。扩展文件损坏、丢失或格数不符时重试原文件。翻译保留原作者优先、占位符一致和逐级语言回退规则。

### 共享资源与诊断

第三个模组只要在 `requires` 声明 `bells`，就可调用 `m:useResources('bells')`，随后用 `m:playAnimation('bells.ring')` 或 `m:playSound('bells.ping')`。用 `m:t('alert',nil,'fr','bells')` 读取其翻译。用 `m:releaseResources('bells')` 独立释放。各客户端共用底层素材缓存，分别持有自己的动画、播放通道和绑定。

`aw.resourceStatus(id)` 与 `anvilweave packs [id]` 区分登记计划、实际绑定和语言目录。检查 `source`、`attempted`、`fallback`、`reason` 和 `retained` 可定位文件来源及失败原因。依赖版本、未知键、冲突和绑定故障也可在 `anvilweave diagnostics [id]` 查看。声明变更后翻译随依赖图更新，已载入媒体要等下一次绑定才会改变。

## 1.39 自定义短音效

运行 `anvilweave-demo sound` 试听提示音，`anvilweave-demo sound pause` 启用暂停提示，`anvilweave-demo sound off` 关闭。标准包可以注册并检查声音文件。实际播放需要 Windows x64 组件包、系统 XAudio2 2.9 和可用音频设备。支持 DF 53.17 配 DFHack 53.17-r1 或 r2，以及 DF 53.18 配 DFHack 53.18-r1。游戏静音时不会打开设备。请用 `anvilweave audio [id]` 查看当前状态。

在要塞启动函数中，用当前客户端 `m` 注册一次，再从任意合适的游戏事件或界面操作播放。文件路径以声明模组的 Lua 文件为起点。下例使用演示包里的半秒提示音。

```lua
m:registerSound('pause','sounds/chime.wav',{bus='ui',volume=0.45,cooldown=350})
m:on('map.paused','chime',function() m:playSound('pause') end)
```

如果音效为可选增强，在这段代码之前检查 `aw.AUDIO_API == 1` 和 `aw.audioStatus().backend == 'ready'`。需要将声音作为硬依赖时，声明 `requires={anvilweave='^1.39.0'}` 和 `compatibility={profile='audio-v1'}`。兼容性检查只确认宿主和组件状态。播放时仍可能遇到设备不可用或玩家静音。

| 接口 | 行为 |
|---|---|
| `m:registerSound(key,path,opts)` | 接受 16 位小端 PCM WAV，单声道或双声道，8000 至 48000 Hz，最多 5 秒、1 MiB。成功返回 `true`，失败返回 `false, reason`。替换失败保留旧声音。 |
| `m:playSound(key,opts)` | 播放一次，可传 `{volume=0.5}`。返回是否启动和失败原因。遇到 `muted`、`playing`、`cooldown`、`busy` 或 `rate_limit` 时直接跳过本次提示。 |
| `m:stopSound(key)` | 停止本模组指定音效，保留注册。 |
| `m:setSoundVolume(v)` | 调整本模组当前与后续声音，范围为 0 到 1。设为零会停止本模组正在播放的音效。会话结束时恢复默认值。 |
| `m:removeSound(key)` | 停止并解除绑定。清理客户端和卸载要塞也会释放对应资源。 |

**音量**　注册时可选 `bus='sfx'`（默认）或 `bus='ui'`。AW 把玩家的主音量、对应要塞音量、模组音量、注册音量和本次音量相乘。后三项均为 0 到 1，默认 1。有声音播放时每三个界面帧检查一次游戏设置。静音会停掉正在播放的声音。不会改写玩家的音量设置。

**多模组协调**　键按模组隔离。采样率、通道数和 PCM 字节一致的声音共享缓存。每个键至多同时播放一次。注册时的 `cooldown` 为两次成功启动之间的毫秒间隔，默认 150，范围 0 至 60000。单模组最多同时播放 3 路，每秒启动 6 次。全局最多同时 8 路，每秒启动 16 次。超额时拒绝新请求，已在播放的其他声音继续。每个模组最多注册 32 个键，全局最多 256 个，PCM 缓存上限 8 MiB。请在绘制回调以外操作音效。此接口面向短提示音，暂不提供背景音乐流或空间定位。

**诊断**　`aw.audioStatus(id)` 的 `entries` 按模组与键排序，包含上次播放和替换失败原因。全局 `backend` 表示组件状态，`active`、`samples`、`bytes` 和 `reuses` 反映活跃通道和缓存。组件文件缺失、被禁用或校验失败时，不会尝试载入。只有第一次实际播放会按固定路径加载 AW 音频组件。最后一个绑定移除时关闭设备。

## 1.38 界面动画与时间轴

在要塞内运行 `anvilweave-demo animation`，03 图标会向右移动，淡出后从起点重新出现。试用 `anvilweave-demo animation pause`、`anvilweave-demo animation seek 1200`、`anvilweave-demo animation resume` 和 `anvilweave-demo animation off`。通过 `anvilweave animations [id]` 检查播放状态。

需要此接口时声明 `requires={anvilweave='^1.38.0'}`。可选接入先检查 `aw.ANIMATION_API == 1`。例如，作者将一张 64×16 的四帧横排图集放入入口脚本旁的 `art` 目录。在要塞启动函数中使用已有客户端 `m` 执行以下两行。

```lua
m:registerImage('wheel','art/wheel.png',{tile_width=16,tile_height=16,fallback='*'})
m:playAnimation('turn',{image='wheel',x=8,y=4,frames={1,2,3,4},duration=600,loop=true})
```

一个图集可以支持多条独立时间轴。同一客户端重新播放同名动画会替换旧动画。模组之间的键相互独立。省略 `frames` 可将整张图一起移动，例如使用演示包的 `moving_logo`。

```lua
m:playAnimation('drift',{
    image='moving_logo',x=42,y=18,dx=12,dy=0,easing='smooth',
    duration=2400,fade_in=400,fade_out=400,loop=true,
    on_event=function(e)
        if e.kind=='loop' then m:log('Cycle '..e.cycle) end
    end
})
```

| 参数 | 含义 |
|---|---|
| `frames` | 按顺序显示的图块序号，从 1 开始按行编号。最多 256 项，允许重复，每项分得相同时间。 |
| `clock`、`duration` | 默认 `ms`，每轮 1000 毫秒。用 `ticks` 跟随游戏刻，游戏暂停时停住。每轮时长为 1 至 86400000 个时钟单位。 |
| `x`、`y`、`dx`、`dy` | 起点和总位移，默认为 0，单位为界面格。负起点从右侧、底部定位。先定位再移动，越界时裁剪。 |
| `easing` | 位移曲线可选 `linear`、`smooth`、`ease_in` 或 `ease_out`，默认匀速。 |
| `fade_in`、`fade_out` | 每轮起止的淡变时间，默认均为 0，两者之和不能超出时长。透明度从 0 到 1 分为九档。 |
| `layer`、`resource` | 同其他绘制层一起排序。设置资源键后仅在持有资源时绘制。 |
| `loop`、`on_event` | 默认播放一次，绘制终点后自动撤下。循环播放请设为 `true`。回调接收独立事件表。 |

**控制与回调**　在绘制回调以外使用 `pauseAnimation(key)`、`resumeAnimation(key)`、`seekAnimation(key,elapsed)` 和 `stopAnimation(key)`。暂停保留当前位置。跳转使用一轮内的绝对位置，重新计算循环编号并保留暂停状态。循环动画跳到一轮末尾会回到起点。手动停止不发送结束事件。停止动画后，已注册的图片仍可供其他图层使用。

AW 在本次绘制提交后调用 `on_event`。每条时间轴每次最多收到一个事件，优先级依次为 `finish`、`seek`、`start`、`loop`、`frame`。可在结束回调中启动同名新动画。界面不可见或资源被占用时停止绘制，重新显示时追上时钟，显式暂停期间的时间不计入。卡顿时只发送最新状态，`e.loops` 汇总跨过的循环次数。涉及游戏结算时请使用模拟事件或定时器。

**诊断**　`aw.animationStatus(m.id)` 返回最近采样的状态。可查看 `state`、`elapsed`、`cycle`、`frame`、`tile`、`dx`、`dy`、`opacity`、`draws`、`fallbacks` 和 `last_error`。回调出错仅停用对应动画。图片缺失时沿用 ASCII 回退，文字仅区分显示与隐藏。用原键重新注册图片可恢复动画显示。

**开销**　每个模组最多 16 条时间轴、2048 格预留额度，全局最多 128 条、8192 格。按序号播放每条预留 32 格，整图播放每条预留 256 格。淡变支持总计不超过 65536 像素的 PNG。首次请求时一次上传七档半透明图块，多模组共享，计入素材缓存，最后一个图片绑定撤销后一起按宿主策略处理。播放失败返回 `false, reason`，例如 `animation_limit`、`fade_too_large` 或 `limit`。替换失败保留之前的动画。非法参数会报告调用错误。

## 1.37 PNG 素材与图片按钮

把 PNG 放在声明模组的 Lua 脚本旁边或其子目录中。下面的例子使用演示包里的 `scripts_modinstalled/art/03.png`。在要塞启动时调用这两行，已有客户端记为 `m`。需要此接口时声明 `requires={anvilweave='^1.37.0'}`，可选功能可以先检查 `aw.ASSET_API == 1`。

```lua
m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})
m:onRender('brand',function(f) f:image(-1,-1,'logo') end)
```

- **尺寸**　34×34 像素分成 2×2 个界面格，`-1,-1` 表示贴右下角。省略两个切图参数时，图片缩放到一个界面格。格子的显示比例由游戏决定。
- **图集**　`f:image(5,3,'logo',3)` 只画第三格。序号从 1 开始，从左到右再从上到下。
- **交互**　`f:imageButton('about',5,3,'logo',onInput,{keyboard=true})` 复用文字按钮的事件和提示。最后还可传一项图块序号。点击范围跟随实际可见的图片或替代文字。
- **错误处理**　首次注册失败返回 `false, reason`，缺图时显示 1 至 32 个可打印 ASCII 字符，默认 `?`。再次注册同名键可重试或更换图片。替换失败保留可用旧图。绘制时若纹理暂不可用，整张图回退，下帧重试。请在绘制回调之外注册和移除图片。
- **作用域**　同一模组内每个键独立。多个模组的文件字节和切图尺寸一致时共享纹理。用 `m:offRender('brand')` 和 `m:removeImage('logo')` 关闭示例。清理客户端或卸载要塞也会撤销绑定，最后一个使用者退出两帧后从活动缓存移除。
- **宿主兼容性**　DFHack 53.17-r2 使用延迟释放。53.17-r1 在删除纹理时可能崩溃，AW 在该版本、53.18-r1 及未验证版本中保留可复用的纹理，直到进程退出。用 `anvilweave assets` 查看 `dynamic` 或 `process` 策略。闲置图块和像素分别显示在 `retained_tiles` 和 `retained_pixels` 中，仍占用总额度。额度用尽时，同内容仍可复用，新图片返回 `limit`。
- **检查**　运行 `anvilweave assets [id]`，或读 `aw.assetStatus(id)`。列表 `entries` 按模组和键排序，`reason` 记录初次加载失败，`reload_error` 记录替换失败，`last_fallback` 记录最近一次绘制回退。共享缓存 `cache` 统计全部使用者，含等待释放的图集和释放错误。
- **限制**　仅支持本地相对 PNG 路径，最长 240 字节。禁止绝对路径、上级目录、设备名和控制字符。已登记模组以声明文件为基准，未登记客户端以调用脚本为基准。每张最多 512 KiB、每边最多 1024 像素，切图须整除且最多 256 格。共享缓存最多 4096 格、4194304 像素。图像只用于 AW 的界面图层。

在要塞运行 `anvilweave-demo image` 可以点击 03 图标查看说明，运行 `anvilweave-demo image off` 关闭。

## 1.36 独立窗口与嵌套布局

在要塞启动回调中，用已有客户端 `m` 把控件页放进可拖动和缩放的窗口。若已注册 General 页，调用 `m:openWindow('main')` 即可。需要此功能时声明 `requires={anvilweave='^1.36.0'}`，或检查 `aw.WINDOW_API == 1` 后再使用。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:openWindow('main', {title='Stock'})
```

窗口位于默认要塞界面，打开后其他 AW 窗口仍可使用。点击窗口会将它移到最前，标题前的星号表示当前最上层窗口。拖动标题栏移动，拖动右下角调整尺寸，右键或退出键取消拖动。右上角关闭当前窗口，控件仍可从管理中心访问。

### 标签和分区

```lua
m:slider('limit', 'Limit', 0, 100, {page='Rules', default=30, step=5})
m:status('state', 'Stock', 'Ready', 'ok', {page='Overview'})
m:progress('load', 'Load', 30, 100, {page='Details'})
m:openWindow('warehouse', {
    title='Warehouse', width=60, height=20,
    tabs={
        'General',
        {title='Supply', layout={row={'Rules', {column={'Overview','Details'}}}}},
    },
})
```

- 页面名引用本客户端已经声明的控件。上例第二个标签左侧为 Rules，右侧从上到下是 Overview 与 Details。单页或单组分区也可以直接写 `layout='Rules'` 或 `layout={row={'Rules','Details'}}`。`layout` 与 `tabs` 二选一，省略时使用 General。
- 每扇窗口最多 12 个标签。每个标签最多 8 个分区、4 层容器。每个 row 或 column 至少有两个子项。分区的最小尺寸为 18 × 5 个界面格，先满足各子项最低需求，再平分剩余空间。切换标签时保存各分区本次会话的滚动位置和子菜单。
- `width` 范围 20 到 84，默认 44。`height` 范围 8 到 34，默认 17。窗口会扩大到所有标签所需的最小尺寸。超出窗口上限的布局会在注册时被拒绝。游戏界面过小时窗口进入 no_space 状态，空间恢复后重新显示。窗口默认在中间错开放置，负数 `x/y` 从右侧或底部锚定。可用 `resource` 绑定已有资源申请。
- 默认按要塞、模组 ID 和窗口键记住位置与尺寸。拖动结束才保存，取消、临时缩小界面、关闭窗口均不会写入。与其他要塞数据一样，正常保存游戏后才能随存档保留。`remember=false` 跳过读取和写入，保留以前的记录。保留在内存中的只有当前会话的临时位置。保存失败时检查 `save_error`。
- `m:focusWindow(key)` 提升本客户端窗口，`m:selectWindowTab(key, 2)` 切换至第二个标签，`m:resetWindow(key)` 恢复已打开窗口的声明尺寸和位置，记忆开启时删除该窗口的记录。`m:closeWindow(key)` 关闭指定窗口。旧版 `m:window` 和 `m:closeWindows()` 仍只管理消息框。
- `anvilweave windows [id]` 或 `aw.windowStatus(id)` 显示窗口顺序、当前标签、尺寸、分区和错误。每扇窗口占用本客户端的 `window.<key>` 绘制键。窗口绘制在常规 AW 图层和 HUD 上方，其他模组直接创建的 DFHack 界面由其自行管理。离开默认要塞界面时不接管输入，地图卸载后清理本次会话的窗口。

## 1.35 主界面控件与自动布局

在要塞启动回调中，用已有客户端 `m` 将管理中心里的控件页显示在主界面。声明 `requires={anvilweave='^1.35.0'}`。如果主界面面板只是可选功能，可先检查 `aw.HUD_API == 1`，旧版本继续使用管理中心。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:slider('limit', 'Limit', 0, 100, {default=20, integer=true, step=5})
m:dropdown('mode', 'Display', {'compact', 'full'})
m:button('reset', 'Reset', function(mod) mod:resetControl('limit') end)
m:showHud('General')
```

已注册控件的作者只需要最后一行。按页面组织独立的长列表时，可传入位置与尺寸上限。

```lua
m:list('stock', 'Stock', rows, function(mod, id) mod:log(tostring(id)) end, {page='Warehouse'})
m:showHud('Warehouse', {title='Stock', x=-2, y=6, width=36, height=13})
```

- `rows` 为 `{id=..., label=..., detail=...}` 组成的数组。选择行时传回原始 ID。只为可见行绘制控件和登记交互区域。点击列表或下拉框进入选项，点左上角返回。滚轮逐行滚动，底部按钮翻页。按钮按键名排序，每行自动排入一到三个按钮。
- `showHud(page, opts)` 默认显示 General 页。重复注册同一页会替换旧布局。复选框、滑条、下拉框和管理中心共用 `controlValue` 和已有回调。滑条拖动期间预览，释放时提交，取消或值已被其他操作改动时丢弃旧输入。进度和状态只读。
- `width` 取 18 到 52，默认 34。`height` 取 5 到 19，默认 13。尺寸以界面格为单位，每一行控件预留两格高度。未指定位置时，AW 从右上方开始摆放，优先避开顶部六行以及其他 AW 面板。传入 `x` 或 `y` 后使用指定位置，另一轴默认右对齐或顶对齐。负坐标从右侧或底部锚定。固定位置之间允许重叠，按 `layer` 排序。自动布局不感知外部叠加层和游戏原生按钮。
- `resource` 选项只检查当前客户端已有的资源申请。每页占用同一客户端的 `hud.<page>` 绘制键，避免与自定义绘制重名。点右上角关闭或调用 `m:hideHud(page)` 只隐藏该页。已注册控件和保存的值保留，资源按原申请方式另行释放。
- 用 `anvilweave hud [id]` 或 `aw.hudStatus(id)` 查看页面、位置、可见行与总行数。状态包括 pending（尚未布局）、active（可绘制）、waiting（等待资源）、no_space（空间不足，下次绘制重试）、failed（绘制失败）。检查叠加层开关和提交帧数可用 `overlay list`、`anvilweave render`。
- 自绘控件在 `f:region` 或 `f:button` 中指定 `scroll=true` 可接收 `kind='scroll'` 事件。向上时 `delta=-1`，向下时为 1，`page=true` 表示翻页。只有指针下方最上层的有效区域可以接收滚动。

## 1.34 按钮、拖拽与输入焦点

需要交互功能时声明 `requires={anvilweave='^1.34.0'}`。可选接入时检查 `aw.INPUT_API == 1`。在要塞启动后用已有客户端 `m` 注册一次。

```lua
local function open() m:window('Stock', 'Ready') end
m:onRender('hud', function(f)
    f:button('open', -2, 3, '库存', open, {
        fallback='Stock', tooltip='查看库存', tooltipFallback='Open stock', keyboard=true,
    })
end)
```

如需快捷键，复用 AW 现有的注册和冲突检测。快捷键已被占用时，按钮仍可使用。玩家可以在管理中心重新绑定。

```lua
m:hotkey('stock', 'Ctrl+Alt+S', function() m:activateInput('hud', 'open') end)
```

图标或自绘控件可以使用独立的矩形区域。拖动示例只在松开时保存新位置，取消后自动回到原位。

```lua
local x, y = 8, 4
local function move(e)
    if e.kind == 'release' then
        x, y = math.max(0, x + e.dx), math.max(0, y + e.dy)
    end
end
m:onRender('handle', function(f)
    x, y = math.min(x, math.max(0, f.width-4)), math.min(y, f.height-1)
    f:text(x, y, 'Move')
    f:region('grip', x, y, 4, 1, move, {drag=true, tooltip='Drag me'})
end)
```

- `button(key,x,y,text,fn,opts)` 绘制文字并按最终显示范围接收输入。支持 `color`、`fallback` 和下述区域选项。`region(key,x,y,w,h,fn,opts)` 只登记界面矩形，作者自行绘制。两者使用界面格坐标，负数从右边或底边锚定。每个区域占一条绘制命令，同层键名不可重复。仅最近一次成功提交的区域有效。
- 重叠时按绘制顺序从上往下查找，只有命中的第一个有效区域处理。区域外点击和未启用的按键交还宿主。点击默认产生 `click`，`right=true` 开启 `right`。悬浮提示用 `tooltip`，最长 128 字符，`tooltipFallback` 为可打印 ASCII。输入回调只接收普通事件表，不要保留绘制帧 `f`。
- `keyboard=true` 时点击取得 AW 键盘焦点，确认键触发 `activate`，退出键释放焦点。点击其他位置也会失焦。`m:blurInput()` 只能释放自己的焦点。`m:activateInput(layer,key)` 可从快捷键触发本客户端已显示的区域，无需键盘焦点。找不到区域、模态窗口、原生文字输入、拖动中、回调重入或执行失败时返回 false。未主动开启键盘操作时不会接管确认键。
- `drag=true` 时左键依次产生 `press`、零到多次 `drag`、`release` 或 `cancel`。按住后移出原区域仍由它接收拖动，右键或退出键取消。拖动事件带起点和相对起点的累计位移 `start_x/start_y/dx/dy`。所有事件带 `kind/key/layer_key/inside/focused`，指针事件带 `x/y`，取消时附 `reason`。焦点切换、界面缩放或指针丢失会中断拖动。图层移除、资源失效、客户端清理和地图卸载后不再调用旧回调，业务逻辑不能依赖最后一次通知来释放资源。
- 用 `anvilweave input [id]` 或 `aw.inputStatus(id)` 查看区域范围、事件数、悬浮、焦点、拖动和错误。出错区域连续显示期间停止响应，其他区域继续工作。用相同键重新注册绘制层可恢复。AW 只能协调通过该叠加层注册的区域。不要覆盖游戏的常用按钮。

## 1.33 共享绘制与窗口管理

声明 `requires={anvilweave='^1.33.0'}`，或把绘制设为可选功能并检查 `aw.RENDER_API == 1`。在要塞启动后，用已有的客户端 `m` 注册一次。

```lua
m:onRender('stock', function(f) f:text(-2, 2, '库存', 14, 'Stock') end)
```

给地图位置加标记时，可用下面的写法。`target` 是模组自己维护的 `{x=..., y=..., z=...}`。需要多个模组商议同一个显示位置时，共用约定的资源名。

```lua
m:claim('hud_stock', 10)
m:onRender('target', function(f)
    f:icon(0, 2, 'star', 14)
    if target then f:mark(target, 'X', 10) end
end, {layer=20, resource='hud_stock'})
```

- 默认要塞界面由 DFHack 的 `anvilweave-render.layers` 统一绘制。可通过 `overlay list` 检查开关。图层按 `layer` 从小到大绘制，默认 0，同层按模组 ID、键名排序。只协调通过 AW 注册的图层。工具栏、菜单和外部叠加层仍可能遮挡内容。
- `f.width` 和 `f.height` 是界面可用格数。文字和图标从左上角 (0,0) 定位，-1 对齐右边或底边，随窗口重算。颜色为 0 到 15，默认 15。单行 UTF-8 优先使用原生文字，其次使用两行高的共享字形，最后显示可打印 ASCII 备用文字，默认 `?`。图标可选 `star`、`heart`、`warning`、`info`、`check`。
- `m:viewport()` 返回本次界面快照，包含尺寸、偏移、图形模式与可选的 `map`，无法读取窗口时返回 nil。`m:mapToScreen(pos)` 和 `m:screenToMap(x,y)` 使用**地图视口里的格子**，与界面格子独立。回调中优先使用同名的 `f` 方法。不可见、越界或楼层不同返回 nil。`f:mark(pos, char, color)` 成功入队返回 true，图形模式优先使用光标图案，文字模式用单个 ASCII 字符，默认 X。
- `resource` 只检查已有的 `claim` 或 `claimMany`，失去资源后跳过回调并丢弃尚未提交的绘制。用 `m:offRender(key)` 注销图层，资源按原申请方式自行释放。`m:closeWindows()` 关闭本客户端通过 `m:window` 打开的消息框并返回数量。`m:clear()` 和地图卸载会清理两者。
- 每层每帧最多 128 条命令，文字及其备用文本取较长者，单条最多 256 个字符，全层合计 2048，标记计 1。仅在回调内使用 `f`，耗时查询应提前完成。回调报错时本层命令全部丢弃，已提交给宿主的绘制无法撤回。
- 用 `anvilweave render [id]` 或 `aw.renderStatus(id)` 检查图层、提交帧数、备用文字次数与错误。active 表示满足绘制条件，waiting 表示等待资源，failed 表示该层已停用。修复后用相同键重新注册。关闭叠加层时不会增加帧数。

## 1.32 延迟任务中的对象引用

需要稍后再读取同一个单位、物品、建筑或任务时，检查 `aw.OBJECT_API == 1` 或声明 `requires={anvilweave='^1.32.0'}`。下面的代码运行在本次要塞会话中，`m` 是当前模组的客户端，`id` 是当前有效的物品编号。

```lua
local ref, why = m:objectRef('item', id)
if not ref then return end
m:after('stack_check', 60, 'ticks', function()
    local item, reason = m:resolveRef(ref)
    if item then m:log(('Stack size %d'):format(item.stack)) end
end)
```

`m:objectRef(kind, id)` 接受 `unit`、`item`、`building` 或 `job` 以及非负整数 ID。请在对象首次确认有效时创建引用，跨回调只保留引用。引用属于创建它的客户端，只保存在 Lua 内存中。清理客户端、停用模组或离开当前地图会使引用失效。切换存档后先取得新的客户端。旧客户端仍会拒绝调用。不要把引用存进配置、存档或跨模组消息。

`m:resolveRef(ref)` 重新读取当前对象并核对身份。成功时返回独立的数据表。单位包含 `id`、`histfig_id`、`race`、`name`、`active`、`alive`、`tick` 和可选的 `pos`、`job_id`。物品、建筑和任务分别使用 `itemInfo`、`buildingInfo`、`jobInfo` 的数据结构。任务引用会遍历在场任务，在当前刻重新计算状态，观察时长从本次读取开始。批量列表仍建议使用 `m:jobs()`。

| 未取得对象时的返回值 | 处理方式 |
| --- | --- |
| `nil, 'missing'` | 对象已不在当前列表或已被移除。旧引用作废 |
| `nil, 'replaced'` | 身份不匹配。旧引用作废 |
| `nil, 'invalid_ref'` | 引用已经失效或来自其他客户端 |
| `nil, 'unavailable'` | 宿主暂时无法核对或读取，可稍后重试 |

引用不会让对象保持存活。AW 结合本局实例标识与对象特征检查身份。如果两次查询之间对象被替换，且编号、实例标识和被检查的特征全部复用，AW 无法识别该变化。首次使用过时的数字 ID 创建引用时也无法追溯过去的对象。原有返回游戏对象的接口保持兼容，请只在当前回调中使用这些原生对象。

## 1.31 宿主适配

AW 1.31.0 沿用 API 1 和旧存档格式。居民查询、地图读取、计时器、站点存储、插件清单和原生事件接入由 AW 统一适配。依赖原有公开接口的模组可以保留原文件和版本范围。请继续通过 `reqscript('anvilweave')` 使用公开接口。内部宿主模块随游戏和 DFHack 调整，不作为扩展接口。

`m:get` 读出的记录与存储隔离，修改后使用 `m:set` 显式保存。重复计时器无法再次调度时，AW 会清理任务并记录失败。模组仍应在每次载入时登记本局所需的监听和定时器。

版本检查仍按已验证的宿主组合进行。直接读取游戏对象、使用 GUI 或调用原生插件的代码需要单独验证。此版本的要塞运行时仍需 DFHack。

## 1.30.1 故障恢复与资源交接

`anvilweave doctor` 只检查已登记的模组。若模组在初始化前决定退出，可以在同一入口先上报原因。AW 会阻止该模组和强依赖项启动，保留可选依赖的降级路径。修复后从同一来源重新提交正常声明即可。原因只允许单行、非空、最多 512 字节，声明中只填版本和原因。

```lua
if not host_supported then
    if aw.AVAILABILITY_API == 1 then
        aw.register('my_mod', {version='1.0.0', unavailable='Unsupported host build'})
    end
    return
end
```

在 `aw.HANDOFF_API == 1` 时，`claim` 和 `claimMany` 的第三个参数可传回调表。下面的三个函数由模组作者提供。使用新接口的模组可以声明 `requires={anvilweave='^1.30.1'}`。

```lua
local held, owner, err = m:claimMany({'pose', 'layer'}, 20, {
    prepare = can_detach, release = detach, rollback = restore,
})
```

每个回调收到资源、拟接手方和原因，参数格式与原来的 `onLost` 相同。抢占时，AW 先运行所有可选的只读 `prepare`，再依次运行 `release`，原因为 `preempted`。返回 `false, reason` 或抛错可以拒绝交接。如果已经进入释放阶段，AW 会按相反顺序调用本轮已尝试释放的持有者的 `rollback`，包括报错方，原因为 `aborted`。恢复函数应允许重复调用，能处理只完成了一部分的释放。恢复失败会记录错误，其他恢复继续。显式释放和清理直接调用 `release`，无法否决。回调中只能查询所有权。旧函数形式照常工作，其外部副作用仍需作者自行恢复。

属性恢复记录损坏时，AW 保留原始数据并报告错误。无法安排必要的到期检查时，新的属性修改会失败。若已有记录的后续检查中断，AW 会提示并在暂停、继续或下次读档时重试。

## 1.30 可选原生组件

标准包只含脚本和资源。Windows x64 组件包包含同一套 AW、两个经过验证的原生渲染器和一个短音效组件，两个安装包选一个即可。安装或更换组件包后请完整退出并重启游戏。工坊订阅已包含上述组件。原生单位渲染需要 SDL 2D 和 smooth-movement。在 DF 53.17 搭配 DFHack 53.17-r1 或 r2，以及 DF 53.18 搭配 DFHack 53.18-r1 的环境中，已联测 Dwarf Actions 0.8.3 与 Dwarf Walking 0.2.16。AW 只接受本版本清单内明确指定且校验通过的组件，不复制文件到 DFHack。

`aw.COMPONENT_API==1` 时，`aw.components()['unit-renderer-v1'].state` 报告文件状态。校验通过后，`abi.actions` 与 `abi.walking` 分别提供渲染器的接口版本。使用前还需核对所需接口版本。状态可用值为 `verified`、`absent`、`disabled`、`incomplete`、`invalid`、`unreadable`。标准包覆盖安装后，残留的组件会显示为 `disabled`。缺失或错误的组件标记也会关闭这些文件。建议关掉游戏、移走旧目录后完整安装一种版本。检查结果在当前脚本环境内缓存。哈希只能用于核对内容，请从可信来源安装整个包。可在 `anvilweave ui compat` 查看组件缺失或损坏的提示。脚本应先查询 `aw.probe{profile='unit-renderer-v1'}.ok` 并核对所需的插件和功能。组件通过检查不代表插件已启动，也不保证适配任意 DLL。

## 1.30 由 AW 维护 DFHack 兼容性

只使用 AW 公开 Lua 接口的作者，可以把支持的 DFHack 版本交给前置库维护。安装 SDK 后执行 `./aw.ps1 new fortress_pulse portable`，或者在原有 `aw.register` 声明里设置以下两个字段。已有其他依赖时保留它们。

```lua
requires={anvilweave='^1.30.0'},
compatibility=aw.HOST_API==1 and {profile='fortress-lua'} or nil,
```

旧 AW 通过最低版本要求阻止启动。新 AW 在标题界面对照已验证的系统、游戏构建和 DFHack 完整版本，条件不符时阻止托管启动与依赖方。自行启动的脚本应先检查 `aw.check(id)`。AW 不会拦截自行执行的脚本。检查独立条件用 `aw.probe{profile='fortress-lua'}.ok`。额外指定的 `df`、`dfhack` 和原生插件条件必须同时满足。

| 接口 | 范围 |
| --- | --- |
| `aw.hostProfiles()` | 返回按名称索引的副本，每个名称对应一组 `{platform,df,releases}`。修改副本不会改变运行中的清单。 |
| `aw.isFortressLoaded()` | 判断当前是否在已载入的要塞地图。 |
| `aw.mapSize()` | 读取地图格数 `{x,y,z}`，失败返回 `nil, reason`。 |
| `aw.smoothMovement()` | 显式读取平滑移动状态 `{enabled,flip,zlevel}`。命令失败、输出不完整或版本未验证时返回 `nil, reason`。不会修改配置。 |

`fortress-lua` 和 `smooth-movement` 分开验证。两项均已在 Windows 上验证 DF 53.17 配 DFHack 53.17-r1 或 r2，以及 DF 53.18 配 DFHack 53.18-r1。前者适合仅通过 AW 操作游戏的模组。后者限定平滑移动命令的版本范围，使用时应另查插件是否已加载，例如 `features={motion={profile='smooth-movement',plugins={['smooth-movement']={}}}}`。可选功能通过 `m:canUse('motion')` 或 `m:withFeature` 选择备用逻辑。两份清单都不批准加载任何 DLL。

运行 `anvilweave ui compat` 查看当前清单。运行 `anvilweave compat * 53.17-r1` 比较同一平台、同一 DF 构建下的版本匹配变化。比较使用当前 AW 的清单，无法还原旧 AW 的实现和当时的插件状态。DFHack 更新后请重启。尚未验证的版本不会自动放行。

## 1.29 模组生命周期与自动恢复

需要在进入要塞时启动监听、离开时释放资源的模组，可以在 `aw.register` 中声明 `lifecycle`。没有这个字段的模组继续使用自己的启动方式。运行 `anvilweave lifecycle` 或 `anvilweave ui lifecycle` 查看托管状态，按 Ctrl+R 刷新。标题界面可查看登记，载入要塞后可以停止和重启。

```lua
--@ module=true
local aw = reqscript('anvilweave')
local function start(m, ctx)
    local count = 0
    m:on('map.paused', 'count', function()
        count = count + 1
        m:watch('pauses', count)
    end)
    m:watch('pauses', count)
end
aw.register('pause_counter', {
    version='0.1.0', requires={anvilweave='^1.29.0'},
    lifecycle=aw.LIFECYCLE_API==1 and {start=start} or nil,
})
```

将声明放在 `if dfhack_flags.module then return end` 之前，以便 DFHack 扫描脚本时登记。已载入要塞时首次登记会立即启动。相同来源、ID、版本和托管依赖的重复登记不会重复启动。修改回调后可手动重启以应用新函数。示例使用本次启动独有的局部变量，重启后从零计数。需要延续的值请使用存档接口。

### 启停与依赖顺序

- `start(m, ctx)` 接收新客户端。`ctx` 包含 `id`、本次地图会话编号 `session`、启动序号 `attempt` 和原因 `reason`。正常返回表示成功。返回 `false, reason` 或抛出异常表示失败。
- 可选的 `stop(ctx)` 在退出、替换、重启、依赖失效以及启动中途失败时调用一次，适合释放作者自行管理的外部资源。它也可能在地图已经不可用时执行，请勿访问旧地图和单位。停止回调出错仍会继续清理。两个回调内都不能改动注册表、停止或重启托管模组。
- AW 按 `requires` 的依赖顺序启动，停止时先停使用方。依赖恢复后，等待中的托管模组自动启动。`optional` 不阻止启动。`aw.check(id)` 保留原有的声明检查语义。若托管实例未运行，请用 `aw.lifecycle(id)` 查看原因。
- 清理包括 AW 计时器、事件监听、服务、资源申请、面板和监视值。旧客户端随之失效。存档数据、已生效的属性修饰和回调已经造成的世界变化不会被回滚。切换要塞后重新创建客户端和重试计数。旧地图的延迟任务即使被调用也不能恢复旧实例。

### 可选的失败恢复

仅在重复初始化安全时使用 `lifecycle={start=start,stop=stop,retries=2,delay_ticks=120,recover=true}`。默认不重试。

| 参数 | 行为 |
| --- | --- |
| `retries` | 允许 0 到 5 次自动重试，默认 0。一次会话内的启动和运行时恢复共用次数。成功后不会重置上限，避免反复崩溃和启动。 |
| `delay_ticks` | 默认为 120，范围 1 到 403200 个游戏刻。暂停时不推进。 |
| `recover` | 默认关闭。开启后，AW 负责执行且出错即停止的回调失败时，下一帧先清理整组实例，再按剩余次数重启。多个同时发生的错误合并处理。发生错误的事件不会重放。设为 `true` 且 `retries=0` 会在清理后等待手动重启。 |

自动恢复不覆盖作者自行创建的 DFHack 定时器、外部原生插件或进程崩溃。对于会扣除物资、生成物品或修改存档的操作，请在函数内部自行保证重复执行安全。计时器与地图事件详见 [DFHack Lua API](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html)。

| 命令 | Lua 接口 | 效果 |
| --- | --- | --- |
| `anvilweave lifecycle [id]` | `aw.lifecycle(id)` | 只读快照。省略 ID 查看全部托管声明，`mods` 按依赖顺序列出状态、启动次数、已计划的重试次数和最近错误。 |
| `anvilweave lifecycle <id> stop` | `aw.stop(id)` | 停止该实例并取消等待中的重试，直到手动重启或下次读档。托管模组执行 `m:clear()` 或 `anvilweave clear <id>` 有相同效果。 |
| `anvilweave lifecycle <id> restart` | `aw.restart(id)` | 重置重试次数并尝试重新启动。仍受依赖和版本检查约束。 |

停止和重启返回当前状态行。`waiting` 等待载入，`blocked` 等待依赖，`running` 正在运行，`retrying` 等待重试，`failed` 需要排查，`stopped` 表示手动停止。查看 `reason`、`dependency`、`last_error` 和 `stop_error` 定位问题。`pending` 表示正在等待安全清理时机。`doctor` 和 `diagnostics` 也会列出异常。

## 1.28 兼容性与功能降级

更新后先运行 `anvilweave compat`，或打开 `anvilweave ui compat`，按 Ctrl+R 刷新。标题界面和要塞均可检查。`ready` 表示当前声明全部满足，`degraded` 表示只有部分功能不可用，`blocked` 表示注册或必需依赖检查失败，`undeclared` 表示模组未声明 `compatibility`。检查范围限于已向 AW 注册的模组。自行在注册前退出的脚本不会出现在报告里。

运行 `anvilweave compat * 53.17-r1` 检查所有模组，或用模组 ID 替换 `*`。末尾版本是你指定的升级前版本。AW 用当前声明对照两个版本，列出匹配结果发生变化的 DFHack 条件，包括 `plugin_checks` 和功能声明里的插件精确版本。AW 没有旧环境的插件和函数清单，无法据此还原旧环境的运行状态。当前版本未知时跳过对比。

### 给一个功能加备用路径

```lua
local aw = reqscript('anvilweave')
aw.register('map_reader', {
    version='0.1.0', requires={anvilweave='^1.28.0'},
    compatibility=aw.COMPAT_API==1 and {
        features={
            dimensions={dfhack='>=53.17-r1 <53.18-r1', lua={'dfhack.maps.getTileSize'}},
            production={plugins={eventful={}}},
        },
    } or nil,
})
if dfhack_flags.module then return end
local m = aw.mod('map_reader', 1) -- 在已载入的要塞运行
m:withFeature('dimensions', function(client)
    local x, y, z = dfhack.maps.getTileSize()
    client:log(('Map size %d x %d x %d'):format(x, y, z))
end, function(client, missing)
    client:log(missing)
end)
```

把注册代码放在带有 `--@ module=true` 标记的脚本中。`aw.COMPAT_API==1` 使旧核心只看到最低依赖要求。示例中的版本范围仅供演示，请按实际支持情况调整。只依赖某个函数时，可以只声明 `lua`。

- `m:canUse('production')` 返回布尔值及不可用原因。未声明的功能返回 `false`。可在注册生产监听前检查。
- `m:withFeature(key, primary, fallback)` 每次调用时检查条件，只调用 `primary(m)` 或 `fallback(m, reason)`，原样返回选中回调的结果。省略备用回调且条件失败时返回 `nil, reason`。回调内部错误直接抛出，避免重复执行有副作用的操作。已启动的计时器或监听需要作者自行停止。
- `aw.probe{df='53.17', lua={'dfhack.maps.getTileSize'}}` 可在不注册模组时单独检查。返回 `ok`、`host`、`checks` 和首个失败的 `reason`。`host.df` 是简化版本，`host.df_raw` 保留原始标签，`host.dfhack` 是 DFHack 版本。版本来源见 [DFHack Lua API](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#core)。
- `aw.compatibility(id, previous_dfhack)` 的两个参数均可省略。`mods` 的每项含 `id`、`version`、`ok`、`status`、`checks` 和 `features`。每项功能含 `key`、`ok`、`checks` 和可选的 `reason`。`changes` 只列匹配变化，`before` 与 `after` 是布尔值。`unavailable` 只统计降级模组中不可用的功能。

### 声明规则

| 位置 | 效果 |
| --- | --- |
| `compatibility.df` 和 `compatibility.dfhack` | 整个模组必需。版本不符或未知时，`aw.check` 拒绝该模组和依赖它的模组。可选依赖仍按原有规则处理。 |
| `compatibility.features[key]` 或 `aw.probe` | 可组合 `df`、`dfhack`、`lua`、`plugins`，同组条件须全部满足。功能不可用时 `doctor` 和诊断中心给出警告，其他功能仍可运行。 |
| `lua` | 函数路径数组，必须从 `dfhack.` 开始。只读表中直接存在的函数，跳过元方法。不会执行目标函数，也不验证签名或当前地图状态。 |
| `plugins` | 如 `{eventful={dfhack='53.17-r2'}}`。默认要求已加载，按需设 `enabled=true` 要求已启用。插件的 `dfhack` 只接受精确版本。只读 `plug` 列表，不加载、启用或安装插件，也无法证明二进制兼容。 |

版本条件支持精确值和 `=`、`<`、`<=`、`>`、`>=`。用空格连接多个条件，全部满足才通过。DF 使用 `53.17` 形式，DFHack 稳定版使用 `53.17-r2` 形式，数字按数值排序。带预发布或构建后缀的 DFHack 版本只做精确匹配。无限制时省略该字段。包含插件检查时，一次完整报告共用一份插件列表，请避免逐帧查询。

## 1.27 农业与植物

在要塞中运行 `anvilweave ui farms` 查看农田、季度计划、施肥、作物和野生植物监听。Ctrl+R 刷新。`anvilweave farms` 输出同一份报告，后接农田建筑 ID 可只查一块。单独查询和打开页面不会开始监听。可安装示例后运行 `anvilweave-demo farms start`，结束时执行 `anvilweave-demo farms stop`。

声明 `requires={anvilweave='^1.27.0'}` 或在可选接入时检查 `aw.AGRICULTURE_API == 1`。以下片段使用当前读档的模组客户端 `m`。

### 在田作物和收获

```lua
local ripe = m:crops{stage='mature', species='MUSHROOM_HELMET_PLUMP'}
m:onFarm('crop.harvested', 'food', function(e) m:log(e.species..'  #'..e.plot_id) end)
```

| 调用 | 返回 |
| --- | --- |
| `m:farms()` | 按建筑 ID 排序的全部农田快照 |
| `m:farm(id)` | 单块农田，建筑缺失或类型不符时返回 `nil` |
| `m:crops(filter)` | 在田作物列表，可省略筛选表。支持 `plot_id`、`id`、`seed_id`、`species` 与 `stage`，同时满足全部条件 |
| `aw.agriculture()` | `season`、`farms`、`total`、`mature`、`tick`、农田采样状态 `observing`、`interval`、`scans` 和区域植物监听 `watches` |

农田有 `id`、`pos`、`complete`、`fertilization`、`max_fertilization`、`plan`、`selected`、`crops`、`counts` 和 `mature`。`plan.spring`、`summer`、`autumn`、`winter` 对应四季的物种 raw ID，未选时为空。`selected` 是当前季节的计划。`counts` 按实际在田物种统计。库存种子和还在送往农田的种子不计入。同一格可关联多个物品，作物数量、占用格数与最终产量可能不同。

作物包含当前物品 `id`、`plot_id`、`species`、`pos`、`form`（`seed` 或 `plant`）、`stage`（`sown`、`growing` 或 `mature`）、`counter`、`duration` 和 0 到 1 的 `progress`。生长计数与物种周期沿用 [DFHack growcrops 的口径](https://github.com/DFHack/scripts/blob/53.17-r1/growcrops.lua#L26-L50)。成熟后游戏可能用新的植物物品替换种子。AW 在监听中按农田、位置和物种核对替换，唯一匹配时保留原 `seed_id`。启动前已经成熟、同格有多个可能来源或没有建立观察基线时，原种子 ID 可能为空。

`m:onFarm(event, key, [filter,] fn)` 接受与作物查询相同的筛选条件。`farm.changed` 只接受 `plot_id`。也可用 `m:on(event, key, fn)` 接收全部同名事件，用 `m:off(event, key)` 解除。回调包含 `event`、`tick`、`id`、`plot_id`、可用的 `species`、`seed_id` 和独立的 `previous`、`current` 快照。筛选优先匹配当前快照，移除时匹配之前的快照。

| 事件 | 观察结果 |
| --- | --- |
| `crop.sown` | 新观察到已种进农田的种子 |
| `crop.growth` | 生长计数增加，包含进入成熟期的最后一次增长 |
| `crop.mature` | 首次进入成熟期或新发现成熟植物 |
| `crop.harvested` | 成熟作物离开农田，且收到相应坐标和时间范围内的收获完成通知，提供 `job_id`、`finished_tick` |
| `crop.removed` | 在田物品消失，包含已确认收获的情况。已关联的种子转化不重复计入 |
| `farm.changed` | 新增或移除农田，建成状态、施肥、种植计划或当前选种发生变化 |

首个农田监听建立静默基线，之后每 25 个游戏刻共享一次采样。移除多等待一次采样以接收迟到的完成通知。同一格多株成熟作物同时消失时不猜测收获对应的 ID。只统计收获时请单独监听 `crop.harvested`。新种下又很快被移除的作物可能落在采样间隔内。

### 物种和种植条件

```lua
local site = m:plantingInfo(m:mapFocus(), 'MUSHROOM_HELMET_PLUMP')
if site and site.candidate then m:log(site.plant.name) end
```

`m:plantSpecies(raw_id)` 查询物种，未知 ID 返回 `nil`。包含 `species`、`name`、`tree`、`seed`、`duration`、`seasons`、`season`、`underground_min`、`underground_max`。`season_ok` 表示可用种子、非树木、当前季节允许种植。`window_ok` 还检查生长周期跨越的每一季，计算方式参考 [DFHack autofarm 的种植窗口](https://github.com/DFHack/dfhack/blob/53.17-r1/plugins/autofarm.cpp#L130-L146)。

`m:plantingInfo(pos, raw_id)` 需要有效物种。未探索或未分配格返回 `nil`。结果提供 `tile`、`plant`、`soil`、`mud`、`depth_ok`、`candidate`。泥层按目标格的实际覆盖量判断。候选地块要求生长窗口合适、地表或地下环境匹配、地面形状合适、有土或泥且没有积液。该筛选不检查具体生态区、洞穴层深度、工人路径、种子库存或建筑占用，最终能否种植由游戏决定。

### 野生植物和树木

```lua
local grove = m:areaAround(m:mapFocus(), 8)
m:watchPlants('forest', grove, function(e) m:log(e.species) end, {kind='tree', changes={'felled'}})
```

`m:plantAt(pos)` 查询扎根在可见格的植物，未找到时返回 `nil`。`m:plants(area, filter)` 同步查询最多 256 格，支持 `species`、`kind='tree'` 或 `kind='shrub'`。只统计根部坐标，树枝不会重复计数。快照包括 `species`、`name`、`kind`、`stage`（`sapling`、`tree`、`shrub` 或 `dead`）、`height`、`dead`、原生 `counter`、`pos` 与 `tick`。野生植物不提供作物成熟百分比。

`m:watchPlants(key, area, fn, opts)` 使用与地图相同的单格或含两端范围，单个范围至多 65,536 格。`opts` 可省略，支持上述物种筛选和 `changes` 数组。回调 `e.event` 为 `plant.change`，`e.changes` 表示本次所有匹配变化，可同时命中多项。`e.previous`、`e.current`、`e.species`、`e.pos` 和 `e.tick` 可用于核实。

- `appeared`、`removed` 表示原本可见的根部出现或消失。由隐藏变成可见时先建立基线。
- `matured` 表示幼树长成，`grown` 表示树体高度增加。生长计数单独增加不会触发通知。
- `died` 表示观察到死亡标记。`felled` 要求成树消失且在观察期间收到根部坐标相同的伐木完成通知，此时还有 `job_id`。仅保留最近 512 条伐木通知。

`m:plantStatus(key)` 提供 `ready`、`area`、`total`、`index`、`passes`、`finished`、`counts`、`events`、`last`。`counts` 为整个范围最近完整一轮的树木、幼树、灌木、死亡植株、隐藏格、未分配格和分物种数量。筛选条件只影响事件。用 `m:unwatchPlants(key)` 或 `m:off('plant.change', key)` 解除。

相同范围的植物监听共享进度，并与地形监听共用每 5 刻最多 64 格的分段扫描预算。越大的范围重访间隔越长。每个订阅者独立建立基线，首次读取不补发历史，短时变化可能遗漏。AW 只读取游戏数据，卸载地图时清理观察状态。

## 1.26 地图与环境

在要塞中运行 `anvilweave terrain`，查看地图光标所在格。没有光标时取视野中心。也可以运行 `anvilweave terrain 104 47 69` 指定游戏内部的 x、y、z 坐标。`anvilweave ui terrain` 打开 Terrain 页，可用 Ctrl+R 刷新选中格、监听范围、扫描进度、温度范围和最近变化。单独查询或打开页面不会启动监听。

模组可声明 `requires={anvilweave='^1.26.0'}`，可选接入时检查 `aw.TERRAIN_API == 1`。以下示例使用本次读档的客户端 `m`。

### 查看单格或小范围

```lua
local t = m:tile(m:mapFocus())
if t and t.visible then m:log(('%s  %s %d/7'):format(t.material, t.liquid, t.depth)) end
```

| 调用 | 返回 |
| --- | --- |
| `m:mapFocus()` | 光标或视野中心的 `{x=...,y=...,z=...}` 坐标 |
| `m:tile(pos)` | 单格快照。地图内未分配区块返回 `nil`，越界坐标报错 |
| `m:areaAround(pos, radius, z_range)` | 以坐标为中心的方形区域，裁剪到地图边界。省略 `z_range` 只取本层，填 1 则包括上下相邻层 |
| `m:tiles(area, filter)` | 同步读取最多 256 格，跳过未分配区块。列表按 z、y、x 升序排列，x 变化最快。筛选表可省略 |
| `m:areaStatus(key)` | 本模组该监听的进度和最近完整一轮统计。没有监听时返回 `nil` |
| `aw.terrainStatus(pos)` | 全局快照含 `size`、`tick`、`areas`、`watches`、`slices`、`interval`、`budget`。传入可选位置时还查询 `tile` |

位置接受 Lua 坐标表或 DF 的 `df.coord`。范围接受单格位置或包含两端的 `{x1=10,y1=20,z1=3,x2=15,y2=25,z2=3}`。每个起点坐标须小于或等于对应终点。地图格坐标从 0 开始。可通过 [DFHack Maps 接口](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#maps-module)核对地图尺寸与区块坐标。

未探索格仅有 `pos` 和 `visible=false`。可见格另有 `tiletype`、`shape`、`material`、`special`、`dig`、`liquid`、`depth`、`temperature`、`light`、`outside`、`subterranean`。`material` 是 `STONE`、`SOIL` 等地形材质类别，无法由它确定岩石品种。`temperature` 读取游戏的 `temperature_1` 原始数值。`light`、`outside` 和 `subterranean` 分别表示游戏记录的光照、室外与地下标记，可独立查询。液体类型取 `dry`、`water` 或 `magma`，深度为 0 到 7。

`m:tiles` 按所有给定条件匹配，支持 `visible`、`tiletype`、`shape`、`material`、`dig`、`liquid`、`light`、`outside`、`subterranean`。枚举名区分大小写。以下两行找出附近的露天水格。

```lua
local water = m:tiles(m:areaAround(m:mapFocus(), 5), {liquid='water', outside=true})
m:log(('Outdoor water tiles: %d'):format(#water))
```

### 监听地形、挖掘和环境变化

```lua
local gate = m:areaAround(m:mapFocus(), 4)
m:watchArea('gate', gate, function(e) m:log(e.crossings.flood) end, {changes={'flood'}, water_at=4})
```

`m:watchArea(key, area, fn, opts)` 在登记时固定范围，同一客户端重复使用同一个键会替换监听。`opts` 可省略。移除用 `m:unwatchArea(key)` 或 `m:off('tile.change', key)`。`m:isListening('tile.change', key)` 查询是否仍在监听。

回调获得独立的 `e.previous` 和 `e.current` 快照，以及 `e.pos`、`e.tick`、`e.event='tile.change'`、`e.changes` 和 `e.crossings`。`opts.changes` 是非空数组，匹配其中任一变化即触发。省略时接收全部变化。某格的一次采样可能同时命中多项，合并为一次回调。用 `if e.changes.liquid then ... end` 检查具体变化。

| 变化名 | 触发依据 |
| --- | --- |
| `terrain`、`dig` | 地形类型变化、挖掘指令变化。开凿中间阶段也可以改变地形类型 |
| `excavated` | 根据上次采样的挖掘指令或石墙开凿阶段与后续形状变化推断开挖完成。单独撤销指令不会触发 |
| `liquid`、`temperature` | 液体种类或深度变化、温度数值变化 |
| `light`、`outside`、`subterranean` | 相应标记改变 |
| `visibility` | 显露或重新隐藏。此次只报告可见性，避免把首次发现的水体误记成突然涨水 |
| `flood` | 水深达到 `water_at` 或回落到阈值以下。默认 4，允许 1 至 7 |
| `magma` | 出现岩浆或岩浆消退 |
| `heat` | 温度达到 `heat_at` 或回落。需指定 0 至 65,535 的整数阈值，使用游戏温度单位 |

`e.crossings.flood`、`e.crossings.magma`、`e.crossings.heat` 分别返回 `rise`（进入条件）、`fall`（离开条件）或 `nil`（未越线）。阈值按格计算。要记录当前已经积水的格子，请主动查询初始状态。

### 分段扫描和性能

单个监听最多覆盖 65,536 格。每个格子的首次采样建立基线，之后才报告变化。晚加入的模组也会先采样一遍。完全相同的范围共享扫描进度，相交范围在同一游戏刻共享格子读取。每 5 个游戏刻轮流采样，总计最多 64 格。每批最多 8 格，批间检查 3 毫秒的软预算。模组回调另计。区域越大，重访同一格的间隔越长，两次采样之间的短暂变化可能遗漏。

`m:areaStatus(key)` 的 `ready` 表示此监听已读过全部格子。`passes`、`index`、`total` 是共享范围的完整轮次、本轮进度与总格数。`finished` 是上一轮完成刻，`counts` 在首轮完成后提供可见、隐藏、缺块、液体、挖掘指令、环境标记计数与可见格温度范围。统计覆盖整轮的采样时间。`events` 和 `last` 是本监听的匹配次数和最近变化。最后一个监听解除时停止计时器，换档清空全部状态。AW 只读取地图。

## 1.25 任务与物流

进入要塞后执行 `anvilweave ui jobs`，在 Jobs 页用 Ctrl+R 刷新。`anvilweave jobs` 输出概览、疑似冲突、最近的结束记录和当前任务。附加数字 ID 可只查一个任务。只打开界面时不会启动持续采样。想直接试用历史和预警，可安装示例并运行 `anvilweave-demo jobs start`，结束时执行 `anvilweave-demo jobs stop`。

模组依赖可写 `requires={anvilweave='^1.25.0'}`。可选接入时检查 `aw.JOB_API == 1`。以下示例使用当前读档的模组客户端 `m`。

```lua
m:onJob('haul.delivered', 'arrival', function(e) m:log(table.concat(e.delivered_ids, ', ')) end)
m:onJob('job.stalled', 'wait', {state='waiting', after=1200}, function(e) m:log(e.id) end)
```

### 按人、物和建筑查询

| 调用 | 返回 |
| --- | --- |
| `m:jobInfo(id)` | 当前任务快照。任务已经结束时返回 `nil` |
| `m:jobs{worker_id=3530}` | 指定工人关联的当前任务，按任务 ID 升序 |
| `m:hauls{building_id=579, item_id=31543}` | 同时关联该建筑与该物品的搬运任务 |
| `m:jobHistory{outcome='completed', limit=5}` | 最近五条完成记录。用 `row.previous.id` 取得任务 ID |
| `m:jobIssues(1200)` | 使用指定停滞阈值的诊断列表。省略参数时取 1,200 刻 |
| `aw.jobStatus()` | 本刻的 `jobs`、状态计数 `counts`、搬运任务数 `hauls`、`issues`、`recent`，以及 `tick`、`observing`、`scans`、`interval` |

`jobs`、`hauls`、`jobHistory` 均允许省略筛选表。筛选项按交集匹配，支持 `id`、`worker_id`、`item_id`、`building_id`、`job`（DF 任务枚举名，如 `ConstructBed`）、`state`、`reaction` 和布尔值 `hauling`。`item_id` 匹配全部物品引用，包含辅助工具。`building_id` 指任务所属建筑。只有列表接受正整数 `limit`，只有历史接受 `outcome`。历史按最后观测到的任务字段筛选，最新的记录排在前面。

每个快照有 `id`、`job`、`state`、`tick`、`first_tick`、`timer`、`unchanged_ticks`、`item_ids`、`inputs`、`hauling`、`suspended`、`repeating`、`item_lost`、`started` 和 `picked_up`。有数据时还提供 `worker_id`、`worker_pos`、`building_id`、`pos`、`reaction`、`haul`。状态取 `waiting`、`assigned`、`working`、`hauling` 或 `suspended`。`started` 和 `picked_up` 记录本次分配中已经看到的开工与取货，即使动作栏短暂清空也会保留。

### 监听任务变化

`m:onJob(event, key, [filter,] fn)` 支持上述通用筛选项。可直接以 `m:on(event, key, fn)` 监听全部同名事件。用 `m:off(event, key)` 解除。回调得到独立的 Lua 表，包含 `event`、`tick`、`id`、`job`、可用的 `worker_id` 和 `building_id`，以及变化前后的 `previous` 和 `current`。首次发现时没有前态，结束时没有后态。筛选优先匹配后态，结束时使用前态。

| 事件 | 触发条件 |
| --- | --- |
| `job.created`、`job.waiting` | 发现新任务、进入等待分配状态 |
| `job.assigned`、`job.started` | 分配或更换工人、观察到执行动作或搬运。赶路期间可以只有分配事件 |
| `job.suspended`、`job.resumed` | 观察到暂停标记设置或解除 |
| `job.stalled` | 连续未见进展达到 `after`，每段停滞只发一次。默认 1,200 刻，最少 10 刻 |
| `haul.started`、`haul.delivered` | 观察到工人或手推车运载货物、结束时核实货物已抵达 |
| `job.finished`、`job.cancelled` | 收到完成信号或核实交付、证据支持推测取消 |
| `job.ended` | 每轮结束的汇总，包含无法判断的结果。做总量统计时只监听这一项 |

同一次分配中，动作短暂中断再继续只计一次开工。换人、解除暂停或重复订单进入下一轮后可再开工。保留旧的 `job.completed` 回调及其参数。新接口把分配和执行分开，并处理进食、饮水等结束时计时器仍为正的情况。实现参考 DFHack 53.17-r1 的[工人分配检测](https://github.com/DFHack/dfhack/blob/53.17-r1/library/modules/EventManager.cpp#L489-L519)和[完成检测](https://github.com/DFHack/dfhack/blob/53.17-r1/library/modules/EventManager.cpp#L678-L724)。

### 读懂结束原因与搬运路线

结束事件和历史记录都有 `outcome`、`reason`、`inferred`。重复订单可能用同一个 ID 完成多轮。任务消失时，AW 先核对货物，再留一个采样周期等待迟到的完成通知。

| `outcome` | `reason` | 依据 |
| --- | --- | --- |
| `completed` | `native` | 收到 DFHack 完成通知，`finished_tick` 为通知所在刻 |
| `completed` | `destination` | 观察到货物曾离开目标位置或处于运送中，结束时核实全部抵达 |
| `cancelled` | `item_lost`、`removed_suspended` | 最后快照标记物品丢失，或暂停且无人认领的任务被移除而所属建筑仍存在。两种情况都标记 `inferred=true` |
| `unknown` | `disappeared` | 列表中已找不到该任务，缺乏更多证据 |

`haul.cargo` 逐件列出货物 `id`、`pos`、`first_pos`、`first_in_transit`、`carried` 和可用的 `container_id`、`holder_id`。`haul.source` 只在单件货物且首次观察时尚未运送的情况下提供，表示首次观测位置。`haul.destination` 是有效的任务位置或目标容器位置。`haul.container_id` 指目标容器。手推车作为运输工具处理。

只有能核对全部货物时才发 `haul.delivered` 并附上 `delivered_ids`。目标为容器时核对容器 ID，地面交付则核对坐标并排除仍在容器中或被持有的情况。货物引用缺失会标记 `haul.incomplete` 并跳过交付确认。首次观测就已在目的地、仅部分抵达或位置无法核实的任务仍可能收到原生完成通知。

### 采样与诊断边界

同一游戏刻共享只读查询缓存。首个任务或物流监听以当前任务为基线，每 10 个游戏刻采样一次，多个模组共用一个计时器。已有任务不会批量补发创建事件。两次采样间的短动作可能遗漏。最后一个监听解除后停止采样，最近 32 条结束记录保留至卸载地图，不写入存档。

`jobIssues` 按工人、投入物和订单分组，返回 `kind`、`job_ids` 与 `resource` 或 `ticks`。`shared_worker`、`shared_item`、`duplicate_order` 分别提示同一工人、同一投入物、同一工坊的相似非重复生产订单。暂停任务不参与诊断。`stalled` 表示在监听期间，工人和物品位置、任务状态、计时器等均未见进展。执行中的睡眠和休息不累计停滞。排队、多份相同订单或共用一堆原料都可能合理。AW 只提示复查，保留所有任务。

## 1.24 建筑与工坊

进要塞后运行 `anvilweave ui buildings`，按 Ctrl-R 刷新。Buildings 页列出建筑总数、工坊和熔炉的状态、位置、当前工人以及排队任务。`anvilweave buildings` 在控制台显示同一份信息。查询或打开页面不会启动后台扫描。

模组可声明 `requires={anvilweave='^1.24.0'}`。可选接入时检查 `aw.BUILDING_API == 1`。以下示例使用本次读档后取得的客户端 `m`。

```lua
m:onBuilding('building.completed', 'rooms', {type='Bed'}, function(e) m:log('New bed '..e.id) end)
m:onBuilding('workshop.idle', 'brewing', {subtype='Still'}, function(e) m:log('Idle still '..e.id) end)
```

### 事件与筛选

`m:onBuilding(event,key,filter,fn)` 支持按 `id`、`type`、`subtype`、`complete` 组合筛选。类型和子类型使用游戏枚举名称，忽略大小写。省略筛选表会收到该事件的全部通知，也可以直接用 `m:on(event,key,fn)`。筛选使用当前记录，移除时使用上次的记录。同名事件和键再次注册会替换旧回调。`m:off('workshop.idle','brewing')` 取消第二条监听。

| 事件 | 触发条件 |
| --- | --- |
| `building.created` | 完成首轮观察后发现新的建筑 ID，包括已放置但尚未完工的建筑 |
| `building.completed` | 同一建筑由未完工变为完工。首次看见时已经完工只报告创建 |
| `building.removed` | 以前观察到的 ID 已退出建筑列表，重新查找也不存在。取消建造和拆除都可能触发，可检查 `e.previous.complete` |
| `workshop.queue` | 任务增加、移除、顺序变化、任务类型或反应变化、暂停或重复标记变化。计时器数值变化不触发 |
| `workshop.start` | 工坊或熔炉开始工作，或当前工作的任务 ID、工人 ID 改变 |
| `workshop.stop` | 先前的工作中断、结束、换人或建筑消失。统计成功生产请使用 `production.completed` |
| `workshop.state` | 两次采样之间工坊状态改变 |
| `workshop.idle` | 已完工且任务队列由其他状态转为空闲。一直空闲不会反复通知 |

回调收到独立的 Lua 表，包含 `event`、`id`、`tick`、`previous` 与 `building`。建筑事件提供基础快照，工坊事件提供包含任务队列的状态快照。创建时缺少 `previous`，移除时缺少 `building`。开工和停工另带 `job_id`、`worker_id`。同一工坊换任务时，先报告旧任务停止，再报告新任务开始。

旧版 `m:on('building.changed',key,fn)` 仍通过 [DFHack EventManager](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#events-from-eventmanager) 提供数字 ID。新的快照事件独立采样。两种来源都可能覆盖同一变化，请选用一种口径计数。

### 状态与队列

`m:buildingState(target[,max_age])` 接受建筑 ID、建筑对象或含 `id` 的快照。返回 `buildingInfo` 的字段以及 `tick`、`state`、`jobs`、`worker_ids` 和可用时的 `active_job_id`、`worker_id`。任务按队列顺序排列，每项含 `id`、`job`、`timer`、`suspended`、`repeating`、`active`，可选 `reaction` 和 `worker_id`。

| 状态 | 判断依据 |
| --- | --- |
| `removing` | 存在拆除任务 |
| `building` | 尚未完工 |
| `idle` | 已完工，队列为空 |
| `suspended` | 队列非空，所有任务都已暂停 |
| `working` | 有未暂停的任务，计时器为正，工人的当前任务 ID 匹配，且工人位于建筑占地内 |
| `queued` | 队列有可执行任务，暂未观察到实际工作。工人可能还在取料或赶路 |

`aw.buildingStatus()` 返回 `total`、`workshops`、`counts` 和观察统计。`workshops` 包含工坊和熔炉，按 ID 排序。`counts` 只列出当前存在的状态，可用 `counts.idle or 0`。所有模组共用状态缓存，默认只复用同一游戏刻的数据。`max_age` 允许 0–1200 刻。`aw.invalidateCache()` 可在同刻主动修改数据后使缓存失效。返回表和事件副本互相独立。

### 占地、工人和物品

| 调用 | 结果 |
| --- | --- |
| `m:buildingInfo(target)` | `pos` 是中心，`bounds` 含 `x1,y1,x2,y2,z`，边界坐标均包含在内 |
| `m:buildingContains(target,pos)` | 检查实际占地和楼层，排除不规则区域的缺口。目标不存在时为 `false` |
| `m:buildingTiles(target[,limit])` | 按行返回占地坐标数组和是否截断的布尔值。大区域建议传入正整数上限 |
| `m:buildingWorkerIds(target)` | 当前队列已分配的工人 ID，包含赶路中的工人 |
| `m:buildingItemIds(target)` | 建筑直接关联的物品、建材和任务输入 ID。仓库内容按 [DFHack 的仓库查询规则](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#buildings-module) 读取。没有递归展开每个容器 |

ID 数组已排序去重。目标建筑已不存在时，快照和数组查询返回 `nil`。使用 ID 时请重新查找，避免跨回调保存游戏对象。

### 观察时机

首次采样只建立基准。建筑列表每轮目标间隔 30 刻，每段最多 128 个条目，每 16 个检查一次约 2 毫秒的扫描预算。工坊和熔炉每 10 个游戏刻观察一次。两个观察器共用计时器，只启用有订阅的部分。只订阅工坊时不扫描整个建筑列表。

短于采样间隔的任务、同一轮内出现又消失的建筑或被合并的多次队列变化可能漏报。`building.removed` 表示建筑记录消失，无法据此推断地图上的所有地形变化。最后一个监听移除时停止观察，读档后重新注册。

## 1.23 物品生命周期与库存预警

在已加载的要塞内运行 `anvilweave inventory` 或 `anvilweave ui inventory`。Inventory 页面列出监听来源、当前扫描进度、上次统计的物品总量和库存阈值。按 Ctrl-R 刷新。查看页面或调用 `aw.inventory()` 只读取当前状态。

模组依赖可声明为 `requires={anvilweave='^1.23.0'}`。可选接入时检查 `aw.INVENTORY_API == 1`。下列示例中的 `m` 是本次读档后的客户端，例如 `local m=aw.mod('my_mod')`。

```lua
m:watchStock('drinks', {type='DRINK',rotten=false}, 50, function(e) m:log(e.direction..' '..e.units) end)
m:onItem('item.rotten', 'meals', {type='FOOD'}, function(e) m:log('Spoiled meal '..e.id) end)
```

### 库存阈值

`m:watchStock(key, filter, threshold, fn)` 按堆叠总量监测，阈值为正整数。首次完整统计只记录基准。总量从 50 降至 49 时发出 `below`，从 49 回到 50 时发出 `recovered`。持续低于阈值时保持安静。需要在启动时立即判断是否短缺，可调用 `m:countItems(filter)`。

- 回调含 `event='stock.threshold'`、`direction`、`threshold`、上次和本次的总量 `previous`、`units`，以及对应的堆数 `previous_objects`、`objects`。`started` 和 `tick` 是本轮扫描开始和结束的游戏刻。
- `filter` 与 `countItems` 共用筛选规则。可传 `nil` 或空表，也可组合 `type`、`material`、`minQuality`、`maxQuality`、`rotten`。品质范围为 0–6，含端点。`rotten=false` 排除已腐烂物品。统计覆盖 `IN_PLAY` 中未移除、未待回收的物品，仍可能包含禁止使用、已占用或无法到达的库存。
- 用 `m:offStock('drinks')` 取消，用 `m:isListening('stock.threshold','drinks')` 检查。共用同一筛选条件的多个阈值只统计一次。

### 物品事件

`m:onItem(event, key, filter, fn)` 可按物品类型、材料令牌和最低或最高品质筛选。省略 `filter` 会观察所有匹配事件。腐烂转换请订阅 `item.rotten`，`rotten` 布尔筛选仅供查询和阈值使用。通过 `m:off(event,key)` 取消。

| 事件 | 判断依据 |
| --- | --- |
| `item.created` | DFHack 报告创建且该物品仍可读取。旧写法 `m:on('item.created',key,fn)` 仍传数字 ID，`onItem` 提供快照。原生通知的覆盖范围参见 [DFHack EventManager](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#events-from-eventmanager) |
| `item.stack` | 同一 ID 的堆叠量发生变化，`delta` 为带符号差值。拆堆、合堆也能触发 |
| `item.container` | 直接容器 ID 改变，进出容器时一侧为 `nil` |
| `item.moved` | 前后两次有效坐标不同，随持有者或容器移动也会触发 |
| `item.wear` | 磨损等级变化 |
| `item.rotten` | 腐烂标志从假变为真 |
| `item.destroyed` | 曾观察到的物品被标记待回收（`reason='garbage_collect'`），或再次查找时 ID 已不存在（`reason='missing'`）。仅离开列表或不再匹配筛选时不触发。此事件无法判定消失原因 |
| `item.consumed` | 观察到公民的 `Eat` 或 `DrinkItem` 任务只有一个对应物品，且任务结束时同一堆恰好少一份。最后一份需同时观察到数量归零和待回收标志。含 `worker_id`、`job_id`、`job` 和 `delta=-1` |

每个回调收到独立的 Lua 表，含 `event`、`id`、`tick`、`previous` 和 `item`。后两项与 `m:itemInfo(id)` 结构一致，包含 `type`、`stack`、`quality`、`rotten` 以及可用的 `material`、`wear`、`pos` 和 `container_id`。创建时没有 `previous`，消失或耗尽时没有 `item`。一次饮酒可能同时引发消耗和堆叠变化，统计时只选一个口径。

### 扫描时机与适用范围

- 物品变化和库存观察共用一轮分段扫描。每段最多检查 512 个条目，每 32 个条目检查一次约 2 毫秒的时间预算。预算用于主动让出执行时间，回调开销和系统调度可能使实测时间更长。
- 每轮目标间隔 60 个游戏刻。大要塞中一轮可能更久。根据物品 ID 续扫，扫描期间新分配的更高 ID 留到下一轮。不同物品的记录可能来自不同游戏刻，短暂变化可能漏掉。首次观察某个物品或加入新监听时只建立基准，创建通知独立接收。
- 仅订阅创建事件时无需库存扫描。仅订阅消耗时每 20 刻观察公民任务并关联任务结束通知。短任务、已消失的输入、复杂多输入任务和制造原料消耗可能无法确认。普通堆叠减少不会单独触发消耗事件。
- 每次读档需重新订阅。同一模组用相同事件名和键重新注册会替换原回调。某个回调出错只停用该监听。移除最后一个监听或卸载地图会停止相关工作。

## 1.22 世界、日历与天气

读档后运行 `anvilweave world` 查看当前时间、季节、天气、世界名、要塞位置和生物群系。`anvilweave ui world` 打开管理中心的 World 页，按 Ctrl-R 刷新。查询和打开页面都不会启动后台计时器。

### 用一两行代码订阅

新项目把 `requires` 中的依赖写成 `anvilweave='^1.22.0'`。若旧项目将本功能作为可选增强，可检查 `aw.WORLD_API == 1`。以下代码放在模组加载要塞、取得客户端之后，`m` 代表 `aw.mod('my_mod')`。

```lua
m:onDate('morning', {hour=6}, function(c) m:log(c.month_name..' '..c.day) end)
m:on('weather.rain.start', 'rain', function(w) m:log('Rain at hour '..w.clock.hour) end)
```

也可以按月或按年重复。规则表只接受整数 `month`、`day`、`hour`，注册时复制规则。

| 规则 | 触发时机 |
| --- | --- |
| `{}` | 每天 00:00 |
| `{hour=6}` | 每天 06:00 |
| `{day=28,hour=18}` | 每月最后一天 18:00 |
| `{month=4}` | 每年夏季第一天 00:00 |
| `{month=12,day=28,hour=23}` | 每年最后一天 23:00 |

同一模组重复注册相同事件和键会替换旧回调。`m:offDate('morning')` 和 `m:off('weather.rain.start','rain')` 分别取消上面两条规则。`m:isListening('time.date','morning')` 可以检查日历规则。`time.date` 只通过 `onDate` 注册。规则属于当前要塞会话，读档后需重新订阅。

### 查询与回调数据

| 调用 | 结果 |
| --- | --- |
| `m:clock()` | `year`、`year_tick`、`month`（1–12）、`month_name`、`day`（1–28）、`hour`（0–23）、`minute`、`season`、`phase` |
| `m:weather()` | `available` 和 `kind`。有效读数为 `clear`、`rain`、`snow`。无法读取时返回 `available=false` 和 `kind='unknown'` |
| `m:world()` 或 `aw.world()` | 包含 `clock`、`weather` 的快照。按可用性附加 `world_name`、`width`、`height`、`site_id`、`site_name` 与 `region` |
| `region` | 要塞在世界地图上的 `x`、`y`，以及可用的 `id`、`name`、`biome`、`rainfall`、`temperature`、`savagery`、`evilness`。环境数值沿用游戏原值，跨群系要塞的具体地块可能不同 |

时间按要塞模式计算，每天 1,200 刻，每小时 50 刻。分钟值向下取整，部分分钟会跳过。`phase` 在 06:00 至 18:00 之前为 `day`，其余为 `night`，只表示时钟分段。`season` 每三个月切换，依次为 `spring`、`summer`、`autumn`、`winter`。

- `time.year`、`time.season`、`time.month`、`time.day`、`time.hour`、`time.dawn`、`time.dusk` 以及日历规则按此顺序检查。回调直接收到时钟字段，另含 `event` 和上次采样时的时钟 `previous`。
- `weather.change` 先发出，再依次发送旧降水的 `weather.rain.stop` 或 `weather.snow.stop`、新降水的 `weather.rain.start` 或 `weather.snow.start`。回调含 `event`、`kind`、上次天气字符串 `previous` 和当前 `clock`。
- 每个回调拿到独立副本。订阅时只记录初始状态。回调中新增的监听从下次采样开始生效，取消的监听立即跳过。单个回调报错时只停用该监听。
- 所有模组共用一个游戏计时器。只有时间订阅时对齐整点，有天气订阅时最多间隔 10 个游戏刻读取一次本地天气。短于采样间隔的变化可能漏掉。暂停时不推进，最后一个监听移除时停止。
- 时间回退或天气读数中断后重新记录基准。时间向前跳跃时每种变化最多通知一次，日历规则只检查到达的小时，跳过的小时不逐一补发。接口仅在已加载要塞时使用，AW 不会修改天气或写入日历存档。

## 1.21 Lua 编辑器支持与项目模板

请解压与核心配套的独立 AnvilWeave SDK，在其目录运行 `./aw.ps1 templates`，再用 `./aw.ps1 new my_cellar panel` 创建项目。在使用 Lua Language Server 的编辑器里打开 `my-cellar/`，从 `scripts_modinstalled/my-cellar.lua` 的 `Your mod starts here` 下方开始修改。输入 `m:` 查看方法，输入 `m:slider(` 查看参数提示。测试后运行 `./aw.ps1 pack my_cellar`。模组安装包仅包含运行所需文件及说明。

SDK 提供库存、人口、生产、通知、面板、调试、兼容性检查、自动启动和版本托管九个模板。编辑器提示对应配套核心，使用新接口前先探测相应能力。旧版核心用户请按模板标注的最低版本选择。游戏和玩家端无需安装 SDK 或 LuaLS。

## 1.20 调试与日志中心

在要塞里用 `anvilweave ui debug` 打开 Debug 页。要排查某个模组的问题，可以先用 `anvilweave doctor` 找到它的 ID。下面以可选示例 `anvilweave_demo` 为例。

```text
anvilweave trace on anvilweave_demo
anvilweave-demo debug
anvilweave trace off
anvilweave report anvilweave_demo
```

示例会读取公民人数和饮品数量，发出一条消息并打开调试页。排查自己的模组时请换成对应 ID，并在开始和停止追踪之间重现问题。调试页会暂停游戏，需要推进时间时请先关闭窗口。

### 查看与导出

| 操作 | 用途 |
| --- | --- |
| `anvilweave ui debug [id]` | 打开全部或指定模组的会话记录。Enter 聚焦选中行的模组，Ctrl-G 回到全部模组 |
| Ctrl-J / Ctrl-F | 在全部、日志、警告及以上、错误、监视值、追踪之间切换，或在当前视图按文字查找 |
| Ctrl-L / Ctrl-R | 冻结或恢复自动刷新，或手动刷新。首行跟随最新记录，选中其他行时尽量保留选择。冻结期间仍会收集新记录 |
| Ctrl-H | 开始或停止追踪。开始时使用当前模组范围，在全部模组页开启时会追踪所有接入者 |
| Ctrl-E | 确认后导出当前模组范围的完整保留记录。搜索词和视图筛选不限制导出内容 |
| `anvilweave logs [id或* [level]]` | 按模组和最低级别列出日志。例如 `anvilweave logs * warn` 列出全部警告和错误 |
| `anvilweave watch [id]` | 列出最新监视值和变更次数 |
| `anvilweave trace on [id]` / `anvilweave trace off` | 开始或停止追踪。默认关闭。停止后仍可阅读保留的历史 |
| `anvilweave trace show [id]` | 查看回调、跨模组消息、服务和队列结果。`From` 标明发送方，`Parent #` 指向上层调用的序号 |
| `anvilweave report [id]` | 直接在当前 DF 数据根目录写入带时间戳的 UTF-8 文本，控制台打印实际路径。重名时添加序号 |

报告包含版本、兼容性自测结果、已有性能采样、近期日志、监视值和追踪。只写入本地，不会自动上传。模组自己写入的消息、错误文字和监视值可能包含私人信息，**分享前请检查文件内容**。回调失败记录只保留首行，完整调用栈仍在 DFHack 日志里。需要耗时统计时另用 `anvilweave profile start` 和 `anvilweave profile stop` 包围复现过程。

### 作者接入

`aw.DEBUG_API == 1` 表示当前版本支持这些接口。每次读档后获取本次会话的客户端。可在计数变化处主动提交数据。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_mod')
local function updateQueue(pending)
    m:watch('pending_jobs', pending)
    if pending > 50 then m:logAt('warn', 'Queue is nearly full') end
end
updateQueue(53)
```

- `m:log(message)` 保留既有控制台输出，同时记入 `info`。`m:logAt(level,message)` 可指定 `debug`、`info`、`warn` 或 `error`，按级别从低到高排列。写入 `error` 日志不会抛出异常。由 AW 调度的回调出错时会自动记一条错误，即使追踪和性能采样都已关闭。
- `m:watch(key,value)` 接受布尔值、有限数字或最多 240 字节的单行 UTF-8 字符串。键名遵守普通 AW 键名规则，最长 96 字节。值改变时才更新，返回 `true`。每个模组最多 32 项，全部模组合计 256 项，超出时返回 `false,'watch limit reached'`。`m:unwatch(key)` 撤下单项，`m:clear()` 同时移除该模组其他运行时任务。AW 不会主动读取局部变量或执行取值函数。
- `aw.debugSnapshot(id,opts)` 返回脱离内部状态的快照。`id` 传 `nil` 表示全部模组。`opts` 可省略，支持 `kind` 取 `log`、`watch` 或 `trace`，`level` 为最低级别，`limit` 为 1 到 768 的整数。`entries` 按最新序号在前排列，`matched` 是限制条数前的匹配数。`overwritten_logs` 和 `overwritten_traces` 是整个会话的淘汰数。
- `aw.setTrace(true,id)` 启动按模组追踪，省略 ID 则追踪全部。`aw.setTrace(false)` 停止。开关由所有模组共享，建议仅在玩家明确操作时切换。`aw.debugReport(id)` 返回报告文本，不写盘。

```lua
local page = aw.debugSnapshot('my_mod',{kind='log',level='warn',limit=10})
for _,r in ipairs(page.entries) do print(r.tick, r.level, r.message) end
```

日志和追踪各保留最近 256 条，独立滚动。日志在历史中压成单行，超过 512 字节的部分会截断。监视值只保留每个键的最新值。界面可见时每半秒检查一次是否有变化。卸载地图会清空会话数据并关闭追踪。

按模组追踪会在写入前筛掉无关回调，保留该模组执行或发起的回调及其同步嵌套调用。队列会记录入队、合并、送达、过期等结果。`seq` 是记录序号，`parent` 表示所属的同步调用，异步派发可能在后续游戏刻单独出现。`ms` 包括嵌套调用耗时。追踪不复制事件参数、请求或返回值。AW 的记录范围限于经本库调度的回调和作者主动提交的信息。

## 1.19 共享模组面板

在要塞中运行 `anvilweave ui panels` 打开面板目录，或用 `anvilweave ui panels my_mod General` 直达某个分区。`anvilweave panels` 在控制台列出分区和控件数。安装可选示例后运行 `anvilweave-demo panel` 体验库存统计和公民名单。

### 添加设置

在模组加载要塞后的初始化代码里写入以下内容。使用自己的模组 ID，依赖声明可写 `requires={anvilweave='^1.19.0'}`。支持多个 AW 版本时先检查 `aw.PANEL_API == 1`。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_mod')
m:slider('volume', 'Volume', 0, 100)
m:toggle('enabled', 'Enable Mod')
```

这两项会自动出现在 `my_mod / General`。控件只负责收集和保存选择，模组用 `m:controlValue('enabled')` 等读取它们并实现具体效果。可编辑控件的声明也直接返回当前值。下面的例子演示了默认值、变更回调和独立分区。

```lua
local function changed(mod, value, old)
    mod:log(tostring(old)..' -> '..tostring(value))
end
local speed = m:dropdown('speed', 'Speed', {'slow','normal','fast'}, {
    default='normal', labels={slow='Slow',normal='Normal',fast='Fast'},
    changed=changed, page='Playback',
})
m:slider('delay', 'Delay', 1, 30, {default=5, integer=true, page='Playback'})
m:button('restore', 'Restore delay', function(mod)
    mod:resetControl('delay')
end, 'Use the default delay.', 'Playback')
```

| 接口 | 约定 |
| --- | --- |
| `m:slider(key,label,min,max,opts)` | 默认值取下限。1.50 起可直接传入数字作为默认值。`step` 控制拖动和方向键的步长，通常为 1。`integer=true` 限制为整数。Enter 打开精确输入，手动输入仍受上下限约束 |
| `m:toggle(key,label,opts)` | 默认关闭。`default` 必须为布尔值。1.50 起可直接传入布尔值作为默认值 |
| `m:dropdown(key,label,choices,opts)` | 同类型、不重复、非空的字符串、数字或布尔值数组。默认选择第一项，`labels` 按实际值映射显示文字 |
| `m:progress(key,label,value,total,opts)` | 只读进度条。`total` 为正且有限，进度值在 0 到总量之间 |
| `m:status(key,label,text,level,opts)` | 只读状态。级别可选 `info`、`ok`、`warning`、`error`，默认 `info` |
| `m:list(key,label,rows,action,opts)` | 可分页和筛选的快照。按 Enter 调用 `action(m,id)`。只读名单可传 `nil` 作为回调 |
| `m:button(key,label,action,help,page)` | 指定第 5 个参数时只在指定分区显示。省略时兼容已有操作页，也出现在 `General`。回调接收 `m`，可返回一行原生提示文字 |

`opts` 可省略。通用选项有 `page` 和 `help`。键名、分区和分组使用字母、数字或下划线开头，后续允许点和短横线。默认先显示 `General`，其余分区按名称排序。控件按声明顺序排列，按钮按键名排在末尾。`label`、`help`、下拉选项文字、状态和列表文字接受单行 UTF-8，最多 240 字节。以 `@` 加翻译键引用本模组的无参数译文，例如 `m:toggle('enabled','@enable')`。切换语言后重新打开或刷新面板。旧式四参数按钮继续使用原生文字。

### 展示数据与列表

```lua
m:progress('jobs','Completed',7,10)
m:status('queue','Queue','3 remaining','info')
m:list('tasks','Tasks',{
    {id=41,label='Prepare meals',group='Kitchen',detail='Three orders left'},
    {id=57,label='Weave cloth',group='Loom'},
},function(mod,id)
    mod:log('Selected task '..id)
end)
```

`rows` 是连续数组。`id` 使用稳定的整数或符合键名规则的字符串，须在列表中唯一。`group` 和 `detail` 可省略。AW 在声明时复制列表。数据变化后用同一键重新提交快照，旧行的操作会被拒绝。较长列表每页 12 行，按组和搜索词筛选后再分页。刷新或切页时才重建显示内容，绘制每帧时不会调用模组查询。

| 操作 | 效果 |
| --- | --- |
| Enter 或点击右侧操作区 | 切换开关、编辑数值、选择选项、执行按钮或打开列表 |
| Ctrl-P / Ctrl-N | 上一分区或下一分区，进入列表后按页移动 |
| Ctrl-F / Ctrl-J | 按字面文本搜索，清空后取消搜索。Ctrl-J 循环切换列表分组和全部行 |
| Ctrl-D | 将当前可编辑项恢复为声明的默认值 |
| Ctrl-R / Ctrl-G | 重新读取已登记内容，或从列表返回分区、从分区返回目录 |

### 保存和多模组协作

- 每个要塞按模组 ID 和控件键分别保存玩家选择。分区移动不会改变存储键。`m:config` 和面板控件各自存储。保存游戏后选择才会随存档保留。读档时重新声明控件、按钮和回调，状态、进度和列表由模组重新提供。
- `m:setControl(key,value)` 和 `m:resetControl(key)` 返回当前值和回调是否成功。写入前会校验类型和范围。值真正改变且写入成功后才调用 `changed(m,new,old)`。回调报错时已保存的值保留，错误可在 `anvilweave performance` 查看。声明时请直接使用返回值初始化自己的功能。
- 老存档的值不再符合新声明时，AW 会提示并暂用默认值。玩家可选择新值或按 Ctrl-D 清除旧记录。`m:removeControl(key)`、`m:removeButton(key)` 只撤下当前会话的对应项。
- `m:showPanel('Playback')` 主动打开分区。AW 正在编辑，或另一模组占用面板或自定义标签页时返回 `nil,'busy'`。保留声明即可，玩家随时能从目录进入。`aw.panels()` 返回包含 `owner`、`page`、`count` 的目录副本。`aw.show('panels',id,page)` 用于玩家明确要求的导航。AW 只能协调使用本管理中心的界面。

## 1.18 多语言与独立翻译包

在要塞中打开 `anvilweave ui languages`，选中语言后按 Enter。新生成的译文立即切换，保存游戏后该要塞会记住选择。消息历史保留发送时的文字。语言设置作用于使用 AW 翻译接口的模组，游戏菜单、AW 管理界面和其他模组已有的固定文案保持原样。

| 命令 | 用途 |
| --- | --- |
| `anvilweave language` | 查看当前语言，首次进入要塞默认为 `en` |
| `anvilweave language zh-CN` | 切换为简体中文地区标签。只有通用 `zh` 时复用该译文 |
| `anvilweave languages` | 列出语言、覆盖数量、冲突及缺失项 |
| `anvilweave languages pantry fr` | 检查 pantry 的法语覆盖情况，保持当前语言 |
| `anvilweave ui languages pantry` | 查看该模组明细。此页切换语言仍影响整个要塞 |

### 模组作者

在主脚本的登记信息中声明 UTF-8 文本。每个模组有独立的键空间。可选接入时检查 `aw.LOCALIZATION_API == 1`。

```lua
local aw = reqscript('anvilweave')
aw.register('pantry', {
    version='1.0.0', requires={anvilweave='^1.18.0'},
    translations={
        en={food_low='Food supplies are low. Only {count} remaining.'},
        zh={food_low='食物库存不足，仅剩 {count} 份。'},
    },
})
```

加载要塞后取得 `local m = aw.mod('pantry', 1)`，在库存检查中调用。

```lua
m:notify(m:t('food_low', {count=12}))
```

需要弹窗时可用 `m:window('Pantry', m:t('food_low', {count=12}))`。`m:t(key, values, tag)` 返回 UTF-8 字符串。省略变量时可以只传键。第三个参数临时指定语言，保持玩家选择。变量为 UTF-8 字符串、布尔值或有限数值。传入原生 DF 名称前用 `dfhack.df2utf(name)` 转码。

### 独立翻译包作者

在自己模组的 `scripts_modinstalled` 目录创建 Lua 脚本，使用独立 ID。以下例子为 pantry 添加法语。

```lua
--@ module=true
local aw = reqscript('anvilweave')
aw.register('pantry_fr', {
    version='1.0.0',
    requires={anvilweave='^1.18.0', pantry='^1.0.0'},
    language_packs={
        pantry={fr={food_low='Il reste {count} portions.'}},
    },
})
```

同一翻译包可以为多个目标提供多种语言。声明依赖后，AW 会按目标版本检查兼容性。被阻止或已注销的模组不参与翻译合并。外部包可以先于原模组登记。

### 匹配与诊断规则

- `default_language` 默认为 `en`，可在 `translations` 同级指定其他默认语言。默认表定义所有合法键及各自的变量名。键最长 128 个 ASCII 字符，首字符是字母、数字或下划线，后续还可用点和连字符。
- 标签统一转为小写并把下划线转为连字符。例如 `zh_Hant_TW` 依次检查 `zh-hant-tw`、`zh-hant`、`zh` 和模组默认语言。查找以单个键为单位。
- 同一语言、同一键优先采用作者译文。多份完全相同的译文只算一份。外部包提供不同译文且作者没有对应译文时，跳过该条目并继续回退。冲突记录会列出来源。
- 用 `{name}` 插入变量，`{{` 和 `}}` 显示字面花括号。变量可以重排或重复。内容按原文插入，百分号和变量内的花括号均无特殊作用。每条模板最多 4096 字节，展开后最多 16384 字节。翻译中多出或缺少变量会跳过该条并报告 `placeholders`。调用时缺少值则保留 `{name}`，未知键返回 `[pantry.key]`。
- `aw.language()` 读取当前语言，`aw.setLanguage(tag)` 写入本要塞选择。`aw.languages(id, tag)` 返回独立快照，省略两个参数可查询全部模组和当前语言。字段包括 `language`、`checked`、`available`、`total`、`translated`、`missing`、`conflicts`、`mods` 和 `issues`。覆盖数量针对所查语言，冲突和格式错误包含各语言。运行中发现的未知键和缺少变量最多记录 128 项，在登记表重建或卸载地图时清空。Diagnostics 页按模组和问题种类汇总。

### 中文和其他字符如何显示

AW 保留 UTF-8 原文。能无损转成 [DF 原生字符集](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html) 的文本直接交给游戏。图形模式下，中文等字符在 AW 通知横幅、消息详情和 `m:window` 中用点阵字体显示。原生公告及控制台保留可读的默认语言文本，无法转换时给出提示。横幅显示 6 秒，可用 `overlay disable anvilweave-text.translations` 关闭。

通知仍限单行 240 字节。直接将 `m:t` 的返回值传给 `m:notify` 或 `m:window` 时，AW 会识别该模组最近 16 条非 ASCII 译文，识别上限为每条 4096 字节。自行拼接或延后发送 UTF-8 通知时可明确指定 `{utf8=true}`，原生字节文本可指定 `{utf8=false}`。已有模组可以继续发送原生字节。字体仅在需要时读取，并按需缓存最多 2048 个不同字符。超出缓存、没有对应字形或纯文本模式会回退。此版不提供复杂文字排版、双向文本或完整表情符号支持。

## 1.17 快捷键注册与冲突管理

在要塞里运行 `anvilweave ui hotkeys`，或在管理中心打开 Hotkeys。列表显示已接入 AW 的动作、当前按键和状态。详情列出所属模组、默认键、生效界面和冲突来源。用 `anvilweave ui hotkeys my_mod` 只看一个模组。

| 操作 | 用途 |
| --- | --- |
| Enter 或双击 | 打开改键窗口，按下新组合，再按 Enter 应用。遇到冲突可按 Ctrl-R 重试，Esc 取消 |
| Ctrl-X | 禁用选中的动作，释放按键 |
| Ctrl-D | 删除本要塞对该动作的改键或禁用设置，跟随作者默认值 |
| Ctrl-F / Ctrl-G | 搜索动作、按键和来源 / 从单个模组返回全部 |
| Ctrl-R | 在主列表重新核对 DFHack 绑定，并尝试恢复缺失的 AW 快捷键 |

更改立即生效。**保存游戏后**，本要塞会保留玩家的选择。其他要塞互相独立。控制台也可以查看、改键、禁用或恢复。

```text
anvilweave hotkeys my_mod
anvilweave bind my_mod open_panel Ctrl+Shift+N
anvilweave bind my_mod open_panel off
anvilweave bind my_mod open_panel default
anvilweave hotkeys --refresh
```

### 作者接入

需要快捷键时声明 `requires={anvilweave='^1.17.0'}`。可选接入时检查 `aw.HOTKEY_API == 1`。在每次要塞载入、取得 `m = aw.mod('my_mod',1)` 后注册。假设 `open_panel` 是已有的 Lua 函数，一行即可接入。

```lua
m:hotkey('open_panel', 'Ctrl+Shift+Y', open_panel)
```

注册一个只在单位详情页生效的动作，查看冲突时仍可从菜单调用同一个函数。

```lua
local r = m:hotkey('unit_notes', 'Ctrl+Shift+Y', function()
    local unit = m:selected()
    if unit then m:log('Selected unit #'..unit.id) end
end, {label='Inspect selected unit', focus='dwarfmode/ViewSheets/UNIT'})
if r.reason then m:log(r.reason) end
```

- 动作名在本模组内唯一。重复登记同名动作会替换旧回调，玩家设置按模组 ID 和动作名保留。回调不带参数，在执行时查询游戏对象。异常交给 AW 的回调诊断处理。
- 使用 Ctrl、Alt 或 Super 中至少一个，可以加 Shift。主键支持 A 到 Z、0 到 9 和 F1 到 F12。修饰键顺序、大小写及 `+`、`-` 两种写法等价。
- `focus` 默认 `dwarfmode/Default`。可以指定单个 `dwarfmode` 下的界面路径。路径区分大小写并按完整的斜杠分段匹配。可在目标界面通过 DFHack 控制台运行 `lua printall(dfhack.gui.getCurFocus())` 查看当前路径。上级与下级范围重叠，互不重叠的界面可以复用按键。
- AW 通过 [DFHack 快捷键接口](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#hotkey-module) 检查已有全局和指定界面绑定。外部命令和已生效的 AW 动作优先。等待中的动作按登记顺序尝试接手空出的按键。手动改到占用键会保留原绑定。恢复默认时若默认键被占用，动作会进入等待。其他工具调整 DFHack 按键后可以刷新列表。游戏本身、系统及其他模组私有窗口直接处理的输入不在这份绑定清单内。
- `m:hotkey` 返回该动作的状态副本。`m:hotkeys()` 只读本模组，`aw.hotkeys(id)` 按来源查询，省略 ID 查看全部。报告含 `entries`、`active`、`conflicts`、`off` 和 `unavailable`。每项含 `owner`、`key`、`label`、`default`、`combo`、`custom`、`focus`、`state` 和可选 `reason`。状态为 `active`、`conflict`、`off` 或 `unavailable`。`active` 表示已绑定，触发仍受当前界面限制。
- `m:removeHotkey('open_panel')` 注销动作并返回是否找到。`m:clear()`、登记失效及卸载地图也会移除对应回调和 AW 创建的绑定。AW 只在要塞中保存玩家的按键选择。请用 AW 管理这些动作，避免把临时的 `_hotkey` 命令写入启动文件。

## 1.16 游戏通知与消息中心

在要塞内运行 `anvilweave ui notifications`，或在管理中心打开 Notifications。列表按最近更新时间排列，星号表示未读。双击带目标的消息或按 Enter，会按照当前坐标定位矮人或建筑。目标已离开地图或建筑被拆除时会提示，视角保持原位。没有定位目标的消息可按 Enter 标为已读。

| 操作 | 用途 |
| --- | --- |
| Ctrl-F / Ctrl-R | 搜索来源、正文或分类 / 刷新列表 |
| Ctrl-U | 切换未读和全部消息 |
| Ctrl-J | 只看当前消息的分类，再按一次取消分类筛选 |
| Ctrl-E | 标为已读，保留当前视角 |
| Ctrl-H | 静音或恢复该模组的游戏公告。静音期间仍可在中心查阅消息 |
| Ctrl-G | 从限定模组视图返回全部来源 |

`anvilweave ui notifications my_mod` 只看某个登记 ID。`anvilweave notifications [id]` 在控制台列出消息和编号，用 `anvilweave locate 12` 定位第 12 号消息。编号仅用于当前会话。消息中心的历史、未读状态及静音选择在卸载地图时清空，不写入 AW 存档数据。

### 一行发送

在要塞中获得 `m = aw.mod('my_mod', 1)` 后即可调用。需要该功能时声明 `requires={anvilweave='^1.16.0'}`，可选接入时检查 `aw.NOTIFICATION_API == 1`。

```lua
m:notify('New work orders are ready.')
```

例如在工坊生产回调中，用固定的合并键更新同一建筑的进度。

```lua
m:notify('Produced '..count..' batches', {
    category='industry', key='batches', priority=2, building_id=event.building_id,
})
```

| 参数 | 规则 |
| --- | --- |
| `text` | 非空单行文本，最多 240 字节，不含控制字符 |
| `category` | 自定义分类，默认 `general` |
| `key` | 可选合并键。分类及键最多 64 个 ASCII 字符，可用字母、数字和下划线，首字符之后还可用点和连字符 |
| `priority` | 整数 0 至 3，依次为低、普通、高、紧急，默认 1 |
| `unit_id` / `building_id` | 可选的非负整数 ID，至多传一种。不保留游戏对象引用 |
| `silent=true` | 只加入历史，不参加游戏公告汇总 |

- `m:notify` 返回消息编号和状态。新消息常见状态为 `pending`、`silent` 或 `muted`，合并返回原编号和 `merged`。从第一条起的 1,200 个游戏刻内，来源、分类、目标、静默选项一致且合并键相同的消息累计次数，使用最新文本和最高优先级。没有键时以完全相同的正文判断。已发过公告的重复消息只有优先级上升才重新排队。
- 历史立即更新。原生公告最早在下一游戏刻投递，暂停时可先看中心。所有模组共用一个计时器，公告间隔至少 100 个游戏刻。同批优先展示最高级别的消息，同级优先轮换来源，再按等待顺序处理。公告附上其余条数，明细仍可单独定位。原生公告中的位置为发送时的位置，AW 中心定位时重新查询。未发送前标为已读或静音会撤出待发队列。取消静音不重播历史。
- 当前地图最多保留 200 条，每个来源最多 50 条。达到上限时优先淘汰已读、已处理、低优先级的待发消息，同级优先淘汰较旧条目。若只能挤掉更重要的待发消息，返回 `nil, 'full'`。无法调度或发送时，失败状态可在中心查看。
- `m:notifications(filter)` 只读本模组，`aw.notifications(id, filter)` 按来源读取，传 nil 可看全部来源。筛选项 `category`、`min_priority` 和 `unread` 可以组合。返回值含 `entries`、`unread`、`pending`、`tick` 以及容量和间隔。每条为副本，含 `id`、`owner`、`category`、`text`、`priority`、`count`、`first_tick`、`tick`、`unread`、`muted`、`state` 和可选的键与目标 ID。`shown` 表示已提交原生公告，`grouped` 表示归入汇总，`seen` 表示发送前已读，`failed` 表示投递失败。
- `m:readNotification(id)` 只标记自己发出的消息，返回是否找到。`m:clearNotifications()` 只清理自己的消息并返回清理数量。`m:clear()` 或登记失效也会清理该来源。玩家对来源的静音选择保留至卸载地图。

## 1.15 要塞数据与存档迁移中心

升级模组前先备份整个存档。在标题画面运行 `anvilweave ui storage` 查看登记项和目标版本。载入要塞后按 Ctrl-R 刷新。Ctrl-F 搜索，`anvilweave ui storage my_mod` 限定一个模组，Ctrl-G 返回全部。控制台用 `anvilweave storage [id]`，作者用 `aw.storage(id)`，省略 ID 可查看全部模组。

页面按模组 ID 和记录键显示当前版本、目标版本、升级前快照与缺失步骤。配置和普通数据使用不同的存储路径。列表只读，不显示存储内容，不运行作者的迁移或校验函数。按 Enter 预演所选的升级或恢复时才运行相应函数。所有改动仍需正常保存游戏才会落盘。

| 状态 | 含义与处理 |
| --- | --- |
| `OFFLINE` / `EMPTY` | 未载入要塞，或当前要塞尚未写入该记录。读取默认值不会建立记录。 |
| `CURRENT` | 已是目标版本。普通数据的自定义校验在访问时运行。 |
| `PENDING` | 存在完整的升级步骤。可先预演，首次正常访问会自动升级。 |
| `GAP` | 缺少中间步骤。联系作者补齐对应版本。 |
| `NEWER` | 存档记录比模组支持的版本更新。请换回匹配的模组。 |
| `INVALID` | 读取、结构或配置约束校验失败。先备份，确认是否有可用快照。 |
| `BLOCKED` | 模组登记或依赖有问题。先查 `anvilweave diagnostics`。 |

### 作者接入

`aw.STORAGE_API == 1` 时可在注册表中增加可选的 `records`。示例把旧记录中的 `visits` 改名为 `total`。版本是每个数据键单独维护的正整数，与模组发行版本和 `configVersion` 相互独立。

```lua
local aw = reqscript('anvilweave')
aw.register('my_mod', {
    version='2.0.0', requires={anvilweave='^1.15.0'},
    records={
        ledger={
            version=2, default={total=0},
            migrations={[2]=function(old)
                old.total, old.visits = old.visits, nil
                return old
            end},
            validate=function(v)
                return type(v)=='table' and type(v.total)=='number' and v.total>=0
            end,
        },
    },
})
```

在要塞里仍用原来的接口。

```lua
local m = aw.mod('my_mod', 1)
local ledger = m:get('ledger')
ledger.total = ledger.total + 1
m:set('ledger', ledger)
```

- 原路径 `anvilweave/<id>/<key>` 保持不变。旧的 `{value=...}` 记录视为第 1 版。新增记录直接按当前版本写入。没有声明的普通键仍沿用旧格式。已启用版本管理的键应保留声明。换 ID 或改键名不会自动搬运数据。
- `default` 和 `validate` 均可省略。未保存时，`m:get(key, fallback)` 优先使用显式传入的非 nil 默认值，否则返回声明中默认值的副本。传入的 fallback 由调用方负责。false 是有效数据。值须为普通 JSON 值，数组须连续，不可混用数组与对象键。
- `migrations[n]` 把第 n−1 版转换成第 n 版，返回新值。每一步使用独立副本，`validate` 必须对最终值返回 true。中间步骤缺失、回调抛错、无效 JSON 或校验失败均在写入前中止。成功时同一条记录只写一次。`m:set` 也会检查旧版本，不能借写入跳过失败的升级。
- 请让迁移和校验函数只处理传入的值。预演、重试或恢复会再次执行函数。AW 会阻止递归访问同一记录，以及回调中通过 AW 修改配置、普通记录和登记项。直接调用 DFHack、修改游戏世界或写外部文件的副作用无法撤销。不同模组或多个键之间没有联合事务。
- `aw.storage()` 返回 `registered`、`fortress`、`blocked`、`errors`、`pending`、`backups` 和 `records`。单项包含 `owner`、`kind`、`key`（普通数据）、`status`（小写）、`stored`、`target`，视情况还包含 `backup`、`recoverable`、`missing`。`aw.audit()` 也会报告缺步、版本过新和无法读取的记录。`PENDING` 只说明步骤已声明，预演成功才能确认该份数据可转换。

### 预演与恢复

默认只预演。以下命令各处理一个模组的一条数据或一份配置。`migrate` 升级当前记录，`recover` 从保留的升级前快照重新执行迁移。确认需要写入时，在对应命令末尾添加 `--apply`。请先停止可能写回该记录的模组任务。

```text
anvilweave migrate my_mod data ledger
anvilweave migrate my_mod config
anvilweave recover my_mod data ledger
anvilweave recover my_mod config
```

Lua 预演使用 `m:previewData('ledger')` 和 `m:previewConfig()`。正常读取 `m:get('ledger')` 和 `m:config()` 会提交必要的升级。`m:recoverData('ledger')` 和 `m:recoverConfig()` 返回恢复预览，分别传入第二个参数 true 或第一个参数 true 才会写入。

**恢复会替换快照之后的改动。** 每条成功升级的记录仅保留升级前的一份快照，跨多版升级也只保留起点。后续日常写入保留该快照，下一次升级会替换它。快照与当前值存放在同一条 DFHack 记录中，可能增加存档体积。删除数据键会同时删除其快照。若整条记录无法解码、快照损坏或旧转换步骤已移除，请使用独立的存档备份。旧版 AW 不能保证识别新格式，降级前请还原配套存档。

## 1.14 原生扩展管理中心

运行 `anvilweave ui plugins` 或 `gui/anvilweave plugins`。标题画面和要塞都可查看。左侧先列出有问题的插件，之后是满足声明的插件和 DFHack 发现的其他插件。右侧显示每个使用者、所需 DFHack 版本、可选性和开关要求。Ctrl-F 搜索，Ctrl-R 重新查询。

使用 `anvilweave ui plugins my_mod` 只看该 ID 用到的插件。共用者的要求仍会一起显示，Ctrl-G 返回全部。`Conflict` 表示多个模组对同一插件指定了不同的 DFHack 宿主版本。只有可选检查未通过时显示警告。单个 Mod 自身是否符合要求可用 `anvilweave audit my_mod` 检查。

```lua
local aw = reqscript('anvilweave')
local report = aw.plugins('my_mod')
```

`aw.PLUGIN_CENTER_API == 1` 时可用。省略 ID 返回完整清单。`report.available`、`complete` 表示能否查询以及返回格式是否完整，`registered` 可用于检查筛选 ID。`declared`、`errors`、`warnings` 和 `conflicts` 按插件计数。`plugins` 数组每项含 `name`、`state`、`loaded`、`enabled`、`level` 和 `checks`。`level` 取 `error`、`warning`、`ready` 或 `other`（无声明）。存在多个宿主版本要求时 `conflict` 为真，多个必需版本不相容时 `required_conflict` 为真。`checks` 按模组 ID 列出各声明和即时检查结果。整个视图只查询一次 `plug`，不做后台轮询。

控制台 `anvilweave plugins [id]` 显示宿主版本、实际路径和已声明的插件。需要安装插件时，从可信来源获取原生 ZIP 和独立的玩家工具，关闭游戏，按 `PLUGINS.md` 检查并确认安装。工具只接受 AW 格式的 Windows x64 插件包，不覆盖已有 DLL。游戏内页面只读。DFHack 版本、原生插件发行版本和模组版本是不同的值，游戏内状态不能证明 DLL 的发行版本或来源。

## 1.13 模组兼容性自测

在 DFHack 控制台运行 `anvilweave audit`，或加上注册 ID 只看一个 Mod。可以在标题画面检查依赖链、重复 ID、冲突和已声明的原生插件。进入要塞后还会检查实时资源队列和 AW 回调。审计不会启动或重置计时、抢占资源、运行待测回调或加载插件。

1. 运行 `anvilweave audit my_mod`，把 `my_mod` 换成自己的注册 ID。遇到声明问题用 `anvilweave diagnostics my_mod` 查看详细来源和依赖链。
2. 载入要塞后运行 `anvilweave profile start`，实际触发要验证的功能，再运行 `anvilweave profile stop` 和 `anvilweave audit my_mod`。已有样本会保留，想重新采样时可先用 `anvilweave profile reset` 清除本次要塞的全部计时和错误记录。
3. `FAIL` 表示发现错误，`WARN` 表示只有警告，`PARTIAL` 表示没有发现问题但缺少计时样本或有合并计时，`PASS` 表示当前样本通过检查。排队属于正常协调，`QUEUE` 只作提示。计时关闭时也会读最近的回调失败记录。每个模组和回调标签的错误合并显示，单次自身耗时达到 10 ms 会产生警告。用 `anvilweave performance my_mod` 进一步查看。

```lua
local aw = reqscript('anvilweave')
local report = aw.audit('my_mod')
```

`report.status` 使用小写。`ok` 表示没有错误，即使有警告或缺少样本也可能为真。自动化检查可读 `errors`、`warnings`、`issues`、`dependencies`、`claims`、`plugins` 以及 `coverage` 中的 `timing`、`calls`、`active`、`overflow` 和 `untimed`（没有计时记录的注册 ID）。`timing` 取 `outside_fortress`、`no_samples` 或 `sampled`。按注册 ID 筛选时，只检查该 ID 自己的插件声明。全局报告会列出没有计时记录的注册 ID。只要还有此类 ID 且未发现错误或警告，就显示 `PARTIAL`。一次性查询类模组可能没有回调可测。即使所有模组都采到了样本，也不能证明每条代码路径都执行过。AW 看不到没有通过它登记的依赖及直接调用 DFHack 的回调。

### 原生插件状态

```lua
local aw = reqscript('anvilweave')
aw.register('my_mod', {version='1.0.0', requires={anvilweave='^1.13.0'},
    plugin_checks={eventful={optional=true}}})
local p = aw.pluginStatus('eventful')
```

控制台等价查询为 `anvilweave plugin eventful`。可以加完整宿主版本，如 `anvilweave plugin eventful 53.17-r1` 或 `aw.pluginStatus('eventful', '53.17-r1')`。传插件名，不带路径和后缀。`p.ok` 表示已加载且符合指定的宿主版本。`p.state` 区分 `loaded`、`unloaded`、`missing`、`unknown` 及 DFHack 报告的其他状态。`p.enabled` 为 true、false 或 nil（无开关或状态不可用）。`p.dfhack` 是当前 DFHack 版本。`p.version_match` 是与传入版本的比较结果，未指定或无法比较时为 nil。

`plugin_checks` 可选。每个插件默认要求已加载，可选项有 `dfhack='53.17-r1'`、`enabled=true`（必须启用）和 `optional=true`（只警告）。审计只查询一次 [DFHack plug](https://docs.dfhack.org/en/stable/docs/tools/plug.html)。插件状态不改变 `aw.check` 的依赖判定。调用前应检查 `p.ok`，需要启用的功能还应检查 `p.enabled == true`。需要兼容旧 AW 时先检测 `aw.PLUGIN_API == 1` 再加入声明。AW 不会从工坊目录自动安装或执行 DLL。独立打包见 [SDK 原生插件指南](https://github.com/byayoi-org/AnvilWeave/blob/main/sdk/NATIVE.md)。

## 1.2 依赖检测与冲突诊断

在标题界面运行 `anvilweave ui diagnostics`。进入要塞后再检查一次，可以看到世界加载后才注册的模组和资源申请。用 `anvilweave ui diagnostics dwarf_step` 单独查看 Walking。也可以在 Mods 中选择模组后按 Ctrl-G，回到全部诊断时再按一次 Ctrl-G。Ctrl-F 搜索，Ctrl-R 重新读取当前状态。

| 看到的结果 | 处理方法 |
| --- | --- |
| Missing dependency | 检查前置的 ID、要求版本、启用情况和启动日志。缺少注册记录也可能是脚本尚未运行。 |
| Version mismatch | 对照要求范围与实际注册版本，选用兼容的前置或更新依赖它的模组。 |
| Dependency blocked | 顺着箭头查看一条最短的原因链。选中 Cause 按 Enter，跳到直接出错的模组。修复后刷新，继续检查其余问题。 |
| Duplicate mod ID、Invalid declaration | 核对来源脚本，排查同时安装的副本或把错误交给作者。分享输出前检查本机路径。 |
| Dependency cycle、Declared conflict、Exclusive resource | 查看涉及的模组和冲突条件。检查兼容更新，或请作者调整循环依赖、互斥规则和独占资源声明。 |
| WARNING、Skipped | 可选依赖被阻止或版本不符时显示警告。未注册的可选依赖显示 Skipped，不计入警告。 |
| Queue | 共享资源显示当前持有者和按优先级排列的等待者。同优先级按 ID 字典序排列。正常排队不计入冲突。 |

`anvilweave diagnostics [id]` 输出文字报告。`anvilweave doctor [id]` 仍可快速检查注册状态。诊断仅读取 AnvilWeave 的注册和资源申请，无法判断其他脚本、RAW 覆盖或工坊订阅是否相互兼容。刷新不会安装、禁用或重载模组。替换文件后请完整重启游戏。

### 作者读取诊断

`aw.diagnostics(id)` 返回独立快照。省略 ID 时查看全部。限定 ID 时统计该模组受到的影响、它声明的依赖和它参与的资源申请。未注册的 ID 返回 `registered=0`，旧版客户端参与的资源仍可见。

```lua
local aw = reqscript('anvilweave')
if aw.DIAGNOSTICS_API == 1 then
    local report = aw.diagnostics('harvest')
    for _, issue in ipairs(report.issues) do
        print(issue.code, issue.advice)
    end
end
```

- `registered`、`blocked` 按模组计数，`warnings` 按警告计数。`fortress` 表示是否在要塞内。多方共用一条冲突声明时，`issues` 中只有一项。
- `dependencies` 按来源 ID、必需和可选、目标 ID 排序。每项含 `owner, target, optional, range, found, state`。状态为 `ready`、`absent`、`missing`、`blocked` 或 `version`。找不到有效版本时 `found` 为 nil。
- `issues` 中的 `severity` 为 `error` 或 `warning`。`code` 可取 `missing`、`version`、`blocked`、`optional_blocked`、`optional_version`、`duplicate_id`、`invalid_declaration`、`cycle`、`conflict` 或 `exclusive`。`affected` 列出受影响的 ID。根据问题类型还会给出 `target, range, found, sources, resource`。
- 连带问题另有 `chain`、`cause_code`、`cause_owner` 和 `cause`。`message`、`advice` 和 `cause` 供人阅读。程序按 `code` 和 `severity` 判断，功能启用前仍用 `aw.check(id, range)`。
- `claims` 是要塞内的资源快照，标题页为空。查询不会调用模组的设置读写函数，也不会改变持有权。

## 1.2 设置编辑器

在要塞内打开 `anvilweave ui settings`。选择数值后按 Enter，拖动滑块或直接输入数字，用上下键微调。Enter 应用，Esc 放弃。编辑器里的 Ctrl-D 把草稿调回默认值，在列表中按 Ctrl-D 则立即恢复当前项。选择枚举项时按 Enter 展开列表。

### 由 AnvilWeave 保存到要塞

在脚本模块顶层注册一次。以下声明会生成带说明的滑块和选择列表，并在本要塞保存设置。

```lua
local aw = reqscript('anvilweave')
aw.register('my_clock', {version='1.0.0', requires={anvilweave='^1.2.0'}, config={
    days={label='Interval', help='Days between reports.', default=3, integer=true, min=1, max=28},
    detail={label='Report style', default='short', choices={'short','full'}},
}})
```

要塞加载后用 `aw.mod('my_clock'):config('days')` 读值，用 `aw.mod('my_clock'):openSettings('days')` 打开对应设置。默认值和约束仍按原有规则校验。仅添加界面说明无需更换配置版本。

| 声明 | 编辑方式 |
|---|---|
| `label`、`help` | 可选单行名称和说明。未给名称时显示键名。 |
| `integer=true` 且有可调的上下界 | 滑块和精确输入，默认每步 1。 |
| `min=0, max=1, step=0.05` | 小数滑块。`step` 指定拖动和方向键的增量，手输和旧存档可保留更高精度。 |
| `choices={...}` | 选项列表，默认值必须位于列表中。不能同时指定 `step`。 |
| 布尔值、文本或无滑块的数值 | 直接切换或输入。 |

### 接入模组已有设置

在要塞加载后用自己的客户端注册。下面的 `prefs` 和 `saveDelay` 由接入模组提供。`saveDelay` 应更新原设置并处理保存错误。选项读写共用原模组的存储位置，作用范围以原设置为准。

```lua
local m = aw.mod('my_clock')
m:option('delay', {label='Delay', default=3, min=1, max=30, integer=true},
    function() return prefs.delay end, function(_, n) saveDelay(n) end)
```

- 可选接入前检查 `aw.SETTINGS_API == 1`。读回调接收客户端，写回调接收客户端和新值。写入后会重新读取，返回值须等于新值。相同值跳过写入。保存失败由回调恢复原值并抛错。
- `m:optionValue(key)` 读取，`m:setOption(key,value)` 修改，`m:resetOption(key)` 恢复默认值，`m:removeOption(key)` 移除控件。`m:clear()` 和卸载地图会解除绑定。换图后重新注册。
- 控制台可用 `anvilweave option my_clock delay 5`，省略值则查询。`anvilweave reset-option my_clock delay` 恢复单项。自管选项和 `config` 独立，重置要塞配置不会触发自管选项的写回调。
- 打开编辑器后，如果其他页面已修改该值，或对应控件已被替换，旧编辑将被拒绝。Ctrl-R 刷新后再试。

## 1.x 作者兼容约定

`VERSION` 是发行版本。`API`、`BUFF_API`、`REGISTRY_API`、`UI_API`、`INDUSTRY_API`、`COOP_API`、`CLAIM_API` 和 1.2.0 新增的 `SETTINGS_API`、`DIAGNOSTICS_API`、`PERFORMANCE_API`、`WORK_API`、`BEHAVIOR_API`、`CLAIM_MANY_API`、`LIFE_API`、`SOCIAL_API`，1.3.0 新增的 `RELATIONSHIP_API`、1.4.0 新增的 `MEMORY_API`、1.5.0 新增的 `SPATIAL_API`、1.6.0 新增的 `NEEDS_API`、1.7.0 新增的 `PERSONALITY_API`、1.8.0 新增的 `SKILLS_API`、1.9.0 新增的 `DISPATCH_API`、1.10.0 新增的 `TRIGGER_API`、1.11.0 新增的 `SAMPLING_API`、1.12.0 新增的 `INTERACTION_API` 和 1.13.0 新增的 `AUDIT_API`、`PLUGIN_API`、1.14.0 新增的 `PLUGIN_CENTER_API`、1.15.0 新增的 `STORAGE_API`、1.16.0 新增的 `NOTIFICATION_API`、1.17.0 新增的 `HOTKEY_API`、1.18.0 新增的 `LOCALIZATION_API`、1.19.0 新增的 `PANEL_API`、1.20.0 新增的 `DEBUG_API`、1.22.0 新增的 `WORLD_API`、1.23.0 新增的 `INVENTORY_API`、1.24.0 新增的 `BUILDING_API`、1.25.0 新增的 `JOB_API`、1.26.0 新增的 `TERRAIN_API`、1.27.0 新增的 `AGRICULTURE_API`、1.28.0 新增的 `COMPAT_API`、1.29.0 新增的 `LIFECYCLE_API` 和 1.30.0 新增的 `HOST_API` 当前均为 1。1.x 保留本文列出的接口名、现有参数、事件名和返回字段含义，可以增加可选接口和新字段。`internal/anvilweave/*`、界面控件树、内部存储格式和诊断输出文本可能调整。请通过公开接口读写数据，程序检查用 `aw.check`、`aw.diagnose` 和 `aw.diagnostics`。

```lua
local aw = reqscript('anvilweave')
aw.register('cellar', {version='1.0.0', requires={anvilweave='^1.0.0'}})
```

旧脚本可以继续使用 `aw.mod('cellar', 1)`。依赖 1.x 时声明 `^1.0.0`。同一份脚本在两代版本上都验证通过后，可使用 `>=0.5.0 <2.0.0`。对新增字段应容许未知项，对可选字段要检查 nil。同一 Mod 持续使用原 ID 与数据键，避免升级后读到另一组数据。框架负责协调通过它接入的 Mod，无法阻止第三方直接写入相同游戏字段。

## 1.1 跨 Mod 协作

强制依赖新功能时，在注册声明中使用 `requires={anvilweave='^1.1.0'}`。以下示例在读档后运行，`aw` 为 `reqscript('anvilweave')`，`m` 为自己的客户端。每个 Mod 只以自己的 ID 获取客户端。

### 旧 Mod 可选接入

从源码的 `examples/optional` 复制 `adapter.lua` 到自己包的 `scripts_modinstalled/internal/my_cellar/`，把 `my_cellar` 换成自己的 ID。玩家只需安装你更新后的 Mod。连接失败时保留原有逻辑，不要让两条路径重复处理同一个事件。

```lua
local m, reason = reqscript('internal/my_cellar/adapter').connect('my_cellar')
if m then m:button('stock', 'Drinks', function(c) c:log(c:countItems{type='DRINK'}) end) end
```

默认连接检查 `aw.COOP_API == 1`。只用 1.0 的功能时可调用 `connect('my_cellar', 'base')`。已经成功加载 1.1 核心库时，可直接使用 `aw.tryMod('my_cellar', 1)`。未进要塞、ID 或 API 无效、模块被阻止时返回 `nil, reason`。适配器还会处理核心库缺失和版本不兼容。每次读档重新连接即可。

旧配置文件仍由原 Mod 读取和保管。先声明配置结构，再在要塞中调用 `local imported, cfg = m:importConfig(values)`。没有记录时按当前结构校验，补齐默认值并返回 `true, cfg`。已有记录或玩家已重置设置时忽略传入值，返回 `false, cfg`。旧版记录需要迁移时先在内存中计算，下一次常规 `m:config()` 访问提交迁移。空表也会写入初始默认值，因此应等旧文件成功读取后再导入。校验或迁移失败会抛错，可用 `pcall` 接住并沿用旧设置。

### 订阅消息和调用服务

库存 Mod 在库存发生变化时发一条通知。需要最新数量时，其他 Mod 可以主动查询。

```lua
-- 库存 Mod，ID 为 cellar
local m = reqscript('anvilweave').mod('cellar', 1)
m:provide('stock', function(request, callerId) return {drinks=m:countItems{type='DRINK'}} end)
m:emit('changed', {drinks=m:countItems{type='DRINK'}})
```

```lua
-- 公告 Mod，ID 为 notice
local m = reqscript('anvilweave').mod('notice', 1)
m:listen('cellar', 'changed', 'report', function(data, senderId) m:log(data.drinks) end)
local ok, value = m:call('cellar', 'stock')
if ok then m:log(value.drinks) end
```

- 可以先订阅再启动发送方。消息同步投递，只发给当时的订阅者。按接收方 ID 和键的字典序回调，每人获得独立副本。同一来源、主题和键重复注册会替换旧监听。`m:unlisten('cellar', 'changed', 'report')` 取消自己的订阅。
- `m:emit(topic, data)` 使用发送者自己的 ID，返回成功数、失败数。没有订阅时返回 `0, 0`。递归或超限时额外返回原因。`m:call(providerId, service, request)` 返回 `true, reply` 或 `false, reason`。服务只返回一个值，`false` 和 `nil` 都可以是成功结果。`m:withdraw('stock')` 撤回自己的服务。
- 消息、请求和响应只允许 `nil`、布尔值、字符串、有限数字、连续数组或字符串键普通表。传单位或建筑 ID 即可。禁止游戏对象、元表、循环和混合键。最多嵌套 32 层表，展开后含根节点最多 4096 个值。非法参数会抛错。回调抛错或返回非法服务结果时，仅移除出错的监听或服务。
- 同一消息或服务不能在当前调用链里直接或间接重入。一次外层调用最多嵌套 16 层、运行 4096 个消息和服务回调。请避免在回调里反复扫描全图。

### 协调绘制和帧任务

两个 Mod 可约定相同的资源名，例如 `dwarf.pose`。启动动作时申请，绘制前检查，结束时释放。下面的 `drawPose` 由你的 Mod 实现。

```lua
local held, owner = m:claim('dwarf.pose', 20)
m:every('pose', 1, 'frames', function()
    if m:owns('dwarf.pose') then drawPose() end
end)
-- 动作结束时调用 m:cancel('pose') 和 m:release('dwarf.pose')
```

优先级是整数，默认 0，较高者持有，同分时 ID 字典序较小者优先。重复申请会更新优先级。未取得资源者继续等待，持有者退出后自动交接。`m:release(resource)` 也能撤回等待中的申请，返回是否有申请。`m:holder(resource)` 返回当前持有者 ID 或 `nil`。`aw.claims()` 返回按资源名排序的持有快照，字段为 `resource, owner, priority, waiting`。1.2 增加 `waiters` 数组，按优先级和 ID 列出 `id` 和 `priority`。整组是否能接手还取决于其他成员的可用性。

资源申请只协调遵守同一约定的 Mod。它不会拦截其他脚本或原生绘制，也不会像注册声明中的独占资源那样阻止整个模块加载。

### 同时申请多项资源

需要完整取得多项资源才能工作时，先检查 `aw.CLAIM_MANY_API == 1`。例如一个动作同时需要姿势和场景图层，使用同一份资源清单申请、检查和释放。

```lua
local slots = {'dwarf.pose', 'scene.layer'}
local held, owner, err, blocked = m:claimMany(slots, 20)
if err then m:log(err) end
-- 每次绘制前检查，排队期间会自动尝试接手
if m:ownsMany(slots) then drawScene() end
-- 功能结束或取消等待时执行 m:releaseMany(slots)
```

- 交接回调（含旧式 `onLost`、准备、释放和回滚）必须同步完成。抢占时挂起视为失败。显式释放和卸载仍会清理持有权。回调产生的外部副作用需要作者自行恢复。
- 成功返回 `true, 自己的 ID`。等待返回 `false, 当前阻塞者 ID, nil, 阻塞资源名`。交接被拒绝时返回 `false, 拒绝方 ID, 错误说明`，原有队列和持有权保持不变。
- 单项和整组共享优先级规则。框架按优先级从高到低依次分配，同分按模组 ID 字典序。每组必须全部可用才会分配，缺项时空闲成员可供其他模组使用。任一项被抢占，整组退回等待状态。其他申请释放后自动重新分配。
- 名称使用非空、无重复、下标连续的字符串数组，顺序任意。重复申请同一组可更新优先级，省略回调会沿用旧回调。同一模组可同时持有多个不重叠的组。改组前先撤回有重叠的旧申请，以免静默覆盖现有的单项或整组回调。
- `m:ownsMany(slots)` 只检查这份完整的组申请。`m:releaseMany(slots)` 可整组释放或取消等待，返回是否撤回了申请。单项 `owns` 和 `holder` 仍可查询组内成员，`release` 无法拆开一组。
- 可传入第三个参数 `onLost(names, nextOwners, reason)`。整组失去持有权时调用一次，此时查询仍返回旧状态。`names` 是排序后的数组，`nextOwners[资源名]` 为预计接手者 ID，空闲时为 nil。两者均为副本。原因及回调限制见下节。原持有者主动退出时，如果连带接手遭另一持有者拒绝，退出仍完成，拒绝方保留资源。再次申请涉及该资源的组即可重试。
- 多个旧持有者依次执行回调时，框架只能回滚自身记录。先前回调已执行的外部操作无法自动撤销，绘制器应在下一帧核对归属和自身状态。

`anvilweave claims` 和 Diagnostics 展示组成员及当前阻塞原因。`aw.claims()` 中持有者或等待者的 `resources` 字段给出完整组名列表。等待中的组还提供 `blocked_resource` 和 `blocked_by`。未被持有的成员不会单独占一行。

### 交接前停止原生绘制

从 1.1.1 起，`aw.CLAIM_API == 1` 表示支持 `m:claim(resource, priority, onLost)`。如果你的绘制器需要先释放原生资源，请检查此标志，或声明 `requires={anvilweave='^1.1.1'}`。旧版会忽略额外参数。下面的 `stopDrawing` 由你的 Mod 提供，成功时返回 `true`。

```lua
local held, owner, why = m:claim('dwarf.pose', 10, function(resource, nextOwner, reason)
    local ok, err = stopDrawing()
    if not ok then return false, err end
end)
if why then m:log(why) end
```

只有当前持有者失去资源时，框架才会同步调用一次 `onLost(resource, nextOwner, reason)`，调用期间仍显示旧持有者。没有继任者时 `nextOwner` 为 `nil`。重复申请可更新回调，省略回调时保留原函数。撤回等待中的申请不会触发回调。

| `reason` | 行为 |
| --- | --- |
| `preempted` | 优先级变化或其他 Mod 申请导致交接。原持有者继续排队。若回调抛错或返回 `false, reason`，本次变更取消，优先级和队列均保持原状，申请方收到 `false, 原持有者 ID, 错误说明`。 |
| `released` | 持有者调用 `release`。回调失败会报告错误，申请仍会撤销。 |
| `cleared` | 客户端清理、注册失效或地图卸载。即使回调失败也会清理。一起失效的等待者不会临时接手。卸载时 `nextOwner` 为 `nil`。 |

回调中只做必要的释放工作。不要再次修改资源申请、清理客户端或变更 Mod 注册。地图卸载时要塞接口可能已不可用。框架无法回滚原生操作，建议在下次绘制前检查 `m:owns(resource)` 并确认上次释放成功。

### 共用功能开关

```lua
-- 下例的 dailyReport 已在该 Mod 的 config 中声明为布尔值
m:feature('reports', 'Daily report',
    function(c) return c:config('dailyReport') end,
    function(c, enabled) c:configure{dailyReport=enabled} end)
```

读取函数必须返回布尔值。写入后读回应立即反映新状态，重复设置相同状态不会再次写入。`m:enabled(key)` 和 `m:setEnabled(key, bool)` 都返回实际状态。`m:removeFeature(key)` 只移除开关。开关直接读写 Mod 的状态，是否跨存档保留取决于 Mod。运行状态也可用 `m:isListening(event, key)` 读取，它查询 `m:on` 注册的内置事件，不查询 `m:listen` 的跨 Mod 消息。

## 1.2 性能监控与异常诊断

在要塞中运行 `anvilweave ui performance`，或在 Runtime 按 Ctrl-G。选择 Callback timing，按 Enter 开始计时。关闭面板，解除暂停并复现卡顿，随后重新打开面板停止计时。按 Ctrl-R 刷新。选中模组按 Enter 查看具体回调，再按 Ctrl-G 返回总榜。直接定位可用 `anvilweave ui performance dwarf_talk`。

控制台运行 `anvilweave performance` 查看排名和近期错误，`anvilweave performance dwarf_step` 查看 Walking 的回调。进入单模组视图只会筛选报告，开始和停止计时均对全部接入模组生效。

| 指标 | 怎么读 |
| --- | --- |
| Self time | 按累计自身耗时排序。若 A 用了 20 ms，其中调用 B 的服务占 15 ms，分别记给 A 5 ms、B 15 ms。 |
| Self mean / Self peak | 单次自身耗时的均值与最大值。峰值很低但累计高时，可以先查调用频率。 |
| Slow calls | 单次自身耗时达到 10 ms 的次数。这个阈值用于定位耗时回调，无法单独判定掉帧原因。 |
| Timed errors | 计时期间回调失败的次数。 |
| Recent error sources | 当前保留的出错回调数。按模组和回调标签合并，显示最近一条错误的首行及累计次数。计时关闭时仍会记录。 |

错误摘要只保留最近 32 个不同的出错回调，每条最多 320 字节，超出后淘汰最久未报错的记录。再次出现时重新计数。回调失败后原有隔离逻辑仍生效，修复后需要重新注册。完整调用栈可在 DFHack 日志中查看。分享前检查错误文本和本机路径。

### 控制计时与读取快照

1.2.1 起可用 `anvilweave performance anvilweave` 或 `aw.performance('anvilweave')` 检查 `behavior.sample`。每轮共享定时采样记录一次。`total_ms` 包含本轮派发的监听回调，`self_ms` 扣除这些嵌套回调。订阅时初始化、两轮之间的主动查询及原生工作完成通知不计入该项。若采样失败，错误摘要会保留，只要仍有订阅，下轮会自动重建基准。

在要塞中运行 `anvilweave profile start`，让目标功能运行一段时间，再用 `anvilweave profile stop` 查看累计结果。`anvilweave profile` 只查看，`anvilweave profile reset` 清空全部计时与错误摘要，保持当前启停状态。计时默认关闭，重复启动会延续上次的统计，卸载地图时停止并清空。数据仅保存在本次地图会话的内存里。

`aw.profile()` 或 `aw.profile('start')`、`aw.profile('stop')`、`aw.profile('reset')` 返回 `active, rows`。按总耗时降序列出已完成的回调，字段为 `owner, label, calls, errors, total_ms, max_ms`。最多分别统计 512 个标签，其余合并到 `*/other`。记录共享公民采样器及本库调度的内置事件、消息、服务、计时器和分帧任务。计时使用 Lua `os.clock`，包含嵌套调用，短回调可能显示 0 ms。不能据此推算整帧或原生渲染耗时。

```lua
local aw = reqscript('anvilweave')
if aw.PERFORMANCE_API == 1 then
    local report = aw.performance('harvest')
    for _, row in ipairs(report.callbacks) do
        print(row.label, row.self_ms, row.slow, row.errors)
    end
end
```

`aw.performance(id)` 返回独立快照，省略 ID 包含全部计时记录。`owners` 和 `callbacks` 按自身耗时降序排列，`failures` 按最近报错顺序列出 `owner, label, message, count`。报告、模组行和回调行都有 `calls, errors, self_ms, self_max_ms, slow`。回调行另有 `total_ms, max_ms`，保留嵌套耗时。`active` 和 `slow_ms` 表示全局开关和慢调用阈值。`overflow` 为真时，部分计时已合并，可用 `aw.performance('*')` 查看合并项。报告中没有某模组的计时记录，只表示尚未采集到可单独归属的调用。

## 1.2 公民行为与状态

打开 `anvilweave ui behavior` 查看公民，按 Ctrl-R 刷新。`anvilweave behavior` 输出人数和采样情况。两条命令末尾都可以加公民的数字 ID。若只需判断某一刻的状态，直接查询即可。需要在动作开始时播放动画，可以在读档后订阅事件。

```lua
local m = reqscript('anvilweave').mod('my_animation')
m:on('unit.work.start', 'pose', function(e) m:log(e.unit_id..' '..e.job) end)
```

可选接入时先检查 `aw.BEHAVIOR_API == 1`，其中 `aw` 为 `reqscript('anvilweave')`。在接入时先用 `m:unitsWithState('working')` 初始化已经开工的公民，再监听 `unit.work.start`、`unit.work.change` 和 `unit.work.stop`。停用时逐项调用 `m:off(event, 'pose')`。每次读档都要重新获取客户端和订阅。

### 查询

| 接口 | 返回值 |
| --- | --- |
| `m:unitState(target)` | 根据数字 ID 或单位对象查一名公民。未找到或位置无效时返回 nil。 |
| `m:unitsWithState(which)` | 按单位 ID 升序返回快照数组。省略参数或传 `'all'` 查看全部，也支持 `'moving'`、`'working'`、`'assigned'`、`'talking'`、`'socializing'` 和下表的四种生活状态。 |
| `m:isMoving(target)`、`m:isWorking(target)` | 布尔值，未找到时返回 false。 |
| `aw.behavior()` | 当前地图的 `active`、目标间隔 `interval`、后台采样次数 `samples`、已分发的采样变化数 `events`、最近读取的游戏刻 `tick` 和情绪扫描开关 `emotions`。一个变化供多个监听器使用时只计一次。原生完成通知单独处理。 |

快照包含 `id`、`tick`、`position={x,y,z}`、`moving`、`working`、`assigned` 和 `activity`。方向 `direction`、任务 `job`、任务编号 `job_id`、分类 `category` 和生活状态 `life` 可能为空。`activity` 依次优先显示 `moving`、`working`、生活状态、`assigned`、`none`。例如赶往农田时，`assigned` 与 `moving` 都可为 true，`working` 为 false。`none` 表示没有观察到上述状态。

同一游戏刻的各次查询共用一次公民读取。`unitState` 和 `unitsWithState` 每次返回独立快照。1.2.1 起，八种 `is…` 状态判断和 `stress` 只取所需字段，省去复制位置、交谈对象和社交成员名单的开销。查询和打开面板都不会启动后台采样。查询之间若间隔超过 6 刻且没有采样器，将重新建立位置基准。

### 事件

| 事件 | 触发条件 |
| --- | --- |
| `unit.move.start`、`unit.move.stop` | 进入或离开移动状态。依据 Move 动作或相邻格位移判断，落地时已在执行任务动作则优先识别该动作。 |
| `unit.move.step` | 两次采样的坐标相邻。一次越过多格时不补发路径。 |
| `unit.move.turn`、`unit.move.zchange` | 移动中已知方向发生变化，或相邻移动跨越楼层。方向用 N、NE 等八方位，垂直移动用 UP、DOWN。 |
| `unit.job.change` | 当前任务的编号或类型变化，包括接取、失去任务和生活类任务。 |
| `unit.work.start`、`unit.work.stop` | 开始或离开可识别的劳动状态。判断依据是任务分类和 Job 或 JobRecover 动作。相同任务短暂缺少动作时最多延续 6 刻。 |
| `unit.work.change` | 前后两次均在工作，任务编号或类型改变。此时只发送一次工作切换，另有任务变化事件。 |
| `unit.work.complete` | 收到 `job.completed` 且任务属于已识别的劳动类别，能确认执行者是活跃公民。任务消失或停止工作本身不会触发完成。 |

所有事件都带 `event`、`unit_id`、`tick`、`source`，有任务时提供 `job_id`、`job`，可识别时提供 `category`。分类示例有 `mining`、`hauling`、`farming`、`construction`、`manufacturing` 和 `reaction`。进食、睡眠等生活任务以及未分类任务不会仅因存在 Job 动作被计为劳动。

采样事件的 `source` 为 `sample`，还包含 `previous_tick`、`from` 和 `to` 两个坐标表、`moving`、`working`，以及可选的 `direction`、`previous_direction`、`previous_job_id`、`previous_job` 和 `previous_category`。`unit.work.stop` 的任务字段指刚停止的工作。完成通知的 `source` 为 `job.completed`，不附带推测的位置或方向。监听器收到各自独立的 Lua 数据，可直接保存数字 ID，稍后通过 `m:unit(id)` 重新查找。

首次开始采样或第一次看到新公民时只建立基准。离开可观察范围不会补发停止事件。有移动或说话监听时每 3 游戏刻采样，只有需求监听时每 30 刻采样，其他组合每 6 刻采样。即使共用更快的定时器，需求阈值仍至少间隔 30 刻检查一次。暂停时游戏刻不推进，最后一个采样监听移除后定时器停止。单独监听完成通知无需轮询。短于采样间隔的动作可能被跳过，精确计数请优先使用适合该任务的原生通知。

### 进食、饮酒、睡眠和休息

先检查 `aw.LIFE_API == 1`。例如要在公民入睡时隐藏头顶文字，可在读档后订阅 `unit.sleep.start`，用 `unit.sleep.stop` 恢复显示。初次加载时用 `m:unitsWithState('sleeping')` 读取已经入睡的公民。

| `life` 或筛选参数 | 查询 | 开始和停止事件 | 游戏任务 |
| --- | --- | --- | --- |
| `eating` | `m:isEating(id)` | `unit.eat.start`、`unit.eat.stop` | Eat |
| `drinking` | `m:isDrinking(id)` | `unit.drink.start`、`unit.drink.stop` | Drink、DrinkItem，包含饮水 |
| `sleeping` | `m:isSleeping(id)` | `unit.sleep.start`、`unit.sleep.stop` | Sleep |
| `resting` | `m:isResting(id)` | `unit.rest.start`、`unit.rest.stop` | Rest |

判断要求公民没有移动动作，且该任务的执行计时已为正。睡眠还要求昏睡计数为正。赶去取餐、前往床铺、帮别人送水和普通闲置均不会仅凭任务分配触发开始事件。

```lua
local m = reqscript('anvilweave').mod('my_dialogue')
m:on('unit.drink.start', 'toast', function(e) m:log('Drinking '..e.unit_id) end)
```

停止事件的 `life`、`job` 和 `job_id` 指向刚停止的行为，`previous_life` 记录上次采样的生活状态。切换生活任务时先发送旧任务停止，再发送新任务开始。中断也会产生停止事件，因此不能用它统计实际消耗的食物或酒水。

### 交谈、社交、情绪和压力

先检查 `aw.SOCIAL_API == 1`。例如只在确认说话对象时记录对方 ID，可以在进入要塞后订阅一次。

```lua
local m = reqscript('anvilweave').mod('my_dialogue')
m:on('unit.talk.start', 'speaker', function(e)
    if e.target_id then m:log(e.unit_id..' -> '..e.target_id) end
end)
```

| 事件 | 含义与字段 |
| --- | --- |
| `unit.talk.start`、`unit.talk.stop` | 一次 Talk 动作开始或结束。`action_id` 标识动作，`choice` 是可用的游戏选项名，`mode` 说明能确认的交谈信息。 |
| `unit.social.start`、`unit.social.stop` | 某名公民进入或离开至少有两名可识别成员的 Socialize 活动。`participant_ids` 包括该公民，也可能包括访客。停止时返回离开前的名单。 |
| `unit.social.change` | 该公民仍在同一活动中，成员发生改变。比较 `previous_participant_ids` 与 `participant_ids`。已合并重复身份，列表按单位 ID 排序。 |
| `unit.stress.change` | 压力数值改变，提供 `stress`、`previous_stress` 和差值 `delta`。正值表示压力增加。 |
| `unit.stress.category` | DFHack 的压力等级改变。`stress_category` 和 `previous_stress_category` 的取值从 0 到 6，0 对应 Miserable，6 对应 Ecstatic。同一次采样可能也有数值变化通知。 |
| `unit.emotion.new` | 观察到新的、有时间戳的原始情绪记录。字段有 `emotion`、`thought`、`subthought`、`strength`、`severity`、`year`、`year_tick` 以及该公民上次检查时的 `last_scan_tick`。 |

说话和社交事件使用 `activity_id` 与 `activity_event_id` 标识活动。`mode` 为 `monologue` 时是独白。能在同一场对话中确认说话人和明确目标时为 `direct`，此时才有 `target_id`。已确认对话但目标不明时为 `conversation`，无法匹配有效对话时为 `unknown`。DwarfTalk 的 `dialogue.delivered` 消息单独提供已送达对话的参与者、首位说话人和轮数等信息。两种接口均不提供台词正文。

同一个 Socialize 活动可以有多名公民，每名公民分别收到成员变化事件。参与名单无法证明两个人正在互相说话。不要把每个公民的通知都计作一场新聚会。

| 查询 | 返回值 |
| --- | --- |
| `m:isTalking(id)`、`m:isSocializing(id)` | 当前是否执行说话动作或参与上述社交活动。两者独立于移动、工作和生活状态。 |
| `m:unitState(id)` | 快照新增 `talking`、`socializing`、`stress` 和 `stress_category`。有说话或社交活动时提供独立副本 `talks` 和 `social_groups`。 |
| `m:stress(id)` | 当前压力值和 DFHack 等级两个返回值。缺少公民或人格数据时返回 nil。 |
| `m:latestEmotion(id)` | 按游戏年月与刻数选出的最近一条原始情绪记录，找不到时返回 nil。此查询不会启动后台扫描。 |

只有订阅 `unit.emotion.new` 才启动情绪轮询，每轮最多检查 8 名公民。读档时已有的记录、回忆和没有有效日期的记录会跳过。记录重新排序或强度自然衰减不会重复通知。同一刻相同类型和原因的记录按出现次数区分。后来加入的监听器也从自己的订阅时刻开始。扫描有延迟，已经移除或晚写入的较旧记录可能漏掉。`tick` 和坐标对应观察时刻，原始情绪的发生时间以 `year`、`year_tick` 为准。

## 1.3 公民关系与近期接触

在加载要塞后查询。可选接入时先检查 `aw.RELATIONSHIP_API == 1`。参数使用单位 ID 或单位对象。只返回本次公民名单中能与历史人物双向核对的对象，访客、外地亲友和未能解析的人物不在结果中。

```lua
local m = reqscript('anvilweave').mod('my_dialogue')
local friends = m:relationships(id, 'friend')
local family = m:relationships(id, 'family')
local contacts = m:recentContacts(id, 600)
local pair = m:relationship(id, other_id)
if pair and pair.partner then m:log('Partner #'..pair.unit_id) end
```

| 接口 | 返回值 |
| --- | --- |
| `m:relationship(a,b)` | 以 a 为起点、b 为对象的独立快照。两人相同或任一人不在范围内时返回 nil。有效的两人即使没有已确认的关系也有快照。 |
| `m:hasRelationship(a,b,kind)` | 指定标签是否成立。未确认或不在范围内时为 false。 |
| `m:relationships(a,kind)` | 按对象 ID 升序返回匹配项。省略 kind 列出有以下任意标签的公民，每人一行。无匹配时得到空数组。 |
| `m:recentContacts(a,max_age)` | 默认最近 1,200 刻。可传 0 至 403,200 的整数，包含边界。按接触时间从近到远排列，同刻按对象 ID 升序。`m:relationships(a,'recent')` 使用默认窗口。 |

快照包含 `source_id`、`unit_id` 和下列布尔标签。每个标签都可作 kind。关系可以重叠，例如同时是恋人和朋友。缺少证据时标签为 false，请勿据此断定二人互不认识。

| 标签 | AnvilWeave 的判定规则 |
| --- | --- |
| `mother`、`father`、`child` | b 是 a 的母亲、父亲或子女。要求父母与子女记录相互对应。 |
| `sibling`、`family` | 同母或同父即为兄弟姐妹，父母可以不在本要塞。相互冲突的同类父母记录不参与推断。family 包括父母、子女和兄弟姐妹。 |
| `spouse`、`lover`、`partner` | 当前配偶或恋人须有双向链接。配偶记录还要排除前任、已故及单位配偶 ID 冲突。partner 包含两者。重复的相同链接合并。 |
| `friend` | 双方对彼此的分数均至少为 50，且都没有明确的个人仇怨。 |
| `enemy` | 双方各自有明确的个人仇怨或分数低至 −75 及以下。单向敌意、普通竞争、阵营敌对均不足以认定。 |
| `recent` | 双方见面次数均大于零，最后接触日期完全一致且在查询窗口内。群体活动中也会有接触记录，不能据此认定一对一交谈。 |

`score` 为 a 对 b 的 `hf_visual.core.love` 分数，`reverse_score` 方向相反。分数范围为 −100 至 100，缺失或越界为 nil。`grudge` 和 `reverse_grudge` 表示对应方向存在明确的仇怨标记。同方向有多条视觉记录时不采用那一侧的分数、仇怨和时间。`contact_age` 是距双方上次确认接触的游戏刻数，超出窗口仍会保留，日期无效、未来、单方缺失或双方不符时为 nil。

本接口不写入游戏，不注册定时器。按需建立公民索引、亲属和接触记录，同一游戏刻内多个模组共用。新刻下次查询时更新，地图卸载时清空。同一刻手动改变底层记录后，可调用 `aw.invalidateCache()`。公开快照只含普通值，修改返回结果不会改变缓存。全要塞逐人查询可能耗时，建议按需要查询选中的公民。

## 1.12 公民互动协调

进入要塞后，检查 `aw.INTERACTION_API == 1`。两个或多个模组可以共同协调由谁发起互动、哪些公民正在参与以及何时释放。前置库只管理使用此接口的模组。原生工作、寻路、属性、说话内容和绘制权限仍由游戏或各自的模组管理。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('social_example')
local id, why, who, owner = m:interact('greeting', {first_id, second_id})
if not id then m:log(why) end
```

将 first_id 和 second_id 换成当前要塞中的单位编号。也可以把双人条件触发器的事件直接传入。下面的例子在两名好友保持邻近 30 刻后申请互动。

```lua
m:trigger('meet', {near={radius=4, relation='friend'}, hold=30, spread=true},
    function(e) m:interact('greeting', e, {duration=60, cooldown=300}) end)
m:on('interaction.start', 'notice', function(e)
    m:log(e.owner..' started '..e.kind..' #'..e.id)
end)
m:on('interaction.end', 'cleanup', function(e)
    m:log(e.kind..' #'..e.id..' ended '..e.reason)
end)
```

### 申请和释放

- `m:interact(kind, people, options)` 接受 1 到 64 个字符的模组键作为互动类型，类型由发起者定义。people 接受双人触发器事件，或按角色排列的 2 到 16 名公民列表。可用单位编号、单位或带 id 的表。提供 histfig_id 时校验历史人物身份。禁止重复编号和稀疏列表。
- 默认 `duration=60`、`radius=4`、`cooldown=0`。时长为 1 到 403200 游戏刻，冷却为 0 到 403200 刻，半径为 0 到 32767 格，均为整数。参加者须是当前活跃、清醒、位置有效且拥有历史人物编号的公民，位于同一层。任意两人间切比雪夫距离均不能超过 radius。距离检查不考虑墙或通路。
- 成功返回互动编号。每人同时只能加入一次互动，先成功的请求保留所有人。申请失败不会占用任何人，也不会自动排队。失败返回 `nil, reason, unit_id, owner`，后两项视原因提供。busy 表示已占用，cooldown 表示发起模组对该人的冷却未结束。其余原因包括 unavailable、unconscious、replaced、out_of_range、timer_error 和 notifying。参数错误直接报错。
- `m:isInteracting(unit)` 返回布尔值，忙碌时另返回发起模组 ID 和互动编号。`m:interactionFor(unit)` 返回独立快照，空闲返回 nil。查询的是前置库的参与状态。活动期间共用一个按需计时器，每 6 刻或更早的到期时点核对在场、身份、意识和距离。最后一组结束后移除计时器。
- `m:finishInteraction(id)` 提前完成，`m:cancelInteraction(id)` 取消。仅发起者有权操作。成功返回 true，失败返回 false 和 inactive 或 not_owner。按时或提前完成才产生冷却，按发起模组及公民计算。其他模组在释放后可立即申请。

### 事件和诊断

开始和结束事件向订阅者提供独立的纯 Lua 快照。常用字段为 event、id、owner、kind、participant_ids、histfig_ids、unit_id、partner_id、started、expires、duration、radius、cooldown 和 tick。两个列表一一对应，unit_id 与 partner_id 是前两人。结束事件的 reason 区分 completed、cancelled、cleared、rewind、人员失效和检查失败等原因，相关公民见 reason_unit。所有事件均在参与状态更新后发送。回调内可以取消自己的互动，结束通知会排在本轮开始通知后。回调内申请新互动返回 notifying，可使用 `m:after` 在后续游戏刻申请。

`m:clear()`、注销和依赖失效会清理该模组的互动与冷却。地图卸载静默清空状态，互动编号不用于跨存档追踪。运行 `anvilweave ui interactions [mod_id]`，Ctrl-F 搜索类型、编号或原因，Ctrl-R 刷新，Ctrl-G 取消模组筛选。控制台使用 `anvilweave interactions [mod_id]`。

`aw.interactions([mod_id])` 返回 tick、active、recent 和 counts。active 按互动编号排列，recent 在全地图范围保留最近 128 条记录，按时间倒序，可查看 busy 的 blocked_by 和 blocking_id。counts 包含 started、completed、interrupted 和 rejected，历史条目滚动后仍保留本地图累计数。

安装示例包后运行 `anvilweave-demo interactions` 启用好友、关怀、烹饪和酒馆规则，`anvilweave-demo uninteract` 结束示例。示例独立运行。联测中的 DwarfTalk 0.79 开发版会让被占用的人暂缓发言，在已核实的对白送达时为仍在附近的人申请 30 刻的互动。聊天文本和 AI 配置不会写入互动记录。Dwarf Actions 与 Dwarf Walking 沿用原有的绘制权限分配。

## 1.11 分批采样与规则耗时

已使用 `trigger` 的模组照常运行。两条规则在同一轮检查同一公民时，如果匹配条件和绑定身份一致，可以共享匹配结果。双人规则还会核对之前保留的伙伴身份。不同模组独立维护等待、压力基准、冷却和已触发状态，各自获得独立的事件表。先登记的规则没有投递优先权。登记基线和不同时刻的样本分开计算。

对覆盖全要塞的规则，可选用 `spread=true` 分批检查。以下写法也能在 1.10 使用。1.10 不会收到新参数。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_social')
local rule = {near={radius=4, relation='friend'}, hold=30, cooldown=300}
if aw.SAMPLING_API == 1 then rule.spread = true end
m:trigger('company', rule, function(e) m:log(e.unit_id..' near '..e.partner_id) end)
```

默认仍在同一轮检查整条规则。分批选项适用于未指定主体 unit 的规则，可以指定 near.unit。每个 30 刻周期开始时，按公民编号排序，按每批约 32 人计算批数，最少 1 批，最多 5 批。143 名公民分成 5 批，每批 28 或 29 人。分批时共用行为采样器，必要时将采样间隔缩短到 6 刻，已经以 3 刻运行时维持原频率。只启用少量简单规则时，增加全体居民采样次数可能带来额外开销。

每批在同一游戏刻读取主体和附近的所有公民。名单稳定时每人每 30 刻检查一次，登记后第一批可早于第 30 刻。回调按实际采样刻投递，批内按主体编号排序。hold 与 cooldown 仍以游戏刻计。新居民在下次建立名单后参与，重分批可能改变个人采样时点。间隔内的短暂变化可能漏掉。遇到迟到的采样会一次处理已到期的批次。需要同步比较全体公民时保持默认设置。

### 定位耗时规则

1. 进入要塞，运行 `anvilweave-demo triggers` 或启动自己的规则。
2. 运行 `anvilweave profile start`，推进游戏后执行 `anvilweave profile stop`。计时按当前地图开启，包含所有模组。
3. 用 `anvilweave ui triggers [mod_id]` 查看每条规则的批数、下次计划刻、检查与复用次数、平均和峰值耗时。Ctrl-R 刷新。控制台可用 `anvilweave triggers [mod_id]` 或 `anvilweave performance [mod_id]`。Performance 页也会列出规则。
4. 规则批次用时达到 3 毫秒会标记并给出建议。可尝试分批、缩小半径或限定主体。行为采样器和其他回调仍使用 10 毫秒慢调用阈值。用 `anvilweave profile reset` 重置统计和诊断，规则本身继续运行。

`aw.triggerStats([mod_id])` 与 `aw.performance([mod_id]).triggers` 都返回当前规则的快照。除 1.10 字段外，每条增加 spread、parts、population、next_tick、cost 和可选的 advice。匹配人数合并各批最近一次的状态，population 是最近采样时可见的公民总数。next_tick 是计划时点，实际以共用采样器为准。

| cost 字段 | 含义 |
|---|---|
| batches、checked | 重置后执行的批次、检查的主体总数，排除登记基线。关闭计时时仍统计。 |
| evaluated、reused | 实际计算匹配和复用结果的次数，两者相加等于 checked。 |
| timed、total_ms、peak_ms | 开启计时期间记录的批次数、累计和峰值毫秒。平均值用 total_ms 除以 timed，timed 为零时没有计时数据。 |
| slow、slow_ms | 达到批次阈值的次数及阈值毫秒。 |

规则耗时包括匹配、计时状态更新和待投递事件整理，已计入 `behavior.sample` 自身时间。共享计算耗时记在先计算的规则上，复用方仍有更新自身状态的成本。回调函数单独计时。耗时低于计时器分辨率时可能显示 0。

## 1.10 公民条件触发器

进入要塞后，使用 `m:trigger(key, rule, fn)` 登记一条规则。可选依赖用 `aw.TRIGGER_API == 1` 检测。下列规则相互独立，提醒只写入 DFHack 控制台。阈值是示例参数。

```lua
local m = reqscript('anvilweave').mod('fort_watch')
local function hint(e) m:log(e.key..' #'..e.unit_id) end
m:trigger('rest', {working=true, fatigue={min=10000}, hold=60, cooldown=1200}, hint)
m:trigger('company', {unit=42, near={radius=3, relation='friend'}}, hint)
m:trigger('support', {alone=4, hold=300, stress_gain=1000}, hint)
m:trigger('practice', {working=true, job='PrepareMeal', skill={name='COOK', min=6},
    near={radius=4, working=true, job='PrepareMeal', skill={name='COOK', max=2}}}, hint)
m:untrigger('rest')
```

将 42 换成当前要塞的公民编号。工作、疲劳、压力和独处都是采样时观察到的条件。附近好友和两名正在烹饪的公民可作为互动候选人，是否发生实际交谈或教学需另行确认。

| 条件 | 含义 |
|---|---|
| `unit` | 可选的在场公民编号或单位。登记时绑定编号及历史人物身份，省略时逐人判断。 |
| `moving`、`working`、`assigned`、`talking`、`socializing`、`eating`、`drinking`、`sleeping`、`resting` | 布尔值。已有任务可用 assigned，实际执行工作可用 working。 |
| `job` | 当前任务的 DF 枚举名，区分大小写。 |
| `hunger`、`thirst`、`fatigue`、`exhaustion`、`stress`、`social`、`entertainment` | 取值与 `m:need` 相同。使用 `{min=下界, max=上界}`，至少提供一侧，含边界。缺少读数时条件不成立。 |
| `skill` | `{name='COOK', min=6}` 等。按原始等级比较，可指定 min、max 或两者。有技能表但尚未训练按 0 级，无法读取技能表则不匹配。 |
| `alone` | 同层切比雪夫距离不超过给定格数的范围内没有其他被采样公民。 |
| `stress_gain` | 可选的正整数。主体从本轮条件开始成立时起，压力净增量至少达到该值才投递。与 hold 同时检查。条件中断、伙伴改变或缺少压力读数都会重置基准。回调的 stress_gain 是实际增量。此选项须与其他条件配合。 |
| `near` | 必填 radius，可附加 unit、上述状态、任务、需求、技能与 `relation` 关系条件。关系方向从本人到伙伴，取值与关系查询相同。同层距离含边界，排除本人。不得与 alone 并用或嵌套。 |
| `hold`、`cooldown` | 非负整数游戏刻，默认 0。分别为全部条件需连续成立的时间、同一公民两次触发的最小间隔。 |

同一层的条件须全部满足。规则至少包含一项实际条件。登记时复制参数并建立基线，首次回调最早在下一次规则采样发生。每 30 个游戏刻检查一次，复用行为采样器。暂停不计时，采样间发生并结束的短暂变化可能漏掉。原本已满足的条件从登记时开始计时。条件仍成立时只发一次，冷却结束本身不会重发。若条件在冷却中重新成立，持续到等待与冷却均满足时触发。

near 为每位主体选一名伙伴。优先保留仍合格的伙伴，否则按距离再按编号选取，换人重新累计 hold。冷却跟随主体。全体监测时双方都合格可各触发一次。需要固定观察方向时指定主体 unit。半径只表示距离，未判断墙壁、路径和房间。公民离开采样名单、身份改变或游戏刻回退会中断计时。

回调收到独立快照。字段有 `event='unit.trigger'`、`source='sample'`、`key`、`tick`、`since`、`duration`、`unit_id`、`histfig_id`、可选 job 和 category。双人规则另含 `partner_id`、`partner_histfig_id`、`distance`。可在回调中使用 `m:post`。同一批次先计算匹配结果再投递，单条规则内按主体编号升序。回调出错时停止该规则并记入性能诊断。

同一模组同名登记会替换旧规则并重新计时。不同模组可使用同名规则。`m:untrigger(key)` 返回是否已移除，`m:clear()`、注销和卸载地图也会清理规则。状态不写入存档。最后一个行为类订阅解除后停止采样。

运行 `anvilweave ui triggers [mod_id]`，Ctrl-F 搜索条件，Ctrl-R 刷新，Ctrl-G 取消模组筛选。控制台用 `anvilweave triggers [mod_id]`。代码用 `aw.triggerStats([mod_id])` 获取当前规则快照。每条含 owner、key、description、tick、interval、hold、cooldown。matched 是匹配人数，分为 waiting（等待确认或持续时间）、cooling（只等冷却）和 latched（本轮已触发）。fired 是累计触发次数，last 记录最近一次的 tick、unit_id、duration 和可选 partner_id。

## 1.9 事件优先级与调度

通过 `aw.DISPATCH_API == 1` 检测支持。在要塞内运行 `anvilweave ui events [mod_id]`，Ctrl-F 搜索话题、模组名或原因，Ctrl-R 刷新，Ctrl-G 取消模组筛选。控制台使用 `anvilweave events [mod_id]`。执行 `anvilweave-demo events` 后推进一个游戏刻，可查看合并三次更新的效果。

### 将一条消息放入队列

```lua
local m = reqscript('anvilweave').mod('my_mill')
m:post('flour', 2, {key='today', mode='sum', priority=2, ttl=120})
```

接收端沿用 `listen`。以下代码应在投递前登记。发布者名称由前置库提供，其他模组用同名话题或键时互不覆盖。

```lua
local log = reqscript('anvilweave').mod('my_log')
log:listen('my_mill', 'flour', 'count', function(amount, sender) print(sender, amount) end)
```

- `post(topic,payload[,opts])` 在提交时复制普通数据，最早下一个游戏刻投递。未传 key 时每次单独排队。有 key 时按照发布者、话题和 key 匹配待发消息。`latest` 默认保留最新值，`first` 忽略后续重复，`sum` 累加有限数值。已有消息不能中途切换合并方式。合并保留最早的排队时间和期限，优先级只升不降。重复被忽略时原值不变。
- 成功返回 `queued`、`merged` 或 `duplicate`。每个模组最多 64 条，总计 256 条。满载时新增请求返回 `nil, 'owner_full'` 或 `nil, 'queue_full'`，已有键仍可合并。无效参数会报错。话题和键沿用 ID 规则，上限为 120 字节。
- `priority` 为 0 到 3 的整数，默认 1，数值越大越优先。`ttl` 为正整数，默认 1,200 个游戏刻。在第 ttl 刻仍可投递，超过后标记过期。普通轮次先处理下一次调度前会过期的消息，再按优先级、等待时间和入队顺序排列。每 4 次投递尝试中有 1 次留给等待最久的合格消息。有限的期限和预算仍可能让消息错过投递机会。
- 所有模组共享一个按需启动的游戏刻计时器。每刻最多尝试 8 条，每条结束后检查 2 毫秒预算，不中断正在运行的回调。暂停期间不会推进。重新入队的新消息等到下一刻。监听者以投递时为准，各自拿到独立数据。同步的 `emit` 仍立即执行。
- `m:cancelPost(topic,key)` 取消自己的待发消息，返回是否找到。按键取消只适用于带 key 的消息。`m:clear()`、撤销依赖和卸载地图都会清理相应队列。队列只在当前会话有效。

### 使用自己的发言间隔或冷却时间

有自己的消息队列时，只把当前满足所有条件的候选项交给 `m:pickEvent(rows,turn,window)`。每项为 `{age=已等待时间,ttl=最长等待时间,priority=优先级}`，同一次调用使用相同的整数时间单位。最多 256 项，turn 从 1 开始，window 是下次机会前的时间。返回原数组的索引和 `deadline`、`priority` 或 `oldest`，全部过期时返回 nil。调用者负责发言、更新轮次和移除原始记录。

```lua
local i, why = m:pickEvent({{age=41, ttl=60}, {age=57, ttl=60, priority=3}}, 1, 6)
-- i == 2
m:recordEvent('chat', 'delivered', {key='pair.42', age_ms=57000, reason=why})
```

`recordEvent(topic,outcome,info)` 用来报告自管队列的结果。`age_ms` 是必填的非负整数，可选字段为 key、priority、reason、blocked、pending。pending 填本次处理后该话题剩余的条数。面板的 AW 显示前置库直接管理的待发条数，Reported 汇总各话题上次报告的待发条数。文本标识 key、reason、blocked 最多 120 字节，不要填写消息内容。可用结果为 queued、merged、duplicate、delivered、expired、cancelled、rejected、failed、unhandled、partial、dropped。

`aw.dispatchStats([mod_id])` 返回独立快照。pending 列出前置库管理的待发消息。topics 按模组、话题和时间单位汇总，最多保留最近使用的 256 组，每组有 counts、last 和最近一次损失 last_drop。recent 保留最近 128 条变化记录。原生队列用 ticks，自管队列的报告用 ms。未记录载荷。最近一次阻塞条件和最终移除原因分开显示。换地图后这些诊断清空。

## 1.8 技能、职业与经验

检查 `aw.SKILLS_API == 1` 即可使用。打开 `anvilweave ui behavior` 选中公民，按 Ctrl-S 查看职业与技能，Ctrl-F 搜索技能名或标识，Ctrl-R 刷新，Ctrl-G 返回。控制台可运行 `anvilweave skills <单位 ID>`。

```lua
local m = reqscript('anvilweave').mod('my_guild')
local p = m:profession(unit_id)
local best = m:bestSkill(unit_id)
local cook = m:skill(unit_id, 'COOK')
local gap, a, b = m:skillGap(unit_id, other_id, 'COOK')
local key = m:jobSkill('PrepareMeal')
local candidates = key and m:workersFor(key, 3)
m:on('unit.skill.levelup', 'learning', function(e) print(e.unit_id, e.skill, e.previous_level, e.level) end)
m:on('unit.profession.change', 'trade', function(e) print(e.unit_id, e.previous_profession, e.profession) end)
```

人物参数接受单位或单位 ID。读取时按游戏刻缓存普通 Lua 数据，返回副本。暂停期间手动修改游戏数据后可用 `aw.invalidateCache()` 重新查询。

- `profession` 返回 `profession` 和 `profession2` 的原始职业标识、主职业编号 `profession_id`、显示名称 `title` 及自定义名称 `custom`。职业与当前指派的工作分别读取。
- `skills` 按原始等级、当前级经验降序列出已记录技能，同分按技能编号升序。`bestSkill` 取第一项，空列表返回 nil。无当前灵魂或数据不可用时技能查询返回 nil。
- `skill` 用 `df.job_skill` 标识查询。每项有 `skill`、`skill_id`、`label`、`unit_id`、`histfig_id`、`tick`、`level`（原始等级）、`effective`（DFHack 当前有效等级）、`rusty`（生疏程度）、`experience`（当前级经验）和 `total_experience`（累计经验）。无记录时 `trained=false`，原始等级和经验为 0。已经有零级记录时 `trained=true`。只在游戏提供对应信息时返回等级名称 `rank` 和升级所需的本级经验总额 `next_xp`，超出名称表的原始等级照常保留。
- `skillGap(a,b,key)` 返回 a 减 b 的原始等级差和双方读数，任一方缺失时返回 nil。标识区分大小写，未知标识报错。
- `jobSkill(job)` 根据 `df.job_type` 静态信息查主技能。未指定或涉及不同材料技能时返回 nil，可由调用者直接指定技能。`workersFor(key[,limit])` 只列有等级或经验、存活、活跃、心智正常且职业允许分配劳动的成年公民，技能关联劳动时还检查劳动资格。按有效等级、原始等级、当前级经验降序，最后按单位编号升序。此查询不检查当班、路径、工具或当前分工，也不会派工。
- 订阅后与行为系统共用采样器。每位公民约每 120 刻检查一次，已有高频监听时分四组轮询。首次观察和重新加载只建立基线。升级事件合并两次观察间原始等级的净增加，提供 `skill`、`skill_id`、`previous_level`、`level`、`delta`。职业事件只比较主职业标识。两者均含 `unit_id`、`histfig_id`、`tick`、`previous_tick`。短暂变化可能漏报。恢复生疏惩罚、改称号不会触发事件。使用 `m:off('unit.skill.levelup','learning')` 等取消订阅。

## 1.7 性格、喜恶与兴趣

检查 `aw.PERSONALITY_API == 1` 后即可调用。进入 `anvilweave ui behavior`，选中公民按 Ctrl-K 查看偏好和性格。按 Ctrl-F 搜索名称、原始标识、`Likes` 或 `Dislikes`，Ctrl-R 刷新，Ctrl-G 返回。控制台用 `anvilweave personality <单位 ID>`。

```lua
local m = reqscript('anvilweave').mod('my_story')
local curiosity, base, change = m:trait(unit_id, 'CURIOUS')
local voice = m:personality(unit_id, {'GREGARIOUSNESS', 'POLITENESS'})
local food = m:preferences(unit_id, 'food')
local arts = m:interests(unit_id)
local likes_cats = m:likes(unit_id, 'creature', 'CAT')
local hates_cats = m:dislikes(unit_id, 'creature', 'CAT')
```

接口接受已加载要塞中的单位或单位 ID，按需读取当前灵魂。同一世界刻内复用读数，返回独立的 Lua 数据，不启动定时器。读档、回退时钟、身份变化后重建缓存。暂停期间若其他脚本修改了性格或偏好，可调用 `aw.invalidateCache()` 后再查询。

- `m:trait(unit,token)` 依次返回有效值、基础值、临时修正。有效值为两者之和。缺少临时修正按 0 处理。超出 0 到 100 时有效值为 nil，仍可检查原始值。
- `m:personality(unit[,keys])` 返回 `unit_id, histfig_id, tick` 和分别以特征名索引的 `traits, base, modifiers`。省略 keys 读取游戏提供的所有性格特征。传入特征名列表可只读指定项，例如 `ANGER_PROPENSITY`。特征只表示倾向，不能证明某次行为或当前情绪。
- `m:preferences(unit[,kind])` 按游戏顺序返回可见并能解析的记录。每项包含 `unit_id, histfig_id, tick, index, type, type_id, visible, kind, opinion, token, label`。index 为原始零基索引。opinion 为 `like` 或 `dislike`。label 用于显示，匹配时使用区分大小写的 token。
- `m:interests(unit)` 只选诗歌、音乐和舞蹈。每条有当前世界的 `form_id`。兴趣无法证明技能水平或近期参加过表演。
- `m:likes(unit,kind,token)` 和 `m:dislikes(unit,kind,token)` 分别检查明确的喜欢和厌恶。false 表示未找到对应的可见记录。不能用“不喜欢”推断“厌恶”。无当前灵魂、无偏好列表或原始记录超过 128 条时，偏好查询返回 nil。已读取但无匹配时列表为空。接口会跳过隐藏记录、未知类型与无效引用。

| kind | token 的形式 |
| --- | --- |
| `creature` | 生物原始标识，如 `CAT`。支持喜欢和厌恶两种方向 |
| `food`、`drink`、`material` | 材料标识，如 `INORGANIC:SILVER`。鱼、鱼类原料和蛋用物品类别加物种，如 `FISH:MUSSEL` |
| `item` | 物品类别，如 `RING`。带子类的可用完整标识，如 `TOY:ITEM_TOY_HAMMER`，也可用 `TOY` 匹配整个类别 |
| `plant`、`tree`、`color`、`shape` | 对应原始定义的标识，如 `OATS`、`OLIVE`、`SKY_BLUE` |
| `poetry`、`music`、`dance` | 以字符串表示的形式编号。仅在同一世界、同一类别下比较 |

## 1.6 人物需求与阈值事件

检查 `aw.NEEDS_API == 1` 后，在已加载的要塞内调用。进入 `anvilweave ui behavior`，选中公民按 Ctrl-N 查看各项读数和完整心理需求列表，Ctrl-R 刷新，Ctrl-G 返回。控制台可运行 `anvilweave needs <公民 ID>`。

```lua
local m = reqscript('anvilweave').mod('my_rest')
local sleepiness = m:need(unit_id, 'fatigue')
local all = m:needs(unit_id)
```

`need` 返回单个数值。`needs` 返回独立快照，含 `unit_id, histfig_id, tick`、以下字段以及可用时的 `stress_category` 和 `entries`。两者接受单位或 ID，只查位置有效的公民。缺少公民或对应读数返回 nil。读数为 0 表示已取得数据。接口只读，单独查询不会启动定时器。

| 字段 | 读数来源 |
| --- | --- |
| `hunger` | 饥饿计时器 `counters2.hunger_timer` |
| `thirst` | 口渴计时器 `counters2.thirst_timer` |
| `fatigue` | 困倦计时器 `counters2.sleepiness_timer` |
| `exhaustion` | 体力消耗 `counters2.exhaustion` |
| `stress` | 当前人格的原始压力值，可为负数 |
| `social` | `Socialize` 的专注缺口 |
| `entertainment` | `MakeMerry` 的专注缺口 |

专注缺口按 `max(0, -focus_level)` 计算。只有唯一且 `need_level > 0` 的对应记录才有数值。亲友相聚、休闲和寻求刺激等独立需求可在 `entries` 中按 `token` 查询。每条包含原生零基 `index`、`id, token, focus_level, need_level, deity_id`。无灵魂或原始记录多于 128 条时省略列表及专注缺口。各字段量纲不同，不宜互相比较。

### 监听需求

```lua
m:watchNeed('rest', 'fatigue', 75000, function(e)
    m:log(e.event..' #'..e.unit_id..' '..e.value)
end, {unit=unit_id, reset=50000})
```

以上两条线是示例。注册时建立基准，首次读到高值不触发提醒。读数从低处达到或超过 75000 时发送一次 `need.high`，之后降到 50000 或以下才发送 `need.recovered`。省略 `reset` 时低于提醒线即恢复。阈值须为有符号 32 位整数，恢复线必须低于提醒线。省略 `unit` 监听全部公民，第五个参数可整体省略。

回调带 `key, need, event, source, unit_id, histfig_id, value, previous_value, tick, previous_tick, threshold, reset`。与行为系统共用采样器，每次检查至少间隔 30 个世界刻。两个采样点之间升高又恢复可能漏报。新公民、读数缺失后恢复、身份改变或时钟回退时重新建立基准，指定人物的监听不会跟随复用的 ID 转移。不同模组可使用相同的监听名。调用 `m:isListening('unit.need','rest')` 检查，调用 `m:unwatchNeed('rest')` 停止。读档后重新注册。

## 1.5 空间查询与范围事件

检查 `aw.SPATIAL_API == 1` 后可使用下列接口。打开 `anvilweave ui behavior`，选中一位公民按 Ctrl-P 查看同层五格内的公民和建筑，以及脚下的房间与活动区。Ctrl-R 刷新，Ctrl-G 返回。控制台命令为 `anvilweave nearby <公民 ID> [半径]`。界面和命令最多显示最近 12 座建筑。

```lua
local m = reqscript('anvilweave').mod('my_social')
local people = m:nearbyUnits(unit_id, 5, {limit=3})
local room = m:sharedRoom(first_id, second_id, 5)
local shops = m:nearbyBuildings(unit_id, 10, {type='Workshop', complete=true})
```

| 接口 | 结果 |
| --- | --- |
| `m:distance(a,b)` | 三轴坐标差绝对值中的最大值。相邻斜格距离为 1。查不到公民时返回 nil。 |
| `m:nearbyUnits(center,radius[,opts])` | 位置有效的公民，带 `id, position, distance, tick`。以公民为中心时排除本人，传坐标则包括该格所有公民。 |
| `m:nearbyBuildings(center,radius[,opts])` | 建筑快照和到最近实际占地格的距离。支持 `type, subtype, complete`，默认排除 Civzone，可用 `type='Civzone'` 显式查找。 |
| `m:zonesAt(center)` | 所有覆盖该格的活动区，含 `id, type, active, room`。关联当前要塞的场所时可有 `location_id, location`，例如 `INN_TAVERN`。 |
| `m:roomsAt(center)` | 区域中的 Bedroom、Office、DiningHall、Dormitory、Barracks、MeetingHall、Tomb、Dungeon、Shrine。所有区域按 ID 升序排列，停用区域仍可查询。 |
| `m:sharedRoom(a,b[,radius])` | 两位不同公民同层且只共享一个启用的房间时返回该房间，附 `first_id, second_id, first_hf, second_hf, z, distance, tick`。指定半径时还要在范围内。多个匹配返回 nil 和 `ambiguous`。 |

中心和距离参数接受公民 ID、单位或地图坐标 `{x=80,y=90,z=67}`。`sharedRoom` 的两端必须是公民。半径为 0 至 32767 的整数，包含边界。搜索默认只看同层，传 `{z_range=1}` 可包括相邻上下层，垂直范围不能超过半径。两种附近查询先按距离再按 ID 升序，`limit` 可限制结果数。距离只表达几何位置，未判断视线、墙体、路径、实际交谈或房间所有权。

### 监听进出

```lua
m:watchRange('door', {x=80,y=90,z=67}, 3, function(e)
    m:log(e.event..' #'..e.unit_id)
end)
-- Stop this watch when it is no longer needed.
m:unwatchRange('door')
```

第二个参数也可传公民 ID，范围会跟着该公民移动。回调后可选传 `{z_range=1}`。事件 `range.enter` 和 `range.leave` 带 `key, unit_id, tick, previous_tick, radius, z_range, from, to, center, previous_center, distance, previous_distance`。移动中心还带 `center_id`。只比较两次采样时的位置，短暂穿过后离开可能无法观察到。新出现、消失、中心缺失、身份更换或回档重新建立基准时都不会伪造交界变化。

与移动事件共用 3 刻采样器，按公民位置建立分层索引。仅查询不会启动定时器。首次查找附近建筑时建立本刻索引，暂停中修改建筑后可运行 `aw.invalidateCache()`。同一客户端同名监听会替换，其他模组的同名监听相互独立。用 `m:isListening('unit.range','door')` 查询。清理客户端或卸载地图会撤销监听。读档后需重新注册。

## 1.4 人物记忆

模块作者可在真实事件确认后调用一次 `remember`，其他模组可从任一参与者的视角查询。要求 `aw.MEMORY_API == 1`。记忆只存在于当前要塞的 DFHack 存档数据中，游戏原生情绪和关系保持不变。

```lua
local m = reqscript('anvilweave').mod('my_social')
m:remember(listener, 'support', {other=speaker})
local last = m:lastMemory(speaker, 'support', {source='my_social', role='target'})
if last then print(last.other_id, last.age) end
```

| 接口 | 含义 |
| --- | --- |
| `m:remember(a,kind[,opts])` | 记录一人事件，传 `other=b` 可记录从 a 到 b 的事件。返回记录副本和是否新增。相同来源、事件、双方、时间、标签和数值的重复写入返回原记录与 `false`。 |
| `m:memories(a[,filter])` | 从近到远查询 a 参与的事件。默认跨来源，最多 128 条。同刻按来源 ID 升序，同源同刻按写入倒序。 |
| `m:lastMemory(a,kind[,filter])` | 取指定事件最新的一条，找不到返回 `nil`。此处不用再传 `kind` 或 `limit`。 |
| `m:forgetMemories(a,kind)` | 删除本模组写入、a 参与的指定类型记录，返回删除数。双人共用一条记录，删除后双方都查不到。其他来源不受影响。 |

人物参数接受单位或 ID，需能找到单位和有效的历史人物编号。写入时找不到人物返回 `nil` 和 `unknown_unit` 或 `unknown_other`。不允许自己与自己组成双人事件。查询会核对单位与历史人物编号，旧编号不会让新人物继承记忆。使用对方身份前，应重新核对其 `hist_figure_id` 与记录的 `other_hf`。

写入默认使用当前游戏时间。延迟入册的事件可同时传 `year` 和 `year_tick`，禁止未来时间。可加 `tag` 和 `value`，后者为 0 至 2147483647 的整数。来源取客户端 ID。来源、事件类型和标签限 64 个 ASCII 字母、数字、下划线、点或连字符，首字符不能为点或连字符。记忆向其他模组开放，请使用固定事件标识，避免写入个人资料、密钥和对白原文。

筛选项有 `source`、`kind`、`other`、`role`（`actor` 或 `target`）、`tag`、`min_age`、`max_age`、`limit`（1 至 128）。年龄按游戏刻计，两端均包含。一天为 1200 刻。以下示例查询距今一至两天之间的闲聊。

```lua
local chats = m:memories(unit_id, {source='dwarf_talk',kind='chat',min_age=1200,max_age=2399})
```

返回记录含 `source, kind, actor_id, actor_hf, target_id, target_hf, tick, year, year_tick, age, tag, value`，并给出查询者的 `unit_id, role, other_id, other_hf`。单人事件无对方。DwarfTalk 0.73 在正式投递后记录三种事件。闲聊 `chat` 从首位发言者指向另一人，倾诉 `support` 从倾听者指向倾诉者，抱怨 `complaint` 从抱怨者指向接收者。

每个来源独立保留最近 128 条，早于满表中最旧记录的补录返回 `nil, 'too_old'`。按需读取，不启动采样器。写入同步交给当前要塞，保存游戏后才随存档落盘。读档、切换要塞或回拨时间时丢弃旧缓存，未来记录不会参与查询。无效参数和损坏的数据会报错。可选接入时可用 `pcall` 保留本模组原有流程。

运行 `anvilweave ui behavior` 选中公民，按 Ctrl-M 查看记忆，Ctrl-G 返回，Ctrl-R 刷新。控制台可用 `anvilweave memories <unit_id> [kind]`。空列表表示尚无匹配的模组记录。

## 1.2 共享缓存与分帧任务

在要塞中输入 `anvilweave ui work` 查看共享查询、库存扫描和待执行任务。Ctrl-R 刷新。控制台命令为 `anvilweave work`。安装示例后，用 `anvilweave-demo stock-async` 试跑一次。以下示例在读档后执行，兼容旧版时先检查 `aw.WORK_API == 1`。

### 同一份查询，多模组复用

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('cellar', 1)
local drinks, stacks = m:cachedCountItems{type='DRINK'}
local workshops = m:cachedBuildingIds{type='Workshop', complete=true}
local people = m:cachedCitizenIds(10)
```

| 接口 | 返回值 |
| --- | --- |
| `m:cachedCountItems(filter, maxAge)` | 对应 `m:countItems` 的堆叠总量和对象数，筛选器不接受 `limit`。 |
| `m:cachedBuildingIds(filter, maxAge)` | 与 `m:buildings` 相同的筛选条件和顺序，返回独立的建筑 ID 数组。 |
| `m:cachedCitizenIds(maxAge)` | 与 `m:citizens()` 顺序相同的公民 ID 数组。 |

`maxAge` 可省略。默认值 0 只允许复用同一游戏刻的结果。范围为 0 至 1200 的整数，按当前调用者的要求判定。暂停时游戏刻停止，示例中的 10 表示可以接受最多 10 个游戏刻前的公民列表。修改返回的数组不影响其他调用者。使用 ID 时用 `m:unit(id)` 或 `m:building(id)` 重新查找，并处理对象已消失的情况。

缓存按查询类型和筛选条件共享，最多保留 128 个键，满时先淘汰最早插入的键。只保存数字和 ID。精确核对当下状态时可直接调用原有实时接口。同一游戏刻内自行改变库存等数据后，可用 `aw.invalidateCache()` 清空本地图的共享结果，尚未完成的扫描会从头开始。请勿逐帧清空缓存。

### 分批统计库存

```lua
m:countItemsAsync('drinks', {type='DRINK'}, function(units, stacks, err, rolling)
    if err then m:log(err) return end
    m:log(('Drinks %d, stacks %d, rolling %s'):format(units, stacks, tostring(rolling)))
end)
```

相同筛选条件的并发请求共用一次扫描。每个扫描每帧最多处理 512 件物品，命中同刻缓存也在队列中稍后回调。扫描跨游戏刻时 `rolling=true`，物品堆叠可能在期间变化，适合展示趋势。该结果不会写入即时缓存。列表长度、分段边界或末尾 ID 改变时会重新扫描，连续三次重试仍无法完成时回调收到 `nil, nil, err`。需要单一时点的精确数量时请用 `m:countItems`。

### 拆分自定义工作

```lua
local ids = m:cachedCitizenIds()
m:task('visit', function(step)
    local id = ids[step]
    if id and m:unit(id) then m:log('Citizen '..id) end
    return step < #ids
end)
```

`m:task(key, stepFn)` 从下一帧开始，回调参数为从 1 开始的步骤编号和队列帧序号。返回 `true` 表示下帧继续，其他返回值结束任务。按队列顺序轮转，同一个任务每帧最多执行一次。每帧至多 8 步，累计约 2 ms 后让剩余任务等到下一帧。单步正在运行时无法抢占，作者需要把循环拆成小段。队列空闲时没有常驻定时器。暂停游戏时仍按画面帧推进。

- 每张地图最多 256 个待执行任务。`task` 和 `countItemsAsync` 共用所属模组的任务键，同键替换旧任务。普通定时器使用独立键。`m:cancelTask(key)` 返回是否取消了任务，取消一个订阅者不影响其他人。取消后不再调用完成函数。
- `m:clear()`、注册失效和地图卸载都会撤销对应任务。卸载地图会清空缓存和统计。回调报错时隔离该任务，可在 Performance 查找 `task/键名`。共享扫描的耗时归给实际执行该步的请求。
- `aw.workload()` 返回独立快照。`pending, frames, steps, completed, cancelled, failed` 记录任务进度。`tasks` 按 ID 排序，含 `owner, key, steps`。`cache` 中 `hits, misses, evictions` 记录复用情况，`scans, joined, slices, restarts` 记录异步扫描情况。`failed` 指抛出异常的任务，已交给完成函数处理的扫描错误通过 `err` 报告。

## 物品、材料与建筑

加载要塞后即可使用。将 `cellar` 换成自己的唯一 Mod ID。用 `aw.INDUSTRY_API == 1` 检测功能，或在注册时声明 `requires={anvilweave='^1.0.0'}`。

```lua
local m = reqscript('anvilweave').mod('cellar', 1)
local servings, stacks = m:countItems{type='DRINK'}
```

同一客户端可以继续查询材料和已建成的酿酒厂。

```lua
local granite = m:material('INORGANIC:GRANITE')
local stills = m:buildings{type='Workshop', subtype='Still', complete=true}
```

| 接口 | 返回值与参数 |
| --- | --- |
| `m:item(id)`、`m:selectedItem()` | 按 ID 查找或读取选中的物品。找不到时返回 nil。 |
| `m:items(filter)` | 返回匹配的物品数组。可按 type、material、minQuality、maxQuality、rotten 筛选，以正整数 limit 限制返回对象数。例如 `m:items{type='BLOCKS',material='INORGANIC:GRANITE',limit=5}`。 |
| `m:countItems(filter)` | 依次返回堆叠总量、对象数。筛选条件同上，不接受 limit。 |
| `m:itemInfo(item)` | 返回包含 id、type、stack、quality、rotten 以及可用时的 material、pos、wear、container_id的快照。quality 取 0 至 5，神器为 6。 |
| `m:material(itemOrToken)` | 接受物品或 DFHack 材料令牌。返回 token、type、index、mode 和 name。植物、生物的查询支持 `PLANT_MAT`、`CREATURE_MAT` 和旧前缀。API 1 的查询结果与物品快照沿用 `PLANT`、`CREATURE`，例如 `PLANT:OAK:WOOD`。令牌未知、物品不存在或物品用种族和种姓代替材料时返回 nil。 |
| `m:building(id)`、`m:selectedBuilding()` | 按 ID 查找或读取选中的建筑。找不到时返回 nil。 |
| `m:buildingAt(pos)` | 按 `{x=10,y=20,z=3}` 或 df.coord 查询占用这个地块的建筑。越界或无匹配时返回 nil，不用于查找活动区。 |
| `m:jobBuilding(job)` | 从原生工作对象查找所属建筑。可用于 job.completed 的回调，找不到时返回 nil。 |
| `m:buildings(filter)` | 返回建筑数组。可按 type、subtype、complete 和 limit 筛选。complete 是布尔值。子类型名称支持 Workshop、Furnace、Civzone 和 Construction。 |
| `m:buildingInfo(building)` | 返回 id、name、type、type_id、可用时的 subtype、subtype_id、custom_id、中心 pos、外接矩形 bounds、job_count、stage、max_stage 和 complete。原生类型编号 -1 通常表示无此分类。 |

查询物品或建筑时，可以传 ID、当前对象或带 id 的快照。`itemInfo` 和 `buildingInfo` 找不到目标时返回 nil。两类 Info 和 material 都是独立的 Lua 表。其他查找和列表返回游戏对象，只在当前回调内使用。跨回调保存 ID，使用时重新查找并检查是否存在。不要把 DF 对象写入 `m:set`。

筛选条件可省略，同时指定多项时需全部满足。物品和建筑类型名忽略大小写。未知条件、无效类型、未知材料筛选令牌和越界质量会报错。库存统计扫描 `IN_PLAY`，跳过已移除和等待回收的物品，包含被携带、禁止使用或已被占用的物品。估算可用库存时还需按用途筛选。建议用按钮或低频定时器查询，避免逐帧遍历。

## 生产与自定义反应

**每完成一项工作记一次**，例如统计酿酒批次。一个配方同时产出酒和种子也只记一次。

```lua
local m = reqscript('anvilweave').mod('cellar', 1)
m:onProduction('brew', {reaction='BREW_DRINK_FROM_PLANT'}, function(e) m:set('batches', m:get('batches', 0)+1) end)
```

**按实际产出执行逻辑**，例如记录最近一批新物品 ID。将代码替换成自己在 RAW 里声明的反应代码即可复用。

```lua
local m = reqscript('anvilweave').mod('cellar', 1)
m:onReaction('record', 'BREW_DRINK_FROM_PLANT', function(e) m:set('last_outputs', e.output_ids) end)
```

- `m:onProduction(key, filter, fn)` 订阅 `production.completed`。省略 filter 时接收全部制造类（Manufacture）和自定义反应（CustomReaction）工作。跳过 completion_timer 大于 0 的任务。进食和饮酒请使用 item.consumed。工作完成不保证产生物品。
- 回调收到 `job_id`、`job`，以及能取得的 `reaction`、`building_id`、`worker_id`。可用 job、reaction、building_id、worker_id 组合筛选。例如 `{job='ConstructBed',building_id=349}`。工作类型名与 RAW 反应代码区分大小写。工作结束时工人信息可能已被清除，按工人筛选会跳过这类记录。
- `m:onReaction(key, code, fn)` 按反应代码订阅 `reaction.product`。接收全部代码时用 `m:on('reaction.product', key, fn)`。每次回调提供 reaction、input_ids、output_ids 和可用的 worker_id、job_id、building_id。物品 ID 数组从 1 开始。输入可能已被消耗，产出可能尚未进入库存。
- 一次工作可以触发多次产出通知，一次通知也可以包含多个物品。前置库在生产前记下已有输出数量，每次只交付本次新增 ID。数组长度表示物品对象数，堆叠数量要读 `itemInfo` 的 stack。不要将工作次数、通知次数和物品份数相加。
- 两类回调各自收到独立快照。重复注册同一个 Mod 的同事件同键会覆盖旧监听。分别用 `m:off('production.completed','brew')` 和 `m:off('reaction.product','record')` 停止。地图卸载后需要重新订阅。

这些接口用于查询和响应事件。库不会自动改写物品、建筑、配方或生产队列。底层行为可查阅 [DFHack 的事件说明](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html) 和 [53.17-r1 的 eventful 实现](https://github.com/DFHack/dfhack/blob/53.17-r1/plugins/eventful.cpp)。

## 游戏内管理中心

在 DFHack 启动器输入 `gui/anvilweave` 或 `anvilweave ui`。标题页可以检查依赖。加载要塞后可编辑配置、查看效果、使用各 Mod 的扩展页。首页导航和详情标题支持三种语言。部分操作、原生标签和详情正文仍使用英文。缺少点阵字体时导航回退到英文。打开时暂停，关闭时恢复此前的暂停状态。

| 页面 | 用法 |
| --- | --- |
| Mods | 查看已注册模块、版本、依赖、独占资源和冲突。选中有配置的模块并按 Enter，跳到它的设置。 |
| Settings | 双击或按 Enter 切换开关、选值或输入数值和文本。输入越界时会提示重试，Esc 取消。 |
| Buffs | 查看单位名、ID、属性、基础值、上次写入值、来源、剩余时间和待恢复记录。这是只读快照。 |
| Features | 切换已接入的功能。可以用 `anvilweave ui features` 打开，或用 `anvilweave feature <id> <key> [on\|off]` 查看或修改单项。 |
| Runtime | 查看资源持有者与等待数，启动、停止或清空回调统计。可用 `anvilweave ui runtime` 打开，或用 `anvilweave claims` 列出资源。 |
| Diagnostics | 核对依赖版本，查看冲突、原因链、处理建议和资源排队情况。Mods 中按 Ctrl-G 可单独检查所选模组。 |
| Performance | 查看各模组的自身耗时、慢回调、近期异常。Runtime 中按 Ctrl-G 可进入。 |
| Work | 通过 `anvilweave ui work` 查看队列、共享缓存命中次数和库存分批扫描进度。 |
| Behavior | 通过 `anvilweave ui behavior [unit_id]` 查看公民位置、动作、社交、压力和最近情绪。 |
| 扩展页 | 由接入的 Mod 提供。例如安装示例后会出现 Workshop，可以启停计数器或查看报告。 |

在图形界面点击页码两侧的箭头或按 Ctrl-T / Ctrl-Y 翻页。按 Ctrl-O 回首页。文本模式可点击标签。方向键选行，Enter 执行，Esc 返回。Ctrl-F 按名称、数值、来源或详情查找，再次查找并清空搜索词可显示全部。Ctrl-R 刷新内容和已注册的标签。设置页的 Ctrl-D 恢复单项默认值，Ctrl-X 确认后只重置当前 Mod 的要塞配置。模组自管选项由原模组负责保存，单独重置。

也可直接运行 `anvilweave ui settings anvilweave_demo` 或 `anvilweave ui buffs`。同一个管理窗口会切换到目标页，不会叠加多份窗口。

## 作者接入共享界面

旧版的 config 声明会自动生成设置页。新界面可通过 `reqscript('anvilweave').UI_API == 1` 检测。以下示例在加载要塞后运行。两行即可添加一个按钮，按下时弹出消息。

```lua
local m = reqscript('anvilweave').mod('harvest', 1)
m:button('count', 'Census', function(c) c:window('Census', 'Citizens: '..#c:citizens()) end)
```

打开管理中心或按 Ctrl-R 即可看到以 Mod ID 命名的页。也可以用 `m:showTab()` 直接打开。指定键的按钮重复添加会替换旧动作，`m:removeButton('count')` 将其移除。

要随模块自动提供完整标签页，在唯一的注册入口声明 ui。下面是独立示例。

```lua
--@ module=true
local aw = reqscript('anvilweave')
aw.register('census', {
    version='1.0.0', requires={anvilweave='^1.0.0'},
    config={enabled={default=true}},
    ui={overview={
        title='Census',
        body=function(m) return 'Citizens: '..#m:citizens() end,
        buttons={
            {label='Settings', help='Edit this fortress only.',
             action=function(m) m:openSettings() end},
            {label='Report', action=function(m)
                m:window('Census', 'Reports enabled: '..tostring(m:config('enabled')))
            end},
        },
    }},
})
if dfhack_flags.module then return end
aw.mod('census'):showTab('overview')
```

| 接口 | 作用 |
| --- | --- |
| `aw.show(page, id)` | page 可选 mods、settings、buffs 或完整标签 ID，例如 census/overview。id 用于定位所属 Mod。 |
| `m:tab(key, spec)` | 动态创建或替换本次地图的标签。spec 格式与上例 overview 一致。 |
| `m:showTab(key)` | 打开指定标签。省略键时打开本客户端的快捷按钮页。 |
| `m:removeTab(key)` | 删除动态标签。若有同键的声明式标签，刷新后重新显示它。 |
| `m:button(key, label, action, help)` | 添加快捷动作。help 可省略。action 收到当前客户端，可返回一行状态文字。 |
| `m:window(title, text)` | 打开原生消息窗口。 |
| `m:openSettings([key])` | 打开当前 Mod 的设置，可指定键名定位。 |

同名标签通过 Mod ID 隔离。body 可为静态字符串或返回字符串的函数，应只读取数据。只在打开或刷新该页时调用，不逐帧执行。动作抛错会显示在窗口底部并写入 DFHack 错误日志。异常处理不会回滚动作已经做出的更改。运行时标签、快捷按钮、事件和任务在 `m:clear()` 或地图卸载时清除。注册声明里的标签继续随可用模块显示。发生依赖冲突后刷新即可移除被阻止的模块页，原有按钮不会再执行。

## 玩家命令

在标题页执行 `anvilweave doctor` 检查已注册模块。加载要塞后再次检查，还能看到当前世界才启用的声明。模块显示 `BLOCKED` 时，先处理输出中的缺失依赖、版本要求、循环链或冲突，再重启游戏。可选依赖警告不会阻止使用。

| 命令 | 用途 |
| --- | --- |
| `anvilweave doctor [id]` | 查看全部或单个已注册模块的版本、错误和警告。 |
| `anvilweave behavior [unit_id]` | 查看各类活动人数和采样状态，指定 ID 后还可查看社交成员、压力和最近情绪。 |
| `anvilweave relations <unit_id> [kind]` | 查看关系与接触时间。也可运行 `anvilweave ui behavior`，选中一人按 Enter 查看关系，再按 Enter 跳到对方的状态页，Ctrl-G 返回原公民。 |
| `anvilweave config <id>` | 读取当前要塞的该模块配置。 |
| `anvilweave config <id> <key> [value]` | 不传值时查询，传值时校验并修改。布尔值写 true 或 false。 |
| `anvilweave reset-config <id> [key]` | 恢复某项默认值，省略键则恢复该模块全部默认值。 |
| `anvilweave option <id> <key> [value]` | 查看或调整模组自管选项，使用该模组的保存方式。 |
| `anvilweave reset-option <id> <key>` | 将一项模组自管选项恢复为它的声明默认值。 |

安装可选示例后，在要塞里试运行以下命令。第二行把下一次力量加成改成 185，最后一行恢复默认值。变更配置后按正常方式保存游戏。

```text
anvilweave config anvilweave_demo
anvilweave config anvilweave_demo bonus 185
anvilweave-demo preview
anvilweave reset-config anvilweave_demo bonus
```

预览前选中一名单位。已经生效的 Buff 维持原来的参数。示例命令名用连字符，注册 ID 为 `anvilweave_demo`。

## 作者声明依赖和配置

将下列内容放进独立 Mod 的 `scripts_modinstalled/harvest.lua`。文件顶层只做声明，DFHack 扫描模块时会加载它。进入要塞并运行 `harvest` 后才获取客户端。这样可以先声明使用者，再声明提供依赖的模块。

```lua
--@ module=true
local aw = reqscript('anvilweave')
aw.register('harvest', {
    version='1.0.0',
    requires={anvilweave='^1.0.0'},
    optional={weather='^1.2.0'},
    conflicts={old_harvest='*'},
    exclusive={'harvest.panel'},
    config={
        enabled={default=true},
        bonus={default=10, integer=true, min=0, max=100},
        season={default='spring', choices={'spring','autumn'}},
    },
})
if dfhack_flags.module then return end
local m = aw.mod('harvest', 1)
if m:config('enabled') then m:log('Bonus '..m:config('bonus')) end
```

### 注册和依赖

- 只要求版本时可以一行声明 `aw.register('my_mod', {version='1.0.0'})`。稳定版本必须是三段数字，不带前导零或预发布后缀。范围支持 `*`、精确版本、`=`、`<`、`<=`、`>`、`>=`、`^` 和 `~`。空格连接的条件需同时满足。例：`^0.3.1` 接受 0.3.1 到 0.4.0 之前的版本，`~1.2.0` 不接受 1.3.0。范围表达式不支持 OR。
- `requires` 缺失、不兼容、成环或上游被阻止时，无法打开该客户端。`optional` 缺失时静默，已注册但不兼容或被阻止时给出警告。`conflicts` 命中时双方被阻止，核心库始终保留。多个来源声明同一 `exclusive` 名称时都被阻止。独占名是作者间约定的标识，不会自动拦截原版资源访问。
- `aw.check(id, range)` 返回是否可用，失败时另返回原因。可省略范围。先检查再启用可选功能。`aw.diagnose()` 返回按 ID 排序的快照，每项有 id、version、sources、ok、errors、warnings。
- 同一脚本再次声明同一 ID 会更新定义。不同脚本声明同一 ID 会报告来源冲突。请在固定入口文件直接调用 `aw.register`，其他文件仅使用 `aw.mod`。同一入口可通过 `aw.unregister(id)` 撤回自己的声明。注册成功只代表格式正确，依赖是否齐全由 `check` 和 `mod` 判定。
- 新冲突会让已打开的相关客户端失效，并停止其监听和任务。解决冲突后重新获取客户端并启动。已保存的属性效果不会因此清空，需要时单独用 `purge`。放在 `scripts_modactive` 中的声明随世界卸载清除。
- 旧版直接使用 `aw.mod` 的脚本仍能工作。只有已登记的模块能作为依赖、使用配置或出现在 doctor 中。检查不包括工坊订阅、未接入模块、RAW 文件或其他模组任意写入的数据。

### 配置与迁移

`m:config()` 返回配置快照，`m:config('bonus')` 读取单项，`m:configure({bonus=15,enabled=false})` 一次更新多项，`m:resetConfig('bonus')` 或 `m:resetConfig()` 恢复默认值。字符串、有限数字和布尔值按 default 的类型校验，支持整数、上下限和 choices。任一新值不合法时整次更新失败。存储键为 `anvilweave.settings/<id>`，与普通数据及 Buff 分开。

配置结构版本 `configVersion` 从 1 开始，独立于 Mod 发布版本。更名时，在新版本声明中替换 config 并加上迁移函数。例如把旧的 `bonus` 改为 `points`，其他项保持不变。

```lua
configVersion=2,
migrations={
    [2]=function(values)
        values.points, values.bonus = values.bonus, nil
        return values
    end,
},
```

函数按目标版本编号逐级执行，返回新值表。首次读取旧配置时触发迁移，完成全部校验后一次写入。缺少步骤、迁移失败、类型错误或尝试用旧版本读取较新的配置时保留原记录。迁移函数只应处理传入的数据。系统在迁移前复制更新参数，并拒绝迁移期间递归读取、更新或重置本 Mod 的配置。

## 两行接入

以下示例分别在要塞地图加载后执行。把 `my_mod` 换成自己的固定、唯一的 Mod ID。

每个游戏日运行一次函数，第一次执行要等满一个游戏日。

```lua
local m = reqscript('anvilweave').mod('my_mod', 1)
m:every('daily', 1, 'days', function() m:log('A day has passed') end)
```

订阅单位死亡事件，回调参数是单位 ID。

```lua
local m = reqscript('anvilweave').mod('my_mod', 1)
m:on('unit.death', 'notice', function(id) m:log('Unit died: '..id) end)
```

按当前要塞保存一次计数。

```lua
local m = reqscript('anvilweave').mod('my_mod', 1)
m:set('visits', m:get('visits', 0) + 1)
```

## API 1

| 调用 | 行为 |
| --- | --- |
| `reqscript('anvilweave').mod(id, 1)` | 取得当前地图的客户端。未进要塞或版本不匹配会报错。 |
| `m:on(event, key, fn)` | 注册事件。同一客户端、同一事件和键重复注册会替换原函数。 |
| `m:off(event, key)` | 移除指定监听，返回是否找到。 |
| `m:after(key, n, unit, fn)` | 经过指定游戏时间或帧数后调用一次，回调无参数。 |
| `m:every(key, n, unit, fn)` | 等待一个周期后首次执行，然后重复。与 after 共用任务键。 |
| `m:cancel(key)` | 取消定时任务，返回是否找到。支持在回调中取消自己。 |
| `m:clear()` | 停止本客户端的监听、定时任务和服务，释放资源，移除功能开关和动态界面，保留数据、配置与属性效果。 |
| `m:get(key, default)` | 键不存在时返回默认值。已存的 false 会原样返回。 |
| `m:set(key, value)` | 写入当前要塞的 DFHack 持久化记录，随游戏存档落盘。 |
| `m:delete(key)` | 删除当前要塞中的指定记录。 |
| `m:log(message)` | 输出带客户端 ID 的日志。 |

| 事件 | 回调参数 |
| --- | --- |
| `job.completed` | DFHack 提供的 job 副本。跳过 completion_timer 大于 0 的任务。进食和饮酒请使用 item.consumed。不要长期持有游戏对象。 |
| `unit.move.*`、`unit.job.change`、`unit.work.*` | [公民行为与状态](#12-公民行为与状态)中的独立快照。用表中的完整事件名订阅。 |
| `unit.eat.*`、`unit.drink.*`、`unit.sleep.*`、`unit.rest.*` | [生活状态](#进食饮酒睡眠和休息)的 `start` 和 `stop` 事件。 |
| `unit.talk.*`、`unit.social.*`、`unit.stress.*`、`unit.emotion.new` | 详见[交谈、社交、情绪和压力](#交谈社交情绪和压力)。 |
| `production.completed` | 制造或自定义反应工作快照。与 job.completed 共用原生监听。 |
| `reaction.product` | RAW 物品产出快照，含输入和本次新增的输出 ID。 |
| `item.created` | 新物品 ID。DFHack 不报告商人、移民、入侵者带入的物品及蛛网。 |
| `building.changed` | 建筑创建或拆除时的 ID。可用 `m:building(id)` 复查，拆除后可能已不存在。 |
| `unit.death` | 单位 ID，可能属于非居民。 |
| `map.paused` | 无 |
| `map.unpaused` | 无 |

## 单位与属性

如需支持不同版本的前置库，先检查 `reqscript('anvilweave').BUFF_API == 1`。以下例子假设 `unit` 是当前地图的有效单位或单位 ID。

给一个单位增加 50% 力量，持续 3 个游戏日。

```lua
local m = reqscript('anvilweave').mod('my_mod', 1)
m:buff(unit, 'strength', 'festival', {mul=1.5, duration='3d'})
```

给全体在场的正常公民增加 100 点专注，持续 1 天。批量调用只提交一次效果记录。

```lua
local m = reqscript('anvilweave').mod('my_mod', 1)
m:buffMany(m:citizens(), 'focus', 'lecture', {add=100, duration='1d'})
```

| 调用 | 行为 |
| --- | --- |
| `m:unit(id)` | 按数字 ID 查找，找不到返回 nil。 |
| `m:selected()` | 获取选中单位，未选中返回 nil。 |
| `m:citizens()` | 返回 DFHack 在场公民列表，不含仅居住者和失常者。 |
| `m:stat(unit, attr)` | 返回 base、value、max、effective 和 sources。 |
| `m:preview(unit, attr, key, opts)` | 预览叠加后的 value、base、max 和 sources，不应用该效果。 |
| `m:buff(unit, attr, key, opts)` | 应用效果，返回与预览同格式的结果。 |
| `m:buffMany(units, attr, key, opts)` | 输入连续数组，元素可为单位或 ID。按 ID 去重并返回数量。任一目标未通过校验时整组不写入。 |
| `m:unbuff(unit, attr, key)` | 只移除自己的这一个来源，返回是否找到。 |
| `m:clearBuffs()` | 移除本 Mod 所有效果，返回已移除来源数和站点待恢复的属性数。 |

支持 DF 的 6 种身体属性和 13 种精神属性，名称忽略大小写，例如 `strength`、`disease_resistance`、`focus` 和 `analytical_ability`。精神属性需要当前灵魂。新增效果要求单位存活且处于活动状态。跨帧请保存 ID 并用 `m:unit(id)` 重新查找，不要长期持有游戏对象。

### 叠加规则

- `opts` 至少包含 `add`（整数加值）或 `mul`（非负倍率）。`duration` 可省略，表示持续到主动移除或单位死亡。时长使用正整数加 `t`、`d`、`m`、`y`，依次代表游戏 tick、日、月、年。
- 来源由单位、属性、Mod ID、键共同确定。重复注册同一来源会替换数值并重置时长。效果在读档时自动续算，无需手动重新注册，否则可能不断刷新时长。
- 先求 `(base + 所有 add 之和) × 所有 mul 之积`，限制到 0 至该单位的原生成长上限，最后四舍五入。不会改写上限、锈蚀值或训练计数器。例：基础力量 1202，甲加 100，乙乘 1.5，结果为 1953。移除乙后为 1302。
- `value` 是原版属性字段，`effective` 是 DFHack 考虑衰减、诅咒等因素后的实际有效值。预览只计算属性字段。每项 `sources` 含 owner、key、add、mul 和可选的 expires（从第 0 年开始的绝对游戏 tick）。
- 每个要塞共用一个定时器，只检查被修改的属性。按最近到期时间调度，最长间隔 60 个游戏 tick。框架把观测到的原始数值差额并入基础值，减去自己的加成后保留已发生的成长。它无法区分其他脚本的绝对覆盖和自然变化，满上限期间也无法补回未发生的训练。
- 单位暂离、灵魂不可用、变身或推算基础值越界时，恢复可暂缓。若清理后仍有 `pending restoration`，保留前置库，等原单位恢复可用再检查。不要在这种情况下直接卸载。历史人物或出生信息不匹配时放弃旧记录并告警，避免把旧值写给另一个单位。

## 生命周期与兼容性

- 地图卸载时，框架清空运行中的任务和监听，并使旧客户端失效。需要每次读档都启用的 Mod，应在自己的 `SC_MAP_LOADED` 处理函数中重新获取客户端并注册。启动时需要检测缺失前置时，可参考示例 Mod 的 `pcall(reqscript, 'anvilweave')`。
- 任务间隔使用正整数。`ticks`、`days`、`months` 和 `years` 以游戏时间计，暂停时停止。`frames` 按 [DFHack 的帧计时](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html#dfhack-timeout)，暂停时仍会运行。AnvilWeave 在地图卸载时使帧任务失效。回调异常会停掉该项，错误信息含 Mod ID 和键。重新注册可恢复。
- ID 和键区分大小写，使用英文字母、数字、下划线、点或连字符，首字符只能是字母、数字或下划线。不同 ID 可复用同名键。共用 ID 的脚本会共享客户端。此机制用于协调合作的 Mod，不提供权限隔离。
- 事件按 `id/key` 字典序执行。派发过程中删除或替换的旧回调会被跳过，新回调从下次事件生效。最后一个监听移除时只解除本库的钩子。底层 eventful 的检测频率由 DFHack 共享管理。
- 数据支持布尔值、有限数字、字符串、连续数组和字符串键的普通表。避免循环、稀疏数组、混合键、超过 32 层嵌套和游戏对象。修改取出的表之后要再次调用 `set`。存储路径为 `anvilweave/<id>/<key>`。对数值精度敏感的大整数建议转成字符串。
- 本版不处理 RAW 合并，也不能协调直接写入同一属性的第三方脚本。

## 诊断

`anvilweave status` 会列出当前客户端及监听和任务。出现 `(idle)` 代表没有运行中的回调。可用 `anvilweave clear my_mod` 单独停止有问题的客户端，后续重新注册仍会生效。

`anvilweave buffs` 列出属性、来源和剩余时间。`anvilweave purge my_mod` 仅清除此 Mod 的效果。`anvilweave clear my_mod` 和 `m:clear()` 清理该 Mod 的运行状态，保留存档数据和跨存档效果。其他 Mod 对它的订阅仍然有效，发送方重新启动后可继续接收通知。

## English quick start

Use `anvilweave ui discovery` or `anvilweave discover [package_id]` for an on-demand, read-only inventory. Missing declarations do not imply broken mods.

Install a matching DFHack build and one copy of AnvilWeave. Restart the game and run `anvilweave doctor`. Check for 1.54.21 at the title screen and again after loading a fortress. Other gameplay mods are optional. Left-click the anvil next to DFHack to open the manager, or right-click it to change icon and badge settings. You can also run `anvilweave icon` in DFHack.

Run `gui/anvilweave` to open Home. Use Left/Right to switch groups, Up/Down to select a row and Enter to open it. Click a status count to inspect the corresponding mods. Click the magnifier or press Ctrl-F or / to search all shortcuts by mod ID or English page name. Esc collapses the search and restores your list. Ctrl-O returns from a detail page with your selection intact. On Home, Ctrl-L cycles through English, Simplified Chinese and Traditional Chinese. Ctrl-D follows the AW language again. Save the fortress to keep this preference. At the title screen the selection lasts only for the current window. Some detail text and native controls remain in English.

### Offline item handoff in 1.43

Check `aw.DELIVERY_API == 1` and the current fortress identity. Only single plain iron bars are supported. Soft reservations do not control vanilla jobs. Save and reload the source before releasing a ticket, then save and reload the receiver before confirming arrival. Keep both worlds paused until their results are verified. Use `anvilweave delivery [mod [operation]]` to check progress. On a discrepancy, stop and preserve both saves and the independent `anvilweave-delivery-v1.log` in the game directory. Use a single writer in the same offline installation. The journal is not an authentication mechanism.

### Read-only inter-mod data in 1.42

Check `aw.INTEROP_API == 1`. In a registered mod, publish a snapshot with `m:shareData('stock', {apples=12})` or expose one declared setting with `m:shareConfig('target')`. A reader declaring `optional={orchard='^2.0.0'}` can use `local ok, value, version = m:readShared('orchard','stock','^1.0.0')` or subscribe with `m:onShared('orchard','target','display',fn,'^1.0.0')`. The callback receives the current state and subsequent changes. Handle `e.available == false` by falling back locally. Settings update only after successful commits. Publishers and subscriptions are fortress-local, so register them at each start. The mod and interface version ranges are independent.

### Short sound effects in 1.39

Register a relative WAV once with `m:registerSound('cue','sounds/chime.wav',{bus='ui',volume=0.45})`. Call `m:playSound('cue')` from an event or input callback. The standard edition validates files. Playback requires the Windows x64 edition, XAudio2 2.9 and either DF 53.17 with DFHack 53.17-r1/r2 or DF 53.18 with DFHack 53.18-r1. Check `aw.AUDIO_API == 1` and `aw.audioStatus().backend == 'ready'` for optional use. Check the playback result too. The audio device opens on demand. Player mute and fortress UI or SFX settings are respected.

Use 16-bit little-endian PCM WAV, 8–48 kHz, mono or stereo, at most 5 seconds and 1 MiB. Use `stopSound` to interrupt a cue, `setSoundVolume` for a client multiplier and `removeSound` to unregister. A cue can play once at a time with a default 150 ms cooldown. Each mod gets up to three simultaneous voices and six starts per second. The global limits are eight voices and sixteen starts per second. Inspect `anvilweave audio [id]` for rejection reasons.

### UI animations in 1.38

Require `^1.38.0` or check `aw.ANIMATION_API == 1`. Register an image and call `m:playAnimation('turn',{image='wheel',x=8,y=4,frames={1,2,3,4},duration=600,loop=true})` once. Omit the frame list for a whole grid. Movement uses cell offsets `dx` and `dy` with linear, smooth, ease_in or ease_out easing. Use `fade_in` and `fade_out` for nine opacity levels on images of up to 65536 pixels. Durations use milliseconds by default or game ticks with `clock='ticks'`.

Use `pauseAnimation`, `seekAnimation`, `resumeAnimation` and `stopAnimation` outside render callbacks. An optional `on_event` callback receives at most one of finish, seek, start, loop or frame after a committed overlay frame. Time hidden by other views or lost claims is included unless explicitly paused. Skipped cycles coalesce. Use simulation timers for game logic. Inspect `anvilweave animations [id]` for errors. Run `anvilweave-demo animation` to try it and `anvilweave-demo animation off` to stop.

### PNG images and buttons in 1.37

In a fortress, register a PNG relative to your declaring script with `m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})`. Call `f:image(x,y,'logo')` from your render layer to draw the full grid. Pass a fourth argument for a single cell, numbered from 1 in row-major order. Omit both dimensions for a one-cell image. For a clickable icon use `f:imageButton('about',x,y,'logo',onInput,{keyboard=true})`. The optional final index selects a cell.

Register outside render callbacks. Use files up to 512 KiB and 1024 pixels per side with up to 256 evenly divided cells. Identical bytes with the same grid share textures across mods. A failed first load returns `false, reason` and draws ASCII. Failed replacements keep the working image. Retry registration after fixing the file. Inspect `anvilweave assets [id]` and call `m:removeImage('logo')` when finished. Unloading the fortress clears all bindings. DFHack 53.17-r2 uses deferred deletion. On 53.17-r1, 53.18-r1 and unverified builds, AW retains idle textures for reuse until process exit to avoid a crash during native deletion. Retained textures count towards the shared limits.

### Non-modal windows in 1.36

Call `m:openWindow('main')` to show the General page. Pass `{layout={row={'Rules',{column={'Overview','Details'}}}}}` as the second argument to split the window. Alternatively use `{tabs={'General','Rules'}}`. Each tab accepts a page name or a table containing title and layout. Up to twelve tabs, four container levels and eight panes per tab are supported. Each pane keeps its scroll state while the window is open. The window must fit within 84 × 34 UI cells.

Drag the title to move or the bottom-right corner to resize. Geometry is remembered per site, client and key unless `remember=false`. Release to commit or right-click to cancel. Saving the game persists site data. `m:resetWindow(key)` restores declared bounds. `m:focusWindow(key)`, `m:selectWindowTab(key, index)` and `m:closeWindow(key)` operate on this client's windows. Tab indices start at 1. The older `closeWindows()` only dismisses message dialogs. Inspect `aw.windowStatus()` or run `anvilweave windows` for geometry, panes, stacking order and storage errors.

### Layout and HUD controls in 1.35

Call `m:showHud('General')` after declaring controls. The HUD shares values with the existing manager. Sliders preview while dragging and commit on release. Dropdowns and lists open in the same viewport. Only visible rows receive hit areas. Buttons automatically wrap into groups. `m:hideHud(page)` leaves the controls and their saved values intact.

Set the optional title, maximum width (18–52), maximum height (5–19), layer or required resource. Automatic placement avoids other AW HUD pages. Setting either x or y opts into explicit placement. Negative positions anchor at the far edge. Pages without space wait for the next layout. Each page uses the render key `hud.<page>`. Run `anvilweave hud` or call `aw.hudStatus()` for geometry and visible row ranges. Custom regions can opt into contextual scrolling with `scroll=true`, then read `delta` and `page` on scroll events.

### Interactive UI in 1.34

Use `m:onRender('hud', function(f) f:button('open', 4, 2, 'Stock', open) end)` with a callback named `open`. For a custom hit area, use `f:region(key,x,y,width,height,fn,opts)`. Coordinates refer to UI cells. The last committed frame determines which target receives input. Regions use layer order, then declaration order. Only one receives a click.

Options include `tooltip`, `tooltipFallback`, `right`, `keyboard` and `drag`. Buttons also support `color` and `fallback`. The default event is `click`. Right clicks require opt-in. Keyboard-enabled targets take focus on click, respond to SELECT with `activate` and release focus on Esc. Use `m:blurInput()` or route a registered shortcut through `m:activateInput(layer,key)`. Drag events use `press`, `drag`, `release` and `cancel`. Movement deltas are relative to the press. Removed layers and lost claims stop receiving callbacks immediately. Keep input handlers independent of the temporary frame object. Inspect `aw.inputStatus(id)` or run `anvilweave input [id]`.

### Shared rendering and windows in 1.33

Register once per fortress with `m:onRender('status', function(f) f:text(-1, 1, 'Ready') end)`. The shared DFHack overlay `anvilweave-render.layers` draws on the default fortress screen. Higher layers draw later, with ties sorted by mod ID and key. An optional `{layer=10, resource='hud'}` requires a separate claim. An error stops that layer. Register again to recover. Use `anvilweave render [id]` or `aw.renderStatus(id)` for details.

UI cell coordinates start at zero. Negative values anchor to the far edge. Use `f:icon(1,1,'star')` and `f:text(x,y,utf8,color,asciiFallback)` for labels. Each layer has 128 commands and 2048 characters per frame, up to 256 per line. Use `f:mark(pos)` for map tiles. `mapToScreen` and `screenToMap` on the frame or client convert between world coordinates and the separate map viewport grid, returning nil outside the current view. Read fresh dimensions via `m:viewport()`. Never keep frames. Use `m:offRender(key)` to remove a layer and `m:closeWindows()` to dismiss this client's message dialogs.

### Managed fortress lifecycle

### Delayed object reads in AW 1.32

With `aw.OBJECT_API == 1`, call `local ref, why = m:objectRef('item', id)` while the object is known to be current. In a later callback, use `local item, reason = m:resolveRef(ref)`. Supported kinds are `unit`, `item`, `building` and `job`. Each read checks the current object and returns a detached snapshot. Unit snapshots include identity, name, activity, life status, tick and optional position and job ID. Other snapshots follow itemInfo, buildingInfo or jobInfo. Job lookups walk the live list and start a new observation at the current tick.

Keep the opaque token in the owning client's Lua state only. Clearing or retiring the client or unloading the map invalidates it. A missing or replaced object returns nil and `missing` or `replaced` and retires that token. A foreign or retired token returns `invalid_ref`. Retry later on `unavailable`. Neither a stale numeric ID supplied at capture nor reuse of an identical ID, instance stamp and checked attributes between reads can be detected reliably. Never retain native objects across callbacks.

AW 1.31 keeps API 1 and existing save keys. Use the public AnvilWeave module for citizen queries, map access, timers, site storage, plugin checks and events. Internal adapters can change between builds. Save modified records explicitly with `m:set`. A repeating timer that cannot be scheduled again stops with a diagnostic. Fortress mode still requires DFHack and a supported host combination.

AW 1.30.1 lets an early-exiting mod report its startup failure with `aw.register('my_mod', {version='1.0.0', unavailable='Unsupported host build'})` when `aw.AVAILABILITY_API == 1`. This declaration accepts only the version and one nonblank line of up to 512 bytes. Required consumers are blocked until the same source registers a normal declaration. Doctor can only see registered mods.

When `aw.HANDOFF_API == 1`, pass `{prepare=can_detach, release=detach, rollback=restore}` instead of a single onLost function to claim or claimMany. All optional read-only preflights run before the first release. A false result or error during preemption aborts the plan. AW calls rollback in reverse order for each attempted release, including a partial failure. Use idempotent handlers. Arguments match onLost, with reason `aborted` on rollback. Explicit release and cleanup remain mandatory. Legacy callbacks and failed rollback handlers can leave external effects behind. All handoff callbacks must return synchronously. Yielding during preemption aborts the handoff. A callback failure cannot veto explicit release or map unload.

Switch editions with the game closed. The standard edition marks leftover renderer files as `disabled`. Only a matching edition marker and both verified files allow the component profile to proceed to host checks.

AW 1.30 adds `HOST_API`. The SDK's `portable` starter depends on AW ^1.30.0 and uses `compatibility={profile='fortress-lua'}`. AW verifies exact builds at registration. Unverified releases block managed startup. After AW validates a new build, a mod using only stable AW APIs can keep the same files. `aw.hostProfiles()` returns detached policy rows. Use `aw.isFortressLoaded()` and `aw.mapSize()` for fortress state and dimensions. The independent `smooth-movement` profile covers the command interface. Check the loaded plugin separately. `aw.smoothMovement()` only reads the three boolean settings. Neither profile authorizes native code.

AW 1.29 adds `LIFECYCLE_API`. In a module scanned by DFHack, add `lifecycle={start=start}` to your registration before the module guard. Each fortress load calls `start(client, ctx)` in required dependency order. `ctx` provides `id`, `session`, `attempt` and `reason`. Return `false, reason` or raise an error to abort startup. An optional `stop(ctx)` runs in reverse dependency order, including after partial startup failure. The map may already be gone. Keep per-session state inside `start`. Neither hook may change registrations or lifecycle state.

AW releases owned callbacks, timers, claims and services. Save edits and external side effects remain. Automatic retries default to zero. For repeatable initialization, use `retries=2, delay_ticks=120`. Set `recover=true` to also retire and restart after an AW callback fails and is stopped. Cleanup is deferred to the next frame. The failed event is never replayed. Startup and callback failures share a budget of at most five retries per session. Retry ticks pause with the game.

`aw.lifecycle(id)` inspects managed instances. `aw.stop(id)` suspends one until restart or next load. `aw.restart(id)` resets the budget and checks dependencies. Run `anvilweave ui lifecycle` or `anvilweave lifecycle pause_counter restart` with the SDK's `pause-counter` starter. Mods without a lifecycle declaration retain their existing behavior.

### Host compatibility and feature fallback

Run `anvilweave compat` or `anvilweave ui compat` at the title or in a fortress. `anvilweave compat * 53.17-r1` compares current declarations against that DFHack release and the current host. The comparison covers registered mods and changes in DFHack version matches only. It cannot reconstruct previous API availability or plugin state.

AW 1.28 adds `COMPAT_API`. A top-level `compatibility={df='53.17',dfhack='>=53.17-r1 <53.18-r1'}` is required for the whole mod. For an optional path use `compatibility={features={dimensions={lua={'dfhack.maps.getTileSize'}}}}`. Call `m:canUse('dimensions')` or `m:withFeature('dimensions', readMap, showSummary)`. The chosen callback receives the client and, for the fallback, the reason. Callback errors propagate. Checks run on demand and do not revoke running timers or listeners.

`aw.probe(rule)` checks one rule. `aw.compatibility(id, previous_dfhack)` returns the host, per-mod checks and version match changes. All conditions in a rule must pass. Numeric ranges apply to stable releases. Use exact DFHack releases for plugin checks. `plugins={eventful={}}` checks that eventful is loaded. No check loads a plugin, changes its state or invokes the Lua function being checked. Try the SDK `compat` starter for a runnable example.

### Agriculture and vegetation

AW 1.27 adds `AGRICULTURE_API == 1`. Use `anvilweave ui farms` to inspect planting plans, fertilization, crops and vegetation watches. Use `anvilweave farms [plot_id]` for text output. The demo starts with `anvilweave-demo farms start` and stops with `anvilweave-demo farms stop`.

```lua
m:onFarm('crop.mature', 'ripe', function(e) m:log(e.species) end)
m:onFarm('crop.harvested', 'food', {plot_id=8}, function(e) m:log(e.job_id) end)
```

Query plots with `m:farms()`, `m:farm(id)` and `aw.agriculture()`. Filter `m:crops()` and `m:onFarm(event,key,[filter,]fn)` by `plot_id`, `id`, `seed_id`, `species` and `stage` (`sown`, `growing`, `mature`). A crop's current item ID can change when a seed becomes a mature plant. `seed_id` survives a unique observed replacement at the same tile, plot and species. Count planted items separately from harvested yield. Read `counter`, `duration` and `progress` for growth.

Farm sampling starts with a silent baseline and repeats every 25 ticks. Subscribe to `crop.sown`, `crop.growth`, `crop.mature`, `crop.removed`, `crop.harvested` or `farm.changed`. The last event tracks plot presence, construction, fertilization and seasonal plans and accepts only `plot_id`. Events include `previous` and `current` when available. Remove listeners with `m:off(event,key)`. Removals wait one extra sample. Confirmed harvests require a mature item to disappear and a matching job completion at that tile. They also trigger `crop.removed`. Ambiguous removals are left unconfirmed.

`m:plantSpecies(raw_id)` returns seasonal flags and a growth window check. `m:plantingInfo(pos,raw_id)` combines those with soil, tile-specific mud, surface or underground placement, ground shape and liquid depth. `candidate` is a preliminary check. Biome, exact cavern depth, occupancy, seed supply and access can still prevent planting.

Use `m:plantAt(pos)` and `m:plants(area,filter)` for visible wild plants at their root positions. Synchronous searches allow 256 tiles. `m:watchPlants(key,area,fn,opts)` samples up to 65,536 tiles on the shared terrain scheduler. Filter by `kind` (`tree` or `shrub`), `species` and optionally `changes` for watches. Check `e.changes` for `appeared`, `removed`, `grown` (height increased), `matured` (sapling became a tree), `died` or `felled` (disappearance with a matching felling job). Only the last 512 felling receipts are retained. Short changes can be missed. `m:plantStatus(key)` shows scan progress, full-area counts and matching events. Stop with `m:unwatchPlants(key)`.

### Terrain and environment

AW 1.26 adds `TERRAIN_API == 1`. Use `anvilweave terrain [x y z]` for a tile report or `anvilweave ui terrain` for the cursor tile, area summaries and sampling progress. Refresh with Ctrl+R. Try `anvilweave-demo terrain start` and `anvilweave-demo terrain stop`.

```lua
local area = m:areaAround(m:mapFocus(), 4)
m:watchArea('gate', area, function(e) m:log(e.crossings.flood) end, {changes={'flood'},water_at=4})
```

`m:mapFocus()` returns the map cursor or viewport center. `m:tile(pos)` returns a detached snapshot or `nil` for an unallocated block. Hidden tiles expose only `pos` and `visible=false`. Visible tiles include `tiletype`, `shape`, `material` (category), `special`, `dig`, `liquid` (`dry`, `water` or `magma`), `depth` (0 to 7), `temperature` (native units), `light`, `outside` and `subterranean`.

`m:areaAround(pos, radius, z_range)` clips to the map and defaults to the current level. Areas accept a single position or inclusive `x1,y1,z1,x2,y2,z2` bounds. `m:tiles(area, filter)` reads up to 256 tiles synchronously, skipping unallocated blocks. Filter by `visible`, `shape`, `material`, `tiletype`, `dig`, `liquid`, `light`, `outside` or `subterranean`.

`m:watchArea(key, area, fn, opts)` observes up to 65,536 tiles. Change a watch by reusing its key or remove it with `m:unwatchArea(key)`. Use `opts.changes` to select any of `terrain`, `dig`, `excavated`, `liquid`, `temperature`, `light`, `outside`, `subterranean`, `visibility`, `flood`, `magma` and `heat`. Omit the options to receive all changes except heat thresholds. One `tile.change` event per changed tile contains `pos`, `tick`, `previous`, `current`, a `changes` flag table and `crossings`. Threshold entries are `rise` or `fall` for water depth (`water_at`, default 4), magma presence or temperature (supply `heat_at`). Excavation is inferred from a designation or worn wall followed by a corresponding shape change. Revealing a tile reports visibility alone.

`m:areaStatus(key)` returns baseline readiness, progress, last complete pass counts and the most recent matching change. `aw.terrainStatus(pos)` reports map dimensions and active watches with an optional tile snapshot. Identical areas share a scan. Every listener starts with a silent baseline. One shared timer reads at most 64 tiles every 5 ticks, checking a soft 3 ms budget between batches of up to 8. Large areas take longer to revisit and brief changes can be missed. Removing the last watch stops the timer.

### Jobs and hauling

AW 1.25 adds `JOB_API == 1`. Use `anvilweave ui jobs` for the Jobs page, Ctrl+R to refresh, and `anvilweave jobs [id]` for a text report. Try `anvilweave-demo jobs start` to collect history. Stop the demo with `anvilweave-demo jobs stop`.

```lua
m:onJob('haul.delivered', 'cargo', function(e) m:log(table.concat(e.delivered_ids, ', ')) end)
m:onJob('job.stalled', 'wait', {state='waiting', after=1200}, function(e) m:log(e.id) end)
```

Read active tasks with `m:jobInfo(id)`, `m:jobs()` or `m:hauls()`. Lists and `m:onJob(event, key, [filter,] fn)` accept `id`, `worker_id`, `building_id`, `item_id`, `job` (DF enum name), `state`, `reaction` and `hauling`. Lists also accept `limit`. Use `m:jobHistory{outcome='completed',limit=5}` for five recent completions, newest first. `m:jobIssues()` flags shared workers, inputs, similar orders and stalls for review. `aw.jobStatus()` includes current jobs, counts, issues, recent endings and sampling status.

Subscribe to `job.created`, `job.waiting`, `job.assigned`, `job.started`, `job.suspended`, `job.resumed`, `job.stalled`, `haul.started`, `haul.delivered`, `job.finished`, `job.cancelled` or `job.ended`. Unsubscribe with `m:off(event, key)`. Events carry independent copies of `previous` and `current` when available. Assignment can precede work. Short gaps between actions do not restart the same assignment. Use `job.ended` alone to count cycles. Repeating jobs can reuse IDs.

Inspect `outcome` and `reason`. A DFHack completion (`native`) or verified delivery (`destination`) yields `completed`. `cancelled` is inferred from `item_lost` or removal of an unassigned suspended order with its building still present (`removed_suspended`). Other disappearances yield `unknown`. A missing job gets one more sampling period for late notifications. `previous.haul.source` estimates the first tile of a single load observed before pickup. Check `haul.destination`, `haul.container_id` and `haul.cargo` for route details. Delivery requires evidence of transit or a prior location away from the target and confirmation of all cargo IDs. Partial loads or missing references cannot certify delivery.

Queries share a per-tick cache. The first observer starts a shared 10-tick sampler with a silent baseline. Brief changes can be missed. Stalls fire once per unchanged interval, after 1,200 ticks by default (minimum 10). Suspended tasks and active sleep or rest are excluded. The last observer stops sampling. The last 32 endings remain available until the map unloads.

### Buildings and workshop queues

AW 1.24 adds `BUILDING_API == 1`. Inspect the fortress with `anvilweave buildings` or `anvilweave ui buildings`. Use `aw.buildingStatus()` to read workshop and furnace snapshots without starting background observation.

```lua
m:onBuilding('building.completed', 'beds', {type='Bed'}, function(e) m:log('Built '..e.id) end)
m:onBuilding('workshop.idle', 'still', {subtype='Still'}, function(e) m:log('Idle '..e.id) end)
```

Optional filters accept `id`, `type`, `subtype` and `complete`. Cancel with `m:off(event,key)`. The new events are `building.created`, `building.completed`, `building.removed`, `workshop.queue`, `workshop.start`, `workshop.stop`, `workshop.state` and `workshop.idle`. Each callback gets `event`, `id`, `tick` and detached `previous` and `building` snapshots when available. Start and stop include `job_id` and `worker_id`. The original `building.changed` still delivers a numeric ID.

`m:buildingState(id)` gives ordered jobs, assigned workers and one of `building`, `removing`, `idle`, `queued`, `suspended` or `working`. Working requires an unsuspended job, a positive timer and the assigned worker performing that job within the footprint. A stop can mean interruption or reassignment. Count successful jobs with `production.completed`. State queries share a same-tick cache. Pass a maximum age of 0–1200 ticks as the second argument to allow older snapshots.

Use `m:buildingContains(id,pos)` and `m:buildingTiles(id,limit)` to respect irregular extents. The latter returns tiles and a truncation flag. `m:buildingWorkerIds(id)` and `m:buildingItemIds(id)` return sorted unique IDs. Missing buildings return nil for snapshot and list queries.

Existing buildings and jobs establish a silent baseline. The shared timer samples workshops every 10 ticks and starts a sliced building pass about every 30 ticks. Brief changes can be missed. Removal includes cancelled plans. Re-register after loading a map.

### Item lifecycle and stock thresholds

AW 1.23 adds `INVENTORY_API == 1`. Use `anvilweave inventory`, `anvilweave ui inventory` or `aw.inventory()` to inspect subscriptions and rolling counts in a loaded fortress.

```lua
m:watchStock('drinks', {type='DRINK',rotten=false}, 50, function(e) m:log(e.direction..' '..e.units) end)
m:onItem('item.stack', 'food', {type='FOOD'}, function(e) m:log(e.id..' '..e.delta) end)
```

Stock uses units across live in-play stacks. The first pass establishes a silent baseline. Later crossings report `below` or `recovered` with `threshold`, `previous`, `units`, `previous_objects`, `objects`, `started` and `tick`. Cancel with `m:offStock('drinks')`. The count is a rolling observation. It can include forbidden or inaccessible stock.

Use `onItem` for `item.created`, `item.stack`, `item.moved`, `item.container`, `item.wear`, `item.rotten`, `item.destroyed` and `item.consumed`. Filters accept `type`, `material`, `minQuality` and `maxQuality`. The `rotten` boolean applies to queries and stock thresholds only. Each event has `id`, `event`, `tick` and detached `previous` and `item` snapshots when available. The legacy `m:on('item.created', ...)` still receives a numeric ID. Remove an item subscription with `m:off(event,key)`.

Destruction means the ID is missing or flagged for garbage collection. Consumption is inferred only from observed single-input citizen Eat or DrinkItem jobs with a one-unit reduction at completion. Short jobs and other uses may go unreported. A stack reduction alone can also represent a split. Avoid double counting related events. Observers share a sliced scan with a 60-tick target interval and up to 512 entries per slice. Brief changes between passes may be missed. Re-register after loading a map.

### Fortress calendar, weather and region

AW 1.22 adds `WORLD_API == 1`. Run `anvilweave world` or `anvilweave ui world` in a loaded fortress. Press Ctrl-R to refresh. Read `m:clock()`, `m:weather()` or the combined `m:world()` / `aw.world()` snapshot. World, site and region fields are optional. The region describes the site anchor on the world map. Climate and alignment values are raw game data.

```lua
m:onDate('morning', {hour=6}, function(c) m:log(c.month_name..' '..c.day) end)
m:on('weather.change', 'local', function(w) m:log(w.previous..' -> '..w.kind) end)
```

Omit `month` for a monthly rule, omit both `month` and `day` for a daily rule. A month alone selects day 1. Valid values are month 1–12, day 1–28 and hour 0–23, with midnight as the default. Cancel with `m:offDate('morning')` and `m:off('weather.change','local')`. Register again on map load.

Clock events are `time.year`, `time.season`, `time.month`, `time.day`, `time.hour`, `time.dawn` and `time.dusk`. Each callback receives the current clock fields, `event` and a previous clock snapshot. Day runs from 06:00 up to 18:00 by convention, independently of tile lighting. Weather callbacks receive `event`, `clock`, `previous` and `kind`. Possible readings are `clear`, `rain`, `snow` and `unknown`. A change precedes a rain or snow stop, then a start, e.g. `weather.rain.stop` followed by `weather.snow.start`.

Subscriptions share one game timer. The first observation is silent. Time jumps coalesce to the latest hour. Local weather is sampled at most 10 game ticks apart and brief transitions can be missed. Missing readings reset the baseline. Queries alone never start a timer.

### Editor support and starter projects

The matching standalone SDK includes nine starter mods and LuaLS definitions. Run `./aw.ps1 templates` in the SDK directory. Create a project with `./aw.ps1 new my_cellar panel`. Open `my-cellar/` in your editor, try `m:` and `m:slider(`, then run `./aw.ps1 pack my_cellar` to create a player ZIP without editor files. Players only need DFHack, a compatible AW core and the mod.

### Debug center

In a loaded fortress, run `anvilweave ui debug`. Enter filters by mod, Ctrl-G returns to all mods, Ctrl-J cycles views, Ctrl-F searches, Ctrl-L freezes or resumes updates, Ctrl-H toggles tracing and Ctrl-E exports the retained history for the current mod scope. Search and view filters apply to the display only.

Use `m:logAt('warn','Queue is nearly full')` and `m:watch('pending_jobs',pending)` where values change. Existing `m:log(message)` calls appear at info level. A watch takes a boolean, a finite number or a single UTF-8 line up to 240 bytes. Use `m:unwatch(key)` to remove it. With `aw.DEBUG_API == 1`, read `aw.debugSnapshot(nil,{kind='log',level='warn',limit=10}).entries` for the most recent warnings and errors. AW keeps the last 256 logs, 256 trace entries and up to 32 watches per mod, 256 total. History is cleared on map unload.

To troubleshoot, run `anvilweave trace on my_mod`, reproduce the issue, then run `anvilweave trace off` and `anvilweave report my_mod`. Substitute the registered mod ID. Tracing defaults to off. It records callback labels, senders, nested calls and queue outcomes without copying arguments or replies. The report is a local UTF-8 file in the DF data directory. Review messages and watches before sharing. `aw.debugReport(id)` returns text without creating a file.

### Shared mod panels

Run `anvilweave ui panels` in a fortress. With the optional demo installed, try `anvilweave-demo panel`. Use Enter to edit, Ctrl-D to reset, Ctrl-P and Ctrl-N to navigate sections or list pages, Ctrl-F to search, Ctrl-J to cycle groups, Ctrl-G to go back and Ctrl-R to refresh.

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_mod')
if aw.PANEL_API == 1 then
    m:toggle('enabled','Enable Mod')
    m:slider('volume','Volume',0,100,{integer=true,default=50})
    m:dropdown('speed','Speed',{'slow','normal','fast'},{default='normal'})
    m:progress('jobs','Completed',7,10)
    m:status('queue','Queue','3 remaining','info')
    m:list('tasks','Tasks',{{id=41,label='Prepare meals',group='Kitchen'}},
        function(mod,id) mod:log('Task '..id) end)
end
```

Declare controls once per fortress load. Editable controls return their current value. Use `m:controlValue(key)`, `m:setControl(key,value)` and `m:resetControl(key)` to read or change it. The optional `changed(m,new,old)` runs after a successful write that changes the value. Save the game to retain choices per mod and site. Reissue progress, status or list snapshots when their source changes. Use a stable, unique ID per row. Pass `page` and `help` in the options table, or use `m:button(key,label,action,help,page)` for a panel action. Labels can reference plain translation keys such as `'@enable'`. A panel remains accessible through the directory if `m:showPanel(page)` returns `nil,'busy'`. Use `m:removeControl(key)` or `m:removeButton(key)` to withdraw an entry without deleting saved choices.

With `aw.LOCALIZATION_API == 1`, add `translations={en={low='Only {count} left'},fr={low='Il en reste {count}'}}` to a mod declaration. In a fortress, call `m:notify(m:t('low',{count=12}))` or `m:window('Stock',m:t('low',{count=12}))`. Templates are UTF-8. Use `{{` and `}}` for literal braces. A separate mod can declare `language_packs={pantry={fr={low='Il en reste {count}'}}}` and require the target mod. Author translations win. Conflicting add-ons fall back to a parent tag and then the author's default language, normally English. Retain the source placeholders.

Select a language in `anvilweave ui languages` and save your game to keep the choice for that fortress. Use `aw.language()`, `aw.setLanguage('fr')` or `aw.languages(id, tag)`. The last call checks coverage without changing the selected language. Native DF messages use lossless conversion or a readable fallback. In graphics mode the AW banner, inbox detail and message dialog can draw translations with the bundled [GNU Unifont](FONT-LICENSE.txt). For assembled or deferred UTF-8 notifications set `utf8=true`. Native game menus and unrelated mods keep their own language.

With `aw.HOTKEY_API == 1`, register `m:hotkey('open_panel', 'Ctrl+Shift+Y', open_panel)` on each fortress load. The optional fourth argument accepts `{label='Open panel', focus='dwarfmode/Default'}`. Use Ctrl, Alt or Super with a letter, digit or F1 through F12. Shift is optional. The callback takes no arguments. Sibling focus paths can share a combination. Parent and child paths overlap. Existing DFHack bindings and active AW actions take precedence. AW cannot enumerate operating system shortcuts, native game controls or private widget input.

Open `anvilweave ui hotkeys`. Press Enter, type a combination and press Enter again. Ctrl-X disables the action, Ctrl-D restores its default and Ctrl-R rechecks bindings. Save the fortress to retain overrides. A busy default appears as a conflict until released. Use `aw.hotkeys()`, `aw.hotkeys(id)` or `m:hotkeys()` for snapshots. Entries report `combo`, `focus`, `state` and an optional `reason`. Call `m:removeHotkey('open_panel')` to release the action. Check `anvilweave diagnostics` for conflicts.

In a fortress, call `m:notify('Low supplies', {category='stock', priority=2, building_id=workshop.id})`. Use `unit_id` instead for a citizen. Run `anvilweave ui notifications` to browse messages. Double-click or press Enter to locate a live target. Ctrl-U filters unread messages, Ctrl-J toggles the selected category, Ctrl-E marks a message read, and Ctrl-H mutes the selected mod's announcements. Ctrl-R refreshes the view. Muted messages remain in the inbox. History and mutes last until map unload.

`aw.NOTIFICATION_API == 1` enables this API. A message needs only a single line of up to 240 bytes. Priority is 0 to 3 and defaults to 1. Optional `key` merges updates from the same owner, category, target and silent mode for 1,200 ticks from the first message. Without a key, identical text merges. AW posts at most one native announcement per 100 game ticks, with the leading message and a count of additional entries. Use `aw.notifications(nil, {unread=true, min_priority=2})` for filtered snapshots. Retention is 50 entries per mod and 200 per map. Use `silent=true` for history only.

Use `anvilweave ui storage` or `aw.storage(id)` to inspect registered site settings and versioned records without running migrations. With `aw.STORAGE_API == 1`, declare `records={ledger={version=2, migrations={[2]=upgrade}}}` on registration. Existing unversioned AW records start at version 1. Keep each upgrade function pure and return the transformed JSON value. Optional validators must return true. Run `m:previewData('ledger')` or `m:previewConfig()` to test before normal access upgrades the record. Each successful upgrade stores one pre-upgrade snapshot in the same record. `anvilweave recover my_mod data ledger` previews rebuilding from that snapshot. Adding `--apply` replaces edits made since the snapshot. Back up the save separately. Each key is independent and external side effects cannot be rolled back.

Run `anvilweave ui plugins` to see the DFHack inventory and shared requirements. Add a mod ID to narrow the list. Use Ctrl-F to search, Ctrl-R to refresh and Ctrl-G to clear the scope. `aw.plugins(id)` keeps all owners of shared plugins visible. `anvilweave plugins` prints the host build and directory for the separate Windows player tool. Follow its `PLUGINS.md` after closing the game. The in-game library never installs or loads DLLs.

Use `anvilweave audit [id]` or `aw.audit(id)` to check registered dependencies, duplicate IDs, resource conflicts, plugin declarations, callback errors and slow calls. Start `anvilweave profile start` in a fortress and exercise your mod before auditing. `partial` means timing coverage is missing or limited. The report covers only observed AW activity. `aw.pluginStatus('eventful')` checks whether DFHack has loaded the named plugin. Check `enabled` separately when the feature needs it. `plugin_checks={eventful={optional=true}}` adds an audit warning if unavailable. AW never installs or loads plugins. The optional version argument refers to the host DFHack version.

For a mod that requires group interactions, declare `requires={anvilweave='^1.12.0'}`. For optional support, check `aw.INTERACTION_API == 1`. In a loaded fortress, replace `my_social` with your own unique mod ID.

```lua
local m = reqscript('anvilweave').mod('my_social', 1)
m:trigger('meet', {near={radius=4, relation='friend'}, hold=30, spread=true},
    function(e) m:interact('greeting', e, {duration=60, cooldown=300}) end)
```

The library reserves all participants together or leaves the group free. Other cooperating mods can listen for `interaction.start` and `interaction.end`. The game still controls native jobs and movement. To try this without writing a mod, install the matching demo, run `anvilweave-demo interactions`, let time pass and open `anvilweave ui interactions`. Stop with `anvilweave-demo uninteract`.

With `aw.CLAIM_MANY_API == 1`, use `local held, owner, err, blocked = m:claimMany(names, priority, onLost)` for a group of distinct resources. A waiting group reserves nothing. Check `m:ownsMany(names)` before use and call `m:releaseMany(names)` to release or withdraw the full set. Keep requests from one mod disjoint. The optional callback `onLost(names, nextOwners, reason)` runs once per lost group before commit. A preemption veto preserves the library's previous ownership and queue. External effects from earlier callbacks cannot be undone automatically.

With `aw.BEHAVIOR_API == 1`, call `m:unitState(id)` or `m:unitsWithState('working')` after loading a fortress. Check `m:isMoving(id)` and `m:isWorking(id)` independently of job assignment. For example, `m:on('unit.move.step', 'walk', function(e) m:log(e.unit_id..' '..e.direction) end)` reports adjacent moves. Use `m:off('unit.move.step', 'walk')` to unsubscribe. Open `anvilweave ui behavior` to inspect a snapshot.

With `aw.LIFE_API == 1`, query `m:isEating(id)`, `m:isDrinking(id)`, `m:isSleeping(id)` or `m:isResting(id)`. Subscribe to `unit.eat.start`, `unit.drink.start`, `unit.sleep.start` or `unit.rest.start` and their `.stop` counterparts. Stops include interruptions. Drinking includes water. The `life` field is `eating`, `drinking`, `sleeping`, `resting` or nil.

With `aw.RELATIONSHIP_API == 1`, call `m:relationships(id, 'friend')`, `m:recentContacts(id, 1200)`, `m:relationship(a,b)` or `m:hasRelationship(a,b,'partner')` for current citizens. Results are independent snapshots. The library requires mutual evidence for friendship and personal hostility. Shared meeting dates can come from group activities. In Behavior, press Enter on a citizen to browse relationships and Ctrl-G to go back.

With `aw.SOCIAL_API == 1`, query `m:isTalking(id)`, `m:isSocializing(id)`, `m:stress(id)` or `m:latestEmotion(id)`. The `unit.talk.start` and `unit.talk.stop` events include monologues. Only `mode == 'direct'` supplies a verified `target_id`. The `unit.social.start`, `unit.social.change` and `unit.social.stop` events report Socialize membership per citizen. Use `unit.stress.change` for the raw delta and `unit.stress.category` for a category change. `unit.emotion.new` scans up to eight citizens per poll, skips memories and may arrive later than the original `year` and `year_tick`.

All clients share one sampler at three simulation ticks for movement or speech and six otherwise. Very brief states can be missed. The first observation sets a baseline. Only `unit.work.complete` uses a native job notification with an identified citizen. It runs without polling. A stop alone does not establish completion.

In 1.1.1, check `aw.CLAIM_API == 1` before relying on `m:claim(resource, priority, onLost)`. The previous owner receives `onLost(resource, nextOwner, reason)` synchronously before ownership changes. Throwing an error or returning `false, reason` cancels a preemption. Explicit releases and cleanup still complete after logging errors. Do not change claims or registrations from this callback.

With `aw.MEMORY_API == 1`, record a shared event with `m:remember(a, "chat", {other=b})`. Query either participant with `m:memories(b, {other=a})` or `m:lastMemory(b, "chat")`. Each producer retains its latest 128 events in the fortress save. Only the producer can remove its events with `m:forgetMemories(a, "chat")`. Use Ctrl-M in Behavior to inspect a citizen.

With `aw.PERSONALITY_API == 1`, press Ctrl-K in Behavior. Use `m:trait(id,"CURIOUS")` for effective, base and temporary values or `m:personality(id)` for all facets. Read visible preferences with `m:preferences(id)` and arts with `m:interests(id)`. Check `m:likes(id,"creature","CAT")` and `m:dislikes(id,"creature","CAT")` independently.

With `aw.NEEDS_API == 1`, press Ctrl-N on a citizen in Behavior or use `m:needs(id)`. Read individual values via `m:need(id,"fatigue")`. Register `m:watchNeed("rest","fatigue",75000,fn,{unit=id,reset=50000})` for high and recovery edges. Stop with `m:unwatchNeed("rest")`. The shared sampler checks at intervals of at least 30 ticks. The initial reading is silent.

With `aw.SPATIAL_API == 1`, use `m:nearbyUnits(id,5)`, `m:nearbyBuildings(id,5)`, `m:zonesAt(id)`, `m:roomsAt(id)` or `m:sharedRoom(a,b,5)`. Default searches stay on one floor. `m:watchRange("door",pos,3,fn)` uses the shared citizen sampler. Stop with `m:unwatchRange("door")`. Press Ctrl-P on a citizen in Behavior.

In a fortress, use `anvilweave ui packs`. On a pack, Enter toggles overrides, Ctrl-H edits priority and Ctrl-E shows its contents. On a resource, Ctrl-P cycles previews and Enter chooses a source. Ctrl-D restores defaults for all packs in this fortress after confirmation. Save the game to keep changes.

Run `anvilweave diagnostics <reader_id>` for shared data link failures. Waiting for an absent optional provider does not block startup. AW 1.44 reports mod and interface mismatches separately and retains up to 32 fault summaries per fortress session. Lifecycle start, stop, migration and validation callbacks must return synchronously.

Version 1.54.21 keeps API 1 and the 0.5 and 1.0 save records. Back up your saves, close the game and replace the library and optional demo together. Run `anvilweave doctor` before and after loading. A mod requiring `^0.5.0` or `<1.0.0` will be blocked until its author updates the declared range. For the new cooperation API, use `requires={anvilweave='^1.1.0'}` or check `aw.COOP_API == 1`. The optional adapter in `examples/optional` lets older mods keep their original behavior when the library is absent. Use only the documented public API. Internal Lua modules can change.

Run `anvilweave-demo link` with the matching demo installed. Open Features to toggle production tracking and daily reports. Runtime shows resource owners and optional callback timings. Press Ctrl-R to refresh. Frame timers continue while paused. Reconnect listeners, services, timers, switches and claims after each map load.

With `aw.WORK_API == 1`, use `m:cachedCountItems(filter, maxAge)`, `m:cachedBuildingIds(filter, maxAge)` or `m:cachedCitizenIds(maxAge)` for shared queries. Age defaults to the current simulation tick and can be up to 1200 ticks. ID arrays are private copies. Use `aw.invalidateCache()` after changing data within a tick. `m:countItemsAsync(key, filter, done)` shares concurrent scans in slices of up to 512 items per frame. Handle `done(units, stacks, err, rolling)`. Rolling counts span ticks and can reflect changes during the scan. Use `m:countItems` for a live synchronous count.

`m:task(key, fn)` runs one step at a time. Return `true` to continue on a later frame. The shared queue runs up to eight steps per frame with a soft 2 ms budget. Keep each step short. `m:cancelTask(key)` cancels either kind of work for the caller. Frames continue while paused. Open `anvilweave ui work` or inspect `aw.workload()` for queue and cache statistics. Unloading a map clears both.

In a fortress, run `anvilweave ui performance` to start timing. Close the window, play, then reopen it and stop timing. Press Enter on a mod to inspect callbacks and Ctrl-G to return. `anvilweave performance [id]` prints a report. With `aw.PERFORMANCE_API == 1`, `aw.performance(id)` returns `owners` and `callbacks` ranked by self time, plus `failures`. Omit the ID for all mods. Timing covers the shared citizen poll (`anvilweave/behavior.sample`) and library-dispatched events, timers, messages, services and queued tasks. Self time excludes nested timed calls. A slow call takes at least 10 ms of self time. Errors from the last 32 distinct failing callbacks are retained even with timing off. `anvilweave profile reset` clears both timings and error summaries. All records expire on map unload.

Use `anvilweave ui discovery` or `anvilweave discover [package_id]` for an on-demand, read-only inventory. Missing declarations do not imply broken mods.

Install a matching DFHack build. Extract the library under the data directory reported by `lua ~dfhack.filesystem.getBaseDir()`, so you have `mods/anvilweave/info.txt`. Restart the game and run `anvilweave status`. Existing fortresses work. Use the two-line examples above after a fortress map loads. Choose a unique client ID. Listeners and timers are scoped to one map session. Register them again after loading. Site data persists with the save. The demo is optional.

Use `m:countItems{type='DRINK'}` for total units and stack count, including held and forbidden items. Query completed workshops with `m:buildings{type='Workshop',complete=true}`. Keep IDs across callbacks and resolve them again when needed. Use `m:onProduction(key, filter, fn)` to count manufacturing jobs. `m:onReaction(key, code, fn)` reports new output IDs per reaction product. A single job may trigger several product callbacks. See the Industry tab in the demo.

Open `gui/anvilweave` for the native mod center. In graphics mode, use the arrows beside the page number or press Ctrl-T / Ctrl-Y. Esc clears the detail filter, then goes back. Ctrl-O returns home. Ctrl-H in Diagnostics and Version watch locates related advice. Home search accepts IDs, English and pinyin with or without spaces. Text mode retains clickable tabs. Ctrl-F filters rows, Ctrl-R refreshes and Enter activates a row. The red X closes the window. Fixed Home shortcuts cycle through available pages in their category. Search results, mod shortcuts and commands retain the global page order. Open a mod ID under Mod settings to read its settings only. Ctrl-G switches between that mod and all mods. In Settings, Ctrl-D restores a single default. Ctrl-X asks before resetting the selected mod's fortress settings. It leaves mod-managed preferences alone. The Buffs tab is read-only.

Run `anvilweave ui diagnostics [id]` or `anvilweave diagnostics [id]` for version checks, dependency chains and suggested fixes. Ctrl-G on Mods checks one mod. Ctrl-G again returns to the full report. When `aw.DIAGNOSTICS_API == 1`, `aw.diagnostics(id)` returns a snapshot with `registered`, `blocked`, `warnings`, `dependencies`, `issues` and `claims`. Omit the ID to include all registrations. Use `issue.code` and `issue.severity` in scripts. A blocked link includes `chain` and `cause_code`. A missing optional integration and a waiting resource claim are normal. Only registered declarations and cooperative claims are visible.

In 1.2, bounded integers get a slider. Add a positive `step` for decimal sliders or `choices` for a list. Use `label` and `help` for single-line text. Drag, type a precise value or use Up/Down. Enter applies the draft, Esc cancels. When `aw.SETTINGS_API == 1`, use `m:option(key, field, read, write)` for existing preferences. Implement `read(client)` and `write(client, value)` using your own storage. The library validates values and checks readback. Handle rollback and raise an error on failure. Rebind after loading a map. Use `m:openSettings(key)` to focus a field.

Run `anvilweave doctor` to diagnose registered dependencies. Declare a mod once at module scope with `aw.register(id, spec)` as in the harvest example. Use `aw.check(id, range)` before calling optional dependencies. Use `anvilweave config <id> [key [value]]` or `anvilweave reset-config <id> [key]` inside a fortress. Settings are stored per site. Unregistered scripts are outside the dependency graph.

Use `m:buff(unit, 'strength', 'festival', {mul=1.5, duration='3d'})` for a three-day multiplier. Preview with `m:preview`, inspect with `m:stat`, remove with `m:unbuff(unit, 'strength', 'festival')`. Buffs persist across loads and directly modify saved attributes. **Before removing or downgrading**, stop applying mods, run `anvilweave purge --all` in each affected fortress, verify `anvilweave buffs` shows no tracked attributes, then save. Keep the library installed while restorations are pending.

[DFHack modding guide](https://docs.dfhack.org/en/stable/docs/guides/modding-guide.html) · [Lua API](https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html)
