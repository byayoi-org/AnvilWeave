# 离线对照多个模组目录

`PackageReview.ps1` 适用于已经解压的本地 DF 模组，包括尚未登记 AW 的包。在完整 SDK 目录内使用 PowerShell 7。请保留同目录下的 `RawReview.ps1` 和 `BindingReview.ps1`。扫描不会启动游戏、加载目标脚本、导入原生库、修改模组、登记客户端或代替玩家选择版本。

## 先找潜在冲突

如需在游戏内复核，单独使用 `-GameReport` 导出 [精简报告](CENTER-REPORT.md)。它与 `-Json`、`-Summary` 互斥，需保留同目录的 `CenterReport.ps1`。

在 SDK 目录运行，每个参数直接指向包含 `info.txt` 的包根目录。不要输入 Steam 库、整个安装目录或压缩包。

```powershell
$mods = @('../mods/river-tools','../mods/garden-helper')
./PackageReview.ps1 -Path $mods -Summary
$r = ./PackageReview.ps1 -Path $mods
$r.packages | Format-Table ref,folder,id,displayedVersion,numericVersion,partial
$r.findings | Format-List code,packages,evidence,advice
```

`-Summary` 返回一段中文文本，按「需核对」「待确认」「参考」排列，每项对应 `level=review|unknown|info`。例如若两个模组使用相同的 `dfhack.onStateChange` 回调键，摘要会标明各自的包编号、脚本和行号。请把行号提供给作者，避免直接禁用模组。默认调用返回结构化对象，`-Summary` 和 `-Json` 二选一。

`packages[].ref` 按输入参数从 1 编号，仅用于在这份报告中定位目录。`findings[].packages` 引用这些编号。把两个目录交换顺序只会改变引用次序，不表示哪个包生效。程序化调用也可用 `./PackageReview.ps1 -Path $mods -Json` 获取一份 JSON 文本。运行前请确保这些本地文件在扫描期间保持不变，分享报告前检查目录名、版本和相对路径。

|发现代码|证据与处理|
|---|---|
|`raw_duplicate`|同类同名 RAW 定义。区分文本一致、不同和证据不足。详见 [RAW 定义对照](RAW-REVIEW.md)。|
|`state_callback_collision`|不同包写入同一个状态回调键。正常订阅同一事件但键不同不报警。详见[事件与快捷键](BINDING-REVIEW.md)。|
|`keybinding_overlap`|不同包中的显式快捷键注册有相同按键和相交的界面条件。用 `anvilweave conflicts` 核对实际脚本候选。|
|`raw_unknown`、`raw_limit`、`raw_encoding`、`binding_unknown`、`binding_limit`|范围、编码或信息不足。核对原文件。|
|`duplicate_id`|不同目录具有相同 DF 包 ID。区分大小写。可能有历史副本，先检查游戏实际选中的版本。|
|`multiple_versions`|同一 ID 至少有两个不同的已知构建号或展示版本。不会推断最新版或建议直接删除。|
|`entry_collision`|两个或更多候选入口完全同名。包括同一包在两个脚本根目录同时提供同名入口。用游戏里的 `anvilweave discover` 核实挂载与选中情况。|
|`entry_case_collision`|存在大小写不同的拼法。请核实平台路径解析。|
|`host_version_check`|Lua 文本中直接用 `==` 或 `~=` 比较 `dfhack.getDFVersion()` 或 `dfhack.getDFHackVersion()` 和固定版本字符串。会提示脚本、行号、比较符和字面值。作者可能已提供备用路径，不要据此移除版本限制。|
|`native_file`|找到 .dll、.so 或 .dylib 文件名。请单独检查适用的宿主及安装方式。|
|`metadata_unknown`、`invalid_entry`|字段或入口名缺失、歧义或不符合识别条件。人工核对原文件。|
|`source_unknown`、`source_limit`|部分内容无法按 UTF-8 检查或超出预算。大脚本仍可参与名称比较，无法计算的摘要为空。|

`format` 为 `aw-package-review/1`，`scope` 为 `offline_static`。`compatibility` 固定为 `unknown`。`partial=true` 代表本轮识别到缺失或读取范围不完整。即使没有报告任何问题，也不能据此认定兼容。`entries[].selected` 始终为空。入口的 `sha256` 对应文件原始字节，可用 [script-info](SCRIPT-INFO.md) 与当前游戏内解析到的入口比较。文件相同也不能证明脚本已执行。

## 边界

- 按行读取根目录 `info.txt` 中的 `[ID:…]`、`[NUMERIC_VERSION:…]` 和 `[DISPLAYED_VERSION:…]`。另外检查顶层 `objects/*.txt` 中可识别的 RAW 定义。依赖图和动态加载需要单独核实。`scripts_modinstalled` 与 `scripts_modactive` 仅以顶层 .lua 文件作为候选入口。检查固定版本比较时也读取这两个目录的下层 .lua 文件。
- 只提示直接比较，忽略注释、普通文本及单独的版本号。别名、拼接、动态代码、作用域遮蔽、复杂表达式或语法错误需人工检查。进一步查看 Lua 的宿主访问可对单包使用 `./aw.ps1 audit ../mods/river-tools`。在游戏中检查实际来源请见[发现指南](DISCOVERY.md)。
- 每次最多 64 个明确目录。跳过 .git 和 .anvilweave。最多遍历 16 层、合计 16,384 个目录项、输出 2,048 条发现。Lua 和 info.txt 各文件最多 65,536 字节，合计最多 8 MiB。RAW 独立预算为每文件 1 MiB、合计 16 MiB。遇到非 UTF-8 的 RAW 时，只对照可识别的 ASCII 标记并标明部分检查。遇到链接、重复输入路径、目录访问错误或超出目录与发现数量限制时终止，不返回可误用的半份报告。请用独立普通副本缩小范围重试。扫描器不提供对并发文件替换的隔离。

## English

Run the PowerShell example above with one or more explicit local mod roots. `-Json` returns structured JSON. Run from the complete SDK in PowerShell 7. Use `-Summary` for a Chinese overview. The command compares supported RAW definitions, literal state callback assignments and hotkey registrations, reads metadata, checks candidate entry names and direct host version comparisons, and reports native filenames. IDs are case-sensitive. Numbers in `findings[].packages` refer to `packages[].ref`, never to load priority. Check `partial` and inspect the evidence before acting. Static review cannot determine registration, selection, actual execution or compatibility. Confirm the chosen entry with `anvilweave discover` and `anvilweave script-info` in the target installation.
