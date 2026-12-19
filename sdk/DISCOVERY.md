# 模组发现与脚本冲突排查 · AW 1.46 / SDK 0.5.1

在标题界面或要塞里运行 `anvilweave ui discovery`。Ctrl-F 搜索，Ctrl-R 按当前清单刷新。选中带一个声明的包后，回车查看 AW 依赖诊断。命令行用 `anvilweave discover` 查看全部，或用 `anvilweave discover relay_inbox` 查看指定 DF 包。界面也接受包 ID。现有 `doctor`、`diagnostics`、`aw.check` 始终按 AW 声明工作。

## 可能重叠的快捷键 · SDK 0.6.22

在 `anvilweave ui discovery`、`anvilweave conflicts [package_id]` 或 `aw.discovery()` 中，AW 可以在未登记的不同模组包之间核对快捷键。仅读取 DFHack 绑定清单，从命令首词匹配已选中的顶层入口，允许带参数，报告不含参数和原始命令行。只要入口被遮蔽、包 ID 有歧义、该组来源未知或前后不一致，就不会把按键归给它。AW 内部转发、别名的实际目标、插件命令的优先级、复杂命令串和脚本中的按键监听不在识别范围内。报告说明按键指向的脚本候选，不能证明是谁注册了按键。

```lua
local r = aw.DISCOVERY_API == 1 and aw.discovery()
if r and r.shortcuts then
    print(r.shortcuts.status, r.shortcuts.matched, r.shortcuts.overlaps)
end
```

- `shortcuts.status` 为 `observed`、`partial` 或 `unavailable`。宿主不支持时不改变原先的包清单可用性。旧核心无该字段。`reason` 可为 `inventory_unavailable`、`inventory_partial`、`bindings_unavailable`、`invalid_binding`、`unsupported_binding` 或 `truncated`。`aw.scriptInfo` 不查询快捷键。
- `matched` 统计本次范围内的直接命令绑定。`overlaps` 按规范化按键和两个不同包的入口对去重，一组各给双方一条 `hotkey_overlap` 警告。按包筛选时保留对端，`analysis.collisions` 仍然仅统计同名入口。扫描最多 4096 条绑定、8192 次同键比较和 256 组重叠。
- `entry`、`scope` 为当前脚本，`peer`、`peer_entry`、`peer_scope` 表示对端。`combo` 为组合键，`focus` 是一处共同适用的界面，空字符串表示全局。界面路径忽略大小写，按完整的 `/` 分段匹配，支持多选 `|`。标题页也可能提前发现要塞内才适用的按键。
- 同键同界面只能证明条件可能重叠。请在目标界面核对两个操作是否可用，必要时通过模组设置或 DFHack 调整其中一个。查询不会触发、改写或移除绑定。需要核对源码时见 [离线事件和按键检查](BINDING-REVIEW.md)。

## 只读冲突分析 · SDK 0.6.21

`anvilweave conflicts` 列出本次检查的发现。`anvilweave conflicts river_tools` 只看一个 DF 包，仍显示同名命令的其他候选。没有发现不等于兼容。`anvilweave ui discovery` 会在打开或刷新时自动对照挂载清单。诊断页遇到未登记 ID 或直接缺失的前置时，用 Inspect（查同名包）进入该 ID 的发现页，Ctrl-G 回到完整清单。AW 名称可能不同于 DF 包 ID。

```lua
local r = aw.DISCOVERY_API == 1 and aw.discovery('river_tools')
if r and r.analysis_api == 1 then
    print(r.analysis.status, r.analysis.collisions, r.analysis.affected)
    for _, p in ipairs(r.packages) do
        for _, f in ipairs(p.findings) do
            print(p.id, f.severity, f.code, f.entry or '-', f.peer or '?')
        end
    end
end
```

保留 `DISCOVERY_API == 1`。旧核心可能没有 `analysis_api`，可照常读取原有清单。新结果只在本次查询内有效，不能据此自动启停、变更模组或决定授权。

- `analysis.status` 的 `observed` 表示有入口可对照。`no_entries` 表示没有可比入口，`not_found` 表示完整清单没有这个精确包 ID，`partial` 和 `unavailable` 表示信息不全或无法查询。先看状态和 `reason`，单靠计数不能判断兼容。
- `analysis.entries` 是筛选后入口数，`warnings` 按警告条数，`affected` 按有警告的包数，`unknown` 按来源待确认的发现条数统计。目录缺失等全局问题另见 `partial`。`analysis.collisions` 每组跨包同名命令只算一次，包括未确定优先级的组。两个包重名可能有两条警告，但只有一组同名命令。
- `collisions[]` 还保留 `cross_package=false` 的包内覆盖。各组 `candidates[]` 给出 `id, name, scope, numeric_version?, selected?`，包括筛选范围外的对端。`resolution` 为 `selected` 才有可归属的 `winner`。`unattributed` 表示解析到了候选之外，`unknown` 表示有查询失败，`inconsistent` 表示解析变化或不唯一。单次解析成功的候选仍保留各自的观测值。`resolution_changed` 时不推断组赢家。
- `entries[].resolved_scope` 指能定位的被选中脚本作用域。Windows 按规范化的文件路径比较入口，DF 包 ID 和 AW 声明 ID 始终区分大小写。`active_numeric_version` 只来自当前世界装载记录。脚本选中只反映查找路径，不表示已执行。

| `packages[].findings[].code` | 依据与处理 |
|---|---|
| `entry_shadows` / `entry_shadowed` | `entry`、`scope` 为当前入口。`peer`、`peer_scope` 给出可证实的对端。优先方的 `count` 是被遮蔽的外包入口数，完整名单看 `collisions`。未知对端不填。核对 DFHack 搜索顺序，建议作者使用独立命令名 |
| `scope_override` | 同包的 installed 与 active 入口发生覆盖，仅提示，不计入跨包冲突 |
| `entry_unresolved` / `resolution_changed` | 来源未知或前后不一致。等待加载完成后刷新 |
| `active_version_mismatch` | 同一 ID 与路径的 `world_build` 和 `disk_build` 不同。核对当前世界和安装版本，不能据此断定存档损坏 |
| `duplicate_id` / `different_origin` | 本次清单内包 ID 重复，或同名 AW 声明无法归入这个包。核对来源，不自动选择副本 |
| `missing_provider` | `peer` 是缺失必需前置的调用方 AW ID，`range` 是要求范围。仅同名 DF 包不能满足依赖，缺席的可选前置不报此项 |
| `declaration_blocked` / `legacy_client` | 前者给出受阻的 AW ID。后者仅表示同名旧客户端存在，不能证明归属 |

`severity` 中 `warning` 提醒核对，`unknown` 表示证据不足，`info` 是中性提示。未登记、纯内容、世界未启用本身均不触发警告。查询没有脚本正文读取、执行或写入。若要比较未经宿主选中的目录、查看硬编码版本判断，使用 [SDK 离线对照](PACKAGE-REVIEW.md)。该工具不判断实际搜索顺序，也不代替游戏内复验。

Use `anvilweave conflicts [package_id]` for a read-only check. Gate on `report.analysis_api == 1`. Review `analysis.status` first, then inspect `packages[].findings` and `collisions[].candidates`. Only a resolved group has a winner. Missing registration alone is neutral. No result proves runtime compatibility. The optional offline scanner compares local packages without loading their scripts.

## 最小接入

在玩家打开诊断页面或点击刷新时查询一次即可。每次查询都要读取依赖库的当前清单并访问本地文件系统。不要逐帧轮询，也不要在尚未结束的加载过程中依据结果改动配置。

```lua
local report = aw.DISCOVERY_API == 1 and aw.discovery('relay_inbox')
local pkg = report and report.available and report.packages[1]
```

省略参数返回全部包。参数是精确匹配的 DF 包 ID，区分大小写，长度 1 至 255 字节，拒绝全空白、路径分隔符、冒号和控制字符。非法参数会抛错。若宿主没有提供清单，返回 available 为 false 的报告。可选使用时先检查能力标记，旧版 AW 不需要改变最低依赖。将发现作为硬需求的新模组可声明 `requires={anvilweave='^1.46.0'}`。

```lua
if report and report.available and not report.partial and pkg then
    for _, entry in ipairs(pkg.entries) do
        if entry.selected == false then
            print(entry.name .. ' is shadowed by ' .. (entry.resolved_by or 'another path'))
        end
    end
end
```

## 快照字段

| 字段 | 含义 |
|---|---|
| available、world、partial、reason | 是否取得清单、是否载入世界、信息是否不全、首项缺失原因 |
| packages | 按 DF ID 排序的独立副本。过滤后为空只能说明本次没有找到匹配项 |
| registered、external、unlinked、no_scripts | 按下表分类的包数量。统计只覆盖本次返回的包 |
| shadowed | 能确认被其他路径遮蔽的入口数。未能解析的入口不计入 |

| packages 中每个包的 state | 证据 |
|---|---|
| registered | 在该包的挂载根目录下发现 AW 声明。允许包内多个声明及不同的 AW ID。声明可处于阻塞状态 |
| unlinked | AW 有同名声明，但无法将其来源归入该包 |
| external | 有已挂载的脚本目录，没有找到可归属的 AW 声明 |
| no_scripts | 没有看到已挂载脚本目录。纯内容包、翻译包和在当前世界未启用的脚本均可能如此 |

- `id` 来自 DF 包。`version` 是可选展示版本，允许与 AW 声明的语义版本不同。`numeric_version` 是可选构建号。active 表示在本世界清单中，mounted 表示 DFHack 已挂载脚本路径。标题页 active 总为 false。进世界仍可能挂载未参与世界生成的安装级脚本。
- `declarations` 列出按来源匹配的 AW 声明，含 id、version、ok。当其中有阻塞项时 blocked 为 true。ok 反映 AW 依赖检查，不能据此判断脚本是否执行或功能是否正常。
- `entries` 列出顶层 Lua 文件。name 不含扩展名，scope 为 installed 或 active。selected 为 true 表示同名查询解析到该文件，false 表示解析到别处，nil 表示无法判断。能在当前清单中定位选中入口时，受遮蔽项的 resolved_by 给出对应包 ID。对单包过滤时同样检查其他包。
- `needed_by` 是缺少同名 AW 必需依赖的声明 ID 列表。other_source 表示同名 AW 声明缺少本包来源证据，legacy 表示同名的未声明 AW 会话客户端已打开。两者均不能证明该客户端属于本包。duplicate 表示宿主所选清单中有多项共享这个 ID。没有遍历被宿主淘汰的历史版本。
- `inventory_unavailable` 表示清单不可用。`active_unavailable`、`paths_unavailable`、`metadata_unavailable`、`entries_unavailable`、`resolution_unavailable`、`invalid_metadata`、`invalid_entry`、`stale_mount` 和 `truncated` 表示信息不完整。partial 针对整个清单。遇到这些情况，避免基于缺失结果做任何判断。

## 兼容与权限

1. 先向作者核实 DF 包 ID、实际入口和公开接口。若双方都使用 AW，检查声明和版本后再通过规定的服务或共享数据协作。
2. 旧模组未登记时，独立兼容模组应以自己的 ID 注册，按原作者提供的公开接口和用户设置协作。找不到可信状态时，让兼容模组自己的增强功能停用。不要代替旧包注册、清理回调或抢占资源。
3. 发现结果仅供排查。脚本来源由运行时提供，无法作为身份认证、权限证明或启用远端交付的依据。同名包不会解锁依赖、配置、共享数据和联网权限。
4. 游戏内查询枚举 DFHack 当前选中的包、已挂载目录中的顶层 Lua 文件以及可用的按键清单。内部模块的注册来源可用于归属，不读取它们的正文。不会查找任意文件夹、完整工坊订阅历史、RAW 冲突或第三方 DLL。游戏和 DFHack 自身的正常加载流程不受此功能影响。每次处理最多 512 个包、2048 条路径、8192 个目录项和 2048 个入口。DFHack 自身枚举耗时随本机文件数量变化。

## English

Use `aw.DISCOVERY_API == 1` before calling `aw.discovery(package_id)` from a user-triggered diagnostic action. The package ID is the exact DF ID. Omit it to inspect the selected inventory. Check available and partial before interpreting missing entries. When present, `report.shortcuts` lists counts for directly matched bindings and possible key overlaps. Check status before interpreting a zero. Confirm both actions in the relevant context. The report distinguishes mounted scripts, active world packages, origin-matched AW declarations, and name collisions. It never executes another mod's entry point. A package listing cannot satisfy a dependency or grant a permission. Leave legacy clients in control of their own behavior.
