# Lua 回调与快捷键检查 · Lua binding review

在解包后的 SDK 根目录运行 [PackageReview.ps1](PACKAGE-REVIEW.md)，传入含 `info.txt` 的本地模组目录。模组无需注册 AW。检查只读取 `scripts_modinstalled` 和 `scripts_modactive` 下的 Lua 源码，不加载脚本，也不会更改快捷键。

```powershell
./PackageReview.ps1 -Path @('./mods/alpha','./mods/bravo') -Summary
./PackageReview.ps1 -Path @('./mods/alpha','./mods/bravo') -Json
```

## 如何复核

- `state_callback_collision` 表示多个包写入 `dfhack.onStateChange` 的同一回调键，键名区分大小写。按键名分组。若两处都运行，后写入的回调可能覆盖前一个。可为各模组采用独有的键名。在不同键下监听同一个事件不会触发这项提示。
- `keybinding_overlap` 表示两个包的快捷键相同且焦点有交集。按写入点两两报告。`add` 可按优先级共存，`set` 可能替换已有绑定。请在游戏内核对两个命令及其生效顺序，必要时改键或缩小焦点范围。
- `packages[].bindings` 是识别到的写入次数。`evidence.key` 为回调键或规范化后的组合键。`evidence.sites[]` 给出包序号 `package`、包内相对路径 `file`、从 1 开始的 `dfhack` 所在行 `line`、写入方式 `action` 及原声明的 `focus`。回调的焦点为 `null`。快捷键的空字符串代表全局。`evidence.focus` 给出一个共同焦点，两个全局绑定相交时为 `*`。报告不收录目标命令全文。
- `binding_unknown` 表示识别到无法判断的写法或源码问题。`binding_limit` 表示达到扫描上限。两者均令报告标记 `partial=true`。遇到这些结果请按相对路径人工复核，或拆分待查的包。

## 识别范围

以下示例展示可识别的声明形式。

```lua
dfhack.onStateChange['example.state'] = on_change
dfhack.onStateChange.example = function(sc) end
function dfhack.onStateChange.another(sc) end

dfhack.run_command('keybinding add Ctrl-G@dwarfmode/Default|dungeonmode/Default gui/sitemap')
dfhack.run_command_silent('keybinding', 'set', 'Ctrl-G@dwarfmode', 'example')
dfhack.run_command{'keybinding', 'add', 'Alt-H', 'example'}
dfhack.hotkey.addKeybind('Mouse4@dwarfmode/ViewSheets', 'example')
```

组合键和焦点按大小写不敏感比较。修饰键按 `Ctrl-Alt-Super-Shift` 排列。焦点按完整路径段匹配，`dwarfmode` 包含 `dwarfmode/Default`，`Default` 与 `Defaults` 互不包含。`|` 表示可选焦点。键名覆盖字母、数字、F1 至 F24、Mouse4 至 Mouse15、反引号及常见编辑和导航键。

忽略注释、字符串里的示例、读取、比较、`nil` 删除及 `keybinding clear`。仅接受无转义的短字符串字面量和上述直接写入形式。变量拼接、别名、函数返回值、长字符串参数、初始化文件和运行时生成的注册可能漏检。不会推断作用域、分支可达性、实际加载顺序或存档是否启用该包。即便 `partial=false` 也不能据此保证实际运行兼容。

每个文件最多检查 256 个候选引用。一次扫描最多记录 1024 次写入，单类同键最多 32 次。回调键限 128 个 ASCII 字母、数字、下划线、点、斜杠或连字符。组合键声明最长 256 个字符，最多 8 个焦点。每次调用最多分析 12 个字符串参数。文件大小、总读取量和报告上限沿用 PackageReview。

## English

Run either command above from the extracted SDK with local package directories. `state_callback_collision` groups writes to the same case-sensitive callback key across packages. `keybinding_overlap` pairs identical shortcuts with overlapping focus paths. Check `evidence.sites` for the source files and lines. Inspect both targets in game before rebinding. Dynamic registrations and load order may escape static review. A `partial` result requires manual review.
