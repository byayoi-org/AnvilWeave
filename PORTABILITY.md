# 用同一份作者原包跟踪 AW 和宿主更新

作者可直接在解压后的 SDK 0.6.17 中运行 `test-portability.ps1`，参见[独立升级测试](sdk/UPGRADE.md)。源码树保留兼容入口 `tools/test-portability.ps1`。它借用 [SDK 原包联测](sdk/CLIENT-TEST.md) 检查一组模组的注册、依赖、加载与卸载。Windows 上可以在不启动游戏、不联网的情况下复查两个版本。**报告只证明指定文件在模拟条件下的结果。**

## 1. 留存作者交付物

在源码根目录打开 PowerShell（本轮用 PowerShell 7 验证）。准备由作者使用 SDK 打包的原始 ZIP、可选的验收探针和保存证据的目录。保留作者发出的 ZIP 字节，不解包重打。示例使用仓库自带的 Orchard 和 Stock Board。

```powershell
$folder = New-Item -ItemType Directory -Path ("./dist/acceptance-" + [guid]::NewGuid().ToString('N'))
$inputs = @{
    Package = @('./tests/fixtures/clients/orchard-2.0.0.zip', './tests/fixtures/clients/stock-board-1.0.0.zip')
    LockFile = Join-Path $folder.FullName 'clients.lock.json'
}
# 有探针时，在生成锁文件前增加 $inputs.Probe = './reviewed-probe.lua'
./tools/test-portability.ps1 @inputs -CreateLock -Origin example
Get-Content -LiteralPath $inputs.LockFile
```

来源标记使用 `example`（项目示例）、`local`（本地样本）或 `author`（作者交付）。这是操作人自报的来源。锁定步骤只记录顺序、文件名、字节数和 SHA-256，不解压、不执行 Lua，也不验证作者身份或代码安全。将原件、锁文件与作者提供的摘要一并保存到受控位置。输入有改动时另建记录，避免覆盖基线。

## 2. 比较两个运行环境

先审阅 AW、原包、探针和运行环境。使用普通 Lua 5.3 时，将下方 `$runtimes` 替换为 `@{BaselineLua='lua'; CandidateLua='lua'}`，或分别指定两个独立解释器的路径。报告会记录解释器摘要和 `standalone=true`。使用同一解释器只能验证模拟版本和核心切换。

使用 DFHack 的 Lua DLL 时，需要一个接受 `Lua DLL 路径` 和 `脚本路径` 的可信 Lua 5.3 运行器。下例的三个环境变量分别指向实际文件。可直接改成绝对路径。

```powershell
$runtimes = @{
    Runner = $env:AW_LUA_RUNNER
    BaselineLuaDll = $env:AW_LUA_R1
    CandidateLuaDll = $env:AW_LUA_R2
}
$compare = @{
    BaselineVersion = '53.17-r1'
    CandidateVersion = '53.17-r2'
    BaselineCoreDirectory = './mod/anvilweave'
    CandidateCoreDirectory = './mod/anvilweave'
}
$report = Join-Path $folder.FullName 'comparison.json'
./tools/test-portability.ps1 @inputs @runtimes @compare -Trusted -Report $report
$result = Get-Content -LiteralPath $report -Raw -Encoding UTF8 | ConvertFrom-Json
$result.baseline, $result.candidate | Format-Table simulatedDFHack, coreVersion, status, reason, passedOrders
```

两个核心目录都应包含 `scripts_modinstalled/anvilweave.lua`。默认基线为工作树核心，候选沿用基线。为了判断只升级 AW 能否解决问题，先固定两个 DLL 路径指向同一个新宿主 DLL，两个版本参数也同为该新宿主版本，再分别指向旧、新核心并换用新的报告路径。保留相同的 `$inputs`。若同时换 AW 和宿主，只能判断这两套组合是否工作。

- 比较时必须显式重传原件路径与 `-Trusted`。锁文件不提供可执行路径。文件名、顺序、内容或探针不符时先中止。锁和报告都拒绝覆盖。锁文件应保持生成时的格式。
- SDK 保留原有的每组 1 至 24 包、每包最多 256 个文件、压缩前后各 32 MiB 等限制，检查条目路径、链接、保留名、重复路径和重复包，并执行 SDK 的 `check`。临时目录用于隔离工作文件。**Lua 仍以当前用户的权限执行**。不要运行来源不明的代码。
- 每个环境单独执行 A → B → A，重复发送加载通知，卸载后检查计时器。多包会换进程反向注册再测。可用 [SDK 探针](sdk/CLIENT-TEST.md) 增加数据隔离、降级行为等断言。单包仅测正序。

## 3. 复验新数据

`-VerifyRestart` 自动带上 `-CarrySaves`，让另一进程在候选环境回读新值。`-CheckDowngrade` 再用基线环境读取同一份候选输出。两次回读都不允许写模拟站点。按 [生成检查脚本](sdk/UPGRADE.md)准备探针，检查 `allPassed` 和各阶段 `reason`。既有 `bothPassed` 仅代表基线和候选。

## 4. 读报告并决定下一步

输入锁不符、缺少授权或公共运行器不可用时，工具中止。空数据对照中两边独立执行。传递模拟存档时，基线失败会跳过候选，候选失败会跳过后面的回读。任一环境未通过时，先写出报告再抛错，让自动测试发现失败。报告按整组 ZIP 归类，不把一个依赖错误归责给组内每个模组。

| status | 判据 | 复查办法 |
| --- | --- | --- |
| `passed` | 所需方向都完整通过模拟测试 | 检查 `passedOrders`、可选依赖降级和探针覆盖范围，再做实机检查 |
| `unsupported` | AW 明确报告声明的宿主或依赖版本条件不满足 | 核对版本范围和宿主策略。在目标宿主上单独更换核心复测 |
| `unverified` | 依赖缺失、环境文件不可用、SDK 预检受阻或证据不完整 | 补齐环境。新增原包时新建锁并重跑两边 |
| `intervention` | 其他运行失败，如生命周期异常、探针失败、提前退出 | 检查 `evidence` 里的首个错误及已完成方向，缩小复现范围 |

`bothPassed` 只代表本组在两个模拟环境通过。报告含锁文件摘要、运行器和 DLL 摘要、SDK 文件摘要、核心版本及脚本目录摘要。脚本摘要按文件相对路径的序数排序，对每行“大写 SHA-256、两个空格、相对路径”用 LF 连接后再对 UTF-8 字节计算 SHA-256，末尾无换行。报告含本地错误和模组输出，分享前检查个人路径与敏感信息。

版本参数是注入的模拟 DFHack 字符串。DLL 只提供 Lua 运行时，工具不校验 DLL 对应哪一版 DFHack。空人口、空库存与内存站点不覆盖真实存档、时间推进、GUI、原生插件、性能或崩溃恢复。工具固定写入 `realGameVerified=false` 和 `independentAuthorVerified=false`。例包通过数不能用于计算独立作者采用率。

默认每侧均从空数据启动。要验证旧数据，创建新锁前将 `$inputs.Probe` 设为 `./sdk/upgrade-probe.lua`（仅用于上面的两个样例），比较时另传 `-CarrySaves`。若基线失败则跳过候选。`lifecycle` 记录各方向受管服务进入 running 和卸载后回到 waiting 的次数。两侧受管状态不同记为 `intervention`。未声明受管服务的客户端仍需功能探针。

## 4. 单独保留作者反馈与实机证据

每个独立项目可复制以下记录，涉及作者身份或日志公开时先确认授权。

| 项目 | 建议填写 |
| --- | --- |
| 来源和范围 | 作者确认的发布地址与版本、交付日期、ZIP 和锁文件摘要、纯 Lua 或含原生组件、依赖清单 |
| 独立接入 | 仅靠 SDK 首次运行所需时间、求助次数、无法自行解决的诊断、直接调用 DFHack 的位置 |
| 实机环境 | DF、DFHack、AW 版本和安装包摘要，隔离存档、人口、负载、日志与测试日期 |
| 实机复测 | 标题、加载、切档、卸载、缺少可选依赖、关键功能和相同负载下的耗时。未测项注明未测 |
| 结论 | 原包通过、只需适配 AW、作者须重发，或证据不足。附同宿主仅更换 AW 的对照报告及实机日志 |

## 维护者回归

审阅源码及测试样本后运行 `./tests/portability/run.ps1 @runtimes -Trusted`。无游戏环境可执行 `./tests/portability/run.ps1 -Lua lua -Trusted`，持续集成也使用这条路径。脚本先核对两个内置原包的固定摘要，再生成隔离的故障样本。报告和临时样本保存在 `dist/stability-1481/portability/<随机目录>/`。复测包含同长度字节变动、顺序变化、探针移除、缺少授权、拒绝覆盖、缺少依赖、宿主和依赖版本限制、非法 ZIP 条目、反向断言失败、缺失 DLL、旧数据回读、无数据基线、探针漏确认、生命周期版本未知与受管状态丢失。

[独立 SDK 样例回归](tests/portability/independent/README.md)另外保留两组 AI 试用的原始 ZIP。它们在持续集成中覆盖单包、可选提供者和联合升级。对比历史发行版时，还可加入旧核心在目标宿主被拒绝的对照。
