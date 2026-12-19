# AnvilWeave 独立作者试用 · 1.54.15

SDK 内的 `UPDATE.md` 介绍如何用 `anvilweave compat` 查阻塞原因，并通过 `diagnose-update.ps1` 验证是否只升级 AW 就能继续使用原包。

本包包含 AW 1.54.15 和 SDK 0.6.31。离线验证只需 Lua 5.3 和 PowerShell，解压两个 ZIP 即可。SDK 中的 `UPGRADE.md` 提供模拟切档和跨版本回放步骤。测试真实游戏时再准备独立安装与测试存档。

从打开这份说明开始计时。选一个方向即可。第一次卡住时记下正在做的步骤和第一条错误，未完成的结果同样有用。无需阅读 AW 内部代码，也无需提交私人存档。

作者已有包含数值、开关或选项设置的模组时，可直接从 SDK 中的 `UPGRADE.md` 开始。`-ModId` 填 `info.txt` 中的登记 ID，例如 `river_cellar`。游戏命令名可能使用连字符，例如 `river-cellar`。用 `new-upgrade-probe.ps1` 生成外部检查脚本并运行 `-VerifyRestart`。需要判断旧版能否读回新版数据时再运行 `-CheckDowngrade`。反馈时记录最先出错的阶段和原因。测试只使用模拟数据。

## 试用短命令

在解压后的 SDK 目录执行 `./aw.ps1 new brook_cellar stock -Aliases aw-sips,brook-drink`，再用 `./aw.ps1 pack brook_cellar` 打包。安装到隔离副本后用 `anvilweave discover` 核对三个入口的来源。进入暂停的测试要塞，比较 `brook-cellar status`、`aw-sips status` 和 `brook-drink status`，检查是否只有 `brook_cellar` 一个示例 ID。详见 SDK 的 `ALIASES.md`。

## 准备

- 使用隔离的《矮人要塞》测试安装和测试存档。推荐 Windows、DF 53.18、DFHack 53.18-r1。使用本包中的 AW、SDK 和示例代码时请遵循 [CC BY-NC-SA 4.0](LICENSE)，保留原署名与许可链接并标明改动。
- 核对 SHA256SUMS.txt。把核心 ZIP 解压进测试安装的 `mods/`，检查 `mods/anvilweave/info.txt`。只安装一份 AW。
- 将 SDK ZIP 解压到单独的开发目录。在 `anvilweave-sdk/` 打开 PowerShell。无需安装通信服务、额外 DLL 或启用网络。
- 复制模组、替换前置或切换依赖后完整重启游戏。标题界面运行 `anvilweave doctor`，核对生效版本和依赖。

## 已有未登记模组时

在 SDK 目录打开 PowerShell 7，运行 `./PackageReview.ps1 -Path @('../river-tools','../garden-tools') -Summary`，将两个示例路径换成要检查的本地模组目录。只读扫描不要求模组接入 AW。需要结构化证据时去掉 `-Summary`，记录 `partial` 与 `findings`，查看 `PACKAGE-REVIEW.md` 了解哪些文件未被检查。请勿上传私人路径。

要核对游戏实际选择，在隔离测试安装中运行 `anvilweave conflicts` 和 `anvilweave ui discovery`。换到目标测试世界后按 Ctrl-R，再核对命令的来源和作用域。按键重叠时先核对目标功能在对应界面是否可用。相同的状态回调键或 RAW 定义请记下双方文件和行号，让作者核实。若同名命令来自一个包的两个脚本目录，请与跨包遮蔽区分。没有报告冲突仍需单独验证功能。

## 方向 A · 写一个纯 Lua 模组

在 SDK 目录执行。已有同名工程时换一个新 ID。

```powershell
./aw.ps1 new trial_census portable
./aw.ps1 check trial_census
./aw.ps1 audit ./trial-census
./aw.ps1 pack trial_census
```

将生成的 `trial-census-0.1.0.zip` 解压到测试安装的 `mods/`。进入要塞后运行 `trial-census status`，记录首次显示居民人数的时间。切换要塞后再次检查。再选一个自己的小需求，只用 SDK 文档和公开接口实现，记录第一次需要向维护者求助的地方。

## 方向 B · 接入另一个模组的公开数据

将 `providers/orchard-2.0.0.zip` 解压到测试安装的 `mods/`。按 SDK 中 `COMPATIBILITY.md` 的跨模组共享说明，写一个自己的看板。可参考 SDK 中的 `examples/stock-board`。先显示自己查询到的饮品数量，再读取 Orchard 提供的可选目标。

- 在要塞 A 运行 `orchard target 43`，用自己的看板确认数值。保存后切到 B，检查默认值 20，再回 A 检查 43。
- 在独立测试安装中只保留 AW 和看板，重启后确认饮品查询仍能工作，并记录缺少可选依赖时的提示。
- 保留自己首次成功的 ZIP。之后更换 AW 或宿主时，直接复用这一份 ZIP，不重新打包。

## 反馈

填写 FEEDBACK.md，记录首次成功或停下的时间、实际读过的说明、第一次失败、是否直接调用 DFHack、切档及缺依赖的表现。若愿意提供作品，请附发布地址、版本和原始 ZIP 的 SHA-256，并说明授权用于哪些测试。

```powershell
Get-FileHash -Algorithm SHA256 ./trial-census-0.1.0.zip
```

只分享必要的脱敏报错。勿附真实存档、设备标识、私人目录、联机配置、签发数据库或密钥。请注明是否为独立作者首次试用。维护者自测与社区反馈将分别统计。

## 可选的冲突中心验证

在独立测试安装中打开 `anvilweave ui conflicts`，先在没有可选报告时核对本机证据。需要导入样本时按 SDK 内 `CENTER-REPORT.md` 生成并写入 `dfhack-config/anvilweave-review.tsv`。Ctrl-R 刷新，Ctrl-J 切换来源。用 `anvilweave review 包ID` 分别查询两个包。记录证据来源、报告时间、包版本和实际功能表现。没有独立安装时仅检查导出文本，记录为离线验证。`CONFLICTS.md` 包含 Lua 示例。不要上传包含私人信息的日志或存档。

## 对比更新前后的检查结果

在同一个测试场景中，更新前后各运行一次 `anvilweave review-export`，保存游戏目录中新生成的两个 TSV 文件。使用 SDK 的 `Compare-Conflicts.ps1 -Before 旧文件 -After 新文件 -Summary` 阅读差异。比较不会加载游戏或改动包。另请记录实际功能表现，避免把不同的存档、键位、配置或构建当成宿主更新造成的故障。详见 SDK 内 `COMPARE-CONFLICTS.md`。

## 试用更新影响分析

在测试副本用 `anvilweave doctor` 查当前登记 ID，再运行 `anvilweave impact <id> <x.y.z|remove>`。对照 `blocked`、`still_blocked` 和 `optional`，记录是否看得出哪个模组需要先处理。收到实际候选包后，按 SDK 的 `IMPACT.md` 复核两组可信包的登记声明。若预演和实际效果不同，请说明变更前后的版本、依赖与复现步骤。无需提交完整日志或存档。

## 试用更新预演界面

在独立游戏副本打开 `gui/anvilweave`，选「兼容检查 → 更新预演」。也可从「已登记模组」按 Ctrl-P 带入选中项。用 Enter 试一个目标版本，再选另一个模组按 Ctrl-X 模拟移除。检查下游的版本要求和依赖链是否对应当前声明。按 Ctrl-D 撤销选中的计划项，Ctrl-J 清空，Ctrl-R 重新核对。退出该页后计划会丢弃。可直接运行 `anvilweave ui impact orchard`，前提是样例已在测试副本完成登记。

提交反馈时请记录当前版本、预演值、受影响模组及哪一条状态与预期不符。请勿附上私人存档、安装路径或完整日志。

## 试用版本巡检

在可丢弃的测试要塞中运行 `anvilweave ui watch`，按 Enter 确认「记为基准」并保存测试存档。退出游戏，只替换一个已登记测试模组的版本，重启后重新载入该存档。在管理中心检查有几项新增受阻、哪些可选依赖发生变化。按 Ctrl-J 暂时忽略本次提醒，再运行 `anvilweave version-watch` 应仍能查到同一批差异。

复验时另开一座没有基准的要塞，确认不会显示上一座要塞的变化。请只反馈版本、去标识的模组依赖和复现步骤。具体字段见 SDK 的 `WATCH.md`。

## 试用修复建议

`repair-reader.lua` 演示如何只用公开 API 接入。若核心尚不支持 `REPAIR_API`，同一份代码仍能显示受阻数量。用 Lua 5.3 在本目录运行下列命令，第二个参数指向已解压核心的 `anvilweave` 目录。

```powershell
lua ./repair-replay.lua ./anvilweave ./repair-reader.lua
```

`repair-replay.lua` 仅用于离线测试。它模拟三个登记声明，先确认两个受阻，再用替换声明验证恢复。不要把模拟脚本装进游戏。旧核心显示 `basic`，新核心显示 `advice`。详细用法见 SDK 的 `REPAIR.md`。

游戏内按 Ctrl-H 从版本巡检或依赖诊断进入修复建议。请分别核对建议范围、已有基准、可能新增的阻断。没有可用的旧版本时可执行 `anvilweave repair <id> <x.y.z>` 独立试算一个版本。来源、版本和实际玩法需在测试副本另行确认。


## 试用联合修复

上面的离线脚本还会运行一次双前置测试。公开接口示例 `compare` 用同一份代码在早期核心保留数量显示，在 1.54.13 显示逐项建议，在 1.54.14 及支持 `REPAIR_PLANS_API` 的核心比较整个方案。后两项均只读。回放脚本中的登记仅用于独立 Lua 模拟。

游戏内打开 `anvilweave ui plans`。在「更新预演」填写两个候选版本后按 Ctrl-P 比较，再按一次返回草稿。按 Enter 会将选定的一组改动带入预演。请核对受影响的 ID、是否有新的受阻或可选损失、搜索是否完整。示例和字段见 SDK 的 `PLANS.md`。
