# 独立 SDK 接入回归

三份客户端 ZIP 和各自的原始探针来自三次分开的 AI 试用。前两次使用 AW 1.54.4 和 SDK 0.6.13，第三次使用同版核心和 SDK 0.6.14。试用者只得到独立试用包及 Lua 5.3。这些样例用于回归，不能计入真人作者采用量。保留原始字节，包括探针换行。脚本在执行前校验摘要。

- Hearth Quota 从缓存读取公民数，检查每个要塞的最低人口和差额。
- Tap Ledger 计算未腐坏饮品缺口，Orchard 缺席时使用本地储备设置。
- Pantry Runway 根据人口、来客和轮数计算餐饮总量缺口。原始探针检查设置、共享快照、独立试算和已知空库存。用 SDK 生成的另一份外置探针检查轮数的持久化。样例只使用公开的总量查询。

共八组场景。联合升级、缺少可选依赖和轮数配置三组还会启动独立进程，分别用新旧核心回读候选保存的模拟数据。两份回读都从相同字节开始。旧版宿主策略对照只更换候选侧的核心，旧核心拒绝新宿主时不会执行后续回读。
- `replay.lua` 是维护侧另写的联合探针。它在同一进程里同时加载两份客户端，分别测试有无 Orchard，并在另一个进程检查旧配置和共享快照。
- `verify.ps1` 使用独立 SDK 的公开入口。默认 CI 使用相同工作树核心，分别模拟 53.17-r2 和 53.18-r1。另传 `-OldHostControl` 时要求旧核心在目标宿主明确拒绝运行，例如使用 1.54.1 与 1.54.4 作为两侧核心。对照与候选必须共用原始输入锁、目标运行时和传输数据摘要。

在仓库根目录审阅输入后执行下列命令，输出目录必须尚未创建。将两个核心路径替换为解压目录即可复核不同版本。

```powershell
$inputs = @{
    SdkDirectory='./sdk'
    BaselineCoreDirectory='./mod/anvilweave'
    CandidateCoreDirectory='./mod/anvilweave'
    Orchard='./tests/fixtures/clients/orchard-2.0.0.zip'
    OutputDirectory='./dist/local-trials'
}
./tests/portability/independent/verify.ps1 @inputs -Lua lua -Trusted
```

Codex AI 试用样例改编自[月之神社同人社区](https://byayoi.org/)的 [AnvilWeave](https://github.com/byayoi-org/AnvilWeave) SDK、Orchard 与 CLIENT-TEST 示例。模组、探针和改动按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 共享。具体改动和署名见各 ZIP 内 README 与 LICENSE。
