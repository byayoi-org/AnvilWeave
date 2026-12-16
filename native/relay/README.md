# AW Relay · 可选本地组件

`awrelay.dll` 用于 Windows x64 和 DFHack 53.17-r1、r2 的 Lua 5.3 运行库。普通离线安装无需加载。组件不持有生产私钥，不发起网络请求，不写游戏物品。玩家授权、服务绑定、消息类型、会话和到期检查位于 [AWX1 接入层](../../sdk/REMOTE.md)。

## 构建和验证

在仓库根目录运行。设置 `$env:AW_ZIG` 指向 Zig 0.13.0，准备支持 `runner <lua53.dll> <script.lua>` 的本地测试程序。构建使用空输出目录，不替换现有组件。

```powershell
./tools/build-relay.ps1 -OutputDirectory ./dist/relay-check
./tests/relay-native/run.ps1 -Runner $runner -LuaDll $dll -ModulePath ./dist/relay-check/awrelay.dll
./tools/test-offline-clients.ps1 -Runner $runner -LuaDll $dll -DFHackVersion 53.17-r2 -CoreDirectory ./mod/anvilweave -RoadsDirectory ../anvil-roads
```

两套 Lua 运行库分别执行后两条命令，保持 `-DFHackVersion` 与实际运行库对应。旧包检查使用 `RoadsDirectory/dist` 内的原始 0.1.0、0.1.1 模组包和 0.1.1 源码包，以及 `dist/delivery-1430/examples` 中的仓库和任务示例。可以用 `-ExampleDirectory` 指定保管这些示例的其他目录。仅从通过固定 SHA-256 检查的归档中提取样本。订单和物品变化在模拟宿主中执行。

## 本地文件约定

`luaopen_awrelay` 只绑定已加载的宿主 Lua，返回版本为 1 的内部适配器。其他模组请使用公开的 AW 客户端。

| 调用 | 行为 |
|---|---|
| `verify(public, bytes, signature)` | Ed25519 验签，公钥与签名分别为 64 和 128 个小写十六进制字符。消息按原始字节验证。拒绝非规范标量和异常子群点 |
| `random()` | 调用 Windows 系统随机源，返回 32 字节的小写十六进制编码。获取失败返回 `nil, entropy_unavailable` |
| `lock(base)` | 在本地绝对路径下独占打开 `.anvilweave-remote-v1.lock`，保持到游戏进程退出。单个已加载的组件实例可锁定至多 16 个目录 |
| `check(base, bytes)` | 已持锁时核对当前文件字节和独立的 32 字节 SHA-256 尾部摘要 |
| `commit(base, previous, append)` | 在锁内重新比较已有字节，追加非空数据，限制 8 MiB。调用方负责 AWX1 逐行编码和业务校验 |

文件操作成功返回 `true`。失败返回 `nil` 与 `ledger_busy`、`ledger_changed`、`ledger_corrupt`、`ledger_full` 或 `ledger_io`。随机临时文件在同目录独立刷写，日志 `anvilweave-remote-v1.log` 与摘要 `anvilweave-remote-v1.tip` 分别通过 Windows 写穿替换，最后复读。两次替换之间可能中断。任一文件缺失、整行截断、两文件不一致，或已有初始化标记而两文件均已丢失时，停止后续写入。请保留原件，按交付记录对账，切勿通过清空文件重试实物操作。

进程锁只约束采用相同锁约定的本地写入端。对全部文件的同步回滚、主动修改或跨设备竞争仍需远端领取裁决和人工核对。
