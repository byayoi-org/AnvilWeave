# AWM1 普通异步消息 · AW 1.45 / SDK 0.5.0

两个安装目录中的同一模组可以交换短消息。普通通信只需要 `messages` 权限，收件回调不会自动扣货或生成物品。消息送达状态不能换成入库授权。需要受控实物变更时请使用[独立的 AWX1 交付接口](REMOTE.md)。

## 给模组作者

在已注册的客户端 `m` 上调用。使用可选功能时保留原有最低版本，先检查 `aw.MESSAGE_API == 1`。只在确实无法离线工作的模组里声明 `requires={anvilweave='^1.45.0'}`。使用已授权的会话，先登记收件再发送。

```lua
if aw.MESSAGE_API == 1 and m:relayStatus().messaging then
    local ok, why = m:onMessage('inbox', function(e)
        if e.kind == 'message' then m:watch('received', e.id) end
    end)
    if not ok then m:watch('mail_error', why) end
end
```

在发送按钮的本地回调里，持有对方端点 ID 即可排队。连接暂时中断时保留同一条待办。

```lua
local result, code = m:sendMessage('B', 'Ready?', {ttl=300})
if result then m:watch('last_message', result.id) else m:watch('mail_error', code) end
```

不要在读档回调中自动新建一条消息。若业务层需要确认对方已完成操作，请交换自己的回执，并把相应业务 ID 和处理结果落盘。将所有正文视为不可信数据。限制解码体积、字段、类型及嵌套深度，不要用 `load`、脚本执行、命令拼接或自动实物操作处理消息。

| 接口 | 用途 |
|---|---|
| `m:relayStatus()` | `messaging` 表明玩家已经允许通信，`online` 仅表示适配器心跳新鲜。只允许普通通信时 `remote` 为假，`reason` 可能是 `permission_denied`，普通通信仍可用 |
| `m:sendMessage(to, body, opts?)` | 接收端点短 ID，正文 1 至 4096 字节。可选 `opts.ttl` 是 1 至 86400 的整数秒，默认 300。`opts.id` 为 64 个小写十六进制字符，通常省略以生成新 ID |
| `m:messageStatus(id)` | 查询本机发件状态。与发送、取消一样，返回 `{id,state,expires}`。过期由下一轮泵处理 |
| `m:cancelMessage(id)` | 仅 `queued` 可取消。已发给适配器的消息可能已被接收，不能撤回 |
| `m:onMessage(key, fn)` | 登记会话监听，成功返回 true。同键替换。收到 `{kind='message',id,from,source,issued,expires,body}` 或 `{kind='status',id,state,expires}`。每个监听取得独立副本 |
| `m:offMessage(key)` | 取消本客户端的监听，返回是否移除 |
| `m:messagePump()` | 手动推进一次，返回 `{online,sent,received}`。sent 表示本轮已写本地发件槽。自动轮询通常已足够，不要在循环中反复调用 |

所有普通消息接口的异常返回 `nil, code, explanation`。端点、模组、服务和监听键使用 ASCII `[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}`。时间为 Unix 秒。消息 ID 与交付 ID 分离，不同发送请用新 ID。在本地记录保留期内以相同 ID、收件人、正文和 TTL 重试会得到原结果。服务还须持久去重。

### 生命周期与预算

- `queued` 已写入本机队列，`awaiting` 已开始交给传输适配器，`acked` 表示传输服务已接收。另有 `cancelled` 和 `expired`。超时或取消也要通过状态查询核对。传输超时不代表对端从未看到消息。
- 自动调度只在存在待办或监听时运行。全局每 4 个画面帧轮询一个活跃客户端，每轮最多处理一条发件和一条收件，每个客户端最多 8 个监听。网络连接、等待、重试和认证由外部进程处理，游戏线程只做受限本地读写和回调。请将配置和消息目录放在本机磁盘，避免网络映射盘。
- 每个渠道最多 16 条待发，128 条发件记录和 128 条未过期收件去重记录。发件终态保留到原到期时间后至少 300 秒，收件去重覆盖有效期。容量满时施加背压。不要删除已提交记录来腾出空间。
- 切档、停用或绑定改变会撤销旧监听。重载后重新登记监听，或调用发送、查询、手动推进来恢复原渠道待办。只有正确的模组、服务、端点和要塞才能访问对应渠道。接收顺序不代表业务顺序。监听需要同步返回，失败的监听会被移除。
- 接收端有监听成功返回后，先写去重记录，再删除收件槽。若在回调完成与落盘之间崩溃，事件可能再次到达。业务层须按发送方和消息 ID 幂等处理。切勿依靠普通消息实现精确一次实物变更。

## 玩家主动启用与本地双目录测试

离线标准包无需安装组件。下面仅用于两套隔离测试副本。准备 Windows x64、DFHack 53.17-r1 或 r2、AW 1.45 标准包和两端各一份 `relay-inbox` 示例。使用原版 `relay-inbox` 命令无需勾选任何交付权限。

1. 在每个测试要塞运行 `lua print(reqscript('anvilweave').fortressIdentity().id)`，将两端的结果分别存为 `$idA`、`$idB`。用 `lua print(dfhack.filesystem.getBaseDir())` 确认两个独立目录 `$A`、`$B`。关闭两套测试游戏。
2. 从可信的独立组件包取出 `awrelay.dll`，先对照发布方提供的 SHA-256，再分别放进两个根目录。让 `$dllHash` 等于确认过的 64 位小写十六进制摘要。不要自动信任新下载的库。
3. 在测试适配器目录下运行以下 PowerShell 示例。将 `$py` 指向装有 `cryptography` 的 Python。测试数据库和私钥只放在服务专用目录 `$srv`，不要复制至客户端。请使用空白测试目录，已有配置时合并权限并保留原绑定。

```powershell
$srv = Join-Path ([IO.Path]::GetTempPath()) ('awm-test-' + [guid]::NewGuid().ToString('N'))
$public = & $py -B ./issuer.py --root $srv init test.qa k1
if ($LASTEXITCODE -or $public -cnotmatch '^[a-f0-9]{64}$') { throw 'Issuer initialization failed' }
foreach ($peer in @(@('A','devA',$idA,$A), @('B','devB',$idB,$B))) {
    $endpoint,$device,$fortress,$base = $peer
    $cfg = Join-Path $base 'anvilweave-relay-v1.conf'
    if (Test-Path -LiteralPath $cfg) { throw 'Keep the existing player configuration' }
    $actual = (Get-FileHash -LiteralPath (Join-Path $base 'awrelay.dll') -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -cne $dllHash) { throw 'Relay checksum mismatch' }
    & $py -B ./issuer.py --root $srv bind $endpoint $device $fortress
    if ($LASTEXITCODE) { throw 'Binding failed' }
    $line = "AWC1|test|test.qa|k1|$public|$endpoint|$fortress|$dllHash|relay_inbox=messages"
    [IO.File]::WriteAllText($cfg, $line, [Text.Encoding]::ASCII)
}
& $py -B ./adapter.py --root $srv --channel relay_inbox A devA $A --channel relay_inbox B devB $B --watch
```

4. 保持测试适配器运行，启动两套游戏再分别加载测试要塞。B 运行 `relay-inbox listen`，A 运行 `relay-inbox send B "Ready?"`，用返回的 ID 执行 `relay-inbox status 消息ID`。B 在 `anvilweave ui debug relay_inbox` 查看发送人、字节数与消息 ID。
5. 如需分别授权实物示例与普通示例，配置最后一栏可写成 `relay_parcel=delivery,relay_inbox=messages`。只收发消息时保留最小权限。要关闭通信，先退出游戏并停止外部适配器，再把配置文件移至安全的备份目录，保留日志与队列。适配器仅允许本地测试，不应暴露到公网。

## 实现替换适配器

文件边界固定在当前安装的 `dfhack.filesystem.getBaseDir()`。一个目录对应一个已注册端点，由一个 AW 实例持有独占锁。每个传输渠道只运行一个外部读写方。所有文件按 ASCII 字节处理，无 BOM、末尾换行或转义。

- `aw-relay-online.txt` 为 `service|endpoint|unix秒`。同一服务与端点，时间不超前且在 6 秒内有效。掉线后停止刷新。心跳只表示传输可用性。
- `channel = hex_lower(SHA256(ASCII("AWM1|service|mod|endpoint|fortress")))`，各字段替换为本机的实际标识。文件采用 `awm-<channel>.out`、`.ack`、`.in` 三个单槽。AW 专用的 `.q0` 和 `.q1` 保存两代队列索引与正文，大小各不超过 192 KiB，传输方不得修改。正文采用十六进制编码，磁盘上的内容可还原，勿传密码和令牌。
- 游戏写 `.out`，服务端核验连接所属服务、模组、端点、来源要塞、收件端点、消息 ID、有效期和长度。按 `(service,mod,sender,id)` 唯一去重，同号异文拒绝。先持久入队，再由适配器原子写 `.ack`，内容为 `AWM1|id|acked`。游戏写入确认记录后删除发件与确认槽。丢失确认时按完全相同的消息重发确认。
- 适配器解析收件端最新有效绑定，用收件要塞 ID 替换 target。把完整消息写入收件目录的临时文件，再以不覆盖方式原子发布至 `.in`。游戏删除该槽后才能进入下一条。投递与服务持久化可能分开完成，允许重投，禁止在原槽未清空时覆盖。
- 服务端拒绝已过期、来源绑定不一致或错误格式。新适配器要自行实现加密认证、撤销、离线邮箱和持久去重。测试版 CLI 不具备正式网络身份认证能力。普通消息和签发服务必须分开处理。

```text
AWM1|service|mod|sender|source|recipient|target|id|issued|expires|bodyhex
```

单行最多 9216 字节。source 是 64 位小写十六进制要塞 ID，target 在出站时为 `-`，入站时为 64 位目标要塞 ID。id 为 64 位小写十六进制，issued 与 expires 是不带前导零的 1 至 10 位 Unix 秒，有效条件为 `issued <= now < expires`，寿命最多一天。bodyhex 为 2 至 8192 个小写十六进制字符，长度必须是偶数。

## 错误处理

| 错误码 | 处理 |
|---|---|
| `offline`、`permission_denied`、`wrong_binding`、`untrusted` | 检查玩家授权、模组 ID、服务和当前要塞绑定。已授权但暂时断线可继续本地排队 |
| `adapter_missing`、`adapter_version`、`unsupported_host` | 检查组件文件、摘要、宿主兼容性，保持离线功能 |
| `ledger_busy`、`ledger_io` | 检查另一游戏进程和本地锁，勿复制或修改账本 |
| `not_registered`、`no_fortress`、`identity_unavailable` | 检查登记与当前要塞身份 |
| `invalid_message`、`invalid_listener` | 检查标识、TTL、字节数、格式或回调类型 |
| `message_conflict`、`message_missing`、`message_committed` | 检查是否复用了编号、查错渠道或已开始发送 |
| `queue_full` | 等待服务确认、记录到期或减少监听，勿无限重试 |
| `mailbox_io`、`mailbox_corrupt` | 保留本机队列，检查权限、可用空间和文件完整性 |
| `scheduler_unavailable`、`reentrant` | 等待可调度的帧，退出当前回调或迁移后再操作 |

## English

AW 1.45 provides opt-in messaging independently of item delivery. Check `aw.MESSAGE_API == 1` and `m:relayStatus().messaging`. Subscribe with `m:onMessage(key,fn)` in each loaded session. Send 1–4096 opaque bytes using `m:sendMessage(endpoint,body,{ttl=300})`. Check `m:messageStatus(id)` for transport acceptance. Only queued messages can be cancelled. The local adapter exchanges single-slot AWM1 files, while network activity runs outside the game. Deduplicate persistent effects by sender and message ID. Never execute a message body or treat an ACK as permission to create an item. The local test service uses disposable keys and provides no production authentication.
