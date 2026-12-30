# 本机只读观察器 AWOBS/1

这是可选的 SDK 模块。AW 核心默认不开启观察器，不读写通信文件，不启动进程，不监听网络，也不复用交付、Relay 或消息队列。玩家应当分别同意启用观察器和交换本机文件。一次仅支持一个可信的本机客户端和一个专用 AW API 1 身份。

## 接入

将 `local-observer.lua` 随自己的图包或模组放入固定脚本目录。在已加载要塞且玩家明确同意后，由模组加载可信的本地文件。下例假定模块放在 `hack/lua/my_mod/local-observer.lua`。路径由模组固定，不能从请求中读取。

```lua
local sdk = require('my_mod.local-observer')
local m = reqscript('anvilweave').mod('my_observer', 1)
local reader, err = sdk.open(m, {enabled=playerEnabled, files=playerAllowedFiles})
if not reader then return nil, err end

-- 接入现有的低频主线程调度器，建议每 200 至 500 毫秒一次。
local function on_update()
    local sent, status = reader:pump()
    if status == 'closed' or status == 'transport_failed'
        or status == 'read_failed' or status == 'write_failed' then
        reader:close()
        return false
    end
    return true
end

-- 玩家关闭、切档、回到标题或停用模组时，取消自己的调度，再调用此函数。
local function on_stop() reader:close() end
```

调用方负责调用 `on_update` 和 `on_stop`。模块自身不注册任何计时器、回调或 AW 后台订阅。只设置 `enabled=true` 可以用 `reader:handle('AWOBS/1 1 - hello')` 在内存中得到 Lua 表。只有再设置 `files=true` 才支持文件传输。AW 核心的 `m:observerCapabilities().enabled` 仍是关闭状态，描述的是核心内置监听能力。此独立适配器的实际能力由握手返回。

## 文件约定

通信限定在游戏安装根目录下已有的 `dfhack-config`。模块校验游戏路径与 DFHack 基目录相符，拒绝 UNC 路径。请仅使用可信、本机独占的普通目录与文件，不要使用网络盘、重解析点、链接或共享写入的目录。Lua 文件接口无法防止同一操作系统账户的恶意进程在检查后替换路径。此机制不提供身份认证、加密或跨用户隔离。

1. 客户端确认两个目标路径均空闲。写好完整请求后，在同一目录以不覆盖的方式发布为 `aw-observer-v1.request`。仅允许单行 ASCII，末尾含 LF 或 CRLF，整条最多 256 字节。
2. 游戏脚本每次 `pump()` 至多处理一个请求。它只读请求，回复仅在 `aw-observer-v1.reply` 不存在时以追加模式新建，写入前还会复查末尾偏移为零。已有回复会阻止继续处理。请等到最后一个字节为 LF 后再读取一整行 UTF-8 JSON，含换行最多 32768 字节。
3. 验证 `version`、请求编号和会话后，客户端先移除自己创建的请求，再移除与该请求匹配的回复。然后使用新编号发送下一条。游戏脚本不会删除文件。若发现旧文件、半截回复、编号不匹配或来源不明的文件，停止通信并人工核对。不要自动清空目录。
4. 同一份请求在未观察到移除之前只处理一次。客户端崩溃后若文件仍在，需核对归属并处理残留。重连请使用新编号重新握手，丢弃旧页和旧游标，重新取快照。响应丢失后也应从握手恢复。

## 请求与响应

请求格式为 `AWOBS/1 编号 会话 操作 [参数...]`，各项之间恰好一个空格。编号范围 1 至 2147483647，同一会话成功请求的编号必须递增。每个观察器至少间隔 100 毫秒处理一次格式有效的请求。每次仅持有一个分区的一个快照，外加至多一个正在采集的后继版本。

```text
AWOBS/1 1 - hello
AWOBS/1 2 SESSION caps
AWOBS/1 3 SESSION watch citizens
AWOBS/1 4 SESSION step REVISION
AWOBS/1 5 SESSION page REVISION 0 32
AWOBS/1 6 SESSION poll REVISION
AWOBS/1 7 SESSION cancel
AWOBS/1 8 SESSION bye
```

把 `SESSION` 和 `REVISION` 分别替换为上一条响应的 `session` 与 `data.revision`，不要猜测它们的格式。成功响应含 `version=1`、`id`、`session` 和 `data`。断开响应省略会话。错误响应含 `version`、可识别时的 `id` 以及 `error`。客户端只能选择下列操作。

| 操作 | 功能 |
| --- | --- |
| `hello` | 必须用 `-` 作为会话。协商版本 1，返回新会话、能力以及 `identity_known`。仅在可信身份可用时提供 `fortress_id` 摘要。重复握手会释放旧观察窗口。 |
| `caps` | 查询分区、只读属性、频率与大小限制。 |
| `snapshot SECTION` 或 `watch SECTION` | 开始一次快照或拉取式订阅。每次扫描预算 32，上限 2048 条。使用新分区前先取消旧窗口。 |
| `step REVISION` | 当初次采集的 `done` 为假时继续。初次采集完成后才可翻页或拉取增量。 |
| `page REVISION OFFSET LIMIT` | 偏移从 0 开始，每页 1 至 32 条。按 `next_offset` 继续，直至该页 `done=true`。 |
| `delta REVISION` 或 `poll REVISION` | 分别用于快照或订阅。若 `done=false`，继续用相同的旧游标、递增的请求编号拉取。完成后旧版本释放，新游标生效。`changes` 含对象 `id` 和 `kind`，具体值请从新版本分页取得。 |
| `cancel` | 释放正在处理的任务、已持有的快照和订阅。已在执行中的单次主线程读取会先返回。 |
| `bye` | 断开会话并释放所有本次观察器持有的游标。 |

当前分区包括 `time`（游戏时间及暂停）、`population`（活跃单位、建筑、在场物品、订单和小队计数）、`citizens` 和 `animals`（经宿主可见性过滤的单位编号、历史人物编号、种族、职业、工作编号及存活标记）、`performance`（模拟及渲染帧率、Lua 内存和采样刻）。活跃单位计数覆盖宿主活跃列表，不能当作公民人数。缺失字段代表未知。协议不输出姓名、报告正文、坐标、隐藏地图、原生对象、地址、脚本、任意命令与存档路径。

采集是跨游戏刻采样，期间可能漏掉瞬时变化。`done` 表示处理结束，`complete` 表示覆盖是否完整，`stale` 表示时间已变化。`resync=true` 或变更超过 256 条时不要据此推断删除，请重新读取新版本并标记未知项。更换存档、回滚或游标被 AW 的共享缓存淘汰后，要重新取样。客户端停止拉取即停止采集，在下次 `pump` 或 `handle` 检测到 30 秒无成功请求或计时器倒退时释放会话。若调用方停止调度，也应主动 `close()`。

### 增量时效

`poll` 和 `delta` 在 `done=true` 时返回新快照的 `stale` 和 `age_ticks`。前者表示是否过期，后者为自新快照开始采集以来的游戏刻数。两次快照间的间隔与新快照自身的年龄可能不同。覆盖完整的结果仍可能已过期。界面只在 `complete == true`、`resync == false` 且 `stale == false` 时显示完整的近期样本。旧适配器缺少时效字段时按未知显示。

## 错误和限制

- `disabled`、`invalid_options`、`unavailable`、`files_unavailable` 表示未启用、选项不合法、当前宿主不可用或文件条件不满足。检查已加载的要塞和玩家授权。
- `invalid_request`、`unsupported_version`、`unsupported_section`、`invalid_page`、`wrong_mode` 表示需修正请求。协议仅支持版本 1。
- `rate_limited`、`replay` 表示应等待并使用新编号。`cancel_first`、`snapshot_pending` 分别要求先释放旧窗口或完成当前采集。
- `wrong_cursor`、`resync_required`、`session_required`、`reply_limit` 要求重新同步。`session_changed`、`closed` 表示应停止旧适配器，在当前要塞重新获得客户端和玩家授权。
- `pump()` 的 `idle`、`busy`、`incomplete` 为等待状态。`files_disabled` 表示只启用了内存接口。`read_failed`、`write_failed`、`transport_failed` 应停止自动重试并核对本机文件，避免覆盖未知数据。

DFHack Remote Interface 可用于受信任的开发和诊断，其通用命令能力超出本协议所需的只读范围。本实现不打开 RPC 服务，也不把外部输入传给命令行、`dfhack-run`、脚本解释器或 SDK 的 `aw.ps1`。后者用于项目管理与打包。若未来使用原生 RPC，应先实现独立的只读服务和本机访问控制，明确禁用通用命令转发。文件模式适合低频观察，频繁轮询、大型实时画面和多人连接不在本版支持范围内。

离线验证可在工程根目录使用 `lua tests/sim-observer.lua`。
