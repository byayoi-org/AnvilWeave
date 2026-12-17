# 小队名册、只读预检与本地观察

AW 1.54.0 · SDK 0.6.8 · API 1 · `aw.MILITARY_API == 1`

模组可以展示当前要塞的小队、成员状态、整队预检结果及本地变化。以下接口只读，不下达命令、不预留资源、不写存档，无需联网。即使 `plan.ok == true` 也不授予派兵、召回或其他执行权限。

| 版本 | 独立可用的接口 | 能力边界 |
| --- | --- | --- |
| P0 · AW 1.51 | `militaryCapabilities`、`squadRoster`、`planExpedition` | 名册、预检可用，`observe`、`depart`、`recall` 关闭 |
| P1 · AW 1.52 | 保留 P0，新增 `observeExpedition` | `observe=true` 仅允许本地比较，`depart`、`recall`、`exclusive`、`return_verified` 均为 `false` |
| AW 1.53 | 沿用四个方法，扩充名册与观察中的可选字段 | `ammunition=true` 表示可读取弹药诊断。派遣、召回、原生排他和回归确认仍关闭 |
| AW 1.54 | 保留原有四个方法，增加 `planExpeditions` | `batch_planning=true` 支持一次读取复核 1 至 8 队。`item_claims=true` 表示预检也检查 AW 的装备占用。执行能力仍关闭 |

## 接入

只依赖名册和单队预检时，声明 `requires={anvilweave='^1.51.0'}` 即可。若必须使用观察功能，将下限改为 `^1.52.0`。若必须使用排班或弹药诊断，使用 `^1.53.0`。若需要同一次名册读取的整批结论或 AW 装备占用检查，使用 `^1.54.0`。当前宿主适配范围为 Windows、DF 53.17、DFHack 53.17-r1 或 r2。运行时先检查 `aw.MILITARY_API`，再按能力表显示可用功能。缺失或为假的能力均按关闭处理。

以下代码使用已加载要塞中的 `aw` 和已注册客户端 `m`。打开或刷新列表时查询一次，玩家选中小队后再预检，避免逐帧扫描。

```lua
if aw.MILITARY_API ~= 1 then return nil, 'unsupported' end
local cap, code, why = m:militaryCapabilities()
if not cap then return nil, code, why end
if cap.roster ~= true then return nil, 'unsupported', (cap.reasons or {}).roster end
local roster, err, detail = m:squadRoster()
if not roster then return nil, err, detail end

local function onSelect(squad)
    if cap.planning ~= true then return nil, 'unsupported', (cap.reasons or {}).planning end
    return m:planExpedition(squad.id, squad.revision)
end
return roster.squads, onSelect
```

也可将 [read-only.lua](military/read-only.lua) 复制到自己模组的 `scripts_modinstalled/internal/my_mod/`，用 `local view = reqscript('internal/my_mod/read-only')` 加载。`view.refresh(aw, m)` 返回名册，`view.preflight(aw, m, squad)` 接收玩家选中的原始小队行。将 `my_mod` 换成自己的目录名。

## 如何显示结果

- `m:militaryCapabilities()` 返回能力表。用 `roster` 和 `planning` 分别判断能否读取名册和预检。`cap.reasons` 是能力名到原因码的映射，例如 `cap.reasons.depart`。
- `m:squadRoster()` 返回独立的 Lua 快照。`roster.squads` 为空表示当前要塞没有小队。小队包含 `id`、`name`、`revision`、`members` 和 `reasons`。数组下标从 1 开始，原生 `id` 和 `slot` 可以为 0，空槽不生成成员。
- 名册和各队分别统计 `assigned`（去重后的编制人数）、`present`（确认存活且在本地图）、`eligible`（满足当前预检条件）和 `skipped`（跳过的异常记录）。成员用本世界的 `hf_id` 标识，`unit_id`、`army_id` 和 `equipment` 可能缺失。`status` 可为 `present`、`absent`、`expedition`、`dead` 或 `unknown`。装备证据、状态与资格分别显示，字段详见 [Lua 注解](editor/api.lua)。
- `m:planExpedition(squad_id, revision)` 重新读取资料。返回表含 `ok`、`squad_id`、`revision`、以上四项计数和 `reasons`。`ok=false` 表示预检完成但整队不满足条件，可展示 `empty_squad`、`members_ineligible`、`equipment_missing` 或 `occupied` 等原因。与能力表不同，小队、成员及预检的 `reasons` 都是字符串数组。

AW 检查 `military.squad.<id>`、`military.hf.<hf_id>` 和 `military.unit.<unit_id>`。任何持有者（含调用方）的占用都会影响相应资格。编制、状态、装备或占用等证据发生变化时，下一次读取会刷新相关修订。`revision` 只在当前客户端的本次要塞会话内用于比较。不要解析、持久化、跨档复用，或将本地编号当作跨世界身份。

## 批量预检与旧版兼容

玩家选中小队时，从各自的名册行复制 `id` 和 `revision`。复核时提交这组选择。保留原修订才能检出选队后发生的变化。小队、人员、装备和令牌只在本机使用。

```lua
-- first 和 second 是玩家选中时保留的名册行
local selected = {
    {squad_id=first.id, revision=first.revision},
    {squad_id=second.id, revision=second.revision},
}
if cap.batch_planning ~= true then return nil, 'unsupported' end
local result, code, why = m:planExpeditions(selected)
if not result then return nil, code, why end
return result.ok, result.plans, result.reasons
```

参数是从下标 1 开始的连续数组，含 1 至 8 个普通表。每项使用本机非负整数 `squad_id` 和同一客户端选中该队时得到的 `revision`。数组和记录都不能有元表。AW 在这次调用内重新读取一次完整名册，检查人员身份和装备冲突，按输入顺序返回 `plans`。只要一队不通过，整批 `ok=false`。`reasons` 汇总各队原因并去重。

| 情况 | 返回与处理 |
| --- | --- |
| 整队合格或当前有阻断项 | `plans[i]` 有单队结果的四项计数、队号、修订、`ok` 和 `reasons`。按行显示原因 |
| 重复选队、同会话旧修订 | 对应行的 `reasons` 含 `duplicate_squad` 或 `stale_revision`。重复的每一行都受阻，失效行不返回新修订。提示玩家重新选择 |
| 队伍已不存在 | 行原因含 `no_squad`，计数和修订缺失。显示未知，避免记成零人 |
| 参数格式错误、旧会话或读取失败 | 整次返回 `nil, code, why`。没有部分结果。切档或同档重载后丢弃旧选择，重新获取客户端 |

`cap.item_claims == true` 时，AW 也检查在场成员的 `military.item.<id>`，覆盖可读的分配物、穿戴物、随身物和已核实的箭袋弹药堆。占用可引起 `occupied`，占用后又释放也可能使旧修订失效。此项只反映 AW 客户端间的协调，无法阻止玩家或原版 AI 改编、换装和接令。批量预检本身无需预留，不发出军令，也无法保证下一刻状态不变。

**需要兼容旧版时**，将 [batch.lua](military/batch.lua) 复制到自己模组的 `scripts_modinstalled/internal/my_mod/`，沿用上面的 `selected`。

```lua
local batch = reqscript('internal/my_mod/batch')
local report, code, why = batch.preflight(aw, m, selected)
if not report then return nil, code, why end
return report  -- 先区分 mode，再显示各队计划
```

- `mode='batch'` 提供整批的 `ok`、`reasons` 和逐队 `plans`。AW 拒绝调用时原样返回错误，避免自动重试。
- `mode='sequential'` 仅在缺少批量能力且支持单队预检时使用。每队各读一次，只返回 `plans`，省略整批 `ok` 和 `reasons`。界面应标出“逐队复核”。重复选择在调用前返回 `invalid_argument`，任一单队调用失败则放弃本轮结果。
- `mode` 与 `item_claims` 是 SDK 包装器返回的标记。直接调用 AW 时从能力表读取 `batch_planning` 和 `item_claims`。二者独立判断。

在 SDK 根目录运行 `lua military/batch-example.lua`。该[离线示例](military/batch-example.lua)使用模拟数据检查批量顺序、逐队降级、失效选择和能力缺失，不连接游戏。

## 排班与弹药诊断

AW 1.53 在 `squadRoster()` 的小队行与成员行中增加了可选字段。观察结果中的 `members` 也可包含这些成员字段。仅在本机展示。旧版客户端可以沿用原来的四个调用。字段缺失时隐藏对应列或显示「未核实」，保留实际读到的 `0` 和 `false`。

| 读取位置 | 如何解读 |
| --- | --- |
| `squad.duty` | `routine` 与 `month` 是从 0 开始的当前排班方案编号和月份。`scheduled` 是当月排班命令数，`orders` 是小队直接军令数 |
| `member.duty` | `active=true` 表示当前活动的参与者名单已核实本人。活动引用残留且无法核实时省略该字段并报告 `orders_unknown`。`patrol` 表示巡逻安排，`orders` 是该岗位的直接军令数 |
| `squad.ammunition.requests` | 每条原版小队需求包含目标发数 `amount`、战斗用途 `combat`、训练用途 `training`、已分配堆数 `assigned_stacks` 和可选已分配发数 `assigned_rounds`。两种用途可同时成立。各条目标供小队使用，不能相加或平分来推算个人配额 |
| `squad.ammunition.paired_stacks` | 弹药堆和单位之间的映射条数。实际携带量需另查个人箭袋 |
| `member.equipment.ammunition` | `quiver_assigned` 和 `quiver_worn` 分别表示已指定箭袋和实际佩戴。`carried_rounds` 是已核实的袋内发数，`combat_rounds` 仅统计同时匹配实持武器与原版战斗需求的发数。这四项均可缺失 |

以下示例接收能力表、选中的小队和其中一名成员。无远程证据的近战成员可以省略个人弹药对象。缺失对象时不推断缺弹。

```lua
local function diagnostics(cap, squad, member)
    local result = {schedule=squad.duty, duty=member.duty}
    if cap.ammunition ~= true then return result end
    result.squad_ammo = squad.ammunition
    local ammo = member.equipment and member.equipment.ammunition
    if ammo then
        result.state = ammo.state
        result.carried = ammo.carried_rounds
        result.combat = ammo.combat_rounds
    end
    return result
end
return diagnostics
```

### 预检排查

在暂停的独立要塞副本中读取一次名册，选中整队并用同一行的 `id` 和 `revision` 预检。先看小队的 `reasons`，再展开成员详情。原因可以重叠，同一成员只计一次。

| 读数或原因码 | 在原版中核对什么 |
| --- | --- |
| `scheduled_duty`、`duty_active`、`orders_active` | 分别查看当月排班、岗位活动与军令或巡逻。整队排班可阻断预检，即使某人的 `active=false` |
| `equipment_missing`、`equipment_conflict` | 在装备面板逐项核对制服要求、实际分配与穿戴，检查空缺、指定物品不符或不同成员共用一件装备 |
| `state='carried'` | 确认实穿箭袋中有弹药。再核对用途与武器。一袋训练弹药可能出现 `carried_rounds > 0` 且 `combat_rounds == 0` |
| `state='missing'`、`ammunition_missing` | 远程配置下未实穿箭袋，或已佩戴的箭袋中没有弹药。先查看个人装备和袋内物品，再对照小队分配 |
| `state='unknown'`、`ammunition_unknown` | 个人状态未知时，容器关系、人员身份或需求尚无法核实。即使个人已带弹或已确认缺弹，整队仍可能因无法逐人证明足额而同时出现 `ammunition_unknown`。此时保留阻断 |
| `injured`、`incapacitated`、`job_active` | 查看伤病、行动能力与当前工作。仅在场无法说明成员可执行任务 |
| `occupied` | 查看 AW 小队、历史人物和单位资源的持有者。若 `cap.item_claims == true`，还需核对物品资源。持有者也可能是调用方自己 |
| `orders_unknown`、`equipment_unknown`、`health_unknown` | 保留证据不足提示，不能从缺失资料推断无命令、已穿齐或健康 |

在测试副本中通过原版界面改变一项排班、装备分配或军令。确认游戏已记录变化后，用旧修订预检，应收到 `stale_revision`。刷新名册、重新选择，再让玩家确认。始终以本次 `plan.ok` 判定整队候选资格，不能用携带发数推断整队合格。

## P1 可选观察

从 AW 1.54 开始，观察结果还可包含本次读取的小队 `duty` 和 `ammunition`，结构与名册相同。字段缺失表示没有相应读数。不要把另一次名册扫描的状态拼入同一检查点。

`m:observeExpedition(squad_id[, baseline])` 按需比较当前小队与同一客户端、同一要塞会话内的观察起点。可将下例放在观察面板中，复用前面查到的 `cap` 和玩家选中的 `squad`。在 P0 上只隐藏观察面板。

```lua
if cap.observe ~= true then return nil, 'unsupported', (cap.reasons or {}).observe end
local first, code, why = m:observeExpedition(squad.id)
if not first then return nil, code, why end

local function onRefresh()
    return m:observeExpedition(first.squad_id, first.baseline)
end
return first, onRefresh
```

也可复制 [observe.lua](military/observe.lua) 并按上述目录方式加载。调用 `observer.read(aw, m, squad.id)` 会先检查能力，刷新时传入第四个参数 `first.baseline`。原有 P0 示例无需更改。

- 首次省略 `baseline` 时建立起点，`compared=false`。已有起点时，即使再次省略也会复用它，`compared=true`。变化量始终相对该起点。
- 只传入本方法返回的 `baseline`。当前快照的 `revision` 用于预检。不要互换、解析或持久化这两个值。切档或客户端重建时关闭旧面板并清除缓存。遇到失效起点，提示玩家重新选择，避免自动丢弃原参数重试。
- `members` 与名册的成员结构相同。`assigned` 为编制人数，`present`、`linked`、`absent`、`dead`、`unknown` 统计各成员状态，其中 `linked` 统计 `status == 'expedition'`。同时显示 `skipped` 和 `reasons` 提示证据缺口。
- `state` 只描述本地所见。可将 `empty`、`local_present`、`partial`、`unresolved`、`army_linked` 分别显示为「空编」「本地在场」「部分满足」「情况未明」「已关联军队」。可选的 `mission_assigned` 仅表示原版任务分配信息，缺失时显示未知。
- 仅在 `compared=true` 时解读 `roster_changed`、`equipment_changed` 和 `orders_changed`。若 `equipment_unknown=true`，标明装备证据不足。两次读取间发生后又撤销的变化可能无法看到。

**无法由这些结果确认真实出发、排他占用或安全返程。** `departed_verified`、`exclusive_verified` 和 `return_verified` 均为 `false`。禁止根据随军关联、人员重新在场或装备相符就宣布任务完成、释放占用或授予执行权限。

## 失败处理

以上接口调用失败均返回 `nil, code, why`。用 `code` 分支，`why` 提供说明。

| 错误码 | 建议处理 |
| --- | --- |
| `unsupported` | 隐藏不可用功能，保留模组其他功能 |
| `no_fortress`、`not_registered` | 加载要塞并取得已注册客户端后再读取 |
| `unavailable` | 资料无法可靠读取，提示稍后刷新 |
| `invalid_argument` | 检查非负整数小队 ID、预检修订或观察起点的格式 |
| `no_squad`、`stale_revision` | 小队不存在、修订或观察起点不匹配，清除选择并刷新列表，等待玩家重新确认 |
| `stale_session` | 丢弃旧客户端与缓存，按当前要塞重新获取客户端和名册 |

## P0 离线界面样本

在 SDK 根目录运行 `lua military/example.lua`（Lua 5.3）。[示例](military/example.lua) 会校验四组数据、失效选择和缺少能力时的处理。可单独使用 `dofile('military/fixtures.lua')` 读取[模拟数据](military/fixtures.lua)，每组含 `capabilities`、`roster` 和按小队 ID 索引的 `plans`。

| 样本 | 编制 / 在场 / 符合条件 | 预期界面 |
| --- | --- | --- |
| `empty` | 0 / 0 / 0 | 无小队，无预检项 |
| `vacant` | 0 / 0 / 0 | 一支空编小队，显示 `empty_squad` |
| `normal` | 2 / 2 / 2 | 小队 ID 为 0，成员位于第 0 和 2 号槽，预检通过 |
| `blocked` | 3 / 1 / 0 | 展示占用、随军和身份未知 |

这些编号、修订和结果均为虚构，仅供界面测试。禁止将样本提交到游戏或用作执行授权。
