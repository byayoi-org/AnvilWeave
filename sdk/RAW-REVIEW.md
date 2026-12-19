# RAW 定义对照 / RAW definition review

用 SDK 的 `PackageReview.ps1` 对照一个或多个模组目录。无需注册 AW、打开存档或启动游戏。工具只读取文件，不执行模组脚本，也不应用 RAW 补丁。

```powershell
$r = ./PackageReview.ps1 -Path @('../mods/one', '../mods/two')
$r.packages | Format-Table ref,id,rawFiles,rawDefinitions,partial
$r.findings | Where-Object code -eq 'raw_duplicate' | ForEach-Object {
    $_.evidence | Format-List object,token,id,content,count
    $_.evidence.definitions | Format-Table package,path,line,sha256
}
```

`-Json` 可供工具读取。`package` 对应本次报告中的 `packages[].ref`，`path` 相对模组根目录，`line` 从 1 开始。`rawFiles` 统计找到的顶层 `objects/*.txt` 文件，含因限制而跳过的文件。`rawDefinitions` 统计成功识别的定义。子目录、图形文件与脚本生成的定义不在本检查范围内。

## 如何复核

`raw_duplicate` 表示同一个或多个包里出现重复的 `OBJECT 类别 + 定义标记 + ID` 组合。按大小写精确对照。先确认这些包是否在同一个世界启用，再到报告所指的行核对内容和作者说明。目录顺序不表示加载顺序，报告无法判断哪个定义生效，也不建议据此自动删包或改档。即使没有重复，`compatibility` 仍为 `unknown`。

| `evidence.content` | 等级 | 含义 |
| --- | --- | --- |
| `different` | `review` | 同一组合至少有两种不同文本，建议先检查这里。 |
| `same` | `info` | 定义块文本一致，可能来自共用副本。 |
| `unknown` | `unknown` | 至少一个定义块没有可靠摘要，请比对原文件。 |

`sha256` 按定义块计算。从定义的左方括号开始，止于同类别下一个已识别的定义或编辑标记、新的 `OBJECT` 或文件末尾。将 CRLF 和 CR 统一为 LF，去除块尾的空格、制表符和换行，然后对 UTF-8 文本取摘要。块内缩进、说明文字等差异也会影响结果。摘要相同仅说明规范化后的文本相同，无法证明出处或运行效果。含替换字符 U+FFFD 的块无摘要。

## 识别边界

只检查行首或紧接前一个 `]` 的方括号标记，允许前导空格与制表符。按当前 `[OBJECT:类别]` 选择对应定义标记。比如 `[CREATURE:DWARF]` 在 `OBJECT:CREATURE` 下可定义生物，在 `OBJECT:ENTITY` 下引用生物。`ITEM_TOOL` 与 `ITEM_WEAPON` 各自计数。`SELECT_`、`CUT_`、`PLUS_` 编辑标记及 `COPY_TAGS_FROM` 等引用不产生定义。本检查不判断多份补丁如何交互。

| OBJECT | 识别的定义标记 |
| --- | --- |
| BODY | BODY、BODYGLOSS（名称后另有四个词形字段） |
| BUILDING | BUILDING_WORKSHOP、BUILDING_FURNACE |
| DESCRIPTOR_COLOR / DESCRIPTOR_PATTERN / DESCRIPTOR_SHAPE | 分别为 COLOR、COLOR_PATTERN、SHAPE |
| LANGUAGE | TRANSLATION、SYMBOL、WORD |
| ITEM | 以 `ITEM_` 开头，后接 AMMO、ARMOR、FOOD、GLOVES、HELM、INSTRUMENT、PANTS、SHIELD、SHOES、SIEGEAMMO、TOOL、TOY、TRAPCOMP 或 WEAPON |
| BODY_DETAIL_PLAN、CREATURE、CREATURE_VARIATION、ENTITY、INORGANIC、INTERACTION、MATERIAL_TEMPLATE、MUSIC、PLANT、REACTION、SOUND、TEXT_SET、TISSUE_TEMPLATE | 同名标记 |

## 覆盖不足

- `raw_unknown` 提示缺少可识别的类别、存在异常定义、ID 超过 255 个 UTF-8 字节或扫描超时等情况。这里只识别上述常见标记，不校验完整 RAW 语法。
- `raw_encoding` 表示文件无法按 UTF-8 可靠解码，只尝试识别 ASCII 标记。
- `raw_limit` 表示触及资源上限。RAW 单文件最多 1 MiB，合计最多 16 MiB，一次扫描最多处理 65,536 个候选标记。最多列出 512 组重复，每组最多显示 64 处位置。`count` 为已识别的该组总数。
- 以上情况会将 `partial` 置为 `true`。请检查跳过的文件，或缩小目录组合重试。分组复查时要把疑似重复的模组放在同一组。

**English** — Run `PackageReview.ps1` on explicit mod directories. `raw_duplicate` identifies repeated, case-sensitive object/type/ID tuples, including duplicates within a single package. Check the package references, relative paths and one-based lines. `same` and `different` compare normalized definition text, not game behavior. Review `unknown` and `partial` against the original files. No load order, winning definition or runtime compatibility is inferred.
