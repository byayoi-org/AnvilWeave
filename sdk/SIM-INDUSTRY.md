# 生产、供应与劳动只读查询

面向已注册的 API 1 客户端。只在加载要塞后读取，不创建计时器、监视、原版任务、订单或库存占用。每次返回独立的 Lua 表，字段中没有游戏对象。以读取时的游戏刻 `tick` 为准，切档后丢弃旧结果和页码。相同编号可能属于不同对象。

## 一个独立模组的用法

```lua
local m = reqscript('anvilweave').mod('my_industry_reader', 1)
local page, err = m:workOrders{limit=8}
if not page then print(err); return end
for _, order in ipairs(page.rows) do
    print(order.id, order.job, order.remaining, order.active)
    local links = m:workOrderJobs(order.id)
    if links and links.rows[1] then
        local r = m:jobDiagnosis(links.rows[1].id)
        if r then
            for _, why in ipairs(r.blockers) do print(why.confidence, why.code) end
        end
    end
end
```

`confirmed` 指本次只读检查能观察到的事实，例如暂停标记或尚未分配工作人员。`inferred` 指结合证据的解释，例如某种输入尚未配齐。`unknown` 指无法证明，例如原版调度器的内部决策。即便所有事实可读，根因也可能未知。只有原版引用明确指向另一项任务时才报告物品被共用，任务自身的引用不算冲突。

以下 `page` 可省略，默认 `{offset=0,limit=64}`。从零起算，单页 1 至 256 个原始位置。`rows` 是从 1 起算的 Lua 数组，筛选后可能为空。`done` 表示到达本轮向量末尾，未完成时把 `next_offset` 交给下一次调用。按页处理并在帧之间让出执行权，取消只需停止调用。翻页期间世界仍可能改变。需要一致性时检查时间、重读 ID 并重新确认对象。`complete=false` 表示只得到一部分数据或证据不足，不能用空页证明全世界不存在目标。

## 原版工作订单

- `workOrders(page)` 按原版管理者界面顺序读摘要。返回 `source='manager_order'`、`id`、`job`、`reaction`、目标物品和材质编号、`target`、`remaining`、`frequency`、`workshop_id`、`max_workshops`、`active` 和 `validated`。仅对正目标值且剩余数量有效的订单给出本轮计数差 `completed`，不累计历史轮次。
- `workOrderInfo(id)` 提供条件、依赖和材料类别。单次查找至多检查 4096 条订单，每类条件最多 128 项。`workOrderStatus(id)` 读审核、激活和数量摘要。
- `workOrderConditions(id)` 的 `rows` 含比较方式、阈值、物品类型、材料与旗标。`workOrderDependencies(id)` 的 `rows` 含关联订单及关系类别。宿主未提供每条条件的即时判定时，`satisfaction='unknown'`。不根据订单激活状态猜测每条条件的真假。
- `workOrderJobs(id)` 只接受原版 `job.order_id` 直接匹配。最多检查 4096 个实际任务并返回 256 个关联，超限时 `complete=false`。任务、队列、订单各有自己的编号空间。AW 的资源订单和交付记录不参与匹配。

## 仓库、工坊与供应

- `stockpiles(page)` 枚举仓库。`stockpileInfo(id)` 包含范围、`max_barrels`、`max_bins`、`max_wheelbarrows` 等原版设置。`stockpileLinks(id)` 返回 `take_from_pile`、`give_to_pile`、`take_from_workshop`、`give_to_workshop` 及 `use_links_only`。每个方向最多 128 个引用。
- `stockpileSettings(id, page)` 返回 `enabled_categories` 和按原版字段名分组的 `filters`。可加 `category='armor'` 等类别筛选。DF 53.18 中护甲等类别分开读取 `quality_core` 和 `quality_total`，两组各有七档。两组都完整可读时 `quality_known=true`。须同时检查类别总开关与具体过滤条件。
- 材质、品质等过滤向量各自返回一页，长度可能不同。请按每个向量的 `size`、`done` 和 `next_offset` 翻页。用 `for i=1,p.scanned do` 访问 `p.rows[i]`，原版编号为 `p.offset+i-1`。读取失败的槽位为 `nil`，零基编号列入 `unknown_indices`，后面的值保留原位置。不要用 `ipairs` 跳过后续数据。明确关闭的布尔项仍为 `false`。仅接受关联来源的开关缺失时，仓库与链接的 `complete` 都为 `false`。
- `stockpileCapacity(id,page)` 按包围框逐格检查真实占地，排除不规则孔洞。只在已探索格上读物品占用标记，返回本页 `tiles`、`occupied_tiles`、`unoccupied_tiles` 和 `unknown_tiles`。此处单位为地图格，无法据此计算容器剩余容量或可放置件数。
- `workshopInputs(id)` 读取工坊或熔炉配置、供应链接和前 16 条队列需求。`workshopOutputs(id)` 提供输出仓库和至多 128 条建筑内部物品引用及其用途。原版没有逐件证明这些物品是成品，积压结论保持 `backlog='unknown'`。
- `workshopSupply(id,page)` 对当前队列共用一次库存分页。`inventory.type_counts` 按需求物品类型给出可用、排除、未知、任务占用及位于关联来源的候选数量。只说明抽样范围内的类型匹配，未验证所有反应、品质、燃料、可达性、容器和搬运限制。工坊链接与仓库的仅接受链接开关分别读取。
- `supplyGraph(page)` 按建筑向量分批返回节点和有向边 `edges={ {from=来源建筑ID,to=目标建筑ID,...} }`。只读显式配置，边在单页内去重。合并多页时按来源和目标再次去重。物流是否实际发生需要独立观察。

## 任务与用工资格

- `jobRequirements(id)` 读当前任务的原料条件、职业技能、劳动项、指派、所属建筑及施工状态。保留至多 64 项原料条件和 128 项实际物品引用，分别用零基 `index`、`requirement` 关联。数量为原版请求值，不能直接与物品堆数比较。每次定位最多检查 8192 个任务。
- `jobDependencies(id)` 返回关联物品、建筑和已知管理者订单依赖，缺少证据的前置任务保留未知。`jobProgress(id)` 读状态和原版计时字段。计时器不是可靠的完成百分比。
- `jobDiagnosis(id,page)` 与 `jobBlockers(id,page)` 读 `blockers`、`requirements` 和 `unknown`。省略第二参数即可跳过库存扫描，显式传 `{}` 会抽查一页库存。至多复核 8 个已关联物品的占用证据。停工、建筑未完成、工人另有任务、物品引用丢失等分别给出原因。未分配原料、工具、空容器、明确指定煤类燃料、抽样中没有合适供应来源等仅列为线索。地图分组不同、工人超出活动区也不能单独证明实际寻路失败。
- `unitLabors(unit_id)` 读原版劳动开关，分 `enabled`、`disabled`、`unknown`。`workDetails(page)` 读劳动分组、模式、允许的劳动项和至多 512 名显式指派人员。`unitWorkDetails(unit_id,page)` 筛选显式指派，不等同于所有实际生效分组。分组 `id` 是当前列表下标，不能用作永久标识。
- `workerRestrictions(unit_id)` 读当前任务、劳动池、昏迷、疼痛、队伍和活动区编号等。`unitJobEligibility(unit_id,job_id)` 补充工坊名单、劳动限制和已知通行证据。队伍成员身份不等同于正在值勤。
- `jobCandidates(job_id,page)` 从活跃单位分页筛选居民，列出各自初筛结果。必要劳动开关、活跃状态、劳动池资格或许可名单不完整且未发现明确限制时，`screening='unknown'`，缺失项列在 `unknown`。`availableWorkers(job_id,page)` 仅返回 `screening='candidate'` 的候选人。单人查询才能追加位置通行证据。候选人可能受原版优先级、技能阈值、工具、轮值、个人需求等影响，AW 不代替调度器做最终决定。

抽样遇到未知数量、不可读物品或跳过的槽位时，`input_availability_unknown` 或 `linked_input_unknown` 表示证据不足，不能据此判定缺料。工坊内部的失效物品引用会使输出清单不完整。按居民身份、建筑类型或显式分组指派正常筛去的记录不会增加 `unreadable`。

## 错误和宿主

失败通常返回 `nil, code`。参数错误为 `invalid_id`、`invalid_query`，对象不存在为 `order_not_found`、`building_not_found`、`job_not_found`、`unit_not_found`，类型不匹配为 `wrong_building_type`。单次查找超限为 `scan_limit`。宿主或会话不可用时可能返回 `unsupported_host`、`stale_session`、`no_fortress`、`unavailable`，库存分页还会转发物品查询错误。原版返回的未知值不可转换成零或假。

沿用 AW 的 `fortress-lua` 宿主适配规则。Windows DF 53.18、DFHack 53.18-r1 的隔离测试存档已确认工作订单、库存过滤器、工坊配置、劳动分组与任务引用结构。其他版本以实际测试和能力检测为准。离线回归入口为 `tests/sim-industry.lua`。
