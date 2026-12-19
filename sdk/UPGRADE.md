# 同一份模组 ZIP 能否跨版本使用

[升级自动诊断 · Update diagnosis](UPDATE.md) 介绍如何用 `anvilweave compat` 查阻塞原因，并通过 `diagnose-update.ps1` 验证是否只升级 AW 就能继续使用原包。

[English](#english) · [原包联测](CLIENT-TEST.md) · [SDK 首页](README.md)

把作者发出的 ZIP 和校验脚本各保留一份。先由旧核心为模拟要塞 A 和 B 写入不同的值。再启动独立进程，让新核心从同一批数据读取、修改并重读。两次注册顺序各有自己的数据。测试不读取 DF 存档。

## 第一次运行

需要 PowerShell、Lua 5.3 和解压后的 AW 目录。以下命令在 SDK 根目录执行。示例使用 Orchard 2.0.0 和 Stock Board 1.0.0，建议先在 AW 1.54.4 上跑通。已有这两个 ZIP 可跳过打包步骤。第一次可把两个核心目录都指向同一份 AW 来检查探针，正式对照时改成对应版本。

```powershell
./aw.ps1 pack orchard -Root ./examples
./aw.ps1 pack stock_board -Root ./examples
$case = @{
    Package = @('./examples/orchard-2.0.0.zip','./examples/stock-board-1.0.0.zip')
    Probe = './upgrade-probe.lua'
    LockFile = './orchard.lock.json'
}
./test-portability.ps1 @case -CreateLock -Origin example
```

创建锁只记录文件名、顺序、长度和 SHA-256。`-Origin` 可选 `local`、`author` 或 `example`，由测试者标注来源。不要覆盖已有锁和报告。**先审阅输入文件和运行时。`-Trusted` 会用当前用户权限执行 Lua，临时目录无法限制代码权限。**

```powershell
$versions = @{
    BaselineCoreDirectory = '../anvilweave'
    CandidateCoreDirectory = '../anvilweave'
    BaselineLua = 'lua'
    CandidateLua = 'lua'
    BaselineVersion = '53.17-r2'
    CandidateVersion = '53.18-r1'
}
./test-portability.ps1 @case @versions -Trusted -CarrySaves -Report ./upgrade.json
$r = Get-Content ./upgrade.json -Raw -Encoding UTF8 | ConvertFrom-Json
$r.baseline, $r.candidate | Format-Table coreVersion, simulatedDFHack, status, reason
$r.candidate.lifecycle | Format-Table
$r.transfers | Format-Table
```

`bothPassed=true` 时两边都通过了指定断言。先不动模组和探针，换旧核心模拟新宿主，再只换新核心、使用同一锁和新的报告名重试。若前一次为 `declared_host_requirement`，后一次通过，即可定位到本次宿主策略变更。`BaselineVersion` 和 `CandidateVersion` 是模拟字符串。需要对照 Lua DLL 时，用 `Runner`、`BaselineLuaDll`、`CandidateLuaDll` 替换两个 Lua 参数。

## 生成检查脚本并复验新数据

如果模组用 `m:config` 和 `m:configure` 持久化一个设置，可直接生成探针。沿用上面的 `$versions`，把示例的 ID、设置键、值和 ZIP 换成自己的。检查脚本和结果文件都放在模组目录外。已有测试脚本和旧锁可继续用于原先的 `-CarrySaves`。

```powershell
./new-upgrade-probe.ps1 -ModId orchard -Setting target -Default 20 -SiteA 31 -SiteB 17 -Updated 32 -Output ./target.lua
$custom = @{
    Package = @('./examples/orchard-2.0.0.zip')
    Probe = './target.lua'
    LockFile = './target.lock.json'
}
./test-portability.ps1 @custom -CreateLock -Origin local
./test-portability.ps1 @custom @versions -Trusted -CheckDowngrade -Report ./readback.json
$r = Get-Content ./readback.json -Raw -Encoding UTF8 | ConvertFrom-Json
$r.baseline, $r.candidate, $r.restart, $r.downgrade | Format-Table coreVersion, status, reason
$r.allPassed
```

默认使用整数，另支持 `-Kind boolean` 和 `-Kind string`。提供合法的默认值和测试值。尽量选择四个不同的值。布尔设置只允许两种值，回到默认值时难以发现重置，可再测一个多值设置。最终验收还应核对自己的业务输出。

| 选项及阶段 | 本例检查的模拟数据 |
| --- | --- |
| `-CarrySaves` 的 baseline、candidate | 基线写 A=31、B=17。候选先读取旧值，将 A 改为 32，再读 B 和 A |
| `-VerifyRestart` 增加 restart | 自动执行上述升级。在每个方向确认候选保存的数据摘要发生变化。用相同的候选核心和 Lua 新开进程，只读核对 32、17、32 |
| `-CheckDowngrade` 再增加 downgrade | 自动包含重启测试。基线环境独立读取同一份候选输出，检查 32、17、32 |

每个进程使用独立临时目录。只有同一注册方向的模拟站点数据参与传递。探针在 `restart` 和 `downgrade` 的每次 loaded 完成业务断言后必须 `return true, ctx.stage`。调用方或探针对模拟站点执行保存或删除时，该只读检查失败，即便调用方捕获了错误。正常启动就会写设置的项目可先做基础升级检查，另行评估写入是否合理。这个限制仅作用于模拟站点接口。

看 `allPassed` 判断所有请求的阶段是否通过。`bothPassed` 沿用旧含义，只看基线和候选。候选失败时不执行后续读取。重启失败时旧版仍可独立回读。`transfers` 和 `candidateTransfers` 分别列出旧版与候选各方向的字节数和 SHA-256。模拟回读不能证明 DF 支持降级真实存档，请勿将游戏存档交给旧版试验。

## 换成自己的模组

1. 换掉 `Package` 和 `Probe`。探针单独存放，参考 [upgrade-probe.lua](upgrade-probe.lua)。更换输入后用新文件名创建锁。单包仅测正序，多包还测倒序。可选提供者缺席时另建一组。
2. `ctx.phase=='loaded'` 时依次检查 A、B、A。`ctx.stage=='baseline'` 时先检查默认值，再用模组公开接口分别写入 A、B，回到 A 后核对。`candidate` 阶段先读取旧值再修改，检查 B 没有串值，并核实 A 的修改能重读。不要只返回成功。还应检查实际功能输出，例如消费方的共享快照和本地降级提示。
3. 每次加载的断言全部完成后显式 `return true`。`false`、报错或漏回一次都会阻止通过。注册和卸载阶段允许直接返回。未传 `-CarrySaves` 时，两边 `ctx.stage` 都是 `fresh`，现有探针可以继续使用。

| 结果 | 下一步 |
| --- | --- |
| `unsupported` | 核对声明的宿主或依赖版本，避免直接放宽版本限制 |
| `unverified` | 查 `reason`。`empty_sites` 表示没有给两站都留下数据，`probe_inconclusive` 表示探针漏确认，`lifecycle_api` 表示测试器无法识别该接口 |
| `missing_save_change` | 候选没有留下可区分的新数据。检查每个方向是否真正持久化了新值 |
| `replay_write` | 回读时尝试修改站点数据，先核查启动和探针逻辑 |
| `environment_changed` | 回读前后核心脚本、版本或 Lua 运行环境不一致 |
| `candidate_failed` | 候选未通过，后续回读未执行 |
| `baseline_failed` | 先修复基线。回放模式下候选不会改从空数据启动 |
| `intervention` | 查看失败阶段的 `evidence`。`lifecycle_changed` 表示同一客户端在两侧的受管状态发生变化 |

报告按顺序记录状态、已完成方向和传输摘要。`loads` 和 `unloads` 统计观察到运行和回到等待状态的次数。非受管脚本记为 `managed=false`，需探针另验功能。模拟数据只在本次测试内传递，限 4 MiB 和 64 层普通表，支持字符串、有限数值、布尔值以及数字或字符串键。报告不直接保存站点内容，但模组输出可能含本地路径和配置，分享前请检查。

## English

Use `new-upgrade-probe.ps1` with a mod ID and a saved config key as shown above. Supply valid values for the default, two sites and an update. Use `-Kind integer`, `boolean` or `string`. For custom checks, `-VerifyRestart` adds a fresh candidate process and `-CheckDowngrade` includes both that restart and a separate read by the baseline. Both get independent copies of the changed candidate state. On each loaded event in `restart` and `downgrade`, assert the updated A, original B and updated A again, then `return true, ctx.stage`. Any simulated site save or deletion during these reads fails the test. Check `allPassed` for every requested stage. `bothPassed` covers the first two only. A successful simulation does not make it safe to downgrade a game save.

Use PowerShell and Lua 5.3 in the extracted SDK. Run the two command blocks above after reviewing the code. Point the core directories at extracted AW packages. Use the same core twice for a first exercise, then compare two releases. Lock creation runs no Lua. `-Trusted` executes the reviewed code with your account permissions. Use a new file for each report.

Replace the example ZIPs and probe with your own. Create a new lock when changing inputs. With `-CarrySaves`, [the probe](upgrade-probe.lua) must return true after every loaded check. Write distinct values in A and B on `baseline`. On `candidate` check them before writing, then modify A and verify isolation and persistence on B and A. A failed baseline skips the candidate. Omit the switch for two fresh runs. Test optional providers separately with and without the provider.

One ZIP runs forward only. Multiple ZIPs also run in reverse with separate state. Version strings simulate Windows hosts. The report records the state size and digest, plus lifecycle observations and log output. Remove sensitive logs before sharing. Neither a real game nor a human author is verified by this test. Validate live inventory, saves, crashes, native code and GUI separately.
