# AWX1 跨安装交付协议 · 1.45.0 / SDK 0.5.0

面向任意注册模组。沿用 API 1 与 DELIVERY_API 1。首次接入检查 `aw.REMOTE_API == 1` 和 `aw.MESSAGE_API == 1`，使用现有客户端 m。未安装可选组件、玩家未授权、未知宿主或签发方不可用时保留本地玩法。联网默认关闭。不要把本机票据交给远端入库，也不要复制本地账本。

## 接口契约

除能力查询外，失败返回 `nil, code, explanation`。下表 id 指单向交付 ID。调用者保管发送过程，不要把交付消息当作可执行指令。网络回调最多展示待办，实物操作须在玩家确认后执行。

| Lua 调用 | 返回值与职责 |
|---|---|
| `m:relayStatus()` | 表，含 messaging、remote、trusted、writable、online、reason、service、endpoint、fortress、session。在线裁决仍须取得有效签名 |
| `m:bindRemote(order, itemId)` | 解析当前会话的签名发货令，开启出口检查，锁定本地物品，返回状态 |
| `m:cancelRemote(id)` | 仅撤销未扣货预留。此编号不可再用 |
| `m:dispatchRemote(id)` | 玩家确认发货。再查物品并执行单次扣除，返回 debited。禁止自动重试 |
| `m:verifyRemote(id)` | 保存且重载后核实，来源进入 released，目标进入 complete |
| `m:remoteRequest(id, kind)` | 取回 ASCII 请求。debit 和 receipt 分别要求已核实扣货、入库。query 查状态，freeze 上报冻结，claim 仅在选点确认后使用 |
| `m:checkRemote(wire, pos?)` | 预检签发消息，提供 pos 时也检查落点。无物品变更 |
| `m:importRemote(wire)` | 导入 grant 到独立入站记录，或核对 confirmed、frozen、status。查询结果不能授权入库 |
| `m:approveRemote(id, pos)` | 本机玩家选点并确认后取得不可序列化的句柄。pos 为整数 x/y/z 表 |
| `m:receiveRemote(handle, permit)` | 仅当前客户端和当前会话的审批，配合签发方对本次 claim 的一次性裁决。再次检查地面和材料，成功进入 credited |
| `m:remoteStatus(id?)` | 单笔或当前模组当前要塞的列表。行含 id、operation、state、role、reason、retryable、next 等 |
| `m:freezeRemote(id)` | 冻结并保留通知待办，用 freeze 请求重发，人工对账 |
| `m:sendMessage(to,body,opts?)` | 异步普通消息，to 为端点，body 最多 4096 字节。opts.id 为独立的 64 位小写十六进制消息 ID，opts.ttl 为秒数 |
| `m:messageStatus(mid)`、`m:cancelMessage(mid)`、`m:onMessage(key,fn)`、`m:offMessage(key)` | 查询、取消及订阅。送达确认不代表已领取 |

## 传输格式与签发

每条 ASCII 单行，不带换行、空白或转义，最大 1024 字节。固定 18 字段、17 个竖线。签名覆盖前 17 字段及其中的 16 个分隔符。拒绝多余字段、未知类型、版本、状态或脱离绑定的报文。正式连接须使用经认证的端点会话和加密通道。签发端校验账户、设备及要塞归属。测试模式 service 必须以 `test.` 开头，正式配置拒绝这个前缀，使用独立密钥。

```text
AWX1|kind|service|kid|mod|delivery|direction|sender|source|recipient|target|manifest|state|issued|expires|session|message|sig
```

- service、kid、mod、sender、recipient 匹配 `[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}`。sender 和 recipient 为不同的注册端点。source 和 target 为各自 `aw.fortressIdentity().id`，必须不同。mod 为 AW 登记 ID。
- delivery、source、target、manifest、session、message 均为 64 个小写十六进制字符。服务端为每个单向交付生成独立随机 delivery。direction 为 forward 或 reverse，每一方向分别填写实际发送与接收人。展示编号不进入身份映射。同号异内容拒绝。message 用于传输去重，重新签发沿用 delivery。
- 唯一货单为 `{"format":1,"type":"BAR","material":"INORGANIC:IRON","objects":1,"units":1,"dimension":150,"quality":0,"wear":0}`。按字段顺序生成 ASCII `1/BAR/INORGANIC:IRON/1/1/150/0/0`，SHA-256 为 `252d828f7711d507f684245a69fe96c4c21f10760e5f4096cd7f0f1288858b82`。禁止转发物品编号、坐标、材质索引、句柄、日志和存档。
- issued 和 expires 为无前导零的十进制 Unix 秒（1 至 9999999999），issued ≤ 当前时间 < expires。寿命 1 至 300 秒，permit 最多 15 秒。校准时钟。签发消息使用 [RFC 8032 Ed25519](https://www.rfc-editor.org/rfc/rfc8032.html#section-5.1) 原文签名，公钥 32 字节、签名 64 字节，均用小写十六进制。轮换时显式切换受信 kid 和公钥，旧凭证失效，请用同一 delivery 续签。撤销时禁用该配置并暂停未完成操作。生产私钥只留在签发服务。
- 端点请求 sig 仅为 `-`，属于经认证会话上的本地核验声明。服务必须核对身份、订单和状态。客户端绝不将这些请求作为服务签名。单机可修改，协议无法证明存档从未修改，无法同时提交两份存档。

| 动作 | 端点请求 kind / state | 服务签名 kind / state |
|---|---|---|
| 创建单向交付 | 服务创建并绑定参与者 | order / reserved，绑定发货会话 |
| 扣货已核实 | debit / released | grant / released，允许目标预检 |
| 实物领取裁决 | claim / claimed | permit / claimed，回显这次 claim 的 session 和 message |
| 收货已核实 | receipt / complete | confirmed / complete，交回来源端 |
| 查询或恢复 | query / query | status / 当前状态，或 frozen / frozen |
| 异常或分叉 | freeze / frozen | frozen / frozen，双方持久暂停 |

签发方必须以数据库事务裁决唯一领取并锁定端点、设备、会话、消息编号。同请求幂等；失联、超时和换设备不会解锁。permit 过期后保留占用并转人工核对。其他凭证允许同号续签。已冻结则优先返回冻结通知，不能批准新领取。接收端仅在玩家确认后请求最后裁决，收到最新许可立即提交，断线丢弃许可。领取请求已获仲裁后发生的争议按人工对账处理。已扣货不自动退款或换号。

## 错误处理

- `offline`、`adapter_missing`、`adapter_version`、`untrusted`、`wrong_binding`、`unsupported_host` 要求先检查启用状态、组件、信任、端点与宿主。
- `invalid_wire`、`protocol_version`、`invalid_signature`、`expired`、`invalid_manifest`、`operation_conflict`、`wrong_state` 拒绝本次报文。过期只重新请求签名。
- `approval_required`、`claim_required`、`save_required`、`not_found` 检查玩家确认、唯一裁决和保存重载顺序。
- `ledger_full`、`ledger_busy`、`ledger_corrupt`、`ledger_changed`、`ledger_io`、`write_failed`、`rollback`、`uncertain`、`frozen` 停止实物操作并保留原始记录。其他物品拒绝码沿用本地交付接口。

## 启用、隔离与恢复

参阅同包 [MESSAGING.md](MESSAGING.md) 的玩家配置示例。安装根目录指 DFHack 的 `dfhack.filesystem.getBaseDir()`。单独下载并核对可选组件，放入根目录，按本地信任清单写入 `anvilweave-relay-v1.conf`。每个安装目录选一个可信服务与一个要塞绑定。配置缺失即关闭。切换信任前处理未完交易并关闭游戏。测试与正式环境不得复用密钥、服务实例或目录。

```text
AWC1|test|test.qa|k1|PUBLIC_KEY|A|FORTRESS_ID|DLL_SHA256|relay_parcel=delivery,relay_inbox=messages
```

`delivery` 包含该模组的普通通信和交付权限，`messages` 仅允许通信。只有列出的模组可以接入。当前适配器为 Windows x64 DFHack 53.17-r1/r2。测试适配器仅处理 test.*。live 模式须自行部署经认证的服务及可信本机适配器，现阶段没有可供玩家连接的生产服务。适配器在本机写入 `aw-relay-online.txt`，一行 `service|endpoint|unixSeconds`，6 秒内有效。心跳仅表示本机传输在线，无法替代签名。

- 服务端收到请求后先核对认证会话的端点、设备、要塞、模组、角色和订单绑定，再处理幂等状态转换。请求的 message 不能跨动作复用，重启后重新取请求。已签发的 order 绑定来源会话，跨会话不可迁移已作出的发货决策。若尚未扣货，可取消本地预留并由服务端人工核对后终止原订单。
- 来源执行 `bindRemote → dispatchRemote → 保存并重载 → verifyRemote → remoteRequest(id,'debit')`。发给签发方，目标得到 grant。目标执行 `checkRemote → importRemote → 玩家选点确认 → approveRemote → remoteRequest(id,'claim')`。服务端此时检查是否冻结并原子锁定唯一领取，返回 permit。立即调用 `receiveRemote(handle,permit)`。保存并重载，执行 `verifyRemote → remoteRequest(id,'receipt')`。来源用 `importRemote(confirmed)` 完成确认。
- 预留仅软锁库存。落点、物品、作业和禁令在提交时再查。已核实的 debit 与 receipt 可离线取回，实际签发、唯一领取、状态裁决和跨端确认必须在线。批准句柄仅在本次本地客户端有效，停用和切档后失效。已观测断线会丢弃待用批准。签发后若状态发生变化，立即推送 frozen，已在途的不可撤销许可需按争议核对。请勿把回执到达当作物理入库。
- 本机操作号是 `awx1.` 加上 `AWX1|service|mod|delivery|direction|sender|source|recipient|target|manifest` 的 SHA-256 小写十六进制。跨服、跨模组、换向均使用独立交付编号。仅凭消息 ID 不得创建新交付。原展示号可以重复。
- 同安装旧日志 `anvilweave-delivery-v1.log` 继续负责来源侧本机扣货。接收端只写本地站点记录与 `anvilweave-remote-v1.log` 和 `.tip`，不导入来源端日志。进程锁防止同一目录并行写。每份远端日志最多 8 MiB、256 个全局交付身份，预留约 2 MiB 处理未完操作。没有自动压缩或清理。检测到损坏、容量不足或不明结果时保留现场，先停止实物操作。
- 观察到冲突后远端状态为 frozen，`notice=true` 表示仍需服务确认。重载时安全检查只检测交付分叉并安排冻结通知，绝不自动执行扣货和入库。适配器在 [AWM1](MESSAGING.md) 同名通道的 `.freeze` 单槽读取 AWX1 请求并在服务端持久冻结后写回 `.frozen` 签名，失败后继续重送。可手动使用 query 与 freeze 核对。日志本身无法读取时，需由服务端按端点暂停并人工查看备份，禁止删日志重试。
- 运行 `anvilweave remote relay_parcel` 查看脱敏状态。仅信任已审查的本地模组与组件。同进程 Lua 可直接访问游戏，模组 ID、文件来源检查和句柄主要防止正常模组误用。对端完全复制整个安装、账号和私钥的情况需要服务端处理。签发方无法判断玩家是否自行修改了单机物品。

## 服务交接

配套测试套件的 `relay/vectors.json` 固定测试时间和公钥，提供 6 种签发消息、5 种端点请求、19 个拒绝样本及 4 个签名正确但绑定不符的样本。测试私钥只在测试服务生成。向量中的示例公钥不代表玩家信任。具体数据库事务及签发失败码见测试套件的 `relay/README.md`。本协议不规定真实服务的 URL、账户令牌、价格或订单 UI。

## English

AWX1 is opt-in and separate from local tickets. Check both the API flags and the active player's binding. A grant permits review only. Ask the player to approve a local tile before requesting an exclusive permit. The service must serialize claims, retain unresolved claims across timeout, authenticate every request and persist freezes before acknowledging them. Do not retry inventory actions. Verify both sides after separate save/reload cycles. See the independent test kit for canonical vectors and the reference authority.
