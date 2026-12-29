# 游戏内受控操作

采用 API 1。在要塞内获取已登记的客户端，先查询 `m:actionCapabilities()`。默认不允许执行，AWOBS/1 观察器没有操作入口。以下命令由玩家在 DFHack 控制台使用，模组不得自行代替玩家授权。这些权限用于可信模组之间的协作。本机 Lua 可以直接调用 DFHack，AW 无法将其他脚本隔离在沙盒中。

| 操作 | 玩家授予本会话权限 | 模组主动启用 | 能力与启用状态 |
| --- | --- | --- | --- |
| 可见目标定位 | `anvilweave camera my_mod allow` | `m:enableActions{locate=true}` | locate、enabled |
| 暂停及继续 | `anvilweave pause my_mod allow` | `m:enableActions{pause=true}` | pause、pause_enabled |
| 单次区域成员调整 | `anvilweave burrow my_mod 42 3 add` | `m:enableActions{burrow=true}` | burrow、burrow_enabled |

将 my_mod 替换成当前已加载的模组 ID。上例中 42 指居民 ID，3 指 Burrow ID，remove 表示移除成员。该项要求在暂停的要塞主界面选择可见、存活的居民与已启用且有格子的活动区，目标状态必须与授权相符。许可在 30 秒、游戏刻推进或切档时失效，先到为准。每次授权须再次启用，首次派发后消耗许可。world_writes 表示当前至少有一项已启用的单次世界写入授权。请逐项检查启用状态。没有批量修改。

撤销时执行 `anvilweave camera my_mod deny`、`anvilweave pause my_mod deny` 或 `anvilweave burrow my_mod deny`。各自独立。模组可传相应的 false 停用，未指定的权限不变。切档、清理客户端和重新载入后重新取得授权。注册只读观察器不授予任何操作权限。

[原版任务和工作订单](SIM-DIRECTIVE.md)支持任务加急、调整工单的工坊上限和未开工数量。创建一次性床铺订单和编辑单个物品条件阈值后，可用 `workOrderReceipt` 跨重载查证。每次操作均需单独确认。变更后及回读不确定时，快照和库存增量游标失效，需要重新读取。自动库存观察会重新建立基线。

## 暂停示例

```lua
local m = reqscript('anvilweave').mod('my_mod',1)
if type(m.actionCapabilities) ~= 'function' then return end
local caps, err = m:actionCapabilities()
if not caps or not caps.pause then return nil, err or 'unsupported_host' end
local enabled, why = m:enableActions{pause=true}
if not enabled then return nil, why end
-- 在玩家请求暂停时调用。本例预期游戏仍在运行。
local a = {kind='pause', expected_paused=false, paused=true, request_id='pause_1'}
local preview, issue = m:previewAction(a)
if not preview or not preview.permitted then return nil, issue or 'permission_denied' end
local valid, reason = m:validateAction(a)
if not valid then return nil, reason end
local result, code = m:executeAction(a)
if not result then return nil, code end
return result.state, result.after
```

## 兼容与恢复

先检查 `aw.SIMULATION_API == 1`，再检查各项能力。缺少字段时按不支持处理。当前实机组合为 Windows x64、DF 53.18 和 DFHack 53.18-r1。其他组合需要分别核对。

| 返回值 | 调用方处理 |
| --- | --- |
| pause_required、ui_busy | 等玩家回到暂停的要塞主界面后重新预览 |
| ineligible_unit、inactive_burrow | 请玩家重新选择符合条件的目标 |
| membership_unknown、identity_unknown | 停止操作，检查成员关系和身份，保留未知状态 |
| unconfirmed、readback_failed | 可能发生了写入。先查历史收据，再读取新的活动区与居民状态，禁止自动补发 |
| stale_session、resync_required | 丢弃旧会话的客户端或快照，重建读取基线。操作权限需重新确认 |

继续游戏同样需要玩家授权。使用新的请求编号，预期暂停状态为 true，目标状态为 false。不要用循环强行维持运行状态。若原版暂停或玩家改变了界面，停止操作并重新确认。已推进的时间无法撤销。

## 请求与结果

* 定位可用 `{kind='locate',target='unit',id=42,request_id='visit_1'}`。target 也可为 building 或 item。纯坐标使用 `{kind='locate',target='position',pos={x=10,y=10,z=1},request_id='visit_2'}`。必须是可见目标。请求发出后结果为 requested，是否实际移动需由界面确认。
* 区域操作使用 `{kind='burrow',unit_id=42,burrow_id=3,expected_assigned=false,assigned=true,request_id='join_1'}`。按同一组编号、目标与预期状态逐项核对。实发后快照需重新获取，包括无法确定写入结果的情况。
* 定位、暂停和活动区操作可在预览时省略 request_id，验证和执行时必须填写。创建工单及编辑条件需要在预览时就指定请求号，并在重载后保留。请求号长度 1 至 64，使用字母、数字、点、下划线与连字符。每客户端至多保留 64 份派发收据。不同动作共用限额。现有请求号不得用于不同参数。
* paused 和 expected_paused 必须都是布尔值。预览返回 before、matches 和 permitted。执行时再次检查当前界面和状态。applied 表示已回读目标值，unchanged 表示原值已符合要求。failed 返回 reason，可能存在写入后读取失败。不要自动换号重试。可用 `m:actionStatus(request_id)` 获取已保存的副本。
* 只在请求首次派发时执行。executeAction 重复请求原参数时，返回带 replayed=true 的历史收据。定位目标移动后重试仍读取原收据。撤销后该执行入口拒绝请求，应查询 actionStatus。创建工单及编辑条件的持久回执请使用 workOrderReceipt 查证。业务需要另一次操作时，应重新预览并分配新编号。所有动作均不承诺撤销。

权限错误包括 permission_denied、invalid_permission。请求错误包括 invalid_request、invalid_id、invalid_position、unsupported_action、request_conflict、request_limit、unknown_request。界面或目标变化可返回 ui_busy、state_changed、target_changed、missing_target、hidden_target、unsupported_host。活动区的成员记录无法核实时可能返回 membership_unknown，写入结果不明时可能返回 unconfirmed。错误码 readback_failed 表示无法可靠确认实际状态。
