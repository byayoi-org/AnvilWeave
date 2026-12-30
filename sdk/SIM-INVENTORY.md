# 观察可见库存与按游标同步

AW 1.54.26 · API 1 · 只读、按需。显示库存概况时优先用自动观察。需要逐堆建立完整列表或自定义用途时使用游标。也可以使用[库存查询](SIM-ACCESS.md)或[共享快照](SIM-WINDOW.md)。

## 局部预览与复核频率

需要快速接入时，用 [SDK 示例](simulation-example.lua) 的 `reader.watchStock(m, receive)`，退出时调用 `reader.stopStock(m)`。示例在使用时分帧准备读取器，若宿主拒绝局部预览选项，会回退到完整观察。自行接入可检查 `m:fortressCapabilities().inventory_local_updates`，或在准备完成后直接使用下列选项。

```lua
local function receive(e)
    if e.kind == 'patch' then
        if e.discard then clearPreview() else preview(e.estimate) end
    elseif e.kind == 'resync' or e.kind == 'stopped' then
        clearPreview()
        markStale(e.reason)
    elseif e.done then
        clearPreview()
        showSample(e.summary, e.complete and e.consistent and not e.stale)
    end
end
local ok, reason = m:watchInventory('stock_ui', {interval=300, budget=32, audit_every=4}, receive)
```

示例中的界面函数由模组提供。audit_every 默认为 1，保持每个周期完整复核。选择 2 至 8 时启用局部预览。interval 与 audit_every 的乘积不能超过 12,000。上例每 300 游戏刻检查下一段，第四个周期做全量复核。周期在上一步处理完后开始计时。每个共享观察组分别取最小的 interval、budget、audit_every，旧订阅加入时仍按每周期完整复核。只有主动选择局部模式的订阅者会收到 patch。

- patch 始终是临时预览，provisional 为真，complete 为假。estimate 是当前整份估计值，直接替换界面预览。changes 对比本代中上一份局部值。它与后续正式 changes 所用的基准不同。收到 discard 时预览失效，不会附带数量或物品编号。
- 预览与上次完整结果分开保存。新一代 done 到达时，无论正式差异是否为空，都要清空上代全部预览。重建、停止、切档时也要清除。预览仅用于显示，不能作为扣货、预留或操作授权依据。
- 轮转每次最多取 budget 与 64 中较小的条数。预留容器时分批复查有证据的子物品。旧物品离场须同时核对在场向量和原版对象。最多核实 8 项离场。可见性变化、关系不完整、无法解释的数量变化或超过 2,048 个局部差异时丢弃估计。严重漂移、溢出或读者脱节可提前启动完整检查。
- 扫描中新增或移除物品可能使完整窗口过期或不一致。除轮转外，已知变更最多补查 `min(budget,8)` 项。新增尾部默认最多补查 8 项，较大的预算可增加到预算的四分之一，最多 16 项且始终不超过预算。尾部超限或含不可见项时不发布估计。离场定位遇到不可见区间，只用两侧已知位置缩小范围，无法证明目标身份时停止。部分瞬时列表变化允许下一次轮转再核实一次。原窗口的 stale、consistent、complete 和已交付数据保持原值。
- 无法恢复估算时仍能更新单行。局部订阅的 hint.updated_ids 若出现，仅含本次 rows 中已确认变化的可见物品编号。按 ID 覆盖对应界面行。勿从缺席推断删除，也勿将这些数量累加到总数。只关心可见物品时可直接读取 rows。
- scanMetrics().inventory 增加 probes（轮转读取位置数）、patches（预览变化数）、avoided（用轮转检查代替完整复核的周期数）、point_only（退回逐项查证的周期数）、invalidations（预览失效次数）。这些是观察计数，不能推导游戏帧率。

可用 scanMetrics().inventory 查看漂移轮数 drift_rounds、过期轮数 stale_rounds、预览恢复次数 rebased、尾部读取 tail_reads、逐项复查 recheck_reads、单行变化 point_updates、额外尝试 shape_retries 和成功次数 shape_recovered。discard_reasons 按失效原因累计，不包含物品编号。

### 局部复核

新物品出现时，即使库存堆数不变，也可能有其他物品刚好离场。AW 会先核对尾部和离场证据，确认后在同一份 patch 中交付增减。模组应一次应用整份变化，避免先加后减造成数字跳动。

小型容器增减物品时，AW 会检查最外层容器、所有剩余子物品的双向引用、可见性、预留和实际数量。默认每组最多 8 个直接子项。预算增加时，组上限按 `budget // 4` 从 8 增至最多 16。每步所有容器合计额外点查和跨箱查证次数不超过预算和组上限中的较小值。涉及嵌套、隐藏、断链、超限或无法核对的物品时，整组预览作废，后续仍可接收可见单行提示。容器复核只影响临时预览，不改变完整窗口或原版库存。

已有物品放入容器、取出或在两个容器间转移时，AW 在同一步核对涉及的原容器和目标容器，包括可见的同组物品。预览用同一条 `changed` 表示同一编号的移动，预留状态和可用量按新位置重新计算。只看到容器数量变化时，可通过该容器的原版引用找回轮转范围外的旧物品，再逐项核实。每步最多处理 8 个容器，额外复查引用时每个容器最多检查 64 个引用。补查到的物品不会添加到原始 `hint.rows` 中。

分帧采集时，先前采集的物品可能已移入后一页的容器，或新物品编号已超出本轮最初固定的上界。AW 每页最多额外检查 4 个可见容器，每个最多 32 个引用。仅当原引用能由已经采到的可见记录或上界以外的新增项解释时，才保留计数证据。随后还要在同一步复核实际的物品和双向引用。隐藏编号不会加入预览。持续缺少数量等证据的记录仍按原有未知状态处理。

遇到临时数量缺失、组内关系变动或局部查证预算不足时，AW 立即发出 `discard`。若可疑旧记录和受影响的旧容器合计不超过 `min(budget, 8)` 项，AW 可在下一次正常轮转中重读这些记录，与暂存的单行变化共用额外查证预算。每代最多重试一次，与列表形状重试共用次数。只有可见性、预留、窗口时效和全部相关记录均可重新核对时，才会基于完整窗口重新给出临时估计。等待期间不新增定时器。若先到完整复核周期，直接采用新的窗口。

同一代预览失效后，在恢复前只发送一次 `discard`。若下一次核实证明库存又回到原值，可能收到 `changes` 为空、带 `estimate` 的 patch。此时仍应显示新的估计值。

`scanMetrics().inventory` 新增以下会话累计值。

| 指标 | 含义 |
| --- | --- |
| signal_replacements | 收到新增提示后，在同一步证实离场并一起交付的批次数 |
| group_reads、group_repairs | 容器额外点查次数、成功复核的容器组数 |
| group_moves、group_rescans | 通过局部复核的旧物品换位次数、主动核对原版容器引用的次数 |
| group_drift_repairs、group_cross_checks | 已复核通过的跨页容器数量、为核对未直接采到的关联容器而额外执行的引用查证次数 |
| group_failures | 按原因细分 `group_unverified`，例如 `budget` 表示点查预算不足，`size` 表示子项过多，`old_links_missing` 和 `old_links_extra` 表示原可见子项与原容器引用数不符且缺少可用证据。只含原因和计数 |
| local_retries、local_recovered | 因行或容器证据不足实际重试的次数、其中成功恢复临时估计的次数。首次丢弃仍计入 invalidations |
| proof_failures | 全部预览核实失败次数，与 discard_reasons 总和一致 |
| invalidations、suppressed_discards | 预览失效次数和合并的重复通知次数，两者相加等于 proof_failures |

## 自动观察

```lua
-- m 是当前要塞的 AW 客户端。只在窗口打开时注册。
local function open(m, show, markDirty)
    if type(m.watchInventory) ~= 'function' then return nil, 'unsupported' end
    return m:watchInventory('stock_ui', {interval=600, budget=32}, function(e)
        if e.kind == 'hint' then
            for _, row in ipairs(e.rows) do markDirty(row.id) end
        elseif e.kind == 'resync' or e.kind == 'stopped' then
            show(nil, e.reason)
        elseif e.done then
            if e.complete and e.consistent and not e.stale then show(e.summary)
            else show(nil, 'partial') end
        end
    end)
end
-- 关闭时调用 m:unwatchInventory('stock_ui')。切档后重新获取客户端。
```

也可以直接传入 `m:watchInventory(key, callback)`。同客户端同名订阅会替换。每个要塞最多 16 个订阅，共用一个 general、maxWear=2 的读取者，占用一条游标配额。与相同用途的手动读取者共享采集窗口。所有订阅者共用最短间隔和最小单步上限。interval 为一轮结束后等待的游戏刻数，默认 600，范围 30 至 12,000。budget 每步默认 32 堆，范围 1 至 128。最后一个订阅退出后释放计时器、订阅和内部读取者。回调抛错只停用该订阅。

| kind | 处理方式 |
| --- | --- |
| baseline | 首次或恢复后的整轮概要。没有逐堆明细。暂停同刻且预留未变化时，新订阅可直接复用刚完成的结果 |
| hint | 原版创建事件或 AW 物品占用变化触发点查。rows 是可见物品的当前查询结果，可能先于基线到达。仅用于标脏或更新单行，不能累计到总数 |
| changes | 定期复核，每页至多 32 个变化，可能为空。按 generation 暂存，等 done 再提交。以最后一页的 summary 为准 |
| resync | 读取窗口失效或资源不足。清空暂存，等自动重试和新基线 |
| stopped | 调度计时器不可用或任务队列持续拥塞。清空暂存，等待宿主恢复后再订阅 |

共享任务队列已满时，若新增或替换订阅需要新的任务槽，申请会返回 `nil, 'queue_full'`，已接受的订阅保持原样。已有订阅定期唤醒失败时，AW 发出 `resync`（`reason='queue_full'`）。立即撤下旧总量和预览，等待下一周期重试。恢复后会收到新基线，若重试仍无法入队则发出 `stopped` 并释放订阅。回调中失效缓存不会截断其他原订阅的这两类通知。避免逐帧重复申请。游戏暂停且队列已满时，到达的变动提示可能要等游戏刻恢复推进后才处理。

暂停期间不推进定期计时。已排队的点查和扫描仍按界面帧推进。队列最多保留 256 个不同物品编号，重复提示合并，每步最多点查 8 个。隐藏或已找不到的物品不会出现在提示中。突发溢出、容器影响、无原版事件的消耗与移动都依靠定期复核。两次观测之间出现又消失的物品可能看不到。禁用 Eventful 或创建事件不可用时仍可定期复核。使用 `m:scanMetrics().inventory` 查看 watchers、native_created、signals、coalesced、targeted、overflow 和 rounds。

## 手动游标

先检测 `type(m.inventoryChanges)=='function'`。首次读取返回可见堆叠的基线。接下来只传递新增、移除或已改变的记录。手动游标本身不启动计时器。其他读取者和自动观察可能先完成下一轮。落后时遇到 resync_required，丢弃本地待应用的数据，从 nil 重建。游戏时钟回退时连缓存重放也会失效。AW 物品预留发生变化后，同刻新读取不复用旧结果，跨越变化的采集会标记 stale。旧快照可查阅，务必检查顶层 stale。

## 首次使用

多个模组同时准备时，调度器每帧至多发起一次读取器脚本查找。初始化可延至后续帧。timing.steps_ms 和 step_names 逐项对应，名称末尾的 `:load` 表示该步只加载模块。wait_frames 只记录因同帧已有加载而主动等待的次数。单次宿主读取无法拆开。此限制只适用于 prepareInventoryScan，不改变同步查询的调用约定。

可在同一帧完成多个已加载模块的绑定，回调仍单独排队。timing.frames 含准备和等待的调度轮次，不含回调。max_frame_ms 是其中最慢一轮的计时。示例 reader.inventory 给纯汇总设置 64 的单批上限，实际批量随耗时调整。紧张的界面可改用 32。每次读取仍遵守调用方上限。

在打开界面时调用 `m:prepareInventoryScan(key, mode, callback)`，让调度器分帧加载读取模块。它不扫描物品，不创建快照，也不会在空闲时启动。返回 true 表示已排队。用 `m:cancelTask(key)` 取消。异步准备完成后，回调收到 timing，含 steps、work_ms、max_step_ms，失败时收到 nil 和错误码。可用模式为 summary（总量快照）、details（含物品明细的快照）和 changes（游标同步）。准备阶段不会提前加载所有自定义筛选或可达性查询依赖。

只需总量时，可直接使用 [SDK 示例](simulation-example.lua) 的 `reader.inventory(m, receive)`。它在准备完成后的帧开始扫描，请先确认客户端提供所需的读取接口。关闭窗口时调用 `reader.cancelInventory(m)`。原有同步接口仍可立即调用。

## 最小接入

游戏加载后获取独立客户端。以下函数每帧最多调用一次。等完成一轮再按界面需要决定何时开启下一轮。示例只暂存变化数量，完整列表宜使用暂存区按页写入，完成后再交给界面。

```lua
local cursor, pending = nil, 0
local function poll(m)
    if type(m.inventoryChanges) ~= 'function' then return nil, 'unsupported' end
    local page, err = m:inventoryChanges(cursor)
    if not page then
        -- 清空未交付的页，稍后重建基线。过期客户端需重新获取。
        if cursor then m:cancelInventoryChanges(cursor) end
        cursor, pending = nil, 0
        return nil, err
    end
    for _, change in ipairs(page.changes) do
        -- 按 change.id 暂存 change.after，removed 则暂存删除标记
        pending = pending + 1
    end
    cursor = page.cursor
    if not page.done then return false end
    local n = pending
    pending = 0
    return true, n, page
end
local function close(m)
    if cursor then m:cancelInventoryChanges(cursor) end
    cursor, pending = nil, 0
end
```

## 游标与范围

- 首次 `m:inventoryChanges(nil, options)`。可省略所有参数。默认 `{budget=32,limit=64,max_age=1200,purpose='general',maxWear=2}`。budget 是每次扫描或核验的条数上限，limit 是每页最多交付的变化数，两者均为 1 至 128。max_age 允许 0 至 1,200,000 游戏刻。purpose 可选 general、storage、construction、brewing、trade，maxWear 可选 0 至 3。暂不接受其他筛选项。
- 后续 `m:inventoryChanges(page.cursor)` 不传配置。无论 done 是否为真，都使用新游标。重复上一个输入只重放上次输出的副本，时间标志也保持原值。已消费的更早游标不可重放。每页只应用一次。done 后用最后的游标开启下一轮。
- `m:cancelInventoryChanges(cursor)` 仅释放当前客户端。丢失游标时可用无参形式释放自己的读取。取消最后一个读取方后释放该范围的缓存。每客户端限一条流，每会话最多 16 名读取方和 2 组不同的 purpose、maxWear 组合。同一范围共享扫描工作，分页、年龄容忍度和取消按客户端独立处理。
- 当前每轮最多核对 131,072 条在场记录，包括隐藏项。仅统计总量时分帧快照上限仍为 262,144。为限制内存，保留当前结果、上个对照窗口和正在分帧采集的窗口。取数过慢、未消费完的页被后续完整窗口替代时需要重建基线。

## 怎样判断结果

| 字段 | 含义 |
| --- | --- |
| phase | scan 采集，verify 分批查证消失的旧 ID，changes 交付已完成的窗口 |
| baseline、changes | 基线的每一行都作为 added。增量仅有 added、changed、removed，零变化时也会有最终页 |
| tick、last_tick、age_ticks、stale | 窗口起点、最近一次采样或查证时刻、从起点算起的年龄以及是否过期（含信号变化） |
| scanned、size | 实际扫描条数和起始原版列表长度。运行中两者可能不同 |
| done、complete、consistent | 最后一页才有 done=true。存在未知量时 complete=false。容器超过读取上限时，其关联仍为未知。仅凭未知不能认定发生搬运。检测到范围漂移或已读的容器关联数不匹配时 complete 和 consistent 均为 false |
| summary | 交付阶段提供可见库存的 stacks、total、available、excluded、unknown、unknown_stacks、concealed、skipped。未知不作可用处理 |

每个变化有 id、kind、before 和 after。新增无 before，移除无 after。比较 type、material、quality、wear、quantity、available、status、complete、pos、holder_id、container_id、forbidden、rotten、dump、in_job、in_building、trade_designated、military_equipment 和 reserved。位置、持有者和材质等在缺证时可缺省。布尔标志指本次是否观察到。若两侧存在的记录均完整，quantity_delta 与 available_delta 分别是数量和可用量的有符号变化。任一端证据不足时省略差值。不要把未知差值当作零。需逐项原因时重新调用 `m:itemAvailability(id)`。

所有窗口都有 sampled=true、may_have_missed=true。某堆在其采样后被消耗，下一轮才可能看到变化。扫描按 ID 继续，开始时固定最高 ID，新增的更高编号留给下一轮。发现边界位移时重新查找上一编号的后继，标记窗口不一致。缺少旧 ID 时复查原版列表和对象，仍活动或可能隐藏时停止本轮。removed 只表示离开可见库存，无法证明消耗原因。若需可靠数量，仅在 done、complete、consistent 均为真且 stale=false 时使用总数。任何窗口都不能代替预留与写入前的即时复核。

自动观察和手动读取都会按容器分别对照内容数量和可见子件中的反向关联。跨页搬运、子件不可见或证据不足可能导致数量不匹配。缺口查证期间还会复查在场列表长度和末项编号。两类检查都只用于发现矛盾，数量相等仍可能漏掉等量替换。遇到不一致时，整轮撤下旧总量，等下一份可信基线或增量窗口。后续 `patch` 可以修正临时估计，已交付的窗口仍保持原标志。

开启局部预览后，首次给出估计前会一并核对本轮已知矛盾的容器，即使触发更新的是另一件物品。每轮最多保留 8 个待核对的容器编号，无法覆盖所有矛盾或无法在预算内核实关联时撤销预览。

## 错误恢复

| 返回的错误码 | 处理 |
| --- | --- |
| invalid_options | 检查参数，选项仅能在初次请求使用 |
| inventory_busy | 自己的流已启动或共享容量已满。继续原游标，或释放不用的读取并退避 |
| inventory_limit | 改用汇总快照或分页读取，不能把前一部分当作全量 |
| source_changed、read_failed、duplicate_item | 丢弃本轮暂存，等待来源稳定后重新获取基线。同范围其他读取者也可能需要重建 |
| resync_required | 游标失效、落后、被取消或不属于该客户端。释放自己的旧流，从 nil 开始 |
| stale_session、unsupported_host、unavailable | 停止读取，重新加载后获取新客户端，先检查宿主支持 |

`m:scanMetrics().inventory` 首次使用后提供 streams、clients、hits、steps、scanned、changes。为当前会话共享计数，scanned 只计实际扫描的条目，changes 不包含首次基线。各次调用的耗时见 `m:scanMetrics().calls.inventoryChanges`。

### 诊断过期和容器漂移

以下计数为可选字段。旧核心可能没有，缺失时请显示“未统计”。比较同一会话两个时间点的差值。

- 用 `stale_rounds / rounds` 统计已交付观察轮次的过期比例，分母为零时暂无样本。`stale_age`、`stale_claims`、`stale_creations` 依次记录超龄、预留信号、物品创建信号。同一轮可能命中多项，不能相加。局部估算和撤销不计入完成轮次。
- `verify_steps` 为缺失复核调用次数。`gaps_verified` 为交付轮中经缺口队列查证的旧 ID 数。最多记 128 个，超过时从未核对的位置继续分帧检查，`gap_fallbacks` 记录回退轮数。仍须同时查证活动列表和存活对象。`before_records` 累计记录变化或移除时保留的旧值数量，不表示当前内存占用。
- 同页容器先收齐反向关联。若子件在后页，扫描期间最多暂存 512 条待核对关联，每件至多两条。提示本身不会触发按 ID 查找。后页必须实际读到可见完整的子件，发生移动时还须复查受影响的箱子与子件。扫描结束即释放待查索引。隐藏、断链或超预算仍可能发出 `discard`，收到后应撤下估算。用 `group_failures` 和 `discard_reasons` 分别排查关联失败与最终撤销，二者计数口径不同。
