# 版本巡检

[English](#english) · [SDK 首页](README.md) · [更新预演](IMPACT.md) · [宿主升级诊断](UPDATE.md)

载入要塞后，打开「兼容检查 → 版本巡检」或运行 `anvilweave ui watch`。AW 自动对照已登记模组的版本、依赖状态以及 DF、DFHack 和平台的变化。巡检本身只读。若有新增受阻，先用 `anvilweave diagnostics <id>` 查明原因。

在要塞默认界面，AW 借用现有工具栏每半秒的更新。连续两次观察稳定后，工具栏以琥珀色标记变化，有受阻模组时优先保留红点。关闭状态标记不影响对比。管理中心总览合并显示一条提醒。「暂时忽略」只关闭当前这次提醒。禁用整个工具栏覆盖层后，可打开管理中心或调用只读接口刷新检查。

## 哪些模组需要复验

右键 AW 图标，点击底栏「版本巡检」或按 Ctrl-W。首页 Ctrl-I 也可打开快捷菜单。待查时底栏有 !，总览的单条提醒优先显示新增受阻，其次是可选降级，再是建议复验。按 Ctrl-B 聚焦受影响模组，Ctrl-F 可输入 ID、`fuyan` 或 `shouzu`。Enter 查依赖诊断，Ctrl-H 查建议，存在关联前置时 Ctrl-P 可预演调整。Esc 依次清除搜索、退出筛选或返回。移除基准的 Ctrl-D 仅在巡检摘要可用。

新增受阻与可选降级依据基准和当前状态比较。建议复验表示仍满足声明，但当前声明涉及变化的宿主条件，或依赖的前置有版本变化。功能和插件声明只用于判断关联，不调用插件或测试脚本。AW 不会自动停用、更新或替换模组。没有保存基准时只能比较本次载入期间的变化。

## 重新载入要塞后对比版本

1. 在巡检首页按 Enter 选择「记为基准」并确认，或在当前组合运行正常时执行 `anvilweave version-watch accept`，再**保存游戏**。这会把当前状态设为该要塞的对照基准。
2. 更新后载入同一要塞，执行 `anvilweave version-watch` 查看变化。确认新组合运行正常后，再决定是否更新基准。
3. 若要移除保存的基准，执行 `anvilweave version-watch forget` 并保存游戏。之后只在本次会话内比较。

没有保存的基准时，AW 使用本次会话首次观察到的状态。首次巡检无法追溯之前的更新。未登记模组请另查[模组发现](DISCOVERY.md)。实际功能仍需在游戏内验证。

## 模组接入

查询时检查能力标记，旧核心可跳过巡检。建议在打开面板或手动刷新时调用。

```lua
local aw = reqscript('anvilweave')
if aw.WATCH_API ~= 1 then return end
local report, code = aw.compatibilityWatch()
if not report then return nil, code end
if report.changed then
    for _, mod in ipairs(report.mods) do
        print(mod.id, mod.before, mod.after, mod.previous or '-', mod.proposed or '-')
    end
end
```

SDK 0.6.36 起，`review` 给出当前依赖关系的影响范围。继续使用 API 1 和 `WATCH_API == 1`，旧核心没有此字段。原有 `mods` 和 `counts` 保持原义。下面的代码接在上例之后。

```lua
local review = report.review
if review and not review.unavailable then
    for _, row in ipairs(review.items) do
        print(row.id, row.kind, row.via, table.concat(row.chain, ' -> '))
    end
end
```

- `review.counts.blocked`、`lost`、`check` 分别统计新受阻、丢失可选依赖、建议复验的登记模组数，不计 AW 本身。每个模组只列一次，`items` 先按上述顺序再按 ID 排列。`unavailable` 为真时请勿将空数组解读为没有风险。
- 每行的 `id` 是当前模组，`kind` 为上述三种状态之一。`via` 为 `host`、`required`、`optional`、`indirect` 或 `declaration`。`host` 按需列出 `df`、`dfhack`、`platform`。`source` 为可定位的上游模组，可能已撤销登记。直接依赖可能附 `range`。
- `chain` 从当前模组开始，展示一条关联路径。超过 16 个节点时 `truncated` 为真，可另看 `source`。新登记和刚恢复的可用模组只在原变化列表中。巡检无法判断未声明的代码依赖，未登记包仍可用[冲突报告对照](COMPARE-CONFLICTS.md)检查。
- 只读结果与缓存相互隔离。自动检查不改变原要塞基准格式，不执行第三方回调或扫描包目录。当前声明改变但版本与可用性均未变化时，会重新评估已有变化的关联路径。没有任何可见版本或状态差异时，无法仅从旧基准重建过去的声明。

`aw.compatibilityWatch()` 需要已加载的要塞和可用的要塞数据。失败时返回 `nil, code`，例如 `fortress_required`。只读查询不会替玩家接受或清除基准。

| 返回字段 | 含义 |
| --- | --- |
| `mode` | `session` 使用内存基准，`saved` 使用该要塞的保存基准 |
| `changed` | 布尔值。仅宿主发生变化时也可为真 |
| `pending` | 布尔值，表示是否有待查看的巡检提醒。多项变化合并为一条提醒，可在界面关闭本次提醒，保留对照基准 |
| `host` | 有变化的宿主项数组，每项含 `key, before, after` |
| `mods` | 有变化的模组数组，每项含 `id, before, after, previous, proposed, action` |
| `counts` | 数字计数。宿主变化 `host`，模组新增、移除、改版 `added, removed, updated`，新增受阻、恢复 `blocked, restored`，可选依赖丢失、获得 `lost, gained` |

模组的 `before` 和 `after` 是基准与当前状态，取值为 `ready`、`blocked` 或 `absent`。`previous` 和 `proposed` 分别是基准版本和当前版本，缺失时可为 `nil`。`blocked` 只计新增受阻。`lost` 和 `gained` 分别按前后均可用的模组数统计，同一模组丢失两项可选依赖只计一次。

`action` 取 `blocked`、`restored`、`added`、`removed`、`lost`、`gained`、`updated` 或 `review`。列表只展示一项主变化，计数可以重叠。`reasons` 包含当前问题代码与可用的目标标识，`lost`、`gained` 为前后均声明的可选前置中变得不可用或恢复的标识数组。仅修改代码或版本约束且可用状态不变时，巡检可能无法识别。基准包含版本、登记 ID、状态及依赖标识，不含脚本路径、完整日志或回调。

若返回 `invalid_baseline` 或 `storage_unavailable`，先核对核心版本和存档备份。AW 不会自动覆盖损坏的记录。`host_unknown` 表示缺少宿主版本，`snapshot_limit` 表示记录超出格式限制，`stale` 表示确认前对照已变化。遇到 `write_failed` 或 `readback_failed` 时不要假定写入成功。

## English

Load a fortress and run `anvilweave ui watch` or open the watch page under **Compatibility**. AW compares registered mod versions, dependency states, DF, DFHack and platform details. Automatic checks are read-only.

1. With a working setup, run `anvilweave version-watch accept` and **save the game** to keep this fortress's baseline across reloads.
2. After updating, reload the same fortress and run `anvilweave version-watch`. Use `anvilweave diagnostics <id>` to investigate new blockers before accepting a new baseline.
3. To return to session-only comparisons, run `anvilweave version-watch forget` and save the game.

The [Lua example](#模组接入) checks `aw.WATCH_API == 1` for older cores. Call `aw.compatibilityWatch()` when opening or refreshing a panel. It returns a report or `nil, code`, including `fortress_required` when fortress data is unavailable.

* `mode` is `session` for the first in-memory observation or `saved` for a fortress baseline. A new session baseline cannot reveal earlier updates.
* `changed` is a boolean. Check both arrays. A host-only change can leave `mods` empty. Each changed `host` entry contains `key, before, after`.
* `pending` is a boolean indicating a pending reminder. AW groups changes into a single reminder. Dismissing it in the UI keeps the baseline intact.
* Each changed `mods` entry contains `id, before, after, previous, proposed, action`. States are `ready`, `blocked` or `absent`. The baseline and current versions (`previous`, `proposed`) can be `nil`.
* `counts` contains numeric fields `host, added, removed, updated, blocked, restored, lost, gained`. Only newly blocked mods count toward `blocked`. Each of `lost` and `gained` counts mods that stayed ready and lost or gained one or more optional dependencies.

Right-click the AW icon and press Ctrl-W. Ctrl-B limits Version watch to affected mods. Enter opens Diagnostics, Ctrl-H opens Advice and Ctrl-P previews a related provider when available.

SDK 0.6.36 adds optional `report.review`. Check its presence and `not review.unavailable` before using `review.items` or `review.counts`. Each consumer appears once as `blocked`, `lost` or `check`, in that order. The last group remains available under its declarations. Each row has `id`, `kind`, `via`, `host`, `chain` and `truncated`, with optional `source` and `range`. Paths start at the consumer and stop after 16 IDs. The original `mods` and `counts` retain their meaning. Checks use declared relationships only and cannot prove runtime failure.

Use [Discovery](DISCOVERY.md) for unregistered packages and [Update impact](IMPACT.md) to preview a planned change. Verify actual behavior in game.
