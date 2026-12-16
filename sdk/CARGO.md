# AWX2 批量交付 · AW 1.49.0 / SDK 0.6.3

供任意已注册客户端使用。标准包离线，沿用 AWC1 和 AW Relay 1.0.0 DLL，现有 delivery 授权范围不变。核心检查 aw.CARGO_API == 1。AWX1、DELIVERY_API、MESSAGE_API 与 REMOTE_API 均保留原行为。AWX1 不接受 AWX2 票据。仅当双方和签发服务明确支持 AWX2 才使用新流程。旧票按原协议办完，禁止降格、替换或拆单。真实玩家认证与传输由接入方负责。

## 公开接口

在当前要塞用自己的 m 调用。联机前，接入方应把本机 protocols、catalog 中可用规格及 limits 发给自己的匹配服务，按双方与服务支持的交集显示功能。AW 不会探测对方目录。能力声明只能用于展示。直到目标端用同一正文预检并回送 ready，来源仍拿不到发货令。没有对方声明时保留原 AWX1 接口，禁止转换已有 AWX2 货单。

异常返回 nil, code, explanation，可附第四项 detail 表，包含 stage、line、index、missing、next、lines 等适用字段，序号从 1 开始。输入都是纯 Lua 值。

| 调用 | 成功结果 |
|---|---|
| m:cargoCapabilities() | protocols、catalog、online、writable、send、receive、reason、limits。表内支持矩阵分 recognize、send、receive。能力不承诺库存 |
| m:cargoStock(filter?,cursor?) | total、available、lines、items、next_cursor。filter 只接受 type、material。每页 64 个本机候选，按数字 id 升序，下一页传上次 next_cursor。数量按全筛选范围统计，非固定快照 |
| m:planCargo(lines) | ok、manifest、selection、lines。ok=false 仍可导出需求。每行 available、missing。manifest 包含 format=2、body、digest、objects、lines。selection 为按规范行顺序展开的本机整数 ID 数组，行内按 ID 排序 |
| m:checkCargo(body,positions) | ok、manifest、lines、positions。每件一个不重复的安全格，按规范行展开的 {x,y,z} 数组。无实物权限 |
| m:preflightCargo(offer,body,positions) | 目标验证报价和落点，返回 ready 请求文本。服务裁决后发给来源 order。此步骤不预占落点 |
| m:bindRemoteCargo(order,body,selection) | 来源验证 order，整批预留，返回 reserved 状态。预留可 m:cancelRemote(id) 取消 |
| m:checkRemoteCargo(wire,body,positions?) | 验签、核对正文和绑定，提供坐标时也验证落点。返回 id、kind、state、role、expires、manifest |
| m:importRemoteCargo(wire,body) | 导入 grant、confirmed、status 或 frozen，返回本地状态。正文重取须使用原编号和摘要 |
| m:dispatchRemote(id) | 玩家明确确认后整批复查并扣货，成功 debited |
| m:verifyRemote(id) | 保存重载后核实整批。来源 released，目标 complete |
| m:remoteRequest(id,kind) | 生成 debit、claim、receipt、query 或 freeze。前两端取证均只重发消息，不重放物品操作 |
| m:approveRemote(id,positions) | 目标在玩家一次确认后取得覆盖整份坐标方案的不透明句柄 |
| m:receiveRemote(handle,permit) | 在原会话立即提交唯一许可，成功 credited |
| m:remoteStatus(id?)、m:freezeRemote(id) | 单笔、列表或冻结结果。AWX2 状态含 protocol、manifest、lines、processed、unknown、remaining、mismatch、failed_index、reason、next、retryable、notice。冻结后只补报和对账 |

## 货单规范

每行 type、material、objects 必填。其余字段在 Lua 组装时可省略，unitsPerObject 固定 1，dimensionPerObject 金属锭 150、其余 1，quality 和 wear 固定 0。只处理普通、未加工或标准单件、无改良和无附加内容的实物。objects 表示独立实物件数。各端独立验证本世界 RAW。以下项以运行时支持矩阵为准。

| type | material | 每件材料量 |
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

自 1.49.0 构建 9067 起，只有本地日志首次进入 debited 或 credited 时仍为无标记第二代记录，才使用当时的旧凭据摘要。完整日志须先通过哈希链、路由、角色、物证与状态转换检查。首次生效的摘要、当前路由和物证按旧格式重算的摘要、存档凭据三者必须一致。后续追加仍写 C2:，同一交付不能退回无标记行。仅有旧预留或授权时，升级后生效的凭据严格使用 C2:。调用方不需要也不能指定凭据格式。

构建 9066 可能将已生效的预览凭据误判为 corrupt_record。升级不会解除已有冻结。发现 frozen、uncertain、rollback 或 corrupt_record 时停止自动重试，保存双方存档、日志、tip 与服务端记录并对账。不要重建凭据、重发实物或单边回档。


输入 1 至 5 行，逐行及总数均为 1 至 8 的 Lua 整数。先按行数限额检查，再按 type 和 material 的 ASCII 升序排序并合并相同规格。拒绝未知字段、非整数、零、负数和越界。正文为 ASCII，最多 512 字节，按下列顺序以分号和斜线拼接，无空格和换行。只接受规范正文，不接受重复行、乱序、前导零或 JSON。业务端如使用 JSON，须在转换为 Lua 表之前拒绝重复键。正文是唯一可传输的货单。禁止发送本机 ID、坐标、原料索引、句柄、存档或账本。

```text
2;BAR/INORGANIC:COPPER/2/1/150/0/0;BAR/INORGANIC:IRON/3/1/150/0/0
```

该正文的 SHA-256 为 `6e10941d865a25578ed3c802905b5c485ab4e284d4d147c9fe6af62f971106da`。签发方在事务中持久保存正文。每次传消息可随附正文或按已认证的交付 ID 重取，必须先核对摘要。正文缺失时停止导入。

## 签发与状态转换

沿用 [AWX1](REMOTE.md) 的 18 个字段、ASCII 1024 字节帧、标识符规则和 Ed25519 签名前 17 字段规则。version 改为 AWX2，manifest 是上述 SHA-256 小写十六进制。消息和交付号分离，受认证端点请求签名字段是减号，不能直接当作服务授权。签发端使用独立签名密钥。客户端仅配置公钥和 DLL 摘要。

1. A 按同一货单提出申请，服务保存完整路由、正文及 A 会话，给 B 签发 offer/offered。B 完成校验后发 ready/ready，session 用 B 会话，message 回显 offer.message。服务核对绑定、期限和状态，签 order/reserved 给 A，回显原 A 会话和原到期时间。
2. A 绑定本机选择，一次确认发货。reserved → debit_pending → debited → 保存重载核实 → released。向服务发送 debit/released，服务给 B 签 grant/released。
3. B 验签导入为 granted。一次本机确认落点，取 claim/claimed，由服务事务锁定领取并回传 permit/claimed，必须回显 claim 的 message 与 session。立即提交，credit_pending → credited → 保存重载核实 → complete。B 发 receipt/complete，服务回 confirmed/complete，A 导入为 confirmed。
4. query/query 查询当前状态，回复 status 或 frozen。失效、断线、切档、身份或货单不符、落点变化均不得强行提交。permit 最多 15 秒，其他凭证最多 300 秒。相同领取请求不延长许可，超时不得重开。授权续签必须同编号同正文。已确认物品变更不得再次执行。
5. 不明结果冻结。freeze/frozen → frozen/frozen，优先于其他裁决，断线后补报。每行 processed 是有物品结果证据的数量，unknown 表示可能已执行，remaining 表示尚未执行。冻结时 mismatch 统计已记成功、当前本机却无法重新核实的件数，不代表一定丢失。failed_index 按规范顺序从 1 计数。中断后以尚未确认的物件为准。取消后若恢复了预留时的存档，可重新查询原单以解除对应的无效预留。遇到部分失败、回档和分叉交给人工核对，禁止擅自补货、退款或新号重发。两份存档没有原子提交保证。普通 AWM1 消息不能触发授权。

常见拒绝码包括 invalid_manifest、invalid_quantity、invalid_request、unsupported_item、material_unavailable、invalid_destination、duplicate_item、reserved、busy、moved、changed、owned、embargo、unverified、operation_conflict、approval_required、claim_required、save_required、offline、permission_denied、unsupported_host、ledger_full、ledger_io、ledger_corrupt、rollback、uncertain、frozen。缺货以 plan 的 ok=false 和逐行 missing 表达。错误恢复同时遵循 REMOTE.md。只可重试传输、查询和安全预检。

## 容量与操作建议

库存和选品仅在请求时扫描。筛选后每页至多 64 件。每次重新汇总，优先按材料过滤，避免逐帧轮询。limits.scan_ms 为 500 毫秒的协作式预算。有宿主时钟时，枚举每 256 项和每批至多 64 件检查耗时，返回 scan_timeout 时不提供部分结果。单次原生调用和排序不能中途抢占。这个预算不适用于落盘、签发或整笔交付。

AWX1 的安装根目录日志保持原格式。AWX2 独立使用 dfhack-config 下的 anvilweave-remote-v1.log 和对应尾部见证，继续使用原 DLL 的独占锁与落盘协议。新日志单行含换行不超过 4096 字节，总计 8 MiB，最多 128 个交付身份。新动作前留出 2 MiB 恢复区和本批最多 20 条记录的空间。ledger_full 时停止新增，不要清空或互相复制日志。升级前备份存档及两套安装记录。旧端只读得懂旧票，已有 AWX2 记录时请继续使用支持 AWX2 的版本。

在游戏中运行 `anvilweave remote 模组ID [交付号]` 查看当前状态。冻结通知走独立通道，临时读写忙时重试。确认后落点失效或许可超时请查询原单。物品未入库也不能自行解除服务端的领取占用。
