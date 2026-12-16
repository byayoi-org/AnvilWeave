# AWX2 批量交付 · 本地签发与服务端协议

AW Relay Test Service 1.1.2 · Python 3.12 · cryptography 50.0.2

供任意使用 AW 批量交付接口的模组联调。先看 [AWX1 测试环境及错误码](README.md)，两端继续使用 AW Relay 1.0.0 DLL、AWC1 的 delivery 权限和 AWM1 心跳。SDK 的 CARGO.md 给出游戏侧接口，在本测试包内名为 CARGO-API.md。

**工具只接受 test. 开头的本地测试实例。** CLI 把传入的端点和设备名当作已认证的本机通道。能运行 CLI 或写入测试目录的人可以控制整个模拟服务。不要将 CLI、数据库或消息槽开放给网络。正式服务须自行验证账户、设备、模组和要塞归属，使用经认证的加密传输、事务和独立的生产密钥。

## 跨协议冻结

1.1.1 在新建、续签及授权前检查同一绑定在 AWX1 和 AWX2 的冻结状态，包括重放已授权请求。存在冻结记录时暂停新的实物操作，先核对双方日志。查询、冻结通知和已发生操作的回执仍可用于对账。此前发出的离线授权无法通过模拟服务即时撤回，客户端需要单独执行过期和本地冻结检查。

## 最快验证

在解压后的 relay 目录启动 PowerShell。将 $py 设置为已安装 cryptography 的 Python 可执行文件。新建测试目录，避免混用正在处理订单的服务。

```powershell
$work = Join-Path ([IO.Path]::GetTempPath()) ('awx2-' + [guid]::NewGuid().ToString('N'))
& $py -B ./test_cargo.py --work $work Vectors
& $py -B ./test_cargo.py --work $work
& $py -B ./test_relay.py --work $work
```

第一条测试只验证 [公开签名向量](cargo-vectors.json) 和业务输入，无需服务数据库。完整 AWX2 测试覆盖三块铁锭、三铁两铜、五行八件、预检、正文恢复、混用旧票、并发抢领、许可超时、提交中断、丢失冻结确认和旧库在途升级。AWX1 另有原始 14 项测试。上述命令不启动游戏，不验证游戏中材料的可用性。

## 签名与正文

每个 AWX2 帧为一行可打印 ASCII，最多 1024 字节。18 个非空字段以竖线分隔。前 17 个字段及其间 16 个竖线的原始字节作为 Ed25519 消息，不附加换行。字段 18 为 128 位小写十六进制字符，端点请求固定写单个减号。请求只能通过已认证通道提交。协议帧字段长度和时间规则沿用 [AWX1](../sdk/REMOTE.md)。

```text
AWX2|kind|service|kid|mod|delivery|direction|sender|source|recipient|target|manifest|state|issued|expires|session|message|sig
```

manifest 为规范正文的 SHA-256 小写十六进制摘要，正文单独保存与传递。以三铁两铜为例，以下行不含代码块末尾的换行。

```text
2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0
```

摘要为 `6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da`。正文最多 512 个 ASCII 字节，第一段为 2，随后 1 至 5 行规格，用分号分隔。每行依次为 type、material、objects、unitsPerObject、dimensionPerObject、quality、wear。各行和总计均为 1 至 8 个独立实物，每件只有 1 个单位，品质和磨损均为 0。无前导零、空白、重复行或未知字段。按 type 再按 material 的 ASCII 升序排列。以下 30 种是签名编码可识别的材料。两端仍须检查各自运行时能力及 RAW 等价性。

| type | material | dimensionPerObject |
|---|---|---|
| BAR | INORGANIC:BRASS | 150 |
| BAR | INORGANIC:BRONZE | 150 |
| BAR | INORGANIC:COPPER | 150 |
| BAR | INORGANIC:GOLD | 150 |
| BAR | INORGANIC:IRON | 150 |
| BAR | INORGANIC:LEAD | 150 |
| BAR | INORGANIC:NICKEL | 150 |
| BAR | INORGANIC:PLATINUM | 150 |
| BAR | INORGANIC:SILVER | 150 |
| BAR | INORGANIC:STEEL | 150 |
| BAR | INORGANIC:TIN | 150 |
| BAR | INORGANIC:ZINC | 150 |
| BOULDER | INORGANIC:BASALT | 1 |
| BOULDER | INORGANIC:GALENA | 1 |
| BOULDER | INORGANIC:GRANITE | 1 |
| BOULDER | INORGANIC:HEMATITE | 1 |
| BOULDER | INORGANIC:LIMESTONE | 1 |
| BOULDER | INORGANIC:LIMONITE | 1 |
| BOULDER | INORGANIC:MAGNETITE | 1 |
| BOULDER | INORGANIC:MALACHITE | 1 |
| BOULDER | INORGANIC:MARBLE | 1 |
| BOULDER | INORGANIC:SLATE | 1 |
| ROUGH | INORGANIC:EMERALD | 1 |
| ROUGH | INORGANIC:RUBY | 1 |
| ROUGH | INORGANIC:SAPPHIRE | 1 |
| WOOD | PLANT:BIRCH:WOOD | 1 |
| WOOD | PLANT:MAPLE:WOOD | 1 |
| WOOD | PLANT:OAK:WOOD | 1 |
| WOOD | PLANT:PINE:WOOD | 1 |
| WOOD | PLANT:WILLOW:WOOD | 1 |

AW 1.49.0 使用第二代目录。按 type 和 material 的组合匹配，数组序号不可作协议位号。发货前取来源 send、目标 receive 和签发方支持清单的交集。原五项的正文和摘要不变。历史识别 history 与当前 RAW 的 recognize 分离。每行 catalogGeneration 是首次支持代际，manifest.catalogGeneration 取各行最大值，不参与签名。

扩展材料写入前请备份双方存档和独立账本。第二代货单的本地 AWX2 明细使用 C2: 前缀，受原哈希链保护。第一代和无标记候选记录仍按规范完整核验。ledger_catalog_newer 表示需要更高代际，保留原件，恢复兼容的 AW 后重启。不要清空、改写或换单补发。旧版 1.48.1 不识别扩展行，可能报 ledger_corrupt，该错误也可能是真实损坏。


`cargo.canonical(text)` 可把仅含 lines 的业务 JSON 转成正文。本地参考工具接受最多 4096 个 ASCII 字节，先拒绝重复键、未知字段、非整数和超限输入，再合并相同规格。type、material、objects 必填，其余字段可省略，提供时必须等于标准值。`cargo.digest(body)` 只接受已经规范的正文。签名验证使用 `issuer.verify(wire, now, service, trusted, body=body)`，其中 trusted 为玩家已确认的 kid 到公钥的映射。验证签名后仍须核对原订单、参与方、角色和会话。业务 JSON、校验和、普通消息和单独一张 grant 都不构成实物许可。

## 运行双端示例

双方和服务都明确支持 AWX2、全部规格及限额后才发起。来源和目标同用 relay_cargo 演示模组。分别把两套游戏根目录设置为 $gameA 和 $gameB，两端要塞 ID 来自公开接口，示例使用 $fortA 和 $fortB。只在全新测试服务初始化一次，重新连接沿用原 $srv。

```powershell
$srv = Join-Path $work 'authority'
$public = & $py -B ./issuer.py --root $srv init test.qa k1
if ($LASTEXITCODE -or $public -cnotmatch '^[a-f0-9]{64}$') { throw 'Initialization failed' }
& $py -B ./issuer.py --root $srv bind A devA $fortA
if ($LASTEXITCODE) { throw 'A binding failed' }
& $py -B ./issuer.py --root $srv bind B devB $fortB
if ($LASTEXITCODE) { throw 'B binding failed' }
& $py -B ./adapter.py --root $srv --channel relay_cargo A devA $gameA --channel relay_cargo B devB $gameB --watch
```

按 [AWM1 设置指南](../sdk/MESSAGING.md) 在隔离副本上手动配置信任、DLL 摘要和 `relay_cargo=delivery`，两端使用上面生成的公钥。勿重复初始化。保持适配器运行。另开一个终端使用同一个 $srv、$py 和 relay 目录。所有 CLI 命令仅在退出码为 0 时读取标准输出，失败时退出码 2，错误码写在标准错误流。输入使用完整字符串参数，不把报文当命令执行。

```powershell
function Invoke-CargoAuthority {
    $output = & $py -B ./issuer.py --root $srv @args
    if ($LASTEXITCODE) { throw 'Authority declined the request' }
    return $output
}

# 每个方向的编号只生成一次，重试必须复用该编号。
$id = & $py -B -c 'import secrets;print(secrets.token_hex(32))'
$body = '2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0'
# $sessionA 取自 A 的 m:relayStatus().session
$offer = Invoke-CargoAuthority offer relay_cargo $id forward A B $sessionA $body
$bodyB = Invoke-CargoAuthority body B devB $id
# B 对 offer 和 bodyB 完成 m:preflightCargo 并发出 $ready
$order = Invoke-CargoAuthority request B devB $ready
# A 绑定货单，确认发货并存盘重载核实后发出 $debit
$grant = Invoke-CargoAuthority request A devA $debit
# B 验证 grant 并导入。玩家确认落点后由程序自动完成下面的限时申请和提交。
$permit = Invoke-CargoAuthority request B devB $claim
# B 入库并保存重载核实后发出 $receipt
$confirmed = Invoke-CargoAuthority request B devB $receipt
# A 导入 confirmed。两端可随时用本端的 query 和 freeze 查询或冻结。
$status = Invoke-CargoAuthority request A devA $query
```

CLI 的 offer 代表签发服务内部的订单建立操作。真实服务从认证状态获得来源端点与会话，并验证双方对同一订单和能力范围的同意。客户端不能自行选择其他发件人的身份。B 使用 m:preflightCargo 验证完整正文、材料和每个落点。不得在普通消息回调中自动创建物品。发送端和接收端各需一次本地确认和一次保存重载。许可最长 15 秒，实际客户端须程序化传递并立即提交，勿依赖手工抄写。

## 持久化和状态机

| 服务收到 | 允许的状态 | 返回的签名消息及约束 |
|---|---|---|
| 新建 offer | 新交付，或相同路由与原 A 会话的 offered / reserved | offer / offered，持久保存规范正文、原 A 会话、预检挑战号及 300 秒期限 |
| B 的 ready / ready | offered 或 reserved | order / reserved。message 回显 offer.message，session 写回原 A 会话，期限不超过原 offer |
| A 的 debit / released | reserved 或 released | grant / released。证明仅在 A 重载核实后提交，可按原编号续签 |
| B 的 claim / claimed | released，或完全相同的已裁决请求 | permit / claimed。回显本次 claim 的 message 和 session，锁定设备、会话、请求号及首次裁决时刻 |
| B 的 receipt / complete | claimed 或 complete，领取设备一致 | confirmed / complete。允许保存重载后的新会话提交和重复取回 |
| 任一方 query / query | 任意 | status 和当前服务状态。冻结时只返回 frozen / frozen |
| 任一方 freeze / frozen | 任意 | frozen / frozen，保留已产生的领取和完成证据，双方转人工核查 |

- 预检时 B 的 ready 使用自己的当前 session，message 必须回显 offer.message。重复 offer 在有效期内复用原挑战号与期限。若超时且尚未提交扣货证明，保留原交付号、路由、会话和正文，请求新 offer 并重新预检。已发生物品动作时仅重取核实证明或查询。若 A 在发货前更换会话，保留原单并先核对。
- 所有服务裁决在 SQLite 立即事务中读取状态、检查请求号、写入结果并提交。正常返回发生在提交之后。领取重发以初始许可截止时刻为准。到期、断网、进程重启或更换设备均不能重新开放领取。旧版本与新版本共用交付编号、请求号、签发密钥和绑定表。首次有效的 AWX2 offer 在同一事务内增加 cargo 表，不覆写旧单和在途许可。禁止用 AWX1 编号创建 AWX2 货单，反向交付另用独立编号。
- 每次传输可另附原正文，或由任一已绑定端点通过 body 取回。验证时重算摘要，缺失或不一致停止处理。签发数据库的正文丢失或损坏时仍可查询或上报冻结。不得替换正文、重置数据库、把多行拆为旧票或用新号绕过冻结。
- 服务优先处理冻结。普通 AWM1 发件槽只传递不透明数据。独立的 .freeze 槽支持 AWX1 和 AWX2，适配器检查端点、通道与模组后提交，收到已提交的签名结果才写 .frozen。断线后补报，丢失应答可重试。冻结后同一服务、模组和任一相关端点的新单也受阻。已发出的短时许可可能仍在途，需要人工对账。
- 旧 AWX1 客户端继续按原 order 接口处理单件铁锭。任一端缺少 AWX2 支持时关闭批量功能。不要让旧签发程序并发打开新服务数据库，主机升级前应先停服并备份。

## 错误码与向量

| 错误 | 处理 |
|---|---|
| invalid_manifest、invalid_quantity | 修正业务输入。收到非法正文或摘要不符时停用该报文 |
| manifest_required | 从受认证服务按原交付号重取。数据库原文丢失时冻结并人工核对 |
| preflight_required、preflight_mismatch | 不签发。复核 B 端预检、挑战号与完整路由 |
| expired、session_conflict、message_conflict | 核对会话、时钟和已处理记录。不可续用旧审批 |
| frozen、claim_conflict、claim_expired、committed | 停止实物操作，查询现有结果并核对，禁止重新编号或自动退款 |

其他错误沿用 [AWX1](README.md)。固定向量含 7 类已签回复、6 类认证请求、18 条拒绝报文、4 条签名成立但绑定错误的 grant、29 条非法正文及 3 条合法但与原摘要不同的正文。additional 包含三铁、八锭、花岗岩、红宝石、橡木和五行八件的有效签名。仅有固定公钥，按向量的 now 时间复验，不接入运行中的授权链。

本机工具不模拟公网、账户认证、真实玩家选择或游戏存档，也不能证明本地物品绝对可信。生产房主程序应当对每笔请求核对身份、模组权限、订单状态、重复消息、冻结优先级和完整货单。仅重试传输，不自动重放物品动作。
