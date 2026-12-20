# 更新前后对照冲突快照 / Compare conflict snapshots

适用于 PowerShell 7.3 及以上。工具只读两份指定的本机 AWCS1 文件。无需启动游戏来对比，脚本不会加载模组、执行快照内容或改动存档。

## 游戏内快速对照

在「兼容检查 → 冲突中心」按 Ctrl-D。第一步选择基准报告，第二步选「当前游戏」或另一份报告。当前游戏会即时采集与导出一致的 AWCS1 内容，不创建新文件。Ctrl-J 仅看新增，Ctrl-F 可搜索 ID、状态或原因代码。Esc 逐级撤销筛选或退回选择。Ctrl-R 可重读第二份报告或重新采集当前游戏。如果第一份文件已更改，请重新选择。

只读列表按 UTC 文件名和同秒编号从新到旧显示游戏根目录中最近 100 份原名导出。仅在可信的本机游戏目录使用。DFHack 并非在所有平台上都能识别目录链接和文件替换。请勿通过链接提供报告。两份历史文件的对照仅供查阅。实时对照中，只有和当前 AW 声明精确对应的记录才可进入诊断或只读预演。两种方式均保持 AWCS1 与下述判定规则。请在同一世界、界面和焦点下复验。

## 采集与对照

1. 更新前打开 `gui/anvilweave` →「兼容检查 → 冲突中心」，按 Ctrl-E 核对本次包数和记录数，确认后保存。也可直接执行 `anvilweave review-export`。两种入口均输出 AWCS1 格式的全部游戏内证据，忽略界面筛选，不合并 SDK 离线样本。游戏根目录会生成 `anvilweave-review-YYYYMMDD-HHMMSS.tsv`。文件名使用 UTC，同秒重名会追加 `-2` 等编号。
2. 更新后，用同一份可丢弃测试存档、相同界面和尽量一致的模组配置，再导出一次。若第一次在标题画面采集，第二次也用标题画面。比较快捷键时，保持相关工具窗口、焦点和绑定环境一致。
3. 在 SDK 目录运行以下命令，按实际文件路径替换示例。前后顺序完全由 `-Before` 和 `-After` 决定。即使两份文件时间相同也可以比较。

```powershell
$pair = @{
    Before = 'D:\Games\Dwarf Fortress\anvilweave-review-20261218-095000.tsv'
    After  = 'D:\Games\Dwarf Fortress\anvilweave-review-20261219-093000.tsv'
}
./Compare-Conflicts.ps1 @pair -Summary
$r = ./Compare-Conflicts.ps1 @pair
$r.packageChanges | Format-List id,status,before,after,reasons
$r.items | Where-Object status -ne persistent | Format-List
```

`-Summary` 返回中文摘要，`-Json` 返回紧凑 JSON，默认返回结构化对象。三个入口使用同一套判定。采集范围涵盖游戏内 AW 声明与当前清单。离线扫描生成的 [AWCR1](CENTER-REPORT.md) 是独立证据，不参与这次对照。

## 解读结果

| `items[].status` | 观察结果 |
| --- | --- |
| `added` | 后一份多出一条可比记录。 |
| `disappeared` | 后一份少了一条可比记录。消失不代表已修复。 |
| `changed` | 同一条记录的分类或建议动作改变了。 |
| `persistent` | 同一条记录的分类和建议动作保持一致。 |
| `uncertain` | 范围或证据不足。结合 `reasons` 和包清单复核。 |

发现按来源、代码、**有序**包 ID、所有者 ID、主题、细节和焦点逐字匹配。ID 区分大小写。入口遮挡方向改变，或者同一快捷键映射到新命令或新焦点，都会产生不同的记录。相同身份出现多次时，先逐条配对完全相同的副本，再按分类与动作顺序配对剩余记录。保留每份副本，无法识别各个副本的真实实例。

- `snapshot_partial`、`scope_changed`、`host_unknown` 表示原清单不完整、标题和世界范围不同，或 AW、DF、DFHack 中有未知版本。这些情况影响整组判定。已知宿主版本不同可以比较。
- `shortcuts_incomplete` 只影响 `hotkey_overlap`。例如更新后无法读取快捷键时，之前的快捷键重叠会归入证据不足，其他可比记录仍可核对。
- `package_added`、`package_removed`、`duplicate_id`、`build_unknown`、`disk_changed`、`active_changed`、`world_changed` 表示相关包在一侧缺失、重复、构建号未知、磁盘构建变化、启用状态变化或世界构建变化。仅关联这些包的发现受影响。未启用时世界构建为空是正常情况。
- `unmapped` 表示未能关联 DF 包，`classification_unknown` 表示分类未知。均保留两侧实际观察。
- `entry_unresolved` 表示另一份快照中，同一包、同一命令和同一作用域的脚本来源未能确认。例如原先 `beta` 的 `mill` 被 `alpha` 遮挡，复查时只知道它仍被遮挡。此时两条记录都列为证据不足。已配对的记录、其他包的同名脚本和不同作用域的入口仍单独判定。

同为 `world` 只说明两次都打开了世界。AWCS1 没有存档身份或内容指纹，无法确认是同一个世界，也无法检测沿用相同构建号的内容变化。新增不说明功能失效。要判断更新影响，需在控制其他变量的测试环境中复验。

## 结构化结果与输入限制

`format` 为 `aw-conflict-compare/1`。`before` 和 `after` 包含 UTC、AW、DF、DFHack 版本、范围、覆盖状态及原始包数和发现数。`counts` 只统计 `items` 的五类判定。每项的 `before` 和 `after` 各为 `{classification, action}` 或空值。`subject`、`detail`、`focus` 保留原文，`?` 表示无值。

`packageChanges` 独立列出包的 `added`、`removed`、`changed` 和 `uncertain`，即使没有冲突记录也会显示。每个 ID 保留两侧的 `{disk, active, world}` 列表。顶层 `partial` 与 `reasons` 汇总限制，`package_incomplete` 和 `finding_incomplete` 分别提示有包或发现尚待核对。

每份输入最多 512 KiB，ASCII 无 BOM，统一使用 LF 或 CRLF 并以换行结束。头部、P 包行、F 发现行分别有 10、5、10 个非空字段，以制表符分隔。最多 1024 个包、384 条发现，每个 ID 列表最多 64 项。遇到不兼容格式、错误计数、无效日期、损坏字段、未列明的包引用、网络路径或链接会停止。请直接使用导出的原文件，避免电子表格自动改写日期、分隔符或构建号。

**English** — Run `anvilweave review-export` before and after a change in the same test context. Supply both AWCS1 files to `Compare-Conflicts.ps1` as shown above. Order follows arguments, not timestamps. Compare `items` and `packageChanges` separately. A missing observation does not establish a fix, and neither snapshot establishes the cause of a change.
