# 在游戏内查看离线冲突证据 / In-game conflict review

用 PowerShell 7 打开完整 SDK 目录，先对照本机已解压的模组包。未向 AW 登记的模组也可以检查。下面的模组目录和游戏目录请换成本机路径。

```powershell
$mods = @('../mods/river-tools', '../mods/garden-helper')
./PackageReview.ps1 -Path $mods -Summary
$text = ./PackageReview.ps1 -Path $mods -GameReport
$text
```

`-GameReport` 只返回一段文本。确认包列表和游戏目录无误后，再执行下方命令。它会将本次报告写入该安装目录的 `dfhack-config`，覆盖同名旧报告。请保留 `-NoNewline`，文本已经含有行尾换行。

```powershell
$game = 'D:\Games\Dwarf Fortress'
$file = Join-Path $game 'dfhack-config/anvilweave-review.tsv'
$text | Set-Content -LiteralPath $file -Encoding ascii -NoNewline
```

在 DFHack 控制台打开冲突中心，或用命令查看报告。最后一行按模组的 `info.txt` 中的 ID 查询。

```text
anvilweave ui conflicts
anvilweave review
anvilweave review river-tools
```

模组有更新、换了测试世界或报告关联不明时，请复核包 ID 和构建号，重新生成报告。离线目录的顺序不代表游戏加载顺序。两份声明重叠并不能证明它们已同时生效，缺少报告或没有提示也不能证明兼容。报告不执行任何模组代码，不改写模组、存档、回调或快捷键。

## 游戏里能看到哪些线索

| 代码 | 对照内容 | 建议 |
| --- | --- | --- |
| `raw_duplicate` | `OBJECT:TOKEN:ID` 与定义块文本比对结果 `different`、`same` 或 `unknown` | 打开列出的 RAW 文件，检查这些定义是否会在同一世界加载。 |
| `state_callback_collision` | 多个包使用相同的状态回调键 | 请作者核对是否有意替换回调，独立功能应使用独立键。 |
| `keybinding_overlap` | 重叠的按键和焦点，`*` 表示全局 | 在对应界面验证按键行为，再决定是否改绑。 |

其他离线发现请用 [目录对照](PACKAGE-REVIEW.md) 的 `-Summary`、`-Json` 或默认对象查看。报告只携带 UTC 时间、检查范围是否完整、包编号与 ID、数字版本、上述线索及包内位置。分享报告前请核对包 ID、相对文件名和键名。不会附带绝对目录、源代码、命令目标或存档内容。

## AWCR1 文件约定

ASCII、无 BOM、字段用制表符分隔、行尾 LF。首行字段依次为 `AWCR1`、UTC 时间 `yyyyMMddTHHmmssZ`、`partial`（0 或 1）、P 行数、F 行数。先列出全部 P 行，再列出 F 行。

- P 行依次为 `P`、原包编号（1 至 64）、包 ID、数字版本（0 至 2147483647，缺失用 `?`）。ID 只允许 1 至 128 个 `[A-Za-z0-9_.-]` 字符，排除 `.` 与 `..`。省略无效 ID 时保留其余包原编号，涉及被省略包的发现不导出。
- F 行依次为 `F`、代码、主题、上下文、升序去重的包编号列表、证据位置列表。主题和上下文各为 1 至 200 个 `[A-Za-z0-9_./:*+@|-]` 字符。回调上下文为 `-`。两个列表各以逗号分隔。位置写成 `编号:包内路径:行号`，没有可用位置时整列为 `-`。
- 路径只接受 `objects/` 下的 `.txt` 或 `scripts_modactive/`、`scripts_modinstalled/` 下的 `.lua`，区分大小写。最多 200 个 `[A-Za-z0-9_./-]` 字符，禁止空路径段、`.` 和 `..`。行号从 1 到 1048576。
- 最多 64 个包、128 条发现、每条 8 处位置，合计不超过 131072 字节。先保留回调和按键，再按内容不同、未知、相同的顺序列出 RAW。优先保留每条发现的基本信息，空间不足时缩减位置样本。
- `partial=1` 表示原扫描不完整，或导出时有不支持的字段、位置、包、超限截断等情况。请回到离线报告核查，必要时分组重扫，保留需互相对照的包。数值版本缺失本身不触发截断，游戏内仍可能无法确认版本匹配。

**English** — From the SDK in PowerShell 7, review explicit mod directories with `-Summary`. Use `-GameReport` and the save command above to replace the local AWCR1 file only when ready. In DFHack, run `anvilweave ui conflicts` or `anvilweave review`. Re-export after changing packages. Findings are static evidence. Check the selected packages and their in-game behavior before taking action.
