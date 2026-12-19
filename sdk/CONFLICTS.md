# 冲突中心 / Conflict center

在 DFHack 控制台输入 `anvilweave ui conflicts`，或从 AW 首页打开「兼容检查 → 冲突中心」。标题界面和要塞内都可以查看，已登记和未登记的包都可能出现。普通玩家无需安装 SDK。

- `Ctrl-J` 依次查看全部、游戏内、离线。`Ctrl-F` 搜索当前列表，`Ctrl-R` 更新证据，`Ctrl-G` 取消包筛选。
- 游戏内条目可按 Enter 进入依赖诊断或包详情。离线证据只展示样本和行号。先看来源和适用范围，再核实功能是否受影响。
- `anvilweave review` 输出全部，`anvilweave review river-tools` 只看涉及该 DF 包 ID 的发现。旧命令 `anvilweave conflicts` 仍然只查游戏内包分析。
- 列表末尾的范围说明不计入发现数。若显示资料不完整或零条，请检查扫描范围、当前世界和快捷键可见性。零条不能保证兼容。

## 如何判断一条提示

在详情中先看来源，再看判断和建议。`Ctrl-F` 可检索包 ID、判断代码或建议代码，例如 `check_script_order`。在已加载世界中，同包提供安装目录和世界专用的两个入口是常见用法。两个包中的同名脚本则需要核对实际解析到了哪个包。

| `classification` | 含义和下一步 |
| --- | --- |
| `blocked` | AW 确实阻止了这项登记。按建议检查前置是否已登记、版本范围、依赖环或排他声明。 |
| `observed` | 已从当前清单确认具体事实，如某命令由另一包解析，或已启用的构建号与磁盘不同。查看脚本来源，确认受影响功能。 |
| `potential` | 一处可能的冲突或可选功能差异。按键重叠先在相应界面分别测试，确有影响再改绑。 |
| `informational` | 同包两个作用域的入口有明确选择，或同名 RAW 文本一致。先确认作者是否有意共用。 |
| `unknown` | 证据不足。如包身份不唯一、没有明确解析目标、报告版本不符。先补齐清单或重新扫描。 |

`classification` 描述单条证据。只读库存无法判断作者意图，也无法证明某个玩法已经失效。`action` 是稳定的建议代码，`advice` 是简短英文提示，界面另有简体和繁体中文。两者都仅供显示，不可交给命令执行器。旧的 `severity` 与 `counts` 保留原含义，`assessments` 按上述五类统计。1.54.8 不含这些新增字段。`scope_override` 对同包覆盖新增一条低优先级记录，保留原本的 `info` 严重度。

需要比较两次观测时，在更新前后各运行一次 `anvilweave review-export`。详见 [使用 SDK 对比更新前后的记录](COMPARE-CONFLICTS.md)。导出仅包含当前 AW 和游戏内来源，不导入离线样本。普通查询不会写文件。

## 第三方接入

```lua
local aw = reqscript('anvilweave')
if aw.CONFLICTS_API == 1 and type(aw.conflicts) == 'function' then
    local report = aw.conflicts('river-tools') -- 可省略 ID
    for _, issue in ipairs(report.issues) do
        print(issue.source, issue.classification or issue.severity, issue.code, issue.advice or '')
    end
end
```

只在玩家主动查询时调用。每次获取一份新的清单和可选文件，避免逐帧轮询。接口不登记模组、不执行目标脚本、不调整加载顺序或按键。请继续用 `aw.check` 检验 AW 前置声明，不要用诊断结果控制模组启用。旧版核心未提供此能力时可隐藏该入口。

| 字段 | 含义 |
| --- | --- |
| `scope` | 可选的 DF 包 ID，精确匹配，不能传路径。与 AW ID 的对应关系来自登记来源。跨包发现对双方都可见。 |
| `issues` | 按阻断、警告、未知、提示排列。每项有 `source`、`severity`、`code`、`packages`。无法归属时包列表可以为空。 |
| `counts` | 按来源 `aw/live/offline` 和严重度 `blocked/warning/unknown/info` 分别统计本次返回条目。一个问题可能同时有静态与运行时线索。 |
| `inventory` | 当前包总数 `packages`、符合范围的数量 `related`、是否已加载世界 `world`、清单 `available/partial/reason`、快捷键观测状态 `shortcuts`。`registered` 在顶层，表示全部 AW 登记数。 |
| `offline` | `status` 为 `absent/loaded/invalid/unavailable`。含可选 `reason/utc`、样本 `partial`、包数 `packages/related`、样本原始发现数 `findings`。 |
| `partial/truncated` | 前者表示清单、按键或报告有缺口，缺少可选报告本身不会置位。后者表示本次返回达到上限且有省略。可按包查询缩小范围。 |

- `aw` 显示前置缺失、版本、排他资源等声明问题，`owners` 为受影响的 AW ID。最多 128 条。
- `live` 来自当前包清单与快捷键。包含同名脚本被遮蔽、构建不符等。检查 `entry/peer_entry/context` 等可选字段。最多 256 条。
- `offline` 来自 [SDK 导出说明与 AWCR1 格式](CENTER-REPORT.md)。限 128 条。`raw_duplicate`、`state_callback_collision`、`keybinding_overlap` 分别提示 RAW、回调键和静态按键重叠。`locations` 是包编号 `ref`、包内 `path` 和 `line`，用编号对应 `builds` 中的 `id/sample/current/world/match`。不要将文件名或标识符传给命令执行接口。

`match` 取涉及包中最不确定的结果，优先级从高到低为 `mismatch`、`ambiguous`、`missing`、`unknown`、`matched`。缺少唯一版本证据时严重度为 `unknown`。版本相符仅指包元数据，无法证明内容未变或双方同时生效。请看 UTC 时间，更新模组或切换存档后重新导出。不会按时间自动判定样本有效。删除可选文件后刷新即可只保留游戏内证据。

## English quick start

On 1.54.9 and later, check `issue.classification` and `issue.action` when present. The five classes distinguish an AW block, an observed fact, a possible conflict, a reference note and insufficient evidence. Only a confirmed AW block is classified as `blocked`. A selected command does not establish gameplay impact. Use `report.assessments` for totals and keep `severity` as a fallback on older cores.

To compare two observations, run `anvilweave review-export` at the same stage before and after updating. [Compare-Conflicts.ps1](COMPARE-CONFLICTS.md) compares explicit snapshots offline. A disappearing record does not prove recovery.

Open `anvilweave ui conflicts` or run `anvilweave review [package_id]`. Ctrl-J cycles through all, in-game and offline evidence. Ctrl-F searches, Ctrl-R refreshes and Ctrl-G removes the package filter. Enter follows attributed in-game findings only. The legacy `conflicts` command never imports an offline report.

Use the guarded Lua example above on demand. The optional exact ID belongs to the DF package. AW registrations are attributed by source. Each snapshot returns fresh `issues` with per-source and per-severity `counts`. Inspect `inventory`, `offline.status`, `partial` and `truncated` before interpreting results. A missing optional sample is normal. A malformed or unreadable file contributes no findings. Static evidence may be stale even if the build numbers match. Verify actual behavior in the target world and use the normal AW dependency API for runtime decisions.
