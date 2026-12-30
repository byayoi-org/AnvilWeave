# AnvilWeave 通用模拟数据接口

AW 1.54.26 · SDK 0.6.39 · API 1 · 能力标记 `SIMULATION_API = 1`

1.54.25 新增跨页容器关联复核、过期原因计数和工作订单进度。读取回执可选分批校验。请先检查宿主能力，旧版可继续使用原来的查询方式。

在现有模组中读取居民、任务、工坊和可用库存，可以按需查询单项，也可以把大型列表分帧读完。只需要总量或变化提示时，优先使用[共享库存观察](SIM-INVENTORY.md)。普通查询无需操作授权。

修改游戏状态前，请先了解[受控操作](SIM-CONTROL.md)的本机授权要求。[工作订单](SIM-DIRECTIVE.md)支持只读预演和复核。创建一次性床铺订单或修改单项阈值需要单独确认，操作后可跨重载查证。

## 最小接入

在已登记的独立模组里，加载要塞后获取客户端。旧核心没有此能力时可以跳过相应功能。

```lua
local aw = reqscript('anvilweave')
if aw.SIMULATION_API ~= 1 then return end
local m = aw.mod('my_mod', 1)
local f, err = m:fortressSummary()
if f then print(f.active_units, f.buildings, f.time and f.time.paused) end
```

[独立示例](simulation-example.lua) 演示异步读取、翻页、增量轮询和取消。[LuaLS 声明](editor/api.lua) 列出方法、参数与返回结构。跨世界或重载后必须重新拿客户端。缓存键、修订号和本机只读观察器的请求编号均限本会话。创建工单和编辑条件的请求号需保留，重载后用 `m:workOrderReceipt(request_id)` 查证。无需原生插件、联网、外部进程或额外授权即可使用核心查询。

## 工坊目录接入

解压 SDK，将 `examples/aw-jobs-board` 整个复制到 `mods/`。安装 AW 后重启，进入要塞，在 DFHack 控制台运行 `aw-jobs-board`。大地图需等待几帧，输出显示采样任务数及年龄。用 `aw-jobs-board cancel` 取消尚未结束的读取。这个独立示例只读，无需其它客户端、联网、写入权限或原生插件。

接入已有模组时，将 SDK 根目录的 `simulation-example.lua` 放入 `scripts_modinstalled/internal/my-mod/`。将下例的 `my-mod` 替换为自己的命令名。把这段放在模组已成功注册、要塞已加载并取得客户端 `m` 的命令处理函数内。不要在标题界面扫描模块时启动读取。

```lua
local reader = reqscript('internal/my-mod/simulation-example')
local started, err = reader.scan(m, function(sample, why)
    if not sample then print(why); return end
    if sample.stale or not sample.complete then print('Refresh required'); return end
    print(sample.job_count, sample.age_ticks)
end)
if not started then print(err) end
```

若文件安装在已有 Lua 搜索路径的 `my_mod/` 子目录，可沿用 `local reader = require('my_mod.simulation-example')`。两种加载方式公开同一组方法。窗口关闭时用 `reader.cancel(m)` 取消任务采样。选择库存观察时，先读[预览和失效规则](SIM-INVENTORY.md)，用 `reader.stopStock(m)` 退订。

## 按用途选择查询

| 组 | 入口与详细文档 | 读数边界 |
| --- | --- | --- |
| 01 物品 | [itemAvailability、inventoryPage](SIM-ACCESS.md) | 用途、堆数、数量、父容器、原版引用和 AW 占用。隐藏内容不计入可用量，未知量单列 |
| 02 任务 | [jobDiagnosis、jobRequirements、jobCandidates](SIM-INDUSTRY.md) | 分开提供阻塞证据、候选样本和未知项。不能还原原版调度器全部判断 |
| 03 供应 | [stockpileSettings、stockpileLinks、workshopSupply、supplyGraph](SIM-INDUSTRY.md) | 读取筛选、容量和指定关系。格子占用、样本和生产余量分开解释 |
| 04 工作订单 | [workOrders、workOrderConditions、workOrderJobs](SIM-INDUSTRY.md) | 原版管理者订单独立编号。只按有证据的字段关联任务 |
| 05 可达性 | [connectivity、pathEstimate、canAccessItem](SIM-ACCESS.md) | 几何距离、连通区、限制和现有路线分别报告。未调用原版寻路求解器 |
| 06 快照 | fortressSummary、fortressSnapshot、scanSnapshot | 摘要仅读取数量等标量。详细窗口按需分页、跨帧、有版本 |
| 07 增量 | getChanges、subscribeChanges | 两次采样间的差异。中间短暂状态可能遗漏 |
| 08 劳动 | [workDetails、unitJobEligibility、availableWorkers](SIM-INDUSTRY.md) | 劳动状态与限制逐项记录。候选人最终是否接单由游戏决定 |
| 09 搬运 | [haulInfo、haulHistory、stockpileFlows](SIM-LOGISTICS.md) | 复用任务观察。实际观察到的位置和确认时刻有采样误差 |
| 10 情绪 | [unitEmotions、unitMemories、unitNeedStatus](SIM-PEOPLE.md) | 读取原版经历和需求。压力来源没有确定因果时保留未知 |
| 11 区域 | [burrows、zones、locations、trafficInfo](SIM-PEOPLE.md) | 区分活动限制、房间、场所和交通权重 |
| 12 消息 | [announcements、gameReports、combatReports](SIM-PEOPLE.md) | 仅原版保留窗口。订阅按编号、内容及重复数检查遗漏 |
| 13 医疗 | [unitHealth、unitWounds、medicalJobs、hospitalStatus](SIM-PEOPLE.md) | 身体、损伤、医疗任务和医院资源按可读字段分别返回 |
| 14 性能 | simulationMetrics、worldLoadMetrics、scanMetrics、cacheMetrics、performanceSnapshot | 宿主速率、实体计数、AW 观察消耗。原版子系统内部耗时不可得 |
| 15 地图 | mapBlock、mapBlocks、mapLayers、watchMapBlocks、mapChanges | 按探索状态裁剪、视点块优先，覆盖层不完整时标明 |
| 16 本机读取 | [observerCapabilities、AWOBS/1](LOCAL-OBSERVER.md) | SDK 需主动启用，固定本地文件、分页、限流、拉取订阅和会话重连，无执行入口 |
| 17 操作 | actionCapabilities、previewAction、validateAction、executeAction、actionStatus、workOrderReceipt | 分别授权视角定位、暂停与继续、单名居民的活动区变更、任务加急和工作订单变更。见[受控操作](SIM-CONTROL.md) |
| 18 历史 | subscribeHistory、exportHistory、unsubscribeHistory | 按要塞、会话、客户端隔离的有限样本和事件摘要 |

## 证据与时效

先看返回值。失败通常为 `nil, code`，取消不存在的任务或订阅可返回 false。证据项的 `confidence` 为 confirmed、inferred、unknown 或 stale。confirmed 只确认该字段的事实，例如任务处于暂停状态。推断必须保留依据。未知、丢失和超出扫描预算的结果不能按零或否计算。各专章列出具体字段的可空性。查询结果是脱离游戏对象的值，客户端可自行保存副本。直接查询只反映调用当时，不能作为以后扣货或修改游戏的授权。

`m:fortressCapabilities()` 列出 schema、sections、session、host、native_readers、metrics 和限制。native_readers 表示宿主适配资格。字段缺失仍以对应读数为准。新增能力延迟初始化，不启用订阅时没有模拟采样循环。

## 快照、共享与分帧

```lua
local rev, err = m:scanSnapshot('overview', {
    citizens=true, jobs=true, workshops=true, inventory=false,
    limit=2048, budget=32, max_age=100,
}, function(s, why)
    if not s then print(why); return end
    local d = s.sections.jobs
    if not d.consistent then print(d.reason); return end
    local page = m:snapshotPage(s.revision, 'jobs', 0, 32)
    if page then print(d.count, s.complete, s.age_ticks, page.next_offset) end
end)
-- 视图提前关闭时使用 m:cancelTask('overview')
```

* `createSnapshot(options)` 与 `fortressSnapshot(options)` 最多执行第一批，返回 status 及 modules 中各列表前 64 行。无参数读 identity、time、population。可选 citizens、animals、units、buildings、jobs、workshops、hauls、military、mood、zones、burrows、locations、stockpiles、orders、inventory、reports、announcements、performance、map。population 给出活跃单位等原始计数，居民数用 citizens 的完整行数。military 只给小队编号、编制槽数、军令数。
* `snapshotStatus(revision)` 仅读状态。`continueSnapshot(revision, budget)` 每次推进一批，返回状态。每帧最多调用一次，避免同步循环。也可用上述 scanSnapshot 自动调度并在完成或失败时收回结果。`cancelSnapshot(revision)` 释放本客户端的引用。已调度的任务用 cancelTask 停止。
* `snapshotPage(revision, section, offset, limit)` 从零开始，按 next_offset 翻页，单页 1 至 128 行。采集未完成时页尾可能暂无新行。读完后再推进 UI 的版本号。
* done 仅表示扫描已结束。complete 表示所有请求组均满足当前读取契约，consistent 表示未观察到集合漂移或截断。按 sections 各自检查 count、scanned、reason、tick。tick 是窗口起点，last_tick 是末次采样，collected_ms 为宿主计时值，age_ticks 相对起点。超出 max_age 或时间倒退标 stale。跨帧窗口始终 atomic=false，集合大小、分页边界、重复编号可发现部分漂移，无法捕获所有页内变化。
* 同一地图中相同数据选项可共享扫描，按 max_age 允许复用旧结果，默认仅同刻。refresh=true 强制重读。会话最多缓存 8 个修订，超出时淘汰最早的窗口。每次预算 1 至 128，默认 32。限制按源记录计算，地图按块，原版链表需重新跳过前缀。单个宿主调用无法中断，预算不保证硬实时。每个修订最多 2,048 行，默认 1,024，另有 65,536 的估算存储单元上限。大列表用独立分页查询。
* 全库存统计推荐 `{inventory=true, summary_only=true, budget=32}`。按 filter、context 筛选，最多检查 262,144 堆，汇总在 sections.inventory.summary，不保留物品行。total = available + excluded + unknown，均为已读数量，unknown_stacks 另计无法确定数量的堆。concealed 和 skipped 表示隐藏与无法读取的记录数。需要物品明细时用 inventoryPage。一般任务与搬运列表最多推进到 4,096 条源记录附近。
* max_age 为 0 至 1,200 刻。即使某次结果过期，调用方仍能检查它的采集时刻。查询相同选项的客户端应根据各自容忍时长重新比较 age_ticks。

## 增量与地图

完成后将 cursor 交给 `m:getChanges(cursor, {budget=32})`。done=false 继续传旧 cursor。done=true 时按 section、kind、id 和 fields 处理 changes，从新 revision 分页读取值。kind 可为 added、removed、changed、replaced、summary_changed。同编号的宿主对象标记或类型发生变化可识别部分替换，地址与标记均被复用时无法可靠区分。窗口并非完整事件日志，may_have_missed 始终为真。

`m:subscribeChanges(key, options, callback)` 先提供带 baseline 的基线，之后按 interval 采集。取消用 `unsubscribeChanges(key)`。间隔 5 至 403,200 游戏刻，默认 100。每客户端最多 8 个同步、消息、地图和历史订阅，整张地图合计 32 个。每批完成后才开始下一次等待。慢消费者如发现 previous 与本地版本不一致，或收到 resync，应放弃未应用差异并重新取基线。单批上限 256 处变动。发生截断时不根据缺行判定对象已删除。退出地图会清除观察器和授权。

地图用绝对格坐标 `area={x1=...,y1=...,z1=...,x2=...,y2=...,z2=...}`，范围含两端。`mapBlock(bx,by,z)` 的 x、y 是 16×16 分块索引。`mapBlocks(area,{offset=0,limit=1,view=pos})` 在最多 1,024 块范围内每次读 1 至 4 块，view 所在块优先。翻页时保持视点不变。`mapLayers{area=area,view=pos}` 按 z 分组。隐藏格只返回 pos 和 visible=false。建筑、植物、地面物品和单位有独立读取上限。快照加 map=true、area，最多 16 块且受总存储上限限制。小视窗可用 watchMapBlocks(key,area,callback)、unwatchMapBlocks(key) 或 mapChanges(cursor)。

## 监控与历史

simulationMetrics 返回宿主报告的模拟与渲染速率、暂停状态、游戏刻和 Lua 堆 KiB。worldLoadMetrics 的 jobs_observed、animals_observed、liquid_tiles_observed 来自最近的对应扫描，液体只统计已观察的有水或岩浆格。scanMetrics 的 by_section 为扫描批次统计，calls 为方法调用统计，以 os.clock 计毫秒，嵌套耗时不可相加。cacheMetrics 报告命中、未命中、淘汰和当前版本数。performanceSnapshot 同时复用 AW 的模组耗时、派发和调度统计。采集数量不能证明卡顿成因。

```lua
local ok, err = m:subscribeHistory('recent', {
    population=true, jobs=true, hauls=true, mood=true, reports=true,
    production=true, consumption=true, deaths=true, performance=true,
    interval=600, capacity=12,
})
-- 稍后读取，若需长期保存请在取消前逐页复制到自己的存储
local page = m:exportHistory('recent', 0, 12)
m:unsubscribeHistory('recent')
```

capacity 取 1 至 64，默认 16。样本按时间先后排列，dropped 标明淘汰或缺失次数。库存可选 summary_only。生产、消耗、死亡、搬运事件复用已有监听，每个采样间隔最多保留 16 条即时事件。报告、公告、情绪、任务各取至多 16 行摘要，合计最多 32 条。检查 dropped_events 和 events_truncated。原版已有消息与轮询样本可能重复。没有观测到事件无法证明事件没有发生。取消后释放本订阅的监听与历史。

关于分帧预算、共享快照的新鲜度、增量及订阅，请参阅[多客户端快照与变化窗口](SIM-WINDOW.md)。

## 操作权限与错误处理

操作限于游戏内代码。玩家在当前要塞主动执行 `anvilweave camera my_mod allow` 后，目标模组再调用 `m:enableActions{locate=true}`。撤销用 `anvilweave camera my_mod deny`。该授权供可信模组协调使用，无法隔离可直接调用 DFHack 的本机脚本。预览可在授权前查看。示例请求为 `{kind='locate',target='unit',id=123,request_id='focus_1'}`，target 也可为 item、building 或 position，位置用 pos={x=...,y=...,z=...}。validateAction 和 executeAction 检查目标、可见性和界面状态。结果 requested 仅表示已请求视角移动。actionStatus(request_id) 查询结果。每会话每客户端最多记 64 个请求，重复请求不再次执行。视角动作无撤销承诺。暂停与继续需另行授权。活动区仅支持暂停时按指定居民、指定区域和指定方向授权一次，最长 30 秒。任务优先级仅调整原版加急标记，工作订单支持工坊上限、数量和单项阈值调整，以及固定类型的受控创建。选择、打开原版面板、劳动配置、仓库和批量写入仍未开放。本机只读协议无操作权限。

| 信号 | 处理 |
| --- | --- |
| unsupported_host、unavailable、read_failed、section_unavailable | 保留未知，参考宿主版本和专章，避免自动执行 |
| invalid_options、invalid_budget、unknown_section、missing_section、invalid_page、invalid_area、invalid_block、invalid_view、area_too_large | 缩小范围或修正参数 |
| snapshot_pending | 每帧推进一次原修订 |
| stale_session、resync_required、wrong_cursor | 丢弃游标，切档后重建客户端，再请求新快照 |
| source_changed、partial_read、row_limit、scan_limit、partial_terrain、partial_overlays | 降低负载、缩小采样窗口或重新采样，保留缺口标记 |
| change_limit、partial_scan | 放弃增量，重新获取所需分组 |
| invalid_subscription、duplicate_subscription、subscription_limit、queue_full、event_unavailable、history_not_found | 检查键、监听能力与数量，先释放旧订阅 |
| unsupported_action、permission_denied、ui_busy、hidden_target、missing_target、target_changed | 停止操作，重新检查玩家许可和目标 |
| invalid_request、request_conflict、request_limit、unknown_request | 校验参数，先查询请求状态，不自动改号重试 |
