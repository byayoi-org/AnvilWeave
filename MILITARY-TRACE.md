# 在独立测试副本中连续观察一支原版小队

`fortress-military-trace.lua` 是供模组作者手动核对原版任务的 QA 工具。使用 Military API 1 的 `squadRoster` 与 `observeExpedition`，需要 AW 1.52.0 以上且 `observe=true`。这次联调基于 AW 1.54.0。原有 `fortress-military-sample.lua` 仍可单独使用。两个工具的起点互不通用。

它只在调用时读取，临时注册一个本地 AW 测试客户端，监听卸载以清除会话。无后台计时器、军令、资源申请、修复调用、联网或写档操作。操作原版界面和记录任务页的工作由测试人员完成。任一行均不能作为出发、召回、物品转移、战损、返程或释放占用的授权。

## 最小复验

1. 只在隔离安装中加载可丢弃的 `QA_*` 存档副本，在要塞模式暂停。检查该副本是否已有原版任务。已在途中时先保持暂停，直接记录当前所见，先前阶段留空。不要在玩家原档尝试。准备独立编号 1 至 999，避免使用真实游戏编号。
2. 在 DFHack 的同一 Lua 环境中运行下例。将脚本路径指向本机测试脚本。第一个 `1` 仅用于首次选择本机名册的第 1 行，末尾 `1` 指匿名场景 C1。首次不确定任务状态和干预情况时使用 `unknown`。

```lua
local run = assert(loadfile('fortress-military-trace.lua'))
local ok, row = run('test-copy', 'start', 1, 'unknown', 'unknown', 1)
assert(ok, row)
```

3. 每次检查点等原版状态实际变化，再暂停、人工核对任务页、成员、库存和命令，运行下例。阶段名称仅作人工备注。每次可重新加载相同脚本，脚本自动复用首次客户端和起点。样例中的 `gathering` 和 `none` 仅适用于确有集结记录且确认无人为救援或工具修复的情况。

```lua
local run = assert(loadfile('fortress-military-trace.lua'))
local ok, row = run('test-copy', 'sample', nil, 'gathering', 'none')
assert(ok, row)
```

4. 结束后运行 `assert(assert(loadfile('fortress-military-trace.lua'))('test-copy','stop'))`，退出不保存。分支试验使用另一份独立副本和新场景号，另起连续观察。对照输出中以 `AW trace ` 开头的匿名行，逐行填入实机表。登记 DF、DFHack 和 AW 构建，保留原版界面是否核对、读档与干预备注。原版编号、角色或物品名称、截图中的身份信息、存档路径、观察令牌及原始对象都留在本机。
5. 每次成功的读数返回 `true, row`，失败返回 `nil, code`。出现 `paused_test_copy_required` 先核对环境。出现 `task_changed` 表示同一小队出现第二个控制器编号。遇到该错误、`stale_session`、`stale_revision`、`no_squad` 或 `unavailable` 时保留此前证据，停止接续，核实后换场景号重新选队。手动停止、地图或世界卸载、客户端失效、检测到不同副本路径或帧计数倒退都会使起点失效。崩溃后内存记录消失。不能用相同场景号拼接两次读档。

## 人工备注

| 参数 | 可选值 |
| --- | --- |
| 原版 UI 阶段 | `before` 受命前，`assigned` 已分配，`gathering` 集结，`partial` 部分离图，`away` 整队在途，`returning` 返程意图，`partial_back` 部分回归，`back` 全员在场，`review` 最终复核，`cancel` 取消或召回分支，`unknown` 未核对 |
| 救援或修复 | `none` 未介入，`manual` 人工，`automatic` 自动，`both` 两者，`unknown` 未核实 |

`fix_scheduled` 只反映是否登记了 `control-panel/fix/stuck-squad` 定时任务，未监控它是否执行。核实有干预时同时记录介入前后的阶段，不能计作自然返程。脚本无法读取测试者看到的原版页面。未出现的阶段应标记缺样本，勿为补齐表格调用命令。

## 如何判读

| 字段 | 证据范围 |
| --- | --- |
| `scene / squad / task / sample` | C 加场景号，S1 固定为本次首次选定的小队，T1 表示本场景曾见过的首个控制器编号。未见过时为 `-`。分配消失后仍保留 T1 便于比较，必须另看当前关联。顺序从 1 开始，首行建立基线。所有内部映射仅存于本次会话 |
| `mission_aw / mission_native / relation` | 分别核对 AW 读数、小队控制器字段、控制器对小队的反向登记。仅 `reciprocal` 有唯一一致的双向记录。其余可能为 `none`、`reverse_only`、`conflict`、`unresolved` 或 `reverse_unknown`。单见正向字段不足以确认任务，`task_live` 只指控制器仍可查 |
| `orders / task_orders / aw_busy` | 小队与各岗位直接军令总数、来源与当前双向关联控制器匹配的命令数、AW 观察原因是否含 `occupied`。不含月排班命令数。没有直接军令不能证明可自由调用。AW 占用只对应采用约定资源键的客户端 |
| `assigned / present / linked / absent / dead / unknown / skipped` | 沿用 AW 观察。历史人物去向和军团成员反查相符才记为随军。不能由随军确认离图、由缺席确认被俘或死亡。跳过的条目与已识别编制分开计算 |
| `task_linked / readable / returning` | 在随军人员中进一步核对历史人物、军团与唯一反查、军团控制器及其主控和小队的双向关联。只读主控目标为 SITE_INVASION 或 MAKE_REQUEST 的返程标志。三个计数依次为关联吻合、标志可读、标志为真的人数。分母为人次，同一控制器可被多人共用。可读数为零表示缺证 |
| `checked / same / changed / unresolved / new_people / old_dead` | 当前岗位、历史人物和单位正反吻合数，以及相对首行同人同单位同槽、发生变化、待核实、新出现的人数。原成员离开名单后，另记能在历史人物中读到死亡年份的人数。成员从名册消失不能说明死因或去向 |
| `injured / health_unknown / restrained / captive` | 记录在场人员的受伤、健康缺证和受限证据。未能在场复核的人员也纳入健康缺证。笼禁、锁链均不能确认战俘身份，`captive=unsupported` |
| `held / inventory_gaps / same_held / moved / wear_changed` | 当前直接库存中能反查持有人的物品数、反查缺口，以及相对首行同一物品同一人同一使用方式、持有人或方式改变、两次均持有且磨损值改变的件数。只分配但未持有的物品不能证明实穿。容器内部、运载工具和物资总量需另核 |
| `ground / unseen / new_items / reassigned` | 首行追踪的物品中可核对地面标记、可见地块和地块物品索引的件数，及暂不能比较的件数。另计本次新出现与两次分配对象不同的物品。位于地面不能单独证明掉落原因，未见不能认定丢失 |

人员和装备差异始终相对首行。首行以及 `equipment_unknown=yes` 时不得把未见差异当作原人原物完整回归。两次人工检查之间的短暂变化可能遗漏。三个核验位 `departed_verified`、`exclusive_verified`、`return_verified` 在该工具内始终标为 `no`。即使重新读到 `local_present`，仍要单独查看伤病、人员变化、装备、物资、军令和干预情况。

## 离线复验

在 AW 源码根目录运行 `lua tests/military-trace.lua report`。使用 Lua 5.3 及 `tests/upgrade/run.lua` 的离线宿主，核心目录为 `mod/anvilweave`，取样工具位于 `tests/fortress-military-trace.lua`。输出的 `SIMULATION AW trace` 行仅含 Lua 测试数据，未启动 DF 或创建游戏单位。

模拟表中 SIM-C1 有 9 个读数，覆盖重回本地后发现伤员、磨损变化和地面物品。SIM-C2 为独立的 3 个读数，覆盖集结后分配与直接军令解除。另有控制器冲突、断链、重复反查、缺席、失效起点、卸载、帧回退、切换副本和匿名检查断言。模拟不能填入实机证据表。
