# 通用物品与可达性查询

适用于提供本组方法的 AnvilWeave API 1 核心。模块为按需、同步、只读查询。无需联网，不修改原版库存、任务、路径或 AW 占用。只在要塞已加载时使用已登记的客户端。切档、退回标题或重新载入后，丢弃之前的客户端、位置、ID 和分页偏移。

## 试用

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('my_fortress_tools', 1)
if type(m.inventoryPage) ~= 'function' then return end
local page, err = m:inventoryPage(0, 64, {
    filter = {type='BARREL'},
    context = {purpose='brewing'},
})
if not page then print(err); return end
for _, stack in ipairs(page.rows) do
    print(stack.id, stack.status, stack.available, stack.confidence)
    for _, b in ipairs(stack.blockers) do print(b.item_id, b.code, b.confidence) end
end
if not page.done then print('Next raw offset', page.next_offset) end
```

这个例子只处理首批 64 个在场物品中的桶。用下一次回调继续扫描，传入相同条件和 `page.next_offset`，不再调用即可取消。扫描多页时，物品进入或离开列表会改变偏移。需要一致性检测或多模组复用时应使用统一快照。做出任何决定之前，再按 ID 重新读取。

## 物品

| 调用 | 返回内容 |
| --- | --- |
| `m:itemAvailability(id, context?)` | 一件或一叠物品及其外层容器的证据 |
| `m:itemBlockers(id, context?)` | `rows` 中每个阻塞原因的 `code`、物品或外层容器的 `item_id`、`confidence` |
| `m:inventoryPage(offset, budget, options?)` | 本页所有匹配记录和计数。选项为 `filter` 与 `context` |
| `m:availableItems(filter?, context?)` | 本页可用记录和全页计数 |
| `m:countAvailableItems(filter?, context?)`、`m:inventorySummary(filter?, context?)` | 全页计数字段，不返回 `rows` |

- `filter` 复用 `countItems` 的 `type`、`material`、`minQuality`、`maxQuality`、`rotten`。没有类型时匹配所有类别。
- `context.purpose` 默认 `general`，按普通取用检查。可用 `maxWear` 指定允许磨损上限，范围 0 至 3，默认 2。指定 `unit_id` 或 `from={x=...,y=...,z=...}` 会追加距离和路径证据，两者互斥。未指定时不评价道路。仅在原地有直接空间证据时，才将指定来源的候选计入已确认可用量。远端同组候选保留未知，防止把连通性当作实际通行许可。
- `brewing` 要求空的原版食物储存桶或工具容器。`storage` 要求空的通用容器，含木桶、箱、桶、瓶、箭袋、杯等。`construction` 读取原版建筑材料标记。`trade` 核对禁运和原版可交易状态。这些用途只检查所列条件，无法保证具体反应、指定材料、工坊或商队接受物品。
- `inventoryPage` 以零为起点，预算为每次检查的原始列表项数，范围 1 至 512。其他列表及计数方法可用 `context.offset` 和 `context.budget`，默认 0 和 128。读取上限按原始记录计算，即使没有匹配项也会推进偏移。
- 页字段包括 `size`、`scanned`、`offset`、`next_offset`、`done`、`partial`、`tick`。`inventoryPage.complete` 表示这一页证据完整。其余列表与汇总方法只有在本次覆盖完整列表且没有未知记录时才返回 `complete=true`。末页 `done=true` 只表示已到列表末尾。前页和末页都可能为 `partial=true`。
- `stacks` 按匹配对象计数，`total`、`available`、`excluded`、`unknown` 按已知堆叠数量计数。四项中后三项之和等于第一项。不明数量或无法读出的记录另计为 `unknown_stacks`，不会暗算为一件。`skipped` 记录无法读取的行数。隐蔽物品和未探索格上的地面物品不返回明细，省略数计在 `concealed`。
- 单条记录包含 `id`、`type`、`quantity`、`available`、`status`、`confidence`、`complete`、`blockers`、`reservations`、`jobs`、`containers`。可选字段包括 `pos`、`material`、`quality`、`wear`、`damaged`、`rotten`、`forbidden`、`dump`、`in_job`、`in_building`、`trade_designated`、`holder_id`、`holder_mode`、`military_equipment`、`hauling`、`empty`、`contents` 和 `access`。字段缺失表示没有取得相应证据。`containers` 由内向外排列，最多八层。发现重复父项、回链不符、循环或超限时保留未知。
- `available` 状态表示本次检查未发现阻塞，`excluded` 表示至少一个已确认阻塞，`unknown` 表示关键证据不全。即使状态已排除，其他未明原因仍可令 `complete=false`。普通查询将 `item.N` 和 `military.item.N` 占用及外层容器占用视为整件协作冲突。请勿将可用量视为已为当前模组锁定的份额。
- 典型原因有 `forbidden`、`in_job`、`held`、`building`、`military_equipment`、`trade_designated`、`dump`、`in_transit`、`rotten`、`damaged`、`aw_reserved`、`not_empty`、`embargo`、`container_unknown`、`position_unknown`、`reference_limit`。交易指定仅用送往贸易站任务证明。正在搬运仅用持有者的搬运装备槽确认。军用装备必须同时有实际穿戴、正确编制与装备分配的证据，未穿戴的待领军需可能无法确认。

## 地图与路径

```lua
local r, err = m:canReach(unit_id, {job_id=job_id})
if not r then print(err); return end
print(r.connected, r.actual_path, r.reachable, r.reason)
```

| 调用 | 说明 |
| --- | --- |
| `m:pathDistance(a,b)` | 两个坐标的几何距离，返回绝对轴差、`euclidean` 和 `manhattan` |
| `m:connectivity(a,b)` | 比较原版步行连通组，附带可读取的端点形状、门盖开合和桥梁状态 |
| `m:canReach(unit_id,target)`、`m:pathEstimate(unit_id,target)` | 目标为坐标或 `{job_id=...}`、`{building_id=...}`、`{item_id=...}` 之一 |
| `m:canAccessItem(unit_id,item_id)` | 叠加物品阻塞原因。已确认阻塞时返回 `item_blocked` |
| `m:canAccessBuilding(unit_id,building_id)` | 采样实际建筑范围及其紧邻格，最多检查 128 个包围盒位置。若 `approach_partial=true`，仍可能有未检查的入口 |
| `m:regionConnectivity(area)` | `{x1,y1,z1,x2,y2,z2}` 闭区间内最多 256 格，可跨层。每条记录的 `component` 仅在本次结果内部可比较 |

`estimate` 用水平两轴差的最大值加垂直层差，置信度为 `inferred`。它没有计算绕行。正连通组相同只证明同组，`connected=false` 也只证明组不同。组号为零、未探索、宿主不可读时 `connected` 缺失，重建路径索引期间标记 `stale`。只能确认端点和区域采样中的地形，无法定位路径中任意一处实际断点。关闭的门未必不能打开。

`actual_path='planned'` 仅表示该单位已有目的地及路径末点相符的原版路径，`path_nodes` 为原版保存的节点数，无法保证仍可完成。`at_target` 表示已处于目标位置，其他情况为 `unknown`。缺少直接证据时 `reachable` 保留空值。活动区端点不在已确认的活动区域内时返回 `restriction='outside_burrows'`，不会据此认定单位绝对不能通过。接口不运行新的寻路任务。

## 错误与验收

调用失败返回 `nil, code`。常见代码为 `unsupported_host`、`unavailable`、`stale_session`、`invalid_context`、`invalid_filter`、`invalid_offset`、`invalid_budget`、`invalid_item_id`、`invalid_unit_id`、`invalid_building_id`、`invalid_job_id`、`invalid_position`、`invalid_target`、`invalid_area`、`area_too_large`、`not_visible`、`unit_position_unknown`、`missing_item`、`missing_unit`、`missing_building`、`missing_job`、`approach_unknown`、`duplicate_item`、`read_failed`。

适配范围沿用现有 `fortress-lua` 宿主清单。分支覆盖见 `tests/sim-access.lua`。实机上能否观察到军装、贸易、禁运、桥梁、活动区域限制和已规划路径取决于存档样本。
