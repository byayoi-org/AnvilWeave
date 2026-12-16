# AnvilWeave 1.42.0 跨模组数据共享验证记录

当前为本地候选版 9058，配套 SDK 0.4.21。当时的公开版本为 1.41.0。本轮保留 API 1，新增 `aw.INTEROP_API == 1`，标准版和 Windows 组件版均支持。

## 作者如何接入

[果园和库存看板的完整示例](sdk/COMPATIBILITY.md#interop)使用两个独立的模组。果园公开库存副本和一个配置项。看板把果园声明为可选依赖，在收到不可用通知时移除对应显示。果园加入、退出、重启时，看板都可以继续运行。

| 需求 | 接口 |
|---|---|
| 发布数据或明确开放某项配置 | `shareData`、`shareConfig` |
| 发现可用项，读取独立副本 | `sharedKeys`、`readShared` |
| 订阅当前值和变动，移除监听 | `onShared`、`offShared` |
| 停止共享 | `unshare` |

接口版本独立于模组版本。读取方检查 `ok`，订阅方检查 `available`，避免把合法的 `false` 当作不可用。需要保留旧核心支持时，先检测能力标记，再选择现有的本地逻辑。详见[接口说明](mod/anvilweave/README.md#142-跨模组只读数据与配置订阅)。

## 实测范围

验证平台为 Windows x64，DF 53.17 和 DFHack 53.17-r1、53.17-r2。

| 测试 | 结果 |
|---|---|
| 两版 Lua 运行库 | 各通过 66 组离线测试。包含启动失败和重试、配置回滚和迁移、监听异常、反馈循环、协程跨档恢复 |
| 两条升级路径 | 两套运行库均核对 1.29.0 与 1.41.0 已发布的核心、示例和法语包摘要，并用实际 ZIP 测试升级到 1.42.0 |
| 1.41.0 接口 | 保留 54 个核心函数、226 个原有客户端方法、56 个原有 API 常量和 83 个事件名称。客户端方法共 233 个 |
| 已有配置和示例 | 验证新旧示例和语言包的四种组合。用 1.41.0 的命令生成资源包偏好，升级后检查单项指定、停用状态与优先级 |
| 隔离要塞 | 标准包和 Windows 组件包各在 r1、r2 运行共享、重新登记与清理。标准包另测托管提供方停用和重启，组件包另测资源包界面、冲突和来源切换。四次运行后均核对原模组和设置的摘要 |
| 作者工具 | 11 个当前项目、双模组示例与 LuaLS 补全通过。另测 24 版旧核心的 264 个项目组合，231 个可运行，33 个按最低依赖版本要求被拦截 |

## 复核方法

先用 `tools/test.ps1` 跑离线和 SDK 测试。候选目录及两个基线目录分别放入对应版本的标准核心、示例和法语包 ZIP。在 PowerShell 中执行以下命令，三个变量指向对应的本地目录。

```powershell
./tools/test-candidate.ps1 -UpgradeOnly -OutputDirectory $candidate -BaselineDirectory $v129 -Lua lua
./tools/test-candidate.ps1 -UpgradeOnly -OutputDirectory $candidate -BaselineDirectory $v141 -BaselineVersion 1.41.0 -Lua lua
```

实际游戏检查使用 [fortress-interop.lua](tests/fortress-interop.lua)，按 `start`、`switch`、`clean`、`managed` 分阶段运行。脚本限制在静音、暂停且存档路径受检的 QA 副本。升级路径测试使用真实包和模拟要塞记录，游戏测试没有保存玩家存档。

## 适用边界

共享只在本次要塞会话内有效。作者必须选择公开哪些键，依赖方必须声明直接依赖。入口不需要原生组件。AW 不自动迁移使用私有 DFHack 接口的旧模组，也不提供 Lua 代码沙箱。对未测试平台和未来 DFHack 版本仍需独立验证。
