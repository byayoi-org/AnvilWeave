# AnvilWeave Demo · 公民行为、跨 Mod 协作、库存、生产与限时属性

本模组由月之神社同人社区开发维护。 [GitHub 源码](https://github.com/byayoi-org/AnvilWeave) · [社团官网](https://byayoi.org/)

本项目原创代码与文档采用 [CC BY-NC-SA 4.0](LICENSE)（署名—非商业性使用—相同方式共享）。社团名称与像素 Logo 不在授权范围内。

## 资源包管理 · Pack manager

运行 `anvilweave ui packs anvilweave_demo`，可查看独立法语包和月铃（需另装）。选中资源按 Ctrl-P 预览，按 Enter 指定来源。选中包按 Enter 切换启用状态、Ctrl-H 设置优先级。保存游戏可保留本要塞的选择。

Open `anvilweave ui packs anvilweave_demo`. Use Ctrl-P to compare samples, Enter to choose a source or toggle a pack, and Ctrl-H to edit a pack's priority.

## 资源包 · Resource packs

运行 `anvilweave-demo pack` 载入 03 图片、动画与提示音。检查 `anvilweave packs anvilweave_demo` 后用 `anvilweave-demo pack off` 清理。安装配套法语包后可在语言目录里看到 fr。标准版仍能显示动画和翻译。

Run `anvilweave-demo pack` to bind the badge, animation and chime. Inspect `anvilweave packs anvilweave_demo`, then run `anvilweave-demo pack off`. The optional French pack adds a translation catalog. Playback requires the Windows x64 edition.

## 暂停提示音 · Pause chime

在要塞里运行 `anvilweave-demo sound` 试听半秒提示音。用 `anvilweave-demo sound pause` 启用暂停提示音，`anvilweave-demo sound off` 关闭。播放需要 Windows x64 组件包和已开启的游戏声音。运行 `anvilweave audio anvilweave_demo` 查看播放状态。示例 WAV 由源码库的 `tools/generate-chime.py` 合成。

In a fortress run `anvilweave-demo sound` to play a half-second chime. Use `anvilweave-demo sound pause` for pause notifications and `anvilweave-demo sound off` to stop. Playback requires the Windows x64 edition and game audio enabled.

## 03 动画 · Animation

运行 `anvilweave-demo animation`，观察 03 图标淡入、移动、淡出和循环。依次运行 `anvilweave-demo animation pause`、`anvilweave-demo animation seek 1200`，可将它停在中点。用 `anvilweave animations anvilweave_demo` 查看状态，随后用 `anvilweave-demo animation resume` 恢复或用 `anvilweave-demo animation off` 关闭。

Run `anvilweave-demo animation` in a fortress. Append `pause`, `seek 1200`, `resume` or `off` to control the moving 03 logo. Its millisecond clock advances even while the simulation is paused.

## 03 图片按钮 · PNG button

在要塞执行 `anvilweave-demo image`，点击 03 图标查看说明。运行 `anvilweave assets anvilweave_demo` 检查图片状态，运行 `anvilweave-demo image off` 关闭。示例将 34×34 像素原图切成 2×2 个界面格，缺失时保留可点击的文字 `03`。

Run `anvilweave-demo image` in a fortress and click the 03 logo. Inspect `anvilweave assets anvilweave_demo` and use `anvilweave-demo image off` to remove it. The button remains usable as ASCII if the PNG is missing.

### 试用模组生命周期

运行 `anvilweave-demo lifecycle` 查看已选择自动启动的模组。可以一起安装 SDK 的 `pause-counter` 示例，载入要塞后就能在 `anvilweave ui debug pause_counter` 查看暂停次数。使用 `anvilweave lifecycle pause_counter stop` 停止计数，使用 `anvilweave lifecycle pause_counter restart` 重新计数。本演示的其他功能仍由命令启动。

Run `anvilweave-demo lifecycle` to inspect managed mods. Install the SDK's `pause-counter` example to see an automatic start on fortress load. The other demo commands remain manual.

### 试用兼容性检查

标题界面运行 `anvilweave compat anvilweave_demo 53.17-r1`，查看从该版本到当前版本的匹配变化。载入要塞后执行 `anvilweave-demo compat`。在 DFHack 53.17 稳定版且地图 API 可用时，演示模组输出地图宽、高与层数。其他情况下会记录无法读取的原因。两条路径都会打开 Compatibility 页面，可按 Ctrl+R 重新检查。

Run `anvilweave-demo compat` in a fortress to see map dimensions or the reason they are unavailable, then inspect the checks in Compatibility.

### 试用农业与植物

1. 在要塞中将光标或视野中心移到树木附近，执行 `anvilweave-demo farms start`，打开 Farms 页。它会观察全要塞的农田，以及启动时所在层 11 × 11 格内的树木。到达地图边缘时缩小范围。
2. 关闭窗口并推进游戏。用 `anvilweave logs anvilweave_demo` 查看作物成熟、确认收获、幼树长成或确认砍伐的记录。`anvilweave ui farms` 可查看观察进度。已存在的作物与树木不会补发历史事件。
3. 使用 `anvilweave-demo farms stop` 解除这三个监听。只打开页面时使用 `anvilweave-demo farms`。

Run `anvilweave-demo farms start` near trees, close the Farms window and let time pass. The demo reports crop maturity and confirmed harvests across the fortress, plus trees maturing or being felled in a fixed 11 × 11 area. Check `anvilweave logs anvilweave_demo` and stop with `anvilweave-demo farms stop`.

### 试用地图与环境

1. 进入要塞，把光标或视野中心移到水渠、矿道附近。运行 `anvilweave-demo terrain start` 观察同一层周围 9 × 9 格，也可在 `start` 后指定 `x y z`。示例固定观察启动时的范围。
2. 关闭窗口并推进游戏。用 `anvilweave ui terrain` 查看扫描进度和最近一次变化。用 `anvilweave logs anvilweave_demo` 查看水深达到或跌破 4/7、岩浆出现或消退及推测开挖完成的记录。同一种液体提示的同一方向每 100 刻最多记一条，事件计数保留全部匹配结果。
3. 用 `anvilweave-demo terrain stop` 移除监听。只想查看状态时使用 `anvilweave-demo terrain`。

Run `anvilweave-demo terrain start [x y z]` to watch a fixed 9 × 9 area on one level. Without coordinates, the demo uses the cursor or viewport center. Close the window and let time pass. Check `anvilweave ui terrain` for counts and `anvilweave logs anvilweave_demo` for rate-limited liquid warnings, recoveries and inferred excavations. Stop with `anvilweave-demo terrain stop`.

### 试用任务与物流

1. 进入要塞，执行 `anvilweave-demo jobs start` 打开 Jobs 页并开始监听。只查看当前队列时用 `anvilweave-demo jobs`。
2. 关闭窗口，推进游戏。用 `anvilweave logs anvilweave_demo` 查看交付的物品 ID、停滞提示和推测的取消原因。用 `anvilweave ui jobs` 复查最近结束的任务，或在 `anvilweave jobs` 后加任务 ID。
3. 执行 `anvilweave-demo jobs stop` 解除示例的三个监听。其他模组的监听继续生效。

Run `anvilweave-demo jobs start`, close the Jobs window and let time pass. Inspect `anvilweave logs anvilweave_demo` for deliveries, stalls and possible cancellations. Use `anvilweave-demo jobs stop` to end these three subscriptions.

### 试用建筑与工坊

1. 在要塞内运行 `anvilweave-demo buildings start`。Buildings 页列出工坊、熔炉、队列和工人。关闭页面后让游戏推进。
2. 运行 `anvilweave logs anvilweave_demo` 查看建筑完工、工坊或熔炉开工和工坊进入空闲状态的记录。
3. 运行 `anvilweave-demo buildings stop` 移除这三个监听。只查看状态时运行 `anvilweave-demo buildings`。

Run `anvilweave-demo buildings start` and advance game time. Inspect `anvilweave logs anvilweave_demo` for construction completions, work starts and idle workshops. Run `anvilweave-demo buildings stop` to stop the three observers.

### 试用物品与库存预警

1. 在要塞里运行 `anvilweave-demo inventory start`，打开 Inventory 页面。关掉页面后让游戏推进一段时间。
2. 用 `anvilweave inventory` 查看扫描进度和饮料库存。首次统计建立基准，后续低于 50 份或恢复至 50 份才会触发阈值日志。
3. 运行 `anvilweave logs anvilweave_demo` 查看饮酒、熟食腐烂和库存记录。
4. 运行 `anvilweave-demo inventory stop` 移除这三个监听。只想查看当前状态时用 `anvilweave-demo inventory`。

Run `anvilweave-demo inventory start` and let the fortress run. Check `anvilweave logs anvilweave_demo` for drinking, spoiled meals and crossings at 50 drink units. Run `anvilweave-demo inventory stop` to stop all three observers.

### 试用世界日历与天气

在要塞内运行 `anvilweave-demo world` 查看日期、天气和区域。按 Ctrl-R 刷新。

1. 运行 `anvilweave-demo world start`，关闭管理页面并让游戏推进。
2. 每天 06:00、换季或天气改变时，示例会写一条日志。运行 `anvilweave logs anvilweave_demo` 查看记录。
3. 运行 `anvilweave-demo world stop` 停止这三个监听。其他示例功能继续运行。

Run `anvilweave-demo world start` to log daily mornings, seasonal changes and local weather. Close the page and let game time advance. Run `anvilweave-demo world stop` to remove the three subscriptions.

### 试用调试中心

在要塞内依次运行以下命令。若要查看受其他模组影响的结果，可在两次运行示例之间推进游戏。

```text
anvilweave trace on anvilweave_demo
anvilweave-demo debug
anvilweave trace off
```

示例读取当前公民人数和饮品数量，经过一次 `stock_sample` 消息传递，在 Debug 页显示 `citizens` 和 `drinks` 两个监视值，并按库存情况记一条信息或警告。Ctrl-J 切换视图，Ctrl-E 可将本模组的会话记录保存到本地。示例每运行一次取样一次，无后台轮询。`anvilweave-demo debug off` 撤掉两个监视值，已有日志保留至历史滚动淘汰或卸载存档。

Run the commands above in a fortress. The demo samples citizens and drinks once, sends the counts through an AW listener and opens Debug. Press Ctrl-J to switch views. Use `anvilweave-demo debug off` to remove the two watches. Tracing stays under player control.

### 试用库存面板

1. 在要塞中运行 `anvilweave language zh-CN`，再运行 `anvilweave-demo panel`。打开的 `General` 分区显示本要塞的实际物资计数。
2. 调整库存目标，用开关切换按件或按堆计数，下拉选择饮品、成品餐或种子。进度条最多显示 100%，库存状态里的数字保留实际数量。切换种类会重新统计，调整目标和计数单位会复用这次统计。
3. 按 Ctrl-N 切到 `Residents`，按 Enter 打开公民名单。Ctrl-J 按有无工作分组，Ctrl-F 按姓名或编号搜索，Ctrl-P 和 Ctrl-N 翻页。选中公民并按 Enter 后，可在 `anvilweave ui notifications` 查看关联该公民的静默消息。
4. Ctrl-G 返回分区，Ctrl-P 回到 `General`。选择“刷新快照”重新统计库存并更新名单。Ctrl-R 只重画已提交给 AW 的数据。
5. 游戏保存后会保留目标、计数单位和物资种类。读档后再次运行 `anvilweave-demo panel`。运行 `anvilweave-demo panel off` 移除本示例的控件，保留设置及其他示例功能。

Run `anvilweave-demo panel` in a fortress. Change the stock target, counting unit or supply type. Choose **Refresh snapshot** to count again. Press Ctrl-N and Enter to browse citizens, Ctrl-J to filter by job assignment and Ctrl-F to find a name. Save the game to retain your choices. Run the command again after loading. Use `anvilweave-demo panel off` to remove these controls.

### 试用多语言

1. 进入要塞并运行 `anvilweave language zh-CN`。
2. 运行 `anvilweave-demo translate`。解除暂停，查看中文提示。示例使用固定数字 12，与实际库存无关。
3. 运行 `anvilweave-demo translate window`，或打开 `anvilweave ui notifications` 查看原文。
4. 可选安装独立的 `anvilweave-demo-fr`，重启后在 `anvilweave ui languages` 选择 French。再次运行示例即可看到法语。用 `anvilweave language en` 恢复英文。

Run `anvilweave language zh-CN` and `anvilweave-demo translate window` in a fortress. The example uses a fictional count of 12. The optional `anvilweave-demo-fr` adds French without modifying the demo. Select a language in `anvilweave ui languages`.

### 试用快捷键

1. 进入要塞，在 DFHack 中执行 `anvilweave-demo hotkey`。返回普通地图，按 Ctrl+Shift+Y 打开示例面板。
2. 执行 `anvilweave ui hotkeys anvilweave_demo`。选中 Open demo tools，按 Enter 后输入新组合并确认。如果示例默认键已被占用，也可在这里重新选择。
3. Ctrl-X 禁用，Ctrl-D 恢复默认。保存游戏可以保留设置。下次读档运行 `anvilweave-demo hotkey` 重新登记动作。
4. `anvilweave-demo hotkey off` 注销本次会话的示例快捷键，保留玩家选择。

Run `anvilweave-demo hotkey` in a fortress and press Ctrl+Shift+Y on the main map. Open `anvilweave ui hotkeys anvilweave_demo` to rebind or disable the shortcut. Run `anvilweave-demo hotkey off` to unregister it for this session.

### 试用通知

在要塞选中一名矮人或建筑，连续运行两次 `anvilweave-demo notify`。打开 `anvilweave ui notifications anvilweave_demo`，查看 `work` 类别的合并计数。解除暂停后会显示一次原生公告。双击有目标的消息定位，Ctrl-E 只标记已读，Ctrl-J 按分类筛选，Ctrl-H 静音此来源。未选择目标也可以发送普通消息。本示例只在执行命令时发出通知。

Select a citizen or building, run `anvilweave-demo notify` twice, then open `anvilweave ui notifications anvilweave_demo`. Check the merged count and double-click the message to locate its target. Allow the game to advance for a native announcement.

在要塞中运行 `anvilweave ui storage anvilweave_demo`。1.15 将 `industry` 生产记录从隐式第 1 版升级到第 2 版，保留累计次数及建筑编号，把 `job` 改名为 `last_job`。有旧记录时可先运行 `anvilweave migrate anvilweave_demo data industry` 预演，再运行 `anvilweave-demo production` 读取并升级。检查 `anvilweave storage anvilweave_demo`，应看到目标版本 2 和快照版本 1。新要塞没有旧记录时显示 `EMPTY`，首次写入直接使用第 2 版。重置示例会删除计数及对应快照。

在标题画面运行 `anvilweave ui plugins anvilweave_demo` 查看示例声明的 `eventful` 及共用者。Ctrl-G 回到完整插件列表，Ctrl-R 刷新。无需另装第三方 DLL。

运行 `anvilweave audit anvilweave_demo` 一次检查示例的依赖、插件和回调。示例为工作和生产事件声明了可选的 DFHack 自带插件 `eventful`，可用 `anvilweave plugin eventful` 查看它的状态。标题画面缺少运行样本时会显示 `PARTIAL`。在要塞开启 `anvilweave profile start`，执行 `anvilweave-demo start`，让矮人完成工作后再审计。用 `anvilweave profile stop` 和 `anvilweave-demo stop` 结束测试。

运行 `anvilweave-demo interactions`，解除暂停后观察附近好友问候、高压力公民与好友、同时烹饪的熟手与新手，以及同一酒馆内参与同一社交活动的 3 到 6 名公民。示例为满足条件的人申请 60 个游戏刻的互动，成功时在 DFHack 控制台显示参加者。完成后示例对同一公民冷却 300 刻。这些标记表示模组发出的互动请求，不会替游戏编写对白或改变原生任务、技能与心情。

用 `anvilweave ui interactions anvilweave_demo` 查看结果，Ctrl-R 刷新，Ctrl-G 查看全部模组。运行 `anvilweave-demo uninteract` 停止这四条规则并取消示例仍在进行的互动。示例仅在当前要塞会话生效。

运行 `anvilweave-demo triggers [unit_id]` 观察工作中的疲劳，省略编号时检查全体公民。每名公民通常每 30 个游戏刻检查一次。全要塞模式会随人口分批检查，指定单人时仍按原时点检查。运行 `anvilweave profile start` 后推进游戏，再用 `anvilweave triggers anvilweave_demo` 查看批次、复用数和耗时。用 `anvilweave profile stop` 停止计时。持续工作且疲劳计时值达到 10000 满 60 刻，在 DFHack 控制台给出一次提示。条件中断后可以再次触发，两次提示至少间隔 1200 刻。示例阈值仅供演示。不会取消任务、修改需求或写入存档。

输入 `anvilweave ui triggers anvilweave_demo` 查看状态，Ctrl-R 刷新。用 `anvilweave-demo untrigger` 结束观察。换地图后需要重新开启。

运行 `anvilweave-demo events`，再推进一个游戏刻。示例把三次更新相加，订阅者只收到一次总数 3。用 `anvilweave events anvilweave_demo` 或 `anvilweave ui events anvilweave_demo` 查看记录。

选中公民运行 `anvilweave-demo skills`，可查看当前职业、等级最高的技能和最多三名烹饪人选。

先安装 AnvilWeave 1.25.0，再将示例包解压到同一个 mods 目录，确认路径为 `mods/anvilweave-demo/info.txt`。重启后运行 `anvilweave doctor`，确认核心库和 `anvilweave_demo` 均为 OK，然后进入要塞。

选中公民后运行 `anvilweave-demo personality`，或在命令末尾加单位 ID。示例读取好奇心、合群程度和易怒倾向，并逐条显示可见偏好的方向、类别、原始标识和名称。完整列表可在核心人物页按 Ctrl-K 查看。

选中公民后运行 `anvilweave-demo needs` 查看七项需求和状态读数。`anvilweave-demo watch-need` 演示单人的困倦提醒，达到 50000 时提醒，降到 30000 时恢复。首次读取仅建立基准。使用 `anvilweave-demo unwatch-need` 停止。前两条命令均可在末尾加公民 ID。

选中公民后运行 `anvilweave-demo nearby` 检查所在区域、同层五格内的公民人数和最近建筑。运行 `anvilweave-demo range` 开始监听这位公民周围三格的进出变化，`anvilweave-demo unrange` 停止。两项命令均可在末尾加公民 ID。

选中公民后运行 `anvilweave-demo memories`，或在命令后加单位 ID。示例读取最近一天的记录数，以及 DwarfTalk 写入的最近一次闲聊、倾诉与抱怨。没有任何模组写过记忆时会显示零条。

从 0.5 或旧版 1.x 升级时先备份存档，关闭游戏并同时更新两个包。1.25.0 示例需要 1.25.0 或后续 1.x 核心库。已有计数、配置和限时属性效果会随存档保留。读档后按需重启计数器。

### 查朋友和近期接触

选中公民后运行 `anvilweave-demo friends`，或输入 `anvilweave-demo friends <单位 ID>`。示例用 `demo:relationships(target, 'friend')` 列出双向朋友，用 `demo:recentContacts(target)` 统计最近 1,200 刻内双方都有一致见面记录的公民。一次群体聚会可同时产生多条记录。

### 观察一名公民

1. 在要塞里打开 `anvilweave ui behavior`，记下公民的数字 ID。也可以直接在游戏中选中公民。
2. 运行 `anvilweave-demo watch <ID>`，把 `<ID>` 换成数字。已选中公民时省略 ID。再次运行可换人。
3. 解除暂停，在 DFHack 日志查看移动、换层、工作、进食、饮酒、睡眠和休息事件。停止可能由中断引起，只有收到可确认执行者的劳动完成通知才显示 `unit.work.complete`。用 `anvilweave behavior` 查看各类活动的人数。
4. 运行 `anvilweave-demo unwatch` 结束观察。它不会停掉其他模组的监听。读档后如需继续观察，请重新选择公民。

使用支持 `SOCIAL_API` 的核心库时，观察命令还会记录说话、社交成员变动、压力和新情绪。`monologue` 表示独白，`direct` 表示已确认目标。输入 `anvilweave behavior <ID>` 查看社交名单、压力和最近一条情绪记录。情绪分批扫描，日志出现的时间可能晚于实际发生时间。

Run `anvilweave-demo watch` for the selected citizen or append a numeric ID from `anvilweave ui behavior`. Unpause to see movement, work, daily life, speech, social groups, stress and new emotions in the log. Use `anvilweave-demo unwatch` to stop.

### 试用共享缓存与分帧统计

在要塞中输入 `anvilweave-demo stock-async`，随后用 `anvilweave ui work` 查看扫描批数和缓存命中情况。按 Ctrl-R 刷新。`anvilweave-demo cancel-stock` 取消尚未结束的手动统计。跨游戏刻的统计会显示 Rolling count，在扫描期间物品数量可能发生变化。

`anvilweave-demo stock` 和 `stock` 服务复用本游戏刻的饮品计数与已建成工坊 ID。启用日报且报告包含库存时，日报会异步统计。`anvilweave-demo stop` 会取消待发送的库存日报。游戏暂停时分帧任务也会执行。

Try `anvilweave-demo stock-async` in a fortress, then open `anvilweave ui work` to see shared scans and cache hits. `anvilweave-demo cancel-stock` cancels a pending manual report. Rolling counts can span simulation ticks.

### 试用设置编辑器

进入要塞，运行 `anvilweave-demo settings`。用滑块调节加成或天数，也可以直接输入数字。选择 Report contents 可以切换工作计数、库存或两者。用 `anvilweave-demo status` 检查选择。加成和天数仅影响下一次主动执行的加成。

已安装 DwarfTalk 0.70 时，运行 `anvilweave-demo talk` 将气泡时长和交谈节奏放到示例的设置页。这个演示需要主动开启。时长为 2 至 30 秒，默认 3 秒。节奏有 quiet、balanced、lively 三档。两项均调用 DwarfTalk 自己的保存函数，影响所有要塞。修改前可以记下原值。Ctrl-D 恢复当前项的默认值。

`anvilweave-demo unlink` 断开示例的协作功能并移除两个控件，已保存的偏好继续生效。下次读档可再次运行 `anvilweave-demo talk`。此演示不改动气泡绘制方式。

Run `anvilweave-demo settings` for sliders and report choices. With DwarfTalk 0.70 installed, `anvilweave-demo talk` adds two preferences to the demo for this session. Changes are saved by DwarfTalk across fortresses. Use `anvilweave-demo unlink` to disconnect.

### 试用跨 Mod 协作

1. 在要塞中运行 `anvilweave-demo link`，或打开 Industry 选择 **Connect mods**。这会启动生产追踪、提供库存查询服务，并在 Features 页加入两个开关。重复执行不会叠加监听。
2. 运行 `anvilweave ui features`。**Track production** 控制本局的生产追踪。**Daily job report** 读写存档配置，需另行执行 `anvilweave-demo start` 启动普通工作计数器才会发送日报。
3. 在 Runtime 开启统计，关闭窗口并让工坊完成生产。重新打开 Runtime 查看耗时。按 Ctrl-R 刷新。
4. `anvilweave-demo unmonitor` 只停止生产追踪。`anvilweave-demo unlink` 还会撤回库存服务并移除两个开关，普通工作计数器继续独立运行。读档后按需再次执行 `link`。

另一个 Mod 可以在读档后订阅生产消息，并在需要时查询库存。把 `my_report` 换成自己的 ID。

```lua
local m = reqscript('anvilweave').mod('my_report', 1)
m:listen('anvilweave_demo', 'produced', 'log', function(e) m:log(e.job) end)
local ok, stock = m:call('anvilweave_demo', 'stock')
if ok then print(stock.drinks, stock.stacks, stock.workshops) end
```

`monitor` 和 `link` 都会在每项生产工作完成时发送 `produced`，内容与 `production.completed` 相同。只有 `link` 会提供 `stock` 服务。可以在示例启动之前订阅。服务尚未就绪时，`m:call` 返回 `false` 和原因，稍后可以重试。

### 查看库存与生产

1. 输入 `anvilweave-demo industry`，选择 **Stock report**。窗口列出饮品总份数、堆数和已建成的工坊数。统计包含携带中或被禁止使用的饮品，搬运和消耗会影响下一次查询。
2. 选择 **Start tracking**，按 Esc 返回并解除暂停。让木工坊制作一张床，或让酿酒厂酿一批酒。
3. 再次打开 Industry。Production jobs 显示生产工作次数、最近的工作类型和建筑 ID。Product events 单独统计 RAW 反应的物品产出通知。一次酿酒可分别触发饮品和种子的通知。两个数字不能相加。
4. 选择 **Stop tracking** 停止生产监听。Workshop 页的全部工作计数器仍可独立运行。

库存只在请求报告时扫描。生产面板读取本要塞的累计值，无需持续扫描物品。

### 在游戏里试用

1. 输入 `anvilweave-demo ui` 直达 Workshop。也可用 `gui/anvilweave` 打开管理中心。
2. 双击 Start counting，按 Esc 回到要塞，解除暂停并等待工作完成。再打开 Workshop，通过 Job report 查看累计值。Stop counting 会停止统计。
3. 通过 Open settings 进入配置页。选中 bonus、days 或 dailyReport 后按 Enter 修改。Ctrl-D 将单项恢复默认值，Ctrl-X 确认后重置本示例所有配置。
4. 下文的 boost 命令会实际修改单位。施加效果后在 Buffs 页查找单位 ID 或 festival，可检查来源、加成和持续时间。用 undo 提前撤销。

用 `anvilweave config anvilweave_demo` 查看当前要塞的配置。以下三个命令分别设置力量加成、持续天数和每日输出。可设置 1 至 500 点、1 至 28 天。修改只影响后续施加的效果，已开启的计数器会在下一次日报时读取开关。

```text
anvilweave config anvilweave_demo bonus 185
anvilweave config anvilweave_demo days 3
anvilweave config anvilweave_demo dailyReport false
```

用 `anvilweave reset-config anvilweave_demo` 重置配置。配置与工作计数分别保存，`anvilweave-demo reset` 不改配置。

选中一名居民，先运行 `anvilweave-demo preview` 查看变化。需要实际体验时再执行 `anvilweave-demo boost`。默认增加 100 点力量，持续一个游戏日，受个人上限限制。重复执行会刷新时长。要提前撤销，执行 `anvilweave-demo undo`。三条命令都支持在末尾加单位 ID，例如 `anvilweave-demo preview 2039`，实际 ID 随存档而异。

属性变化会写入存档。卸载示例前，运行 `anvilweave purge anvilweave_demo` 并确认无待恢复记录，然后保存。若还要移除核心库，按核心库说明清理所有来源。

| DFHack 命令 | 效果 |
| --- | --- |
| `anvilweave-demo industry` | 打开 Industry 生产面板。 |
| `anvilweave-demo stock` | 立即打印库存和工坊报告。 |
| `anvilweave-demo monitor` | 开始记录生产工作和反应产出。重复执行会替换旧监听。 |
| `anvilweave-demo production` | 显示生产统计和最近记录。 |
| `anvilweave-demo unmonitor` | 停止生产统计，保留数据。 |
| `anvilweave-demo start` | 开始统计接收到的工作完成事件，默认每个游戏日输出一次累计值。重复启动不会重复计数。 |
| `anvilweave-demo status` | 显示该要塞已记录的累计值。 |
| `anvilweave-demo stop` | 停止全部工作计数和日报，保留累计值。生产监听独立运行。 |
| `anvilweave-demo reset` | 停止两组监听，删除本示例的三项计数和最近记录，清除本示例的全部属性效果。 |

计数只覆盖运行期间收到的事件，随正常保存写入存档。读档后按需执行 `monitor` 和 `start` 继续累计。用 `anvilweave status` 查看监听和任务是否在运行。

Install beside AnvilWeave 1.25.0. Try `anvilweave-demo interactions` to reserve nearby groups, inspect `anvilweave ui interactions`, then run `anvilweave-demo uninteract`. Use `anvilweave-demo triggers` to monitor sustained fatigue at work. Inspect `anvilweave ui triggers anvilweave_demo` and stop with `anvilweave-demo untrigger`. Try `anvilweave-demo nearby` or `anvilweave-demo range` with a selected citizen. Stop the watch with `anvilweave-demo unrange`. Run `anvilweave-demo memories [unit_id]` to inspect recorded events. Upgrade both packages together. Use `anvilweave-demo friends [unit_id]` to list friends and count recent contacts. Run `anvilweave-demo link` to share stock, send production events and enable the Features switches. Run `anvilweave-demo unlink` to disconnect. Run `anvilweave-demo industry` for stock reports and production tracking. A single job can trigger several reaction product events. Restart tracking after loading a save. Open `anvilweave-demo ui` for the Workshop tab and the independent general job counter. Select a citizen and run `anvilweave-demo preview`, then `anvilweave-demo boost` for +100 strength for one day by default. Use `anvilweave-demo undo` to remove it early. The `reset` command clears all counts and demo buffs. Purge effects and save before uninstalling.
