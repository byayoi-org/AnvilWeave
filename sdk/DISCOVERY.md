# 模组发现与脚本冲突排查 · AW 1.46 / SDK 0.5.1

在标题界面或要塞里运行 `anvilweave ui discovery`。Ctrl-F 搜索，Ctrl-R 按当前清单刷新。选中带一个声明的包后，回车查看 AW 依赖诊断。命令行用 `anvilweave discover` 查看全部，或用 `anvilweave discover relay_inbox` 查看指定 DF 包。界面也接受包 ID。现有 `doctor`、`diagnostics`、`aw.check` 始终按 AW 声明工作。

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
4. 查询仅枚举 DFHack 当前选中的包和已挂载目录中的顶层 Lua 文件。内部模块的注册来源可用于归属，不读取它们的正文。不会查找任意文件夹、完整工坊订阅历史、RAW 冲突或第三方 DLL。游戏和 DFHack 自身的正常加载流程不受此功能影响。每次处理最多 512 个包、2048 条路径、8192 个目录项和 2048 个入口。DFHack 自身枚举耗时随本机文件数量变化。

## English

Use `aw.DISCOVERY_API == 1` before calling `aw.discovery(package_id)` from a user-triggered diagnostic action. The package ID is the exact DF ID. Omit it to inspect the selected inventory. Check available and partial before interpreting missing entries. The report distinguishes mounted scripts, active world packages, origin-matched AW declarations, and name collisions. It never executes another mod's entry point. A package listing cannot satisfy a dependency or grant a permission. Leave legacy clients in control of their own behavior.
