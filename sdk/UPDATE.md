# 升级后如何判断该改哪一边

[预演版本或比较两组 ZIP](IMPACT.md) · [命令别名与重名处理](ALIASES.md) · [English](#english) · [兼容声明](COMPATIBILITY.md) · [存档回放](UPGRADE.md)

## 玩家和整合包作者

在 DFHack 控制台运行 `anvilweave compat`，或在 AW 管理器的兼容检查页查看对应模组。`anvilweave compat * 53.17-r2` 用当前声明、当前 AW 的支持清单和当前平台比较宿主。旧 DF 版本按给定的稳定版 DFHack 前缀推算。若只检查一个模组，把 `*` 换成登记 ID。此操作不安装更新，不改模组或存档。

`aw.compatibility(id, previous_dfhack)` 保留 API 1 原有状态和计数。新版为 `mods` 中每行增加可选的 `action` 和 `advice`。读取旧 AW 时容许这两项为空。`previous_df` 是推算值，`changes[].kind` 也可能为 `df`。声明比较无法复原过去的游戏状态。

|action|处理建议|
|---|---|
|declared_match|当前声明满足。进入测试要塞核实实际功能。|
|check_aw|查看是否已有支持该宿主的 AW，或使用已验证的宿主组合。|
|check_mod|复核模组本身的声明，保留独立版本限制。|
|dependencies / conflict|查依赖、版本、循环或资源冲突，先运行 `anvilweave doctor`。|
|fallback|可选能力不可用，检查备用功能。|
|plugin / component|核对所需插件或组件。普通查询不主动扫描原生插件。|
|lifecycle|运行 `anvilweave lifecycle <id>` 查启动、停止或回调记录。|
|multiple / unverified|逐条看建议，证据不足时保留未知。|

仅已登记的模组有上述逐项结果。未登记包可使用发现工具和静态审阅，不能据此证明能正常运行。插件、直接访问 DF 结构、动态加载及具体玩法均需单独验证。

## 作者离线复验

在解压后的 SDK 0.6.18 根目录用 PowerShell 和 Lua 5.3 执行。第一次只需将随包核心和 SDK 解压到同一父目录。示例将新旧核心都指向这份 AW，仅改变宿主，预期 `keep`。

```powershell
./aw.ps1 pack orchard -Root ./examples
./aw.ps1 pack stock_board -Root ./examples
$case = @{
    Package = @('./examples/orchard-2.0.0.zip','./examples/stock-board-1.0.0.zip')
    Probe = './upgrade-probe.lua'
    LockFile = './diagnosis.lock.json'
}
./test-portability.ps1 @case -CreateLock -Origin example
```

换成自己的 ZIP 时用 `-Origin local` 或 `author` 并提供匹配的探针。只测加载时可以同时去掉 `Probe` 和 `-CarrySaves`。锁定前后保持文件名、顺序和内容不变。创建锁不会执行 Lua。**执行前请自行审阅包、核心、运行环境和探针。`-Trusted` 会以当前用户权限运行代码，临时目录没有沙箱隔离能力。**

```powershell
$target = @{
    BaselineCoreDirectory = '../anvilweave'
    CandidateCoreDirectory = '../anvilweave'
    BaselineVersion = '53.17-r2'
    CandidateVersion = '53.18-r1'
    Lua = 'lua'
}
./diagnose-update.ps1 @case @target -Trusted -CarrySaves -Report './diagnosis.json'
```

实际对照时把 `BaselineCoreDirectory` 改为曾经能工作的旧核心目录，另填新报告名。例如改用 1.54.1 时，这两个示例没有明确要求标准宿主配置，旧核心也未验证新宿主。即使脚本运行通过，仍会返回 `unverified / inconclusive_control`。不要为了通过测试而删除版本限制。

锁定同一组模组，分别运行旧 AW 与旧宿主、旧 AW 与目标宿主、新 AW 与目标宿主。多包按正逆序分别验证，出现阻塞后可能提前终止。携带存档时，对照与候选从相同的模拟要塞数据分别开始。重启与回退另用 `test-portability.ps1 -CheckDowngrade`。也可将 `Lua` 换为 `Runner`、`BaselineLuaDll` 和 `CandidateLuaDll` 三个参数，换用不同的 Lua 运行库。两种方式都模拟 Windows 宿主，均未启动游戏。

|diagnosis.verdict|适用范围|
|---|---|
|keep|旧 AW 在目标宿主通过，候选也通过。没有证据要求更换这组模组。|
|update_aw|对照中旧 AW 的标准宿主配置阻塞，升级 AW 后同组原包通过。仅直接受影响的模组标为 `profile_restored`。|
|author_review|目标仍被作者独立声明的 DF 或 DFHack 限制挡住。请联系相应作者核实。|
|dependency|先处理报告中指出的依赖或冲突，再用新锁重新测试。|
|unverified|基线失败、宿主、依赖或可选功能声明变化、宿主未核验、能力降级、回调异常或证据不足。不要自动更新。|

JSON 保留 `baseline`、`control`、`candidate` 及 `diagnosis`（`aw-update/1`）。按 `diagnosis.mods[].id` 定位受影响者。组内其他成员可能仍是 `unverified`，下游被连带阻塞不能归咎于该模组。请检查 `reason`、`target` 及每阶段的 `declarations` 和 `evidence`。可在 `declarations.forward.mods[].contract` 对比依赖、冲突、排他资源、插件和可选功能声明。诊断读取注册后的结构化声明，日志中的报错词不决定归因。静态检查可能遗漏间接调用。探针只覆盖作者编写的断言。

自动化请检查 `allPassed` 和 `diagnosis.verdict`，`bothPassed` 只描述首尾两次运行。仅 `keep` 和 `update_aw` 正常返回。其余诊断先写新报告再报错。输入校验失败不会生成有效报告。原始日志可能含私人路径和数据，分享前请脱敏。没有结果能保证未来版本或其他模组组合一定可用。

## English

Run `anvilweave compat [id|*] [previous-dfhack]` for read-only advice on registered clients. The inferred old DF version uses the stable DFHack prefix and today's AW policy. Optional fields `action` and `advice` supplement the API 1 status. Verify native plugins, fallback behavior and gameplay in a disposable installation.

The PowerShell example locks two reviewed clients and their probe. `-Trusted` executes code with your permissions. Review all inputs before running. Compare the old installation, old AW on the target host, and candidate AW on that same host. With `-CarrySaves` both target runs start from copies of the same simulated sites. Use a new file for each report. Only `keep` and `update_aw` succeed. Review `diagnosis.mods` for affected IDs. `dependency`, `author_review` and `unverified` require follow-up. This is an offline Windows simulation, including when using DFHack Lua DLLs. Remove private information from logs before sharing.
