# AWX1 模拟签发方与 AWM1 测试适配器

批量交付与跨协议冻结测试见 [AWX2 联调与服务端约定](CARGO.md)。

这套工具用于两套独立游戏目录的受控联调。只接受 `test.` 前缀的服务实例。测试服务通过 CLI 接受命令，把调用者指定的设备和端点当成已认证的本地测试通道。**任何能执行命令或写入测试目录的人都可以控制这套测试服务。不得把 CLI、文件槽或测试数据库暴露到公网。** 正式服务需自行实现受认证、加密、可撤销的端点连接。

本目录不包含生产密钥、游戏存档、私人账户或运行中的服务。模拟签发密钥只在初始化时生成，并存入测试服务目录。每个独立游戏目录只配置公开验证密钥。测试账号绑定、商队及订单玩法不在这里实现。

## 准备

使用 Python 3.12 与 `cryptography`，本轮测试版本为 50.0.2。Python 和依赖安装在测试机上，一般离线模组用户无需安装。下面的 PowerShell 命令以本目录为当前目录。请把 `$py` 设为本机 Python 可执行文件。使用专用的可写目录存放测试数据，勿放在游戏安装目录、模组或存档中。

```powershell
$work = Join-Path ([IO.Path]::GetTempPath()) ('awx-test-' + [guid]::NewGuid().ToString('N'))
& $py -B ./test_relay.py --work $work
$srv = Join-Path $work 'authority'
$public = & $py -B ./issuer.py --root $srv init test.qa key1
if ($LASTEXITCODE) { throw 'Test authority initialization failed' }
```

`test_relay.py` 只创建临时目录，运行 14 项测试并清理本轮临时数据。覆盖正反例、两个会话竞争、同号异内容、反向交付、密钥替换、过期、提交前失败、服务重启、通知丢失与冻结。它不运行游戏。要重复演练同一交易，请复用同一个 `$srv`，新建目录会丢失以前的裁决。

## 端点与普通消息

将 `$a`、`$b` 设为两个独立的测试游戏根目录，`$fortA`、`$fortB` 分别取自两端的 `aw.fortressIdentity().id`。仅在玩家已显式选择测试服务并核对公钥、组件及权限后启用。端点名与设备名均为普通测试标识，不能充当生产认证凭证。

```powershell
& $py -B ./issuer.py --root $srv bind A deviceA $fortA
& $py -B ./issuer.py --root $srv bind B deviceB $fortB
& $py -B ./adapter.py --root $srv --channel relay_parcel A deviceA $a --channel relay_parcel B deviceB $b --channel relay_inbox A deviceA $a --channel relay_inbox B deviceB $b --watch
```

在独立终端运行适配器。去掉 `--watch` 时每次仅处理一轮。连续模式每轮后等待 200 毫秒，按 Ctrl+C 退出。退出后本机心跳很快失效。只测消息时可以省去两个 `relay_parcel` 通道。服务对每个端点、设备和要塞 ID 施加唯一绑定。完全相同的重复登记成功，冲突登记失败。测试时每个游戏根目录、端点分别只绑定一个设备，单个通道只运行一份测试适配器。

心跳文件 `aw-relay-online.txt` 内容为 `service|endpoint|unix_seconds`。心跳仅表示本机测试适配器最近完成了一轮轮询，不授予入库权。各通道文件位于对应安装目录。文件名为 `awm-<channel>.<suffix>`，其中 channel 为 ASCII 文本 `AWM1|service|mod|endpoint|fortress` 的 SHA-256 小写十六进制摘要。下列内容均为无换行的 ASCII 数据。

| 后缀 | 写入方 | 约定 |
|---|---|---|
| `.out` | AW | `AWM1|service|mod|sender|source|recipient|-|id|issued|expires|bodyhex`，正文 1–4096 字节，编码为小写十六进制 |
| `.ack` | 适配器 | 数据库提交后返回 `AWM1|id|acked`。确认传输层已接管，接收端可能尚未上线 |
| `.in` | 适配器 | 将 out 的第 7 字段替换为注册的目标要塞 ID。仅当槽为空时发布，AW 消费后删除 |
| `.freeze` | AW | 单条 AWX1 的 freeze 请求，校验服务、模组与绑定，拒绝其他请求 |
| `.frozen` | 适配器 | 事务提交后送回签名的 frozen。AW 清理请求，丢失时重发同一请求 |

消息寿命 1–86400 秒，待处理容量每个服务、模组和接收端 128 条，每个通道每轮至多接收一条并投递一条。已受理消息按服务、模组、发送端与消息号去重。保留同一条原文重试，异文冲突时保留首条。断线期间的有效消息保存在测试数据库。中断时可能重复投递，接收端应持久去重。正文只作为数据处理，即使它本身为合法的 AWX1 报文也不调用签发服务。

## 实物消息

公开 Lua 接口、逐字段限制和错误说明见 SDK 的 `REMOTE.md`。以下为本地 CLI 对应关系。输入、输出均为一条 AWX1 文本。只有退出码为 0 时可以使用标准输出。出错时退出码为 2，错误码写入标准错误。将对应 Lua 操作返回的原文作为单个参数传入，不执行收到的文本。所有订单先由服务账本生成并绑定单向交付编号，正式服务端应在自己的事务里生成随机编号并保存其与订单方向的对应关系。

```powershell
# 创建新交易时生成一次，重试和重新连接必须沿用同一个 delivery
$delivery = & $py -B -c 'import secrets;print(secrets.token_hex(32))'
# A 端当前客户端 m:relayStatus().session 为 $sessionA
$order = & $py -B ./issuer.py --root $srv order relay_parcel $delivery forward A B $sessionA
# A 在本地确认、扣货并保存重载和核验后导出 $debit
$grant = & $py -B ./issuer.py --root $srv request A deviceA $debit
# B 验证导入 grant，玩家确认落点后生成 $claim
$permit = & $py -B ./issuer.py --root $srv request B deviceB $claim
# B 保存重载并核实实物后生成 $receipt
$confirmed = & $py -B ./issuer.py --root $srv request B deviceB $receipt
# 两端可分别提交本端生成的 query 或 freeze
$status = & $py -B ./issuer.py --root $srv request A deviceA $query
```

- 服务签发消息按前 17 个字段原始 ASCII 字节作 Ed25519 签名。端点请求的签名字段为 `-`，仅能在受信的端点连接中提交，不能作为授权导入。模拟器只认本地工具约定的设备名。所有普通 AWM1 消息与签发方实物请求分离。
- 同一消息号绑定端点、交付、请求种类和会话。签发服务逐次读取当前状态，绝不在冻结后重播旧许可。请求重连后使用新的消息号，同一交付编号保持不变。重复 debit 可在 released 续取 grant，重复 receipt 可在 complete 续取 confirmed。独立的反向订单需要全新的交付编号，方向为 reverse，端点和要塞按实际发件人与收件人填写。
- 唯一领取在 SQLite 的立即事务内裁决。许可回显 claim 的会话和消息号，最多 15 秒。相同设备、会话和消息的重试只能取回有效期内的同一结果，不延长时间。不同会话或设备不能抢领。期限届满、断线和进程重启均不撤销占用。服务收取同设备重载后的核验回执时允许新会话。
- freeze 优先于后续裁决。双方重连可查询冻结状态。即使已入库仍保留领取与回执记录，交由人工对账。冻结不能撤回正在其他进程执行的提交。正式客户端必须在确认后在线申请并立即使用最新许可，断线、服务不可用或状态不明时暂停。
- `issuer.py --root DIR public` 查看当前公开密钥。测试密钥轮换使用 `issuer.py --root DIR rotate key2` 生成新私钥、替换签发密钥并打印新公钥。先暂停操作，在两端同时更新受信配置，撤销旧公钥并重新验证交付状态。旧消息需按当前状态申请续签，已裁决的领取绝不换号重开。不要将本地 SQLite 文件作为部署包发布。

## 兼容向量和服务端错误码

`vectors.json` 使用固定验签时间与独立测试公钥，无私钥。运行 `test_relay.py` 即可逐条验证。字段 `valid` 为 11 种消息，`requests` 列出只允许由已认证端点提交的 5 种类型。另有 19 条不应接受的签发消息和 4 条密码学校验可通过、但与订单绑定不一致的 grant。验证上下文时应将它们与正例的完整交付绑定对照。

下表是模拟服务的返回值。核心的 Lua 错误码按 SDK 另行定义，部分签名和格式拒绝在核心合并为同一类。

| 服务结果 | 处理 |
|---|---|
| `test_service_required`、`wrong_service`、`untrusted_key`、`key_conflict`、`bad_signature` | 核对测试服务、公钥、密钥 ID 与验签，不能绕过 |
| `invalid_id`、`invalid_message`、`protocol_version`、`invalid_direction`、`wrong_kind`、`invalid_state`、`invalid_manifest`、`invalid_body` | 拒绝输入，修正编码后再提交 |
| `not_yet_valid`、`invalid_time`、`expired` | 核对时钟和有效期。需要续签时沿用交付编号 |
| `binding_conflict`、`wrong_endpoint`、`wrong_mod`、`operation_conflict`、`message_conflict`、`session_conflict` | 核对身份和交付映射，禁止覆盖已有记录 |
| `not_found`、`not_released`、`committed`、`claim_required` | 查询当前状态，不能自动执行实物操作 |
| `claim_conflict`、`claim_expired` | 领取已被占用。保留日志，等待人工核实 |
| `invalid_channel`、`invalid_directory`、`invalid_path`、`queue_full` | 检查通道、路径和积压。只重试传输 |
| `already_initialized`、`not_initialized`、`storage_error` | 检查测试数据库路径、可用空间与数据完整性。禁止用空库重置在途交付 |

## 正式服务需替换的职责

Silk Road 或其他接入方应提供真实的账号、设备和要塞绑定，独立服务实例及密钥管理，经过认证的传输，离线邮箱，状态查询与订阅，持久化全局单向编号、请求去重、唯一领取、冻结仲裁和人工对账。普通消息不能触发签发裁决。每次查询和重试都要先检查冻结记录。服务无法证明单机存档未被玩家修改，也无法与两台机器的本地保存做原子提交。此测试工具不验证公网连接、跨电脑故障、生产认证或密钥托管。
