# 核对脚本来源与兼容适配 · AW 1.48 / SDK 0.6.3

如果你正在为一个不依赖 AW 的模组提供兼容补丁，用自己的 ID 注册。先从 [模组发现](DISCOVERY.md) 找到 DF 包 ID 与顶层命令名。需要确认具体脚本时再按需读取摘要。

```lua
if aw.SCRIPT_INFO_API ~= 1 then return end
local info, why = aw.scriptInfo('legacy_lamp', 'legacy-lamp')
if info then print(info.version, info.scope, info.sha256) end
```

命令行可用 `anvilweave script-info legacy_lamp legacy-lamp`。核心不会加载被检查的脚本，也不会根据摘要自动授权。它检查 DFHack 当前解析的文件，无法判断进程中是否还缓存了另一个版本。更换文件后重启并重新核验。脚本摘要无法验证作者、依赖模块、别名最终指向的代码或整个安装包。

## 返回值

`aw.scriptInfo(packageId,entry)` 的两个参数均为精确匹配的非空字符串，每个至多 255 字节。入口不含 .lua，只能是已挂载目录枚举出的顶层命令。拒绝路径分隔符、冒号、控制字符、全空白、单独的点和双点。无需开启网络。控制台、标题页或要塞均可检查当前已挂载的脚本。

| 成功字段 | 用法 |
|---|---|
| id、name、scope | DF 包 ID、命令名、installed 或 active。active 挂载只在对应世界可见 |
| version、numeric_version | 可缺失的展示版本与构建号。适配器应拒绝未经验证的组合 |
| world、active | 是否已加载世界、该包是否参与当前世界。安装级命令可独立于世界清单 |
| state、legacy、other_source | 与 discovery 的同名字段一致。不要接管已声明、已有旧客户端或来源不明的目标 |
| sha256、bytes | 实际读取的文件原始字节的 SHA-256 小写十六进制与文件长度。换行符变化也会改变摘要 |

返回表是独立快照，不含本机路径、源码或句柄。失败返回 `nil, code`。

| code | 建议 |
|---|---|
| invalid_request | 修正输入，不能传入目录 |
| inventory_unavailable、incomplete | 当前宿主没有完整清单。等加载完成后重查，不根据半份清单执行操作 |
| missing_package、missing_entry | 核对安装、命令名和世界挂载范围 |
| ambiguous_package、ambiguous_entry | 同一包 ID 或该包同名入口有多个候选，检查重复安装和双重挂载 |
| shadowed、resolution_changed | 该包的入口未选中或解析结果发生改变。用 discover 核对搜索结果 |
| too_large、read_failed | 阅读上限为 65536 字节。不要拿截断数据计算摘要，也不要跳过校验 |

常规 discovery 不会为每个入口打开文件。scriptInfo 每次重查清单，并在读文件前后重新核对解析结果。只在用户操作时调用，不要逐帧调用。校验与之后的操作并非原子步骤。不能把可被同一进程修改的 Lua 环境当作隔离边界。

## 安装与验证独立样例

在 Windows DF 53.17、DFHack 53.17-r1 或 r2 的隔离测试副本中，安装标准 AW 1.48 主包。把 SDK 的 `lab/legacy-lamp`、`lab/legacy-bell`、`lab/legacy-link` 三个目录分别放入 mods，重启。前两个包可单独运行，只有第三个包登记 AW。不会给目标补写依赖声明。

| 玩家操作 | 预期 |
|---|---|
| `legacy-link lamp inspect` | 核对版本、挂载范围及文件摘要，不导入目标 |
| `legacy-link bell status` | 显示 diagnostic only。不会执行 Bell 命令 |
| 在要塞中运行 `legacy-link lamp status` | 显式加载已审核且支持 module 的 Lamp，读取开关与管理状态 |
| `legacy-link lamp enable` | 缺少 confirm，拒绝操作 |
| `legacy-link lamp enable confirm` | 调用公开启用入口并回读。恢复游戏再暂停，用 `legacy-lamp status` 可查看计数 |
| `legacy-link lamp restore confirm` | 恢复本次接手前的开关，放弃控制权。若原来开启，可先用 disable confirm 再验证恢复 |
| `legacy-lamp external` 后再尝试控制 | 报告 other_manager，目标保持原开关。测试结束用 `legacy-lamp release` 解除模拟占用 |

兼容样例只使用公开 AW API 与已核对的 DFHack 接口。`lab/legacy-link` 的 run 是样例内部函数。confirm 是用户操作约定，无法验证调用方身份。此样例不对其他脚本承诺通用启停支持。

用 AW 1.48.1 与 Legacy Link 1.0.1 复测。Lamp 和 Bell 均保持 1.0.0。若成组抢占在另一资源处被否决，适配器保留原开关的恢复记录，已排队的撤回也会失效。调度撤回失败会否决抢占。未核对的宿主构建只能做静态检查。

## 给适配器作者

1. 用经过审阅的目标发布物建立固定清单，核对确切宿主、版本、入口和摘要。不要从未知安装自动学习摘要。不要代替目标注册、补齐依赖、接管其全局函数或改写源文件。
2. 只有目标明确支持模块查询、状态回读、幂等开关和退出清理时才开放控制。普通命令只显示诊断。即使是 reqscript 也可能执行模块初始化代码，不能用它探测未知包。
3. 保留本次会话最初的开关状态。用目标的公开接口判断外部管理者，用 AW 资源声明协调配合的适配器，避免抢占。无法识别不公开状态的第三方工具。同一开关被外部反复切换后恰好回到原值，也无法仅靠布尔值识别。
4. 仅在玩家明确操作后变更。调用前核实仍有控制权，调用后重新读取。unverified 或 target_error 表示效果不能确定，先由玩家核查，禁止自动重复。入口、管理方、状态或会话改变后放弃旧恢复记录。卸载、抢占和自动清理过程不再调用目标。
