# AnvilWeave 1.45.0 · 跨安装交付验收

2026-12-16 · 构建 9061 · SDK 0.5.0 · 本地测试候选版 · 月之神社同人社区 [byayoi.org](https://byayoi.org/)

**AW 侧 17 项已实现，8 组验收在下列范围内通过。** Windows x64 同一台电脑上，两套独立游戏同时运行，使用两个世界、独立存档、独立账本和本机测试签发方。DFHack 53.17-r1 和 53.17-r2 各独立完成一轮。没有用真实账户或跨电脑公网服务。保留离线安装，生产服务就绪前请保持远端实物入口关闭。

[交付 API、字段与错误码](sdk/REMOTE.md) · [普通消息与玩家启用](sdk/MESSAGING.md) · [签发方命令、服务端约束与错误码](relay/README.md) · [互操作向量](relay/vectors.json)

## 实物结果

| DFHack | A · The Eternal Planets | B · The Plane of Visions | 双方再次重启后 | 补报冻结测试 |
|---|---|---|---|---|
| 53.17-r1 | 10 → 9 | 0 → 1 | A confirmed，B complete，9 + 1 | 丢弃首条通知，重连后服务与 B 均冻结第二笔，仍为 9 + 1 |
| 53.17-r2 | 10 → 9 | 0 → 1 | A confirmed，B complete，9 + 1 | 同上 |

A、B 使用同一公开示例 relay_parcel。测试脚本在暂停的隔离要塞内显式触发发货、选点和收货确认。A 发货后保存并重启，核实后发出扣货声明。B 在自己的目录中验签、领取、保存并重启，核实后第一次回执被丢弃。补发回执后来源导入服务确认，再重启双方并复查。另用 relay_inbox 传输同一普通消息，接收一次，库存未变。每个最终进程的 103 个 Lua 和 DLL 文件与交付 ZIP 一致。两端日志摘要不同且分别匹配本地校验文件，B 没有来源侧旧扣货日志。仅交换协议消息，未复制、共享或手改 AW 日志。

**另组旧档回滚演练**　保留上述验收目录。另两对已完成交付的隔离副本换用最终核心，关停后仅把 A 的游戏存档还原到扣货前，保留该目录原有的独立记录。两版均观测到 A 恢复为 10、离线即冻结，拒绝重发、撤销和导出扣货声明。重连上报后 B 同步冻结，仍有 1 块，不再签发回执。A 收到冻结确认。此时合计 11，必须人工对账，AW 不擅自删货或退款。7 份原始 world.sav 校验值未变。测试进程已退出。

## 任务逐项对应

| 项 | 落地接口与行为 |
|---|---|
| 01 能力 | relayStatus 分开返回 messaging、remote、trusted、online、writable、reason。缺配置默认关，未知宿主禁止写物品 |
| 02 身份 | 保留 fortressIdentity。服务实例、模组、端点、两端要塞、方向及交付号共同绑定。测试签发方额外限制端点与设备，复制档重复登记拒绝 |
| 03 映射 | 每次单向交付一个 64 字符全局号。awx1. 加绑定摘要生成 69 字符本地操作号。展示号不参与，冲突拒绝，保留已有记录 |
| 04 线格式 | AWX1 单行 ASCII，18 字段，最多 1024 字节。6 类签发消息和 5 类认证端请求。表内规范、货单摘要、正反例和错误处理见上方链接 |
| 05 信任 | 独立可选 DLL 提供 Ed25519 验签、随机数和持久写入。配置固定 DLL 摘要、服务、公钥与 kid。测试域和正式域分开，轮换后旧凭证失效。无生产私钥 |
| 06 出口 | bindRemote 固定货单与接收方并软预留，dispatchRemote 提交前复查出口。仅可 cancelRemote 未扣的预留。首版只有一块普通铁锭 |
| 07 扣货证明 | verifyRemote 复用本地扣货核实，保存重载后才能 remoteRequest(id,'debit')。仅重取证据 |
| 08 入站 | checkRemote 无实物变更，importRemote 验证签名和本方绑定，独立登记 grant。保留同安装交付的旧检查 |
| 09 领取 | 模拟服务用 SQLite 事务持久锁定唯一 claim。permit 绑定会话和消息，有效期至多 15 秒。超时不重开 |
| 10 入库 | 本地选点确认后 approveRemote 返回当前客户端句柄。receiveRemote 再验许可、落点和物品。消息回调不自动入库 |
| 11 回执 | credited 保存重载并经 verifyRemote 成为 complete，再取 receipt。来源导入 confirmed。普通消息 ack 不改变实物状态 |
| 12 恢复 | 变更前记录意图，结果明确才推进。歧义冻结，freezeRemote 保留 notice，签名确认之前持续补报。已扣货无自动退款或补发 |
| 13 异步 | sendMessage、messageStatus、cancelMessage、onMessage、offMessage 和 messagePump。外部适配器负责传输，游戏端每 4 帧轮询一个客户端，单轮至多一发一收。正文最多 4096 字节 |
| 14 可靠收发 | AWM1 独立消息号，持久待办、重发、去重、过期和背压。每通道待发 16，历史和收件去重各 128。回调与落盘间中断可重复，业务也须幂等 |
| 15 隔离 | 玩家选择服务和每个模组的 messages 或 delivery 权限，按服务、端点、模组、要塞及会话核对。切档清理监听和审批，观测到断线后旧许可不可用 |
| 16 存储 | 独立 anvilweave-remote-v1.log 与 .tip，进程锁与一致性检查。8 MiB、256 个交付身份，预留约 2 MiB。用 anvilweave remote relay_parcel 查看脱敏原因、下一步及能否重试 |
| 17 接入 | SDK 0.5.0 提供 LuaLS 与两份可独立安装的公开 API 示例。通用测试适配器、模拟签发方、向量和 SHA-256 随包提供 |

## 八组验收证据

验证包的日志只摘录测试结果，原始样本和完整测试记录保存在隔离目录。下面的 rN 表示分别测试 r1、r2。模拟宿主使用对应的 Lua 运行库，实机指实际游戏进程。

| 组 | 结果 | 证据来源 |
|---|---|---|
| 1 双目录 | 两轮各扣一次、入一次，保存重载后 9 + 1，来源收到确认 | 实机 qa/final-rN-A、B 和 qa/integrity |
| 2 重放 | 丢失第一份回执仍可重取，重启后重复回执与普通消息不重复变更。覆盖过期、乱序及重复确认 | 实机 final，tests/messages.lua、服务重启用例 |
| 3 同展示号 | 双向和不同模组独立，同交付号更换绑定拒绝，原记录保留 | 模拟宿主 tests/relay-native/offline.lua、真实 DLL 向量、测试签发方 |
| 4 异常授权 | 19 条非法签发样例、4 条签名有效但绑定不符的样例拒绝。实机 B 拒绝坏签名，原库存 0 | vectors-final-rN、service-final、实机 approve 阶段 |
| 5 抢领与断线 | 竞争仅一次成功，复制要塞绑定被拒绝，过期占用保留。旧回调及审批不能跨会话复用 | SQLite 双会话、DLL 与模拟宿主，实机断线与重连 |
| 6 条件变化 | 预留后移动、作业占用、私有、禁运和无效落点在变更前拒绝 | tests/remote-faults.lua、tests/host-delivery.lua 和带 DLL 的状态机 |
| 7 故障与回滚 | 四个扣货和入库中断点各检查两种保存结果。覆盖写失败、容量、截行、整行丢失、进程争用、旧档分叉。仅有一致证据才恢复 | 模拟中断与真实文件故障，实机丢通知、重启和旧档回滚见 qa/run-rN-A、B。未强杀正在写盘的游戏 |
| 8 离线 | 不装适配器，原包 AW Silk Road 0.1.1 本地交付、0.1.0 未完单升级、仓库与任务两种顺序、未知宿主只读均通过 | clients-final-rN，原 0.1.1 ZIP SHA-256 为 dd5c790d92ee82202426741a41fcc0d38113106753c03579466cefd95b01c43c |

## 兼容矩阵

| 检查 | 53.17-r1 | 53.17-r2 |
|---|---|---|
| 离线核心与 SDK 项目 | 73 组通过，11 个项目加载 | 同左 |
| 从 1.29、1.41、1.42、1.43、1.44 模拟升级 | 5 组通过 | 5 组通过 |
| SDK 15 个示例原样打包，正反顺序 A → B → A | 通过 | 通过 |
| SDK 对 26 个历史核心，具体版本见 sdk/legacy-rN.csv | 253 次兼容加载，33 次按最低版本阻止 | 同左 |
| 可选 DLL、失效数据与协议向量 | 通过 | 通过 |
| 同机独立游戏目录与回滚副本 | 通过 | 通过 |

保留 API 1 和 DELIVERY_API 1。对比 1.44，公开核心函数 55 个，客户端方法由 243 增到 261 个，另增 REMOTE_API 1 和 MESSAGE_API 1。旧本地票据、站点存储、共享数据和本地消息语义不变。SDK 的 LuaLS 补全通过。单独运行分发包内 Python 测试 14 项全部通过。七个候选构建归档校验通过，四个可选测试包重新构建的校验和一致。

## 复测入口

在源码根目录下使用 PowerShell 7。将 $runner 指向接受 lua53.dll 和 Lua 脚本的测试执行器，$dll 指向匹配的 DFHack Lua 运行库。$module 指向已核验的 awrelay.dll。Python 需要 cryptography。换另一版本时同时更换 DLL 和版本参数。最后一项需要相邻的原样 Silk Road 测试包。

```powershell
./tools/test.ps1 -Runner $runner -LuaDll $dll -DFHackVersion 53.17-r2
./tests/relay-native/run.ps1 -Runner $runner -LuaDll $dll -ModulePath $module
./tests/relay-native/test-vectors.ps1 -Runner $runner -LuaDll $dll -ModulePath $module
& $py -B ./relay/test_relay.py --work (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N')))
./tools/test-offline-clients.ps1 -Runner $runner -LuaDll $dll -DFHackVersion 53.17-r2 -CoreDirectory ./mod/anvilweave -RoadsDirectory ../anvil-roads
```

可选套件构建使用 Zig 0.13.0 和空输出目录，运行 `./tools/build-relay-kit.ps1 -Zig $zig -OutputDirectory $out`。实机复测请使用两份独立测试安装和备份世界。按 AWM1 指南配置测试公钥和权限，按 relay/README.md 建立端点和启动心跳，按 relay-parcel 包内 README 操作。源码中的 tests/fortress-remote.lua 带本轮测试路径、站点和暂停条件保护，不能直接对玩家存档运行。

## AW Silk Road 接入清单与限制

1. 保留 0.1.1 离线分支。新客户端在两个端点都使用 anvil_roads 注册，启用远端使用 1.45 及以上兼容版本。普通消息只检查 messaging，交付检查 remote 和当前状态。让玩家显式确认发货及收货位置。服务不可达时停用远端实物按钮，保留查询、本地记录和原玩法。
2. 服务端建立经过认证和加密的长连接或请求通道，校验账户、设备、端点、服务、模组和要塞归属。实现 AWM1 离线信箱与幂等确认。生产密钥保留在签发端，客户端单独信任公钥并支持撤销。模拟 CLI 信任传入的测试设备名，不能开放到公网。
3. 每个单向交付独立编号并持久映射。按 AWX1 实现创建 order、debit → grant、claim → permit、receipt → confirmed、query → status/frozen 和 freeze → frozen。客户端请求的签名字段为减号，必须另行认证。正式适配器须接通这些请求与响应，建立推送或轮询，保留冻结补报。每次裁决优先检查冻结，超时不释放已裁决领取。
4. 对账处理归贸易工程。仅在未扣货时允许直接解除预留。不得用新编号绕过疑单。旧档回滚、审批超时、已签许可在途时新发生冻结都可能需要人工核对。为防止换号绕过分叉，当前服务、模组和要塞绑定下有冻结记录时，同一绑定的新扣货和入库也会暂停。收到冻结确认不等于解冻，此测试版没有自动解冻或自动归档。日志容量有限。不要删除日志或重置签发数据库来恢复交易。

**未验证范围**　跨电脑与公网传输、生产账户、真实服务器、密钥托管、长时间压力和物理断电。测试未覆盖不同系统的可选原生组件。受信本地模组共用游戏进程，不能抵御恶意本地代码或整台设备克隆。服务签字表示接受一次交付声明，不能证明存档从未被修改。两份存档没有原子提交保证。此版本未开发特定贸易玩法，也未将 AW Silk Road 本体改为联网版本。
