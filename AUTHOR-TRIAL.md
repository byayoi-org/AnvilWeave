# AnvilWeave 独立作者试用 · 1.49.1

从打开这份说明开始计时。选一个方向即可。第一次卡住时记下正在做的步骤和第一条错误，未完成的结果同样有用。无需阅读 AW 内部代码，也无需提交私人存档。

## 准备

- 使用隔离的《矮人要塞》测试安装和测试存档。推荐 Windows、DF 53.17、DFHack 53.17-r1 / r2。使用本包中的 AW、SDK 和示例代码时请遵循 [CC BY-NC-SA 4.0](LICENSE)，保留原署名与许可链接并标明改动。
- 核对 SHA256SUMS.txt。把核心 ZIP 解压进测试安装的 `mods/`，检查 `mods/anvilweave/info.txt`。只安装一份 AW。
- 将 SDK ZIP 解压到单独的开发目录。在 `anvilweave-sdk/` 打开 PowerShell。无需安装通信服务、额外 DLL 或启用网络。
- 复制模组、替换前置或切换依赖后完整重启游戏。标题界面运行 `anvilweave doctor`，核对生效版本和依赖。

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
