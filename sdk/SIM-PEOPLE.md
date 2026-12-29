# 原版居民、区域、报告与医疗记录

适用于 AW API 1 的只读模拟接口。通过 `aw.mod` 获取当前地图的客户端，在另一个存档中重新获取客户端。返回普通 Lua 表，修改这些表不会修改游戏。所有接口均按调用读取，不创建后台计时器，不写入存档。原生对象和迭代器不会跨调用保留。

```lua
local aw = reqscript('anvilweave')
local m = aw.mod('workshop_reader', 1)
local messages, why = m:announcements{type='CANCEL_JOB', limit=12}
if not messages then return nil, why end
for _, row in ipairs(messages.rows) do
    print(row.year, row.tick, row.text)
end
-- 在后续采样时机再请求下一页，停止调用即停止扫描。
local next_offset = messages.next_offset
```

## 约定

- 查询成功返回表，失败返回 `nil, code`。数据页有 `rows`、`offset`、`scanned`、`done`、`complete`。向量页的 `total` 是原始槽位数，包含不匹配或未使用的槽位。实际匹配数用 `#rows`。列表第一个元素为 `rows[1]`。
- 可选过滤表 `f` 支持从 0 开始的 `offset` 和 1 至 128 的 `limit`，默认返回最多 64 行。`scan_budget` 限定检查的原始槽位数，范围 1 至 256，默认 256。过滤后可能出现空页，请根据 `next_offset` 继续。分帧时每个调度周期读取一页。偏移量表示此刻容器中的位置，原版插入或删除可能改变排序。需要跨时间同步请使用快照或订阅。
- `done` 表示抵达当前数据源末尾。向量页的 `complete` 表示本页无已知截断或缺行，`full` 代表一次读取覆盖整个数据源。区域限制结论与医疗任务链表要求一次读完才算完整。`unreadable` 表示无法读取的槽位数。报告、活动区、生活区和地点页通过 `size`、`previous`、`last` 暴露页边界，快照可检测扫描中的移位。生命周期事件前已经返回的表只描述采集时刻。
- `confidence='confirmed'` 描述已读取的字段。推断有单独的置信度标记。缺失字段为未知，不能补成 0 或 false。未获宿主支持、地图失效或参数不合法常见返回 `unsupported_host`、`unavailable`、`stale_session`、`invalid_query`。具体记录不可用时可能返回 `unknown_record`。

## 居民心理

| 接口 | 数据与边界 |
| --- | --- |
| `m:unitEmotions(unit_id, f)` | 逆序读取原版情绪表。包括 `year`、`tick`、`emotion`、`thought`、`subthought`、`severity`、`strength`、`relative_strength` 和回想标志。 |
| `m:unitThoughts(unit_id, f)` | 仅保留没有短期、长期或反思回想标记的经历。原版记录可能被删减。 |
| `m:unitMemories(unit_id, f)` | 依次读取 `core_memories`、`longterm`、`shortterm` 的有效槽位。保留源和索引，区分经历时间、记忆形成时间。未分配原版记忆库时返回 `nil, 'memory_unavailable'`，此时仍可查询情绪。与 AW 自定义记忆存储隔离。 |
| `m:unitStressFactors(unit_id, f)` | 当前 `stress`、`longterm_stress`、压力类别、原版情绪页。两次有效读取时提供 `previous_tick` 和 `delta`。单独的原版记录不能确定压力变化原因，`causality='unknown'`。 |
| `m:unitNeedStatus(unit_id)` | 复用 AW 需求快照的 `entries`、饥渴、疲劳等字段。非重复且强度大于零的需求出现负专注值时，提供 `first_observed_tick`、`observed_span`。仅代表采样跨度，中间是否持续未知。 |

正负体验依据原版情绪除数符号推断，见 `valence_confidence`。仅在死亡、目睹死亡等相应思绪类型下解释 `subthought`，返回可能的 `related_histfig_id` 或 `incident_id`，标记 `link_confidence='inferred'`。其余场景保留原值。每个客户端最多保留 128 个居民的观察，每人最多 128 项需求，按进入顺序淘汰。客户端解除、切档、时间回退或人物身份不符时重建观察。错误包括 `invalid_unit_id`、`unit_unavailable`、`no_personality`、`needs_unavailable`。不可见的非居民不会返回人物记录。

## 区域和通行

- `m:burrows(f)`、`m:burrowInfo(id, pos?)` 提供启用、暂停、取材限制原始标志 `limit_workshops`、分区块数和单位数。详情最多附带 128 个单位 ID。传入已探索的 `{x,y,z}`，可得到该点是否在区域内的 `contains`。不导出未探索区域地图。
- `m:unitBurrows(unit_id, f)`、`m:unitRestrictions(unit_id, pos?, f)` 读取原版启用、停用分配。仅当分配完整且状态一致，才返回 `has_active_burrow`。存在启用分配且可核实时，`within` 表示目标点是否处于其中至少一个区域内。不能据此认定单位实际可达、必然接单或被禁止通行。
- `m:zones(f)` 支持 `type`、`location_id`。用 `zoneInfo(id)` 查询活动区，用 `roomInfo(id)` 查询房间类活动区。返回用途、所有者、活动状态、矩形边界、最多 128 个指派 ID 和可解析的位置资料。边界内可能有空洞。核对单格归属请用既有 `zonesAt`。
- `m:locations(f)` 支持 `type`，例如 `INN_TAVERN`、`HOSPITAL`、`TEMPLE`、`GUILDHALL`。返回当前地点中原版抽象建筑的访问标志、价值和关联数量。ID 属于地点内的独立命名空间。活动区的 `location_id` 可与其关联。
- `m:trafficInfo(pos)` 返回已探索格子的 `Normal`、`High`、`Low` 或 `Restricted` 交通偏好。限制权重不证明通行失败，`passability='unknown'`。
- 可能的错误包括 `invalid_position`、`unknown_tile`、`hidden_tile`、`invalid_burrow_id`、`burrow_unavailable`、`invalid_zone_id`、`zone_unavailable`、`not_room`、`locations_unavailable`、`location_unavailable`。按 ID 关联只检查前 256 个地点条目，超限后返回 `scan_limit` 或在活动区上标记不完整。

## 原版消息

`m:announcements(f)` 读取原版公告。`m:gameReports(f)` 读取原版报告。`m:combatReports(f)` 只保留枚举名以 `COMBAT_` 开头的记录。三个接口都从各自原版向量末端向前读取，支持精确匹配 `type`、`category`、`after_id`（排除小于或等于该 ID 的记录）。原版可复用既有公告并增加 `repeat_count`，只按新 ID 过滤会遗漏此类更新。

保留原版 ID、类型、文字、时间、可见位置、续行标志、`speaker_id` 以及可用的活动 ID。按枚举名归类战斗、取消、死亡、伏击、攻击、建筑异常和生产异常等。未知类型归为 `other`，不解析消息文本猜测关联单位、物品、具体入侵或建筑完工。每条最多读取 2048 字节原文，查看 `text_truncated`。只覆盖游戏仍保留的记录，AW 通知中心另有接口。

## 医疗与身体

- `m:unitHealth(unit_id)` 提供血量、疼痛、昏迷、发热、感染数值、站立与抓握肢体计数、呼吸视力标志和最多 32 个活跃综合征。综合征可能有其他用途，单个数值不能证明疾病或丧失行动能力。
- `m:unitBodyParts(unit_id, f)` 读取身体部位定义与损伤状态。`m:unitWounds(unit_id, f)` 读取伤口、攻击者记录、诊断与治疗标志。每个伤口最多 32 条部位明细，包括出血和疼痛，超过时标记 `parts_truncated`。
- `m:unitMedicalNeeds(unit_id)` 读取医疗请求位及最近的最多 32 条操作记录，缺记录返回 `no_medical_record`。
- `m:medicalJobs(f)` 筛选诊断、包扎、手术、搬运伤员等明确的工作类型。支持 `type`、`patient_id`。原版工作链表从头恢复偏移，最多跳过 2048 项，单页检查 256 项及一次后继探测。单任务仅查前 32 条引用。队列缩短可能返回 `stale_offset`，达到上限时 `reason='scan_limit'`。没有伤员引用的任务不会猜测病人。
- `m:hospitalStatus(location_id)` 读取医院地点的原版计数、需求目标和缺货标志，保留原版计量单位。结果来自游戏维护的统计表，可能滞后。请用地点 ID，传入其他类型地点会返回 `not_hospital`，无效 ID 会返回 `invalid_location_id`。

## 核验入口

`tests/sim-people.lua` 使用 Lua 5.3 及零基索引模拟向量，检查异常、回档、不同读者、分页和重新载入。实机可观察的医疗记录和战斗报告依赖当前要塞。缺少样本时请保留未知状态。涉及宿主适配的入口为 `host-people.lua`、`host-buildings.activity_zones`、`host-time.tick` 和 `hosts.lua` 的堡垒兼容策略。
