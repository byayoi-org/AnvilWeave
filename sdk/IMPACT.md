# 更新前检查模组依赖

[English](#english) · [SDK 首页](README.md) · [宿主升级诊断](UPDATE.md)

| 现在有什么 | 工具 | 能回答的问题 |
| --- | --- | --- |
| 要改的版本号或打算移除的模组 | DFHack 的 `anvilweave impact`、Lua 的 `aw.updateImpact` | 按当前登记的要求，哪些模组会受阻，哪些可选功能会变化 |
| 已审阅的新旧两套客户端 ZIP | SDK 的 `Compare-Updates.ps1` | 新包是否改了实际声明，连带影响哪些原包 |
| 客户端包不变，准备升级 DF、DFHack 或 AW | `diagnose-update.ps1` | 只改宿主或核心后，旧包是否仍能通过模拟测试 |

## 在游戏中预演

在管理中心打开「兼容检查 → 更新预演」，或运行 `anvilweave ui impact [模组 ID]`。从「已登记模组」按 Ctrl-P 可直接预演选中的模组。按 Enter 或双击输入目标版本，Ctrl-X 模拟移除，Ctrl-D 撤销选中项，Ctrl-J 清空全部。可以连续调整多个模组。星号标明计划项，选中受影响模组即可查看依赖链。Ctrl-R 重新核对。切页或回首页时，草稿保存在本次窗口内，返回预演会按当前登记重新核对。Ctrl-J 清空草稿，关闭窗口或切换存档时自动丢弃，不会写入存档。

可在标题界面或暂停的要塞中使用。先用 Ctrl-F 查找模组，预演成功后会取消筛选，显示全部下游。顶部的「新增受阻」只统计原先可以启用、变更后无法启用的模组。「可选降级」按仍可启用但失去可选依赖的模组计数。同一模组仅计一次。版本号相同会撤销该项，输入无效会保留上一次有效结果。AW 核心可试算版本，不能模拟移除。

标准预览版 1.54.11 增加了 `aw.show('impact', id)` 页面。较早的 `IMPACT_API == 1` 只说明支持计算，不能据此判定界面可用。面向旧核心的模组可继续直接使用下方计算接口。

在标题或要塞界面打开 DFHack。先用 `anvilweave doctor` 查 AW 登记 ID。以下示例使用假设已经登记的模组。

```text
anvilweave impact orchard 3.0.0
anvilweave impact orchard remove
anvilweave impact orchard 3.0.0 legacy_panel remove
```

所有改动同时计算。若 `fruit_press` 要求 `orchard ^2.0.0`，而 `juice_shop` 需要 `fruit_press`，第一条会给出 `juice_shop -> fruit_press -> orchard`。先看 `fruit_press` 是否有接受新版本的发行包。链上的 `juice_shop` 可能只需恢复前置即可运行，无需先改自己的代码。

| action | 含义 |
| --- | --- |
| `blocked` | 原先就绪，预演后受阻。先核对根因和实际要求 |
| `still_blocked` | 原本已受阻。对比前后错误，可能还有新的原因 |
| `restored` | 旧阻断已解除，仍需验证实际功能 |
| `optional` | 仍能登记，有可选依赖丢失或恢复。查看各项依赖变化 |
| `removed` | 计划移除。命令只预演，不删除文件 |
| `review` | 模组自身版本变化，需核对新版本实际声明 |
| `compatible` | 关联的提供方发生变化，当前必需的版本约束仍满足。先保留原包做功能测试 |
| `unaffected` | 当前依赖图没有指向变动项的有效路径，或本次输入未改变版本 |

每个 ID 只有一个主判断，按移除、受阻、恢复、可选变化、自身改版、关联但可用、无已知影响的顺序确定。预演仅比较登记、宿主约束、依赖、冲突和排他资源。它不修改运行中的登记、服务、存档或模组目录。不会读取替换包、扫描未登记脚本或推断新的宿主支持策略。可另用 `anvilweave discover` 和 `anvilweave review` 排查脚本来源与按键等问题。

## 公共接口

```lua
local aw = reqscript('anvilweave')
if aw.IMPACT_API ~= 1 then return nil, 'unsupported' end
local plan, code, id = aw.updateImpact({orchard='3.0.0', legacy_panel=false})
if not plan then return nil, code, id end
for _, row in ipairs(plan.mods) do
    if row.action == 'blocked' then
        print(table.concat(row.chain, ' -> '), row.root and row.root.code)
    end
end
return plan.counts
```

使用无元表的非空映射。键为精确登记 ID，值为稳定版 `X.Y.Z` 或 `false`。同一 ID 在命令中不可重复。错误返回 `nil, code, id?`，整批作废。`invalid_request` 为输入结构或 ID 格式问题，`invalid_version` 为无效版本，`unknown_mod` 为未登记，`ambiguous_mod` 为多个来源，`invalid_declaration` 为无效或已报告不可用的声明，`core_required` 表示无法模拟移除 AW 本身。

报告 `scope='registered'`，`changes` 按 ID 列出 `before`、`after` 版本，移除时后者为 `false`。`counts` 按主判断统计，`mods` 按 ID 返回独立快照，包含核心。每行有 `before/after` 状态、`previous/proposed` 版本、`action` 和一条代表性 `chain`。受阻或恢复时 `root` 给出根因，全部直接阻断见 `previous_errors/errors`。`dependencies` 只列保留模组中有变化的依赖边，包括 `target`、`range`、`optional`、`before/after` 状态和已知的 `previous/proposed` 版本。可选项同时获得和丢失时，主原因优先显示丢失。多条路径可能指向同一个提供方，请按 ID 查阅其他行。按需调用，避免逐帧遍历整张图。

## 拿到候选包后

**先审阅全部输入再传 `-Trusted`。** 工具会用当前用户权限执行核心和客户端的注册代码。临时目录用于分开两组运行，无法隔离不可信代码。只对未知包做只读检查时使用 `PackageReview.ps1`。

在解压后的 SDK 目录中运行下例。核心目录应包含 `scripts_modinstalled/anvilweave.lua`，另需 Lua 5.3 和 PowerShell 7.3 以上。示例移除了可选提供者。

```powershell
./aw.ps1 pack orchard -Root ./examples
./aw.ps1 pack stock_board -Root ./examples
$provider = './examples/orchard-2.0.0.zip'
$client = './examples/stock-board-1.0.0.zip'
$options = @{
    CoreDirectory = '../anvilweave'
    Before = @($provider, $client)
    After = @($client)
    Lua = 'lua'
    DFHackVersion = '53.18-r1'
}
$report = ./Compare-Updates.ps1 @options -Trusted
$report.mods | Format-Table id,action,packageChanged,contractChanged
$report.mods | Where-Object id -eq stock_board | ConvertTo-Json -Depth 8
```

两边各列 1 至 24 个符合 SDK 检查规则的完整客户端包。需要保留的包两边都列，按包内 ID 对齐，文件名不参与配对。使用同一个核心与模拟宿主，多包时分别正反序登记。可改用 `-Runner` 和 `-LuaDll` 代替 `-Lua`。`-Summary` 输出便于阅读的文本。只执行登记阶段，未加载要塞或执行升级探针。

返回 `aw-package-impact/1`，`scope='simulated'`。`blocked` 表示候选集合含受阻项，包括原先的问题。`review` 表示有变动需复验，`unchanged` 仅表示没有检测到变化。校验失败、顺序不一致、宿主未验证、入口重名或脚本执行失败会返回 `unverified`。检查 `reason`，重名时查看 `collision`。仅在本机排障时使用 `-Verbose`，避免转发含有本地路径和脚本消息的输出。

每个 `mods` 项含匹配后的 `before/after` 证据。`packageChanged` 使用 ZIP 的 SHA-256，重新压缩也可能产生变化。`contractChanged` 仅比较两侧都存在的模组的依赖、冲突、排他、宿主、功能及插件检查声明，不覆盖任意业务代码或数据迁移。`links` 可核对要求和实际提供的版本。新增且已就绪的包为 `added`，新增但受阻的包为 `blocked`。登记结果不能证明原生插件、资源、存档和玩法可用。准备更新前再用 `test-clients.ps1`、存档探针和独立游戏副本复验。

## English

Open **Compatibility → Update preview**, run `anvilweave ui impact [mod_id]`, or press Ctrl-P on a registered mod. Press Enter or double-click to try a version, Ctrl-X to simulate removal, Ctrl-D to undo that entry, or Ctrl-J to clear the plan. Combine edits and select a dependent to inspect its chain. Ctrl-R rechecks the plan. The draft survives page changes and Home within this window. Returning rechecks current declarations. Ctrl-J, closing the window or switching saves clears it. The preview uses current declarations only. The API flag identifies the calculation method, not the availability of this page.

Run `anvilweave impact orchard 3.0.0` or `anvilweave impact orchard remove` to preview a version change or removal without installing anything. Use AW registration IDs. Repeat pairs to model a single combined update. In Lua, check `aw.IMPACT_API == 1` before calling `aw.updateImpact({orchard='3.0.0'})`. Values of `false` model removals. The current host and declarations stay fixed.

For actual replacement packages, compare both complete sets with `Compare-Updates.ps1`. Review the code before passing `-Trusted`. This executes client registration code with your permissions. Each group is simulated on the same core and host. Check `verdict`, `mods[].chain`, package digests and both dependency lists. Existing blocks and newly blocked clients are distinguished. Neither tool proves in-game compatibility or save migration. Use a disposable test installation for final verification.
