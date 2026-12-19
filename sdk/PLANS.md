# 联合修复 · Repair plans

[English](#english) · [修复建议](REPAIR.md) · [更新预演](IMPACT.md) · [版本巡检](WATCH.md)

标准预览 1.54.14 和 SDK 0.6.30。新增 `REPAIR_PLANS_API = 1`，保留 API 1 和原有 `aw.repairAdvice()` 的逐项试算。联合修复仅按需读取已登记的依赖声明和已有巡检基准，无需联网。

## 玩家怎么比较方案

1. 从「兼容检查 → 联合修复」或 `anvilweave ui plans` 打开。从「修复建议」按 Ctrl-P 也可以进入。AW 参考当前版本问题、已有基准中曾就绪的版本和已发生的声明冲突。
2. 若提示没有候选，在「更新预演」中为相关模组输入自己查到的版本，然后按 Ctrl-P。AW 会试算只调一个前置、同时调整多个前置等选择。草稿里手动指定的移除项会保留在原草稿内，不参与候选版本搜索。
3. 查看受阻总数、预计恢复、新增受阻、可选功能变化。只有没有新增受阻、没有可选损失且无需模拟停用的方案才可能被推荐。标记推荐不代表模组已验证可用。
4. 再按 Ctrl-P 可返回原草稿。按 Enter 则用选中方案替换预演草稿，按当前登记重新核对影响。两个操作都不会实际安装、停用或替换文件。
5. 查看工坊或作者发布记录，确认版本可获取、声明仍然相同。在独立测试副本验证玩法。确认后再决定是否调整正式环境或更新巡检基准。

### 一个例子

假设某个烘焙模组同时要求 orchard 和 mill 都是 2.x，目前两者都是 3.0.0。单独修改任意一项都无法恢复烘焙模组。同时匹配两项时，烘焙模组及其下游有机会一起恢复。AW 对每一种组合重新解析一次完整声明，每个恢复的模组 ID 只计算一次。

```text
anvilweave plans
anvilweave plans orchard 2.0.0 mill 2.0.0
anvilweave plans orchard 2.0.0 orchard 2.1.0 mill 2.0.0
```

命令中的版本均为举例。同一 ID 可以给出多个候选，每个方案只取其中一个版本或保留现状。若要查看一份明确指定的变更，即使该变更没有恢复任何项目，也可运行 `anvilweave impact orchard 2.0.0 mill 2.0.0`。

## 第三方接口

```lua
local aw = reqscript('anvilweave')
if aw.REPAIR_PLANS_API ~= 1 then return end
local result, code, id = aw.repairPlans({
    orchard = {'2.0.0', '2.1.0'},
    mill = '2.0.0',
})
if not result then return nil, code, id end
local first = result.plans[1]
if first and first.status == 'recommended' then
    local preview, why = aw.updateImpact(first.changes)
    if not preview then return nil, why end
    print(#first.restored, first.remaining, result.truncated)
end
```

参数省略时使用当前证据。支持普通表 `{[id]=version}` 或 `{[id]={v1,v2,...}}`，可在一个表里混用。每个 ID 最多输入 8 条稳定版本 X.Y.Z，数组从 1 开始且必须连续。重复版本和当前版本不产生额外试算。显式输入优先于同值基准。不会把缺少登记的提供者当成可用模组，也不会根据区间边界臆造版本。

失败时返回 `nil, code, id?`。`invalid_request` 表示参数结构、键或数组不合法，`invalid_version` 表示非稳定版本或尝试传入移除标志，`too_many_versions` 表示单个 ID 的输入超过 8 条。`unknown_mod`、`ambiguous_mod`、`invalid_declaration` 分别表示未登记、存在多个同名来源、声明无效或模组报告不可用。

### 如何读取结果

| 字段 | 含义 |
| --- | --- |
| `scope`、`blocked` | `registered` 和当前受阻模组数 |
| `targets` | 有候选的不同模组 ID 数量 |
| `evaluated`、`limit`、`truncated` | 实际试算次数、单次上限、是否有组合未试算 |
| `omitted` | 已试算且有恢复效果、因显示数量限制未列出的方案数 |
| `plans` | 按顺序列出的方案，最多 8 条 |

- `changes` 是本方案的完整改动表，可直接传给 `aw.updateImpact` 复核。`steps` 给出 `id`、`before`、`after`、`source`。来源为 `candidate`、`baseline`、`isolate`。后者的 `after=false` 只模拟移除当前冲突或独占竞争的参与方，绝不会停用 AW。
- `restored`、`blocked` 是预计恢复与新增受阻的模组 ID 数组。`removed` 单列模拟移除的模组，它们不计入恢复。`remaining` 是方案生效假设下仍受阻的总数。
- `lost`、`gained` 是前后均就绪的客户端中失去、恢复至少一项可选依赖的 ID 数组。同一客户端可能在两列都出现。
- `status` 为 `recommended`、`alternative`、`isolation` 或 `risk`。先看没有上述损失的版本调整，再看不引入额外受阻或可选损失的隔离试算，最后是可能引入新问题的方案。每类优先减少新增受阻和可选损失，再优先恢复更多受阻模组、减少模拟移除与改动项、恢复更多可选功能。并列时按 ID 与版本文本稳定排序。仅首个无损版本方案标为推荐。若首项是隔离或有风险方案，则没有推荐项。

### 范围与限制

单次调用最多检查 64 个非空组合。未超限时完整枚举。超限时先尝试能覆盖当前版本问题的联合调整和部分大型独占组的隔离，再按改动数量从少到多枚举到上限。`truncated=true` 表示建议只在已比较的方案中排序。可缩小显式候选集合，或用更新预演核对指定方案。

只列至少恢复一个受阻模组或一项可选依赖的方案。空列表可能表示没有候选、现有候选未带来恢复，或当前搜索预算尚未找到。不会将只靠移除受阻方而减少的计数视为恢复。调整依据是当前版本的声明。如果新版本改变了依赖关系，须重新登记并核对。该接口不会处理未登记包、保存游戏或运行第三方回调。建议在用户打开界面或主动刷新时调用，避免每帧执行。

## English

Use `anvilweave ui plans` or Ctrl-P in Repair advice. In Update preview enter version candidates and press Ctrl-P to compare. Press Ctrl-P again to return to the original draft, or Enter to preview the selected combination. Manual removals remain in the original draft. No plan changes the installation, registrations, saved baseline or game state.

Check `aw.REPAIR_PLANS_API == 1` before calling `aw.repairPlans(candidates)`. Use a map of registered IDs to one stable version or a dense array of up to eight versions each. Omit the argument to use available baseline and conflict evidence. The CLI accepts repeated ID/version pairs. The result is a report or `nil, code, id?`. See the example above and the SDK editor definitions.

Each combination is resolved independently against the current declarations. Reports contain up to eight beneficial plans. `truncated` indicates that the 64-trial budget prevented exhaustive comparison. `omitted` counts beneficial evaluated plans outside the displayed list. Only a version-only plan with no new blocks or optional losses can be recommended. Within this group AW favors more restored registrations, fewer edits and then more optional gains. An isolation trial is never recommended. A simulated removal never counts as recovery.

Pass `plan.changes` to `aw.updateImpact` to inspect a complete change set again. Verify actual release availability, changed declarations and gameplay on a separate copy before deciding what to install.
