# 单任务加急与工作订单调整

适用于 AW 1.54.26、API 1。先检查 `aw.SIMULATION_API == 1`。实际写入与[其他受控操作](SIM-CONTROL.md)共用预览、校验、执行和查询收据接口，只在要塞主画面暂停时可用。当前适配 Windows x64 的 DF 53.18 与 DFHack 53.18-r1。模组应检测能力字段，旧版或未知宿主缺少能力时保留只读功能。

## 工作订单预演与可行性

`m:planWorkOrder(request)` 按需检查一张现有工单，返回该工单的只读摘要及建议变更，失败时返回 nil 和原因。可用于制作工单模板选择器、核对条件或显示操作前后差异。读取时无需暂停、授权或联网。能力字段 `order_planning` 表示具备预演接口。受控执行使用下文单独的请求结构。即使持有其他工单操作许可，也无法把预演结果交给 executeAction 执行。

```lua
-- 42 为本次示例所选的原版工单编号，实际使用时由玩家选取。
if type(m.planWorkOrder) ~= 'function' then return nil, 'unsupported_host' end
local draft, err = m:planWorkOrder{kind='create', template_id=42, amount=3}
if not draft then return nil, err end
local first = draft.source.conditions[1]
if first and first.value == 5 then
    local change, why = m:planWorkOrder{
        kind='condition', order_id=draft.source_id, condition_index=first.index,
        expected_value=5, value=6,
    }
    if not change then return nil, why end
    print(change.comparison, change.before, change.after)
end
return draft.source.job, draft.amount
```

| 请求 | 范围 | 返回内容 |
| --- | --- | --- |
| create | template_id 指定一张现有工单，amount 为 1 至 9,999 的整数 | source 为原工单摘要，amount 为建议的新工单每批数量。不会分配 ID、创建对象或入队。 |
| condition | order_id 和 condition_index 定位一个物品条件。expected_value 和 value 为不同的 0 至 9,999 整数 | condition_index、comparison、before 和 after 描述原比较符和阈值变化。threshold_met 固定为 unknown。 |

两种结果均含 kind、source_id、tick 和独立的 source 副本，固定标记为 read_only=true、executable=false、reason='execution_disabled'。source 是当前工单，原值保持不变。新模板不继承原工单的编号和激活状态。工单编号与条件索引只在当前载入的要塞中有意义。读取结果不会保留原版对象、分配写入收据或消耗现存许可。切换要塞后请丢弃旧草案，重新选择来源。

条件索引从 0 开始，使用 workOrderConditions 返回的每行 index。Lua 数组的第一行位于 rows[1]，对应原版 index=0。仅复核所选条件当下的索引和预期阈值，无法根据这两个数字证明此前选取的条件仍是同一个对象。展示时请重新核对物品、材质、比较符等字段。此版本不替原版管理者评估满足情况。

两种计划都要求来源符合下文数量调整的资格要求，且没有指向其他工单的依赖条件。普通预演仅检查当前来源，不保证其他工单没有指向它的反向链接。阈值预演仅接受能识别比较符、可读原值且没有嵌套 contains 要求的物品条件。预演成功仅证明当前字段可读取和对照，不能证明可以安全落单。

| 失败原因 | 处理方式 |
| --- | --- |
| invalid_plan、unsupported_plan、invalid_id | 使用普通 Lua 表，检查 kind 及该类型允许的字段，去掉操作收据或多余字段。 |
| invalid_amount、invalid_condition_index、invalid_threshold | 重新检查整数范围。条件索引为 0 至 127，阈值必须发生变化。 |
| unsupported_host、unsupported_template、unsupported_condition、linked_order | 当前宿主、任务与周期、物品条件或工单依赖超出预演范围。保留只读详情。 |
| missing_target、ambiguous_target、identity_unknown、partial_read、scan_limit | 当前来源无法唯一定位或无法完整复核。不能用缺失值代替零。 |
| order_unavailable、order_busy、condition_not_found、state_changed | 工单、条件或预期值已不符合要求。重新加载工单信息，让玩家确认新目标。 |
| stale_source、stale_session | 采样时间不一致或原客户端已失效。重新取得当前要塞的客户端和数据。 |

### 确认前的只读复核

模组在玩家选中一份方案后可开启一次复核。玩家看完方案返回暂停的要塞主画面时，再用同一个客户端核对来源。两次调用均须位于暂停的要塞主画面。普通预演仍可在运行中使用。

```lua
if not m:actionCapabilities().order_plan_review then return nil, 'unsupported_host' end
local draft, err = m:planWorkOrder{kind='create', template_id=42, amount=3, review=true}
if not draft then return nil, err end
-- 保留 draft.review_token 原对象。条件预演也可添加 review=true。
local function check()
    local result, why = m:planWorkOrder{kind='review', review_token=draft.review_token}
    if not result then return nil, why end
    if result.replayed then return nil, 'already_checked' end -- 示例界面的本地提示
    return result.source.job, result.amount
end
return check
```

- 每个客户端只保留最近一份带复核的预演。新申请替换以前的申请，普通预演互不影响。`review_token` 是临时 Lua 表，只按对象身份识别。保留原表，不要复制、存档或经消息总线传递。其他客户端、旧世界或重载后的新客户端无法复用。
- 申请与复核均核对原工单、条件对象身份线索、数量与剩余量、材料约束、依赖、工单编号排列以及下一可用编号。开启复核时，所有物品条件都须能识别比较符，阈值在 0 到 9,999 之间，且没有嵌套 contains 要求。发现指向原工单的反向依赖时返回 `linked_order`。最多检查 4,096 张工单和 8,192 条依赖，每张最多 128 条依赖。仅在请求时检查，不进行后台轮询。两次观察无法证明中间从未改变过。
- 复核失败会消耗这次申请。成功时返回原方案的独立副本，`reviewed=true` 且 `replayed=false`。同一令牌再次查询只返回首次成功时的历史副本，`replayed=true`。如需了解当前状态，须重新申请。复核不会创建工单、改阈值、持有编号、修改写入许可或产生可提交的操作。
- 令牌和历史结果仅在同一游戏刻且经过时间不足 30 秒时有效。用宿主 `dfhack.getTickCount()` 计时，时钟回退、不可读取、超时或游戏刻变化会使复核失效。暂停不会延长时限。

| 复核失败原因 | 处理方式 |
| --- | --- |
| unknown_review、review_expired | 令牌无效、已被替换、已消耗或已过期。丢弃旧方案并重新选择。 |
| ui_busy、pause_required | 关闭其他界面，在暂停的要塞主画面重新申请。 |
| allocator_unknown、allocator_conflict | 下一工单编号不可用、已被占用或存在指向它的依赖。停止复核，不尝试修复编号。 |
| target_changed、state_changed | 工单、条件、队列或编号发生变化。重新读取并展示差异。 |

## 受控创建与物品条件编辑

先检查 `m:actionCapabilities()` 的 `order_create`、`order_condition`。支持表示可以尝试预检，`_enabled` 后缀表示这个客户端已启用且许可仍有效。只有在要塞主界面暂停时才可以操作。联网、外部应用和自动化后台没有新增入口。

| 请求 | 限定范围 | 玩家在 DFHack 控制台输入的示例 |
| --- | --- | --- |
| order_create | 仅 ConstructBed，一次性全局订单，数量 1 至 99 | `anvilweave work-order my_mod create bed-042 ConstructBed 1` |
| order_condition | 只改现有物品条件的阈值，索引从 0 开始，原值和新值均为 0 至 9999 的整数 | `anvilweave work-order my_mod condition limit-043 10 0 5 6` |

每个客户端最多一份此类确认。它绑定操作类型、请求号、完整参数、当前要塞、游戏刻和原版队列证据。确认须在同一游戏刻、30 秒内使用，退出要塞后失效。重新确认替换旧许可，撤销命令为 `anvilweave work-order my_mod deny`。数量和工坊上限许可与这两类操作互不通用。此机制用于协调可信本机模组，不能阻拦有 DFHack 脚本权限的代码直接调用宿主。

```lua
local a = {kind='order_create', request_id='bed-042', job='ConstructBed', amount=1}
-- 修改条件时换用独立请求，并从当前存档读取订单编号和条件索引
-- local a = {kind='order_condition', request_id='limit-043',
--            order_id=10, condition_index=0, expected_value=5, value=6}
local view, why = m:previewAction(a)
if not view then return nil, why end
-- 展示实际参数，让玩家在游戏内完成上表中相应的确认，再从确认事件调用下列函数。
local function submit()
    local allowed, err = m:enableActions{[a.kind]=true}
    if not allowed then return nil, err end
    local checked, reason = m:validateAction(a)
    if not checked then return nil, reason end
    return m:executeAction(a)
end
```

对每个业务意图固定一个 request_id，限 1 至 64 个英文字母、数字、下划线、点或连字符。两类操作共用请求号。调用方保留原请求号，不能因为超时、崩溃或查不到回执就换号再试。执行前拒绝超过 128 张旧订单、单表条件或依赖超过 128 个、全队列条件及依赖合计超过 512 个的情况。创建路径调用宿主 workorder 的固定工作类型和正数量，核对原队列、新订单及下一编号。条件编辑仅面向已确认且未开工的独立订单，复查对象身份和完整条件，保留比较符、依赖和原版调度状态。无自动撤销、重排、删除、回拨编号或模板克隆。

### 重载与异常恢复

重载后调用 `local receipt, reason = m:workOrderReceipt(request_id)`。此查询不需要写权限，也不会补写、重派或复活许可。当前会话内同参重复调用可返回 replayed，重载后请直接查询回执。同号不同参数报 request_conflict，重新申请已完成的请求报 request_spent。查询结果按模组、世界起源、要塞和请求号隔离，同源副本共用防重范围。

| 结果 | 调用方处理 |
| --- | --- |
| applied 且 observation 为 after | 已核对目标状态。执行成功仍需正常保存游戏。 |
| needs_review | 停止自动化，并向玩家显示订单号与原因。missing_receipt 可能是读回旧存档，missing_journal 表示缺少安装侧记录，incomplete 表示提交中断，current_state_unconfirmed 表示当前状态已变或无法确认。 |
| observation 为 before、after、unknown | 仅描述当前状态与原请求的关系。相似状态不足以认领未完成的写入。后续生产、其他队列变化或未暂停都可能使观察变成 unknown。 |
| 返回 nil 和 journal_checking | 分批校验尚未完成。下一帧再用原请求号查询，不要执行或重新申请。 |
| 返回 nil | unknown_request 表示本次查证找不到该请求的证据，不能推断从未执行。journal_unavailable 表示读取、完整性或写入校验失败。journal_full 时停止新增事务。禁止自动改号重发。 |

**首次追加失败。** 若执行已经返回 `needs_review`，随后完整查证也确认安装日志和存档均无该号记录，当前客户端的 `actionStatus` 和 `workOrderReceipt` 仍可返回 `session_only=true` 的失败回执。其 `transaction='incomplete'`、`observation='unknown'` 和 `progress.state='unknown'` 表示没有持久提交证明。保留的订单号仅是当时的目标编号，日后可能被其他订单使用。不要据此认领产物。

同一客户端不能重新授权该号，换参数或在创建与条件编辑间切换会报 `request_conflict`。允许查询时，同参执行重放只返回原失败状态，不触发再次写入。撤销许可后仍可查证。日志损坏、不可读或正在分批核验时，按上表处理，不用本地失败回执代替查证。清除客户端、切档或重启会丢弃会话记录。两处都没有持久证据时，重载后可能得到 `unknown_request`。调用方须保留未决请求并停止自动重试。

安装根目录使用 `anvilweave-orders-v1.log` 和 `anvilweave-orders-v1.tips`，前者上限 4 MiB。仅执行时追加。摘要链与独立的末端记录相互核对，存档侧保存请求和脱离宿主对象的证据。安装侧待处理记录、存档待处理记录、原版执行与回读、存档完成回执、安装侧完成记录按此顺序执行。只有两处完成记录和当前证据均匹配才报告查证成功。中断后保留待核对状态，手工对照原版订单和备份。请将两份记录与存档一起备份。按单机单写者设计，文件刷新和回读无法保证断电落盘。两边证据一起丢失或被同步回滚、并发写入、恶意改写均超出保障范围。

### 读档后分批查询

历史记录较多时可以用 `m:workOrderReceipt(id, {max_lines=16})`。每次最多校验 1 至 128 行，预算按日志行计算。省略选项沿用同步查询。首次取文件和最后复核文件仍有读取成本，行数并不保证耗时上限。

```lua
-- 在界面刷新回调中调用一次，切档后重新取得客户端。
-- 旧版可能忽略第二个参数并执行同步查证。需要控制单帧开销时先检测能力。
local caps = m.actionCapabilities and m:actionCapabilities()
if not (caps and caps.order_receipt_paging and m.workOrderReceipt) then return nil, 'unsupported_host' end
local receipt, err, scan = m:workOrderReceipt(request_id, {max_lines=16})
if err == 'journal_checking' then
    return 'checking', scan.checked_lines, scan.total_lines
end
if not receipt then return nil, err end
return receipt.state, receipt.transaction, receipt.progress
```

`checked_lines` 和 `total_lines` 表示本机共享日志的校验进度，与当前模组的订单数量无关。等待期间不能推断请求是否存在。分批查询由调用方推进，每帧最多调用一次即可。若同时发起同步查询或写入预检，仍需同步完成待校验部分。校验失败时保留现场，检查日志和备份。

### 追踪生产中的工单

同一个请求号可按需反复只读查询。每次查询返回当前样本，AW 不在后台轮询。旧版不一定提供下列新增字段。展示进度前先检查 `caps and caps.order_progress` 和 `receipt.progress`，已经有安全判断的调用方继续使用原来的 `state`、`reason` 和 `observation`。

- `transaction` 表示历史提交证据。只有安装和存档记录均已提交且一致才是 `committed`。若为 `missing_receipt`、`missing_journal` 或 `incomplete`，保留 `progress.state='unknown'`，现场相似的订单无法弥补缺失的证据。
- `progress` 描述当前可见情况。即使精确的事后快照已因游戏推进而失效，仍可显示匹配工单当前的数量和关联任务。例如 `transaction='committed'`、`state='needs_review'`、`progress.state='partial'` 可以同时出现。停止自动化，向玩家展示当前剩余量，不要据此重派。
- `progress.basis='template'` 表示一次性床铺订单的编号、任务类型、数量、周期、工坊限制及条件结构与模板一致。`definition` 表示还原编辑前的阈值和调度字段后与保存的完整定义摘要相符，并且当前阈值等于请求的新值。两者都要求列表中编号唯一，不能排除外部工具重建了外观相同的工单。

| progress.state | 观察到的情况 |
| --- | --- |
| queued、validated、active | 分别为等待确认、已确认或已激活。激活不代表已经分配工人。 |
| partial、remaining_zero | 本批剩余量已小于目标或为零。周期性订单可能在下一批重置。 |
| absent | 当前队列内没有该编号。无法据此区分完成、删除和取消。 |
| changed | 数量、定义或阈值发生变化，查看 progress.reason 并重新核对。 |
| unknown | 缺少凭据、编号不唯一、读取不完整或超出扫描上限等。无法核对时不提供猜测数量。 |

匹配后，`target`、`remaining`、`active` 和 `validated` 直接反映当前批次，条件编辑还返回 `threshold`。`tick` 表示采样游戏刻。队列最多核对 4,096 张工单。关联任务按 `job.order_id` 计数，最多检查 8,192 个链表节点。仅 `jobs_complete=true` 时使用 `linked_jobs`，任务号重复或链表异常时不填零。追踪结果不证明最终产出或入库。

## 加急、上限与数量调整的支持范围

| 操作 | 可检查的原版状态 | 允许的单次变更 |
| --- | --- | --- |
| priority | `m:jobRequirements(job_id).do_now` | 在普通与加急之间切换。仅修改原版 do_now 标记。原版调度器决定何时分配工作。 |
| order 的 max_workshops | `m:workOrderInfo(order_id).max_workshops` | 修改这张工作订单的工坊数量上限。只接受 0 至 16 的整数。原值为 0 时，也可以重新授权调回 0。 |
| order 的 amount | `m:workOrderInfo(order_id)` 的 target 和 remaining | 将尚未开始的工单总量和剩余量一并调整至指定值。新旧值都必须为 1 至 9,999 的整数。 |

加急仅适用于原版已挂出、位置可见且未分配工人的一般任务。特殊、暂停、工作中、取物中或物品丢失的任务不可编辑。此能力不修改挖掘指定的数字优先级，也不会强派工人。

工单须经原版管理者确认、未激活、未指定单个工坊，数量大于零且尚未消耗，当前没有关联任务。上限仅影响工单后续调度。上限和数量调整仅修改相应字段。需要创建或编辑条件时，请按前文流程单独确认。原版 active 和 validated 都不能表示玩家主动暂停。

数量调整要求原版 amount_total 和 amount_left 同时等于预期值，且 finished_year 与 finished_year_tick 仍为 -1。不接受无限、部分完成或已经有完成记录的工单。例行工单调整的是该订单的目标数量，后续周期由游戏自行调度。AW 不将周期性工单改成一次性工单。

## 接入步骤

在玩家触发操作时先单独预览，确认要操作的编号及原状态。请将示例中的 my_mod 换成当前模组 ID，编号和状态均使用当前档案数据。下列控制台命令由玩家按需选择一条执行，模组不得替玩家授权。每种操作在每个模组下分别只有一个有效许可，后一次授权替代同类前一次许可。

| 玩家意图 | DFHack 控制台命令 |
| --- | --- |
| 任务 42 从普通改为加急 | `anvilweave priority my_mod 42 urgent` |
| 任务 42 从加急恢复普通 | `anvilweave priority my_mod 42 normal` |
| 工单 12 的上限从 0 调为 1 | `anvilweave order my_mod 12 0 1` |
| 工单 12 的上限从 1 调回 0 | `anvilweave order my_mod 12 1 0` |
| 工单 12 从每批 2 件改为 3 件 | `anvilweave order my_mod 12 amount 2 3` |
| 工单 12 从每批 3 件调回 2 件 | `anvilweave order my_mod 12 amount 3 2` |
| 分别撤权 | `anvilweave priority my_mod deny` 或 `anvilweave order my_mod deny` |

许可限同一游戏刻、最长 30 秒，切档后失效。每次新授权都需要模组重新启用对应能力。接口面向可信本机模组，观察器没有执行入口。能直接调用 DFHack 的 Lua 脚本不在本权限机制的隔离范围内。

```lua
-- 在已经获取的 API 1 客户端 m 上调用。仅从本地玩家交互事件调用。
local function dispatch(m, request)
    if type(m.actionCapabilities) ~= 'function' then return nil, 'unsupported_host' end
    local caps, err = m:actionCapabilities()
    if not caps or not caps[request.kind] then return nil, err or 'unsupported_host' end
    if request.amount ~= nil and not caps.order_amount then return nil, 'unsupported_host' end
    local ok, why = m:enableActions{[request.kind]=true}
    if not ok then return nil, why end
    local valid, reason = m:validateAction(request)
    if not valid then return nil, reason end
    return m:executeAction(request)
end

local urgent = {kind='priority', job_id=42, expected_do_now=false, do_now=true,
    request_id='priority_42_1'}
local cap = {kind='order', order_id=12, expected_max_workshops=0, max_workshops=1,
    request_id='order_12_1'}
local batch = {kind='order', order_id=12, expected_amount=2, amount=3,
    request_id='order_12_2'}
-- 玩家确认前使用 m:previewAction(batch)，在本地显示工单和目标数量。
-- 此后仅提交已单独授权的一条请求，例如 dispatch(m, batch)。
```

priority_enabled、order_enabled、order_amount_enabled 分别表示加急、工坊上限、工单数量已启用且仍有有效许可。world_writes 表示至少还有一种原版写操作可用。目标是否符合全部条件须在提交前重新检查。

两项工单操作都通过 `m:enableActions{order=true}` 启用，共用一个许可位置。授权数量会替代工坊上限许可，反之亦然。每条请求只能包含一对新旧值，即使编号和数值相同，也不能跨字段使用许可或复用请求号。成功操作均不保证撤销。需要恢复时先重新读取状态，按反方向重新确认并使用不同请求号。

## 加急、上限与数量调整的回读和故障处理

- 收据 state 为 applied 表示已从同一对象回读目标值。before 和 after 对任务为布尔值，对工单为整数。派发一次后许可即消耗，失败也不会自动重试。真实派发后重新获取快照，丢弃旧游标。
- 同客户端同会话中重复执行原请求时返回原收据，replayed 为 true。请求号与参数冲突会被拒绝。若许可已撤销、超时或状态改变，优先用 `m:actionStatus(request_id)` 查历史收据。重载后不恢复许可或收据，请重新读取当前原版状态。
- 收据 state 为 failed 且 reason 为 unconfirmed 或 readback_failed 时写入可能已发生。先复核原版状态并通知玩家，禁止自动换号重发。
- 工单数量增大时先修改总量，减小时先修改剩余量，避免中间状态下剩余量超过总量。每次写后都重新定位目标并核对其他字段和关联任务。写入失败时，只有确认仍为同一对象、其余条件不变、数量仍恰好处于本次单字段变更后状态，才尝试还原该字段并回读。write_not_applied 表示原值未变，rolled_back 表示已核对还原值，两者都返回 failed。如果证据发生变化则停止并保留 unconfirmed。此机制不保证崩溃后自动回滚。
- 接口返回 nil 时检查第二个返回值。invalid_request、unsupported_limit 表示参数、目标值或原值不在接口范围。permission_denied、pause_required、ui_busy 表示授权或主界面条件不满足。unsupported_host 表示当前宿主不可用。
- missing_target、hidden_target、ambiguous_target、identity_unknown、target_changed、state_changed 表示目标、身份或预期状态无法确认。job_unavailable、order_unavailable、order_busy 表示当前工作状态不允许修改。scan_limit 表示超过 8,192 个任务链节点、4,096 张工单或数量调整的单类条件上限 128，无法完整核实，停止写入。
