# 修复建议 · Repair advice

[English](#english) · [版本巡检](WATCH.md) · [更新预演](IMPACT.md)

适用于标准预览 1.54.13 和 SDK 0.6.29。保持 API 1，能力标记为 `REPAIR_API == 1`。无需网络服务。

## 玩家怎么用

1. 在 AW 管理中心选择「兼容检查 → 修复建议」，或运行 `anvilweave ui repair`。从「依赖诊断」「版本巡检」可按 Ctrl-H 直达。
2. 查看共同前置、直接相关的模组、连带受阻的模组和可行范围。较新、较旧、其他版本表示应该往哪个方向查找。范围来自当前登记声明，AW 没有查询工坊发行记录。
3. 有候选时按 Enter 查看这一项变更的完整预演。没有候选时按 Enter 查看相关诊断。检查新增受阻与可选功能损失，一次只在独立副本验证一项调整。
4. 若要求没有交集，先找依赖方是否有兼容的版本，向作者提供彼此冲突的范围。若缺少登记，先核对安装和启用状态。AW 登记 ID 可能与原版模组 ID 不同。
5. 验证后再更新巡检基准并保存游戏。修复建议不会修改基准、执行下载、替换文件或停用任何模组。

例如，两个模组分别要求 `^2.0.0` 和 `>=2.0.0 <4.0.0`。若当前前置是 3.0.0，就应核对可用的 2.x 版本。再加入一个要求 `^4.0.0` 的模组后，三方没有共同版本。此时单独改前置版本无法消除所有受阻。

## 命令

```text
anvilweave repair
anvilweave repair orchard 2.0.0
anvilweave impact orchard 2.0.0
```

第一条列出已登记模组的依赖问题。第二条为有问题的提供者提供假设版本。可传入多组不同 ID 和版本，每个版本分别试算。若需要同时变更多个模组，请使用 `anvilweave impact`。没有登记的前置缺少完整声明，因此只给出约束，不能假设安装后就能恢复。

## 模组作者

```lua
local aw = reqscript('anvilweave')
if aw.REPAIR_API ~= 1 then return end
local report, code, id = aw.repairAdvice()
if not report then return nil, code, id end
for _, issue in ipairs(report.items) do
    print(issue.target, issue.code, table.concat(issue.ranges, ' OR '))
    for _, p in ipairs(issue.previews) do
        print(p.id, p.version or 'remove', #p.restored, #p.blocked, p.remaining)
    end
end
```

`aw.repairAdvice({orchard='2.0.0'})` 为已登记的提供者补充候选版本。默认在标题页和要塞都能运行。要塞中可参考已有的会话基准或保存基准，只使用曾处于就绪状态的有效版本。没有基准、记录不可用或基准中该模组未就绪时，仍可分析当前登记要求。调用不会建立新基准或消费巡检提醒。请按需调用，避免逐帧执行。

| 字段 | 说明 |
| --- | --- |
| `scope` | 固定为 `registered`，只分析已登记声明，不含未登记包扫描、资源包偏好、运行时回调和实际玩法 |
| `blocked`、`warnings` | 当前受阻模组数与警告条数。间接问题归并到原因项，数量不一定等于建议条数 |
| `items` | 必需依赖与阻断问题优先，同类优先显示受影响面较大的条目 |
| `truncated` | 每次调用最多预演 24 种单项变化。超限仍保留全部建议。显式候选优先，然后是基准版本和互斥方隔离 |

### 建议条目

- `target` 是提供者或相关模组 ID。`found` 是已登记版本或实测宿主值。宿主类另有 `host`、`expected`，独占资源另有 `resource`。
- `owners` 是直接涉及当前问题的模组，`affected` 还包括连带受阻的模组。一个模组可能同时涉及多个根因。
- `rules` 每条含 `id`、`kind`、`range`。`kind` 为 `required`、`conflict` 或 `optional`。会列出原本可用的依赖方和当前尚未触发的冲突声明。
- `ranges` 为互不重叠的稳定版本范围，相邻条目是“或”的关系。必需范围取交集后排除冲突。纯可选版本问题还会核对所有可选要求，无法兼顾时保留必需依赖优先。非版本类条目没有范围。`direction` 若存在，为 `upgrade`、`downgrade` 或 `either`。
- `code` 可为 `missing`、`version`、`incompatible`、`optional_version`、`conflict`、`exclusive`、`cycle`、`duplicate_id`、`invalid_declaration`、`unavailable`、`host_version`、`host_unknown` 或 `component_unavailable`。未安装可选前置本身不会触发安装建议。
- `previews` 每条彼此独立，按当前声明模拟。`id` 和 `version` 指明改动，`version=false` 仅模拟移除。`source` 为 `candidate`、`baseline` 或 `isolate`。只有声明冲突和独占竞争才提供隔离预演，永远不会模拟停用 AW 本身。
- `fits` 仅用于版本，表示符合该项列出的范围。`restored`、`blocked` 分别是预计恢复和新增受阻的 ID 数组。`lost`、`gained` 是持续就绪的模组中失去或恢复可选依赖的 ID 数组。`remaining` 是预演后仍处于受阻状态的总数。被模拟移除的模组不计作恢复。

候选表可省略，或传入普通的 ID 到稳定版本字符串映射。候选只为现有问题补充预演。失败返回 `nil, code, id?`。`invalid_request` 表示参数类型或键不合法，`invalid_version` 表示版本非稳定 X.Y.Z，`unknown_mod` 表示未登记，`ambiguous_mod` 表示同 ID 多来源，`invalid_declaration` 表示声明无效或模组报告不可用。命令行重复提供同一 ID 会被拒绝。结果不含脚本来源、原始异常或回调。

## English

Open `anvilweave ui repair` or press Ctrl-H on Diagnostics or Version watch. Enter opens a single-change preview or the related diagnosis. Run `anvilweave repair` to inspect registered dependencies. Supply a hypothetical version with `anvilweave repair orchard 2.0.0`. Verify release availability separately and test changes on a disposable copy.

Check `aw.REPAIR_API == 1`. Call `aw.repairAdvice()` on demand or supply a map of registered IDs to hypothetical stable versions. Each alternative is evaluated independently against the same host and current declarations. Use `aw.updateImpact(changes)` for a combined plan. The function returns a report or `nil, code, id?`. The SDK editor definitions describe all fields.

A report includes `items`, blocked registration and warning counts, and `truncated`. The limit of 24 applies to projections only. Each item groups direct participants, downstream effects, declared constraints and disjoint matching ranges. Required ranges include clients that currently work. Conflict ranges are excluded. Optional-only problems also consider optional requirements. Empty intersections require reviewing client declarations. Bounds do not establish release availability.

Previews use explicit candidates, previously ready versions from a watch baseline, or isolation of a conflicting provider. `version=false` simulates removing one registration. Check new blocks, optional losses and remaining blocks even when a version fits. No files, registrations or saves are changed. A preview cannot validate changed declarations in a different release or its gameplay.
