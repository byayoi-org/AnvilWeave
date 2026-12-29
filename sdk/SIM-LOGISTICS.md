# 搬运观测与仓库流向

API 1 · 只读。五个查询复用当前地图的任务记录。单独查询不会启动定时器，也不会补录过去的搬运。需要连续观测时，选择以下一种方式。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_mod', 1)  -- 已登记、地图已加载

m:onJob('job.ended', 'cargo', {hauling=true}, function(e)
    local batch = m:haulHistory{id=e.id, limit=1}
    -- 同一 ID 可能重复使用。结合时间、货物和任务类型查看。
end)
-- 停止时调用 m:off('job.ended', 'cargo')
```

也可用 `m:subscribeHistory('cargo', {hauls=true})` 启动有界历史采样，结束时调用 `m:unsubscribeHistory('cargo')`。导出的 `logistics` 是当时的滚动窗口汇总。相邻窗口可能重叠，直接累加会重复计数。

## 五个查询

| 调用 | 返回 |
| --- | --- |
| `m:haulInfo(job_id)` | 当前搬运任务，查不到返回 `nil, 'haul_not_found'`。尚未订阅时只能获得当前快照。 |
| `m:haulHistory(filter)` | `rows` 按结束记录从新到旧排列，`capacity=32` 与其他已结束任务共享。 |
| `m:itemMovementHistory(item_id)` | 仅包含该货物的搬运历史。推车、接收容器等辅助角色不计入。 |
| `m:stockpileFlows(id)` | 涉及该储藏区的搬运意图及证据，每件货物一行。详见下文。 |
| `m:logisticsSummary(filter)` | 窗口汇总，跳过全部储藏区查询。 |

ID 为非负 32 位有符号整数。无效 ID 返回 `nil, 'invalid_id'`。历史和汇总共用可选筛选表，支持 `id`、`worker_id`、`building_id`、`item_id`、`state`、`job`、`reaction`、`outcome` 和正整数 `limit`。沿用 `jobHistory` 的值域，`hauling` 固定为 true。指定 `item_id` 后只保留命中的货物，再按任务条数应用 `limit`。筛选无效返回 `nil, 'invalid_filter'`。

## 如何读一条记录

- `id`、`job`、`state`、`worker_id`、`worker_pos` 取自最近一次在场观测。单件货物且来源可知时提供 `source`。多件货物请查看各自的 `cargo[i].source`。目标为 `destination` 或 `container_id`。
- 时间单位是游戏刻。任务首次和末次在场观测分别为 `first_observed`、`last_observed`。原生任务完成回执另记为 `finished_tick`。结束记录的 `end_tick` 优先使用回执时间，缺失时使用记录确认时间 `end_observed`。`elapsed_observed` 是首次观测到结束或当前观测的间隔。
- 每个 `cargo` 元素含 `id`、`pos`、`holder_id`、`carried`。观察到首次拾取转换才填 `pickup_tick` 和 `wait_observed`。若首次看见时已经在运，`first_in_transit=true`，来源和初始等待时间未知。
- `arrival_observed` 取交付证据写入结束记录的确认刻。任务消失时监视器会等一次轮询以接收迟到的完成回执，因此该值是到达时间上界。`transport_observed` 从拾取观测算到确认。缺少端点时省略对应时长。`observed_distance` 累加在场采样坐标之间的三轴绝对差，不推算采样间的路径、转弯和消失后的最后一段。
- `outcome` 可为 `active`、`completed`、`cancelled` 或 `unknown`。仅有原生完成回执时任务已完成，货物依然可能 `delivery='unknown'`。仅当监视器逐件核对到达目标位置或接收容器时标记 `delivery='observed'`。引用缺失时 `cargo_incomplete=true`。仅凭任务消失保留未知。取消由 `item_lost` 或 `removed_suspended` 推断，`confidence='inferred'`。`item_lost` 是任务级标志，不能证明某件物品被销毁。
- `complete=false` 提醒调用方这是有限采样。共享监视器按 10 游戏刻采样，可能错过短暂任务或交接。卸载地图会清空记录。

## 仓库流向与统计口径

`source_pile_now`、`target_pile_now` 用查询时的储藏区范围关联历史端点。先限定楼层和边界，再核对实际覆盖格，避免把异形储藏区的空洞算入。每次查询最多索引 512 个储藏区，缺专用列表时最多检查 2048 座建筑。最多核对 256 个不同端点、512 次格归属。无完整索引时不猜测归属。不会枚举库内物品。

`source_status`、`target_status` 使用 `identified`、`outside`、`ambiguous`、`unobserved`、`unavailable`、`limit`。交付目标为可移动容器时标为 `container`，不认定该容器所在仓库。`stockpileFlows` 的 `rows` 包含 `job_id`、`item_id`、`from`、`to`、`direction`（`in`、`out`、`internal`、`unknown`）、`outcome`、`delivery` 和 `delivered`。其中 `delivered=false` 仅表示未确认。`unresolved` 统计因端点未知而无法判定是否涉及该区的货物。`observed_transfers` 仅计已核对送达且两端分别对应不同储藏区的货物记录。历史布局可能已改变，关联始终标记为推断。

`logisticsSummary` 的 `history_size`、`completed`、`cancelled_inferred`、`unknown` 和 `item_lost` 按任务计数。`delivered` 按交付的货物 ID 记录计数，未换算堆叠数量。`wait_ticks` 和 `transport_ticks` 是各货物有证据的累计时长，分别对应 `wait_samples` 和 `transport_samples` 个样本。分母为零时均值未知。

离线回归可用 `lua tests/sim-logistics.lua`。测试使用真实 AW 客户端和模拟宿主，未加载游戏或玩家存档。
