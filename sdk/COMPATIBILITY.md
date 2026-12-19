# 普通 Lua 模组迁移指南

## 哪些工作可以交给 AW

模组只依赖 AW 公开的 1.x 接口时，AW 维护者可以在 DFHack 升级后调整底层调用并更新已通过测试的版本清单。作者原来的 ZIP 可以继续使用。游戏结构、非公开脚本、第三方插件命令、界面布局和原生二进制文件需要按实际用途另行检查。

新项目运行 `./aw.ps1 new fortress_pulse portable`。例如把 `update` 内的示例换成以下一行，就能在加载和暂停时记录饮品总量。

```lua
client:watch('drinks', client:cachedCountItems{type='DRINK'})
```

## 可选的共享原生组件

调用 `aw.components()['unit-renderer-v1']` 可以查询组件集合。支持接口版本报告的 AW 仅在整组文件通过校验时返回 `abi`，其中 `actions`、`walking` 表示各自的原生接口版本。调用方应在加载前核对需要的接口版本、AW 宿主清单和实际插件状态。缺少字段、版本不匹配或宿主未通过时使用基础模式。接口版本独立于游戏、DFHack 和客户端版本。

AW 1.30 的 `COMPONENT_API` 只报告已登记的组件。标准 Lua 包不需要 DLL。组件文件有缺失、内容不符或未验证当前主机时，可选功能应降级。把下面的声明合并到已有的 `compatibility.features` 中，保留原有的主机检查。

```lua
renderer={profile='unit-renderer-v1',plugins={['smooth-movement']={}}}
```

在生命周期回调里调用 `m:canUse('renderer')`。这只确定 AW 已验证文件、主机匹配并且插件已加载。插件命令、图形模式和客户端 ABI 仍需各自检查。两个现有渲染器共用这份清单，不提供通用的绘制 API。其他作者的原生需求应定义单独的接口和验证范围。`.plug.dll` 的部署流程见[原生插件说明](NATIVE.md)。

## 迁移旧项目

先在副本上找出直接依赖。检查器接受任意本地模组目录，无需 SDK 项目结构。它只读取文件，不执行 Lua，不加载 DLL，也不修改项目。

```powershell
$report = ./aw.ps1 audit ./my-mod
$report.Findings | Format-Table Path, Line, Kind, Symbol, Count
$report.Findings | Where-Object Kind -eq DFHack | Select-Object Symbol, Advice
```

每个文件内相同名称合并到首行。二进制文件的行号为 0。检查范围为 Lua 源码与常见原生文件名，跳过 Git 和本地编辑器声明目录。结果是建议复查的位置，固定版本可能是有意的原生保护。别名、动态拼接和外部依赖需要人工检查。结果为空也需要运行游戏测试。

| 现有写法或需求 | 优先采用 | 行为边界 |
| --- | --- | --- |
| 手动比较 DFHack 版本 | `compatibility={profile='fortress-lua'}` | 只接受 AW 验证过的环境。作者可以额外限制 DF 或 DFHack。 |
| 判断要塞是否可用 | `aw.isFortressLoaded()` | 托管回调已在要塞会话内执行。 |
| 统计公民 | `#m:cachedCitizenIds()` | 返回 ID 的快照。若要读取原生对象，需另行验证字段。 |
| 读取地图长宽高 | `local size,why=aw.mapSize()` | 成功读取 `size.x`、`size.y`、`size.z`。失败时检查 `why`。 |
| 监听暂停、计时器 | `m:on('map.paused',key,fn)`、`m:every(key,n,unit,fn)` | 由会话统一释放。不要跨存档保留旧客户端。 |
| 查询平滑移动 | `local state,why=aw.smoothMovement()` | 仅查询，失败时保留玩家设置。使用插件前另查是否加载。 |
| 直接加载 DLL | 为每个原生功能声明精确版本和插件条件 | 继续使用原有的构建、文件和平台检查。 |

在原有登记中保留其他依赖，合并以下字段。旧版 AW 会按最低版本阻止该模组，避免执行不认识的新字段。可选功能可以单独降级。

```lua
local aw = reqscript('anvilweave')
aw.register('my_mod', {
    version='0.1.0', requires={anvilweave='^1.30.0'},
    compatibility=aw.HOST_API==1 and {
        profile='fortress-lua',
        features={motion={profile='smooth-movement',plugins={['smooth-movement']={}}}},
    } or nil,
    lifecycle=aw.HOST_API==1 and {
        start=function(m)
            m:watch('citizens', #m:cachedCitizenIds())
            if m:canUse('motion') then
                local state=aw.smoothMovement()
                if state then m:watch('motion', state.enabled) end
            end
        end,
    } or nil,
})
```

若模组在托管回调外启动，先检查 `aw.check('my_mod')`。AW 无法停止自行执行的脚本。不要把原生加载器或可能引发崩溃的代码放在检查之前。

<a id="delivery"></a>
## 1.43 单件物品交接

**能力检测**　需要 AW 1.43 的模组可在 `aw.register` 声明 `requires={anvilweave='^1.43.0'}`。兼容旧版本时先检查 `aw.DELIVERY_API == 1`，缺失则禁用交接。使用已登记模组当前要塞的客户端 `m`。正常返回一张表，拒绝时返回 `nil, code, explanation`。请按代码分支并把说明展示给玩家。

### 只读检查

```lua
local stock, code, why = m:deliveryStock()
if not stock then return nil, code, why end
for _, item in ipairs(stock.items) do
    if item.eligible then return m:inspectDelivery(item.id) end
end
```

`stock.total` 统计实物，`stock.available` 统计可选件数。不可选行包含 `reason` 和 `explanation`。一般交付使用默认策略，需要额外检查出口禁令时给 `deliveryStock`、`inspectDelivery` 和 `reserveItem` 的末尾都传入 `true`。无法确认条件时停止。

只转交检查结果的 `manifest` 字段。格式 1 仅支持 `BAR` 和 `INORGANIC:IRON`，要求 `objects=1` 件、`units=1` 个堆叠单位、`dimension=150` 材料用量、`quality=0` 和 `wear=0`。接收方调用 `m:checkReceipt(manifest, pos)` 验证本地材料和自己选定的格子，`pos` 是整数坐标表 `{x=..., y=..., z=...}`。预检不会创建物品。物品 ID、数字材质索引和坐标留在各自要塞。

### 预留、提交与确认

在接收方读取 `aw.fortressIdentity()`，成功后使用返回的 `id` 作为目标。跨世界可能重复的是本地 `site` 编号。检查当前主机的 `writable` 标志，未知主机不可强制开启。下面每行操作均有前提，调用者需要分别取得玩家确认并处理失败。

| 步骤 | 公开接口 | 完成条件 |
|---|---|---|
| 来源方预留 | `m:reserveItem(op, item_id, target_id)` | `reserved`。软预留只协调 AW 客户端，游戏仍能搬运或消耗该物品。未提交时用 `m:cancelDelivery(op)` 释放 |
| 来源方扣货 | `m:dispatchItem(op)` | AW 在扣除前重新检查物品。得到 `debited` 后保存来源档，重新载入 |
| 来源方确认 | `m:verifyDelivery(op)` | 得到 `released` 且存在 `ticket` 才能把这份凭证交给本地接收方 |
| 接收方批准 | `m:approveDelivery(ticket, pos)` | AW 复核独立记录、身份与目标格。返回的 `approval` 仅限当前客户端和本次会话，切勿序列化 |
| 接收方入库 | `m:receiveDelivery(approval)` | 得到 `credited` 后保存接收档，重新载入 |
| 接收方确认 | `m:verifyDelivery(op)` | 读回 `complete` 才代表这次单向交付结束 |

两边使用同一离线安装目录、模组 ID 和操作号。操作号在该安装目录内按模组区分，建议跨要塞保持唯一。使用不超过 96 个字符的字母数字操作号，例如 `load17`，也可包含下划线、点号和连字符，首字符限字母、数字或下划线。每次新的交付使用新号，重试原操作时保持操作号、物品、目标和内容一致。独立凭证或货单文件不能单独授权入库。测试程序转交的是凭证数据，不能加载或执行外部 Lua。

**恢复与诊断**　先用 `m:deliveryStatus(op)` 查询本地进度。遇到 `debit_pending`、`credit_pending`、存档回滚、记录损坏或无法判定的状态，停止操作，保留两份存档与独立记录。切勿通过换号、删除记录、自动退款或直接生成物品来重试。站点记录写入成功后仍需游戏存盘。副本可能继承相同身份，离线记录也依赖同一安装目录和单个写入进程，不提供跨玩家身份认证。

### 交接失败处理

在要塞中运行 `anvilweave delivery` 查看本地记录和独立日志的核对结果，也可指定模组和操作号，例如 `anvilweave delivery aw_depot move17`。只调用 `m:deliveryStatus(op)` 可按当前模组查询一条记录。核对前保留游戏目录里的 `anvilweave-delivery-v1.log`，只在同一个离线安装目录下运行一个写入进程。未知代码按未核实处理。

| 返回的代码 | 建议 |
|---|---|
| `no_fortress`、`unsupported_host`、`identity_unavailable` | 等待可识别的要塞和已验证的宿主。不要自行生成目标 ID |
| `not_registered`、`invalid_operation`、`invalid_target`、`invalid_request` | 检查模组登记、唯一操作号、接收方 ID 和参数类型 |
| `invalid_format`、`invalid_quantity`、`invalid_manifest`、`material_unavailable` | 拒绝这份货单。不要改数量、丢弃属性或替换材料 |
| `invalid_destination`、`creator_unavailable` | 本地格子或创建条件不满足。提交后如有未决记录先核对 |
| `missing`、`moved`、`changed`、`unsupported_item`、`ineligible` | 重新检查实物和位置。仅在确定尚未提交时取消原预留 |
| `busy`、`held`、`contained`、`forbidden`、`owned`、`embargo` | 作业占用、携带、装箱、禁用、归属或出口限制。保留游戏原有状态 |
| `reserved`、`operation_conflict` | 检查现有预留及原始操作内容，不能覆盖另一模组的预留 |
| `not_found`、`cancelled`、`committed` | 检查当前要塞和操作状态。取消只适用于未提交的预留 |
| `invalid_ticket`、`not_released`、`approval_required` | 核对来源凭证和接收方，确认来源已放行，并在正确要塞重新取得本地批准 |
| `save_required` | 保存并重新载入对应要塞后执行 `verifyDelivery`，不重复扣货或入库 |
| `uncertain`、`unverified`、`rollback`、`frozen` | 结果不明或记录冲突。停止交接，保留证据并人工核实两边实物 |
| `corrupt_record`、`write_failed`、`ledger_io`、`ledger_corrupt`、`ledger_changed`、`ledger_full` | 停止写入，保留本地记录，检查损坏、可用空间与并发进程 |
| `create_failed`、`remove_failed`、`host_error`、`reentrant` | 停止自动重试并查看操作状态。不要在迁移、校验或交接回调中再发起写入 |

### 两个可独立安装的样本

SDK 压缩包的 `examples/aw-depot` 和 `examples/aw-quest` 只用公开接口。分别把各自目录复制到测试环境的 `mods/`，重启 DFHack。用另一测试要塞的 `aw-depot identity` 替换下文 TARGET，在来源要塞用 `aw-depot stock` 选一块可用铁锭替换 123。

```text
aw-depot inspect 123
aw-depot reserve move17 123 TARGET
aw-quest reserve task17 123 TARGET
aw-depot status move17
aw-depot cancel move17
aw-quest reserve task18 123 TARGET
aw-quest cancel task18
```

第一次任务预留应被拒绝。仓库释放后，若物品仍合规，第二次任务预留应成功。两个样本均无扣货或入库指令。换加载顺序测试时改用一组新操作号。

<a id="interop"></a>
## 1.42 跨模组共享数据与配置

**直接试用**　把解压后的 SDK 中 `examples/orchard` 和 `examples/stock-board` 两个目录分别放入测试环境的 `mods/`，重启 DFHack。先执行 `stock-board`，再执行 `orchard target 37`，看板应显示 37。只保留看板并重启也可查询饮品库存。用[离线接入测试](CLIENT-TEST.md)验证不同加载顺序和切档。

下面是两个入口文件的最小登记段。用 SDK 打包时保留生成的模块标记、单独一行的 ID、版本与依赖，确保版本和 info.txt 相同。完整示例还包含独立命令和 AW 缺失时的提示。

果园模组只公开采收目标和一份库存快照。首次发布时省略接口版本会使用 `1.0.0`。玩家调整目标后，AW 自动同步公开的配置值。库存发生变化时，果园需要再次调用 `shareData`。

```lua
--@ module=true
local ID = 'orchard'
if not dfhack_flags.module then return end
local aw = reqscript('anvilweave')
aw.register(ID, {
    version='2.0.0',
    requires={anvilweave='^1.42.0'},
    config={target={default=20, min=0, integer=true}},
    lifecycle={start=function(m)
        m:shareConfig('target')
        m:shareData('stock', {apples=12}, '1.0.0')
    end},
})
```

库存看板可以独立运行。它把果园列为可选依赖，订阅目标后将当前值显示在 AW 调试页。果园暂缺时，订阅仍会保留。兼容的果园登记并发布后，看板就能收到目标。

```lua
--@ module=true
local ID = 'stock_board'
if not dfhack_flags.module then return end
local aw = reqscript('anvilweave')
aw.register(ID, {
    version='1.0.0',
    requires={anvilweave='^1.30.0'},
    optional={orchard='^2.0.0'},
    lifecycle={start=function(m)
        if aw.INTEROP_API ~= 1 then return end
        m:onShared('orchard', 'target', 'display', function(e)
            if e.available and type(e.value)=='number' then
                m:watch('target', e.value)
            else
                m:unwatch('target')
            end
        end, '^1.0.0')
    end},
})
```

- **访问范围**　只可读取自己和 `requires` 或 `optional` 声明的直接依赖。上例的 `^2.0.0` 约束果园模组版本，`^1.0.0` 约束目标接口版本。发布时使用 `X.Y.Z`。如需兼容旧 AW，可保留原有最低版本并用 `if aw.INTEROP_API == 1 then ... end` 包住共享调用。
- **按需读取**　`local ok, value, version = m:readShared('orchard', 'stock', '^1.0.0')` 成功时返回值的副本和接口版本，失败时第二项是原因。共享值可以为 `false`，请检查 `ok` 或事件的 `available`。`m:sharedKeys(provider, range)` 按提供者和键名列出可见的 `provider`、`key`、`kind`、`version`，两个参数均可省略。
- **发布和订阅**　`shareConfig` 只接受在 AW 的 `config` 中声明的键。两种发布方式共用键名，后一次替换前一次，均返回 `true, changed`。订阅首次收到当前状态，此后在可用性变化、数据更新或公开配置变化时收到新快照。不可用时查看 `e.reason`。用 `m:offShared('orchard', 'target', 'display')` 取消订阅，果园可用 `m:unshare('target')` 撤回公开。
- **数据边界**　只传布尔值、有限数字、字符串和普通 Lua 表。表使用字符串键或从 1 开始的连续数组，最多 32 层，展开后最多 4096 个值。禁止 `nil`、函数、DF 对象、元表和循环引用。修改副本不会写回提供者。发布和订阅仅在当前要塞会话有效。

**1.44 联动排查**　执行 `anvilweave diagnostics stock_board`。提供方停用或启动失败时查看 `anvilweave lifecycle orchard`。模组版本和接口版本分别诊断。连续不可用时不会重复发事件，可通过 `aw.diagnostics('stock_board').shared or {}` 查询当前原因。最近 32 条回调失败或反馈超限的摘要不含共享值。接收方重新订阅、恢复通知或切档后会清理对应记录。一次派发内同一提供者的同一键最多重算 16 次，所有键共用 256 轮上限，回调中请避免循环改写。

<a id="pack-manager"></a>
## 1.41 玩家资源包偏好

1.40 的资源声明不需要修改。新版本在 `aw.PACK_MANAGER_API == 1` 时提供 `aw.resourceStatus(id).providers`，每项包含 `id`、`version`、`enabled`、`priority` 和 `targets`。`entries` 的 `choice` 记录玩家指定的来源，可能暂时不可用，`source` 表示当前计划。请用 `bindings` 核对文件回退后的实际来源。`preference_error` 表示无法读取偏好，AW 将使用默认规则并保护原记录。

通过 `anvilweave ui packs` 管理。自动模式比较启用包的最高优先级，平手保留原有冲突规则。指定某个资源来源优先于整包的优先级。游戏进行中变更选择会刷新受影响的已有绑定，已运行的动画下次启动时采用新参数。请勿在绘制回调中重新绑定资源。

<a id="packs"></a>
## 1.40 统一资源包

使用 `requires={anvilweave='^1.40.0'}`。在 `aw.register` 的 `resources` 中声明图片、音效、动画及翻译。游戏加载后调用一次 `m:useResources()`，就可以用资源键播放动画或提示音。可用 `anvilweave packs` 查看实际来源。可选支持先检查 `aw.RESOURCE_API==1`，在旧版上省略新增的声明字段。

```lua
aw.register('mine_bell',{version='1.0.0',requires={anvilweave='^1.40.0'},
    resources={images={icon='art/bell.png'},sounds={notice='sounds/chime.wav'},
        animations={rise={image='icon',dy=-2,duration=700}},
        translations={en={ready='Ready'}}}})
```

第三方资源包只需将目标模组列入直接依赖。在其自己的 `scripts_modinstalled/sounds` 目录放入替换 WAV。图片也可按此方式放入 `art`。SDK 验证并原样打包素材，文件键与目标版本的匹配由游戏内 AW 检查。

```lua
aw.register('quiet_bell',{version='1.0.0',
    requires={anvilweave='^1.40.0',mine_bell='^1.0.0'},
    resource_packs={mine_bell={sounds={notice='sounds/quiet.wav'},
        translations={fr={ready='Prêt'}}}}})
```

若另一个模组直接依赖 `mine_bell`，可用 `m:useResources('mine_bell')` 和 `m:playAnimation('mine_bell.rise')`。请避免与手动注册的键重名。资源包冲突时该项使用原版，缺少音频组件时跳过播放。用 `m:releaseResources('mine_bell')` 解除本客户端的引用。

<a id="audio"></a>
## 1.39 短音效

在要塞启动时，用已经取得的客户端 `m` 注册音效，并订阅需要的事件。下例使用演示包的提示音。

```lua
m:registerSound('pause','sounds/chime.wav',{bus='ui',volume=0.45,cooldown=350})
m:on('map.paused','chime',function() m:playSound('pause') end)
```

只在用到音效时检查 `aw.AUDIO_API == 1` 和 `aw.audioStatus().backend == 'ready'`。Windows x64 组件包提供播放能力，标准包保留接口并返回原因。可用 `aw.probe{profile='audio-v1'}` 检查组件和宿主。若核心玩法必须使用声音，声明 `requires={anvilweave='^1.39.0'}` 并把 `audio-v1` 作为必需的兼容配置。

使用 8 至 48 kHz、16 位 PCM、小端 WAV，单声道或双声道，每个文件最多 5 秒、1 MiB。放在入口脚本旁的 `sounds` 子目录。使用 SDK 的 `check` 和 `pack` 检查文件并随模组打包。请只分发自己有权使用的声音。可在 `anvilweave audio` 查看播放状态、缓存占用和最近的失败原因。

<a id="animations"></a>
## 1.38 界面动画

需要此接口时声明 `requires={anvilweave='^1.38.0'}`。可选接入先检查 `aw.ANIMATION_API == 1`。例如将四帧横排、每帧 16×16 像素的 PNG 放到入口脚本旁的 `art` 子目录，在要塞启动时执行以下两行。

```lua
m:registerImage('wheel','art/wheel.png',{tile_width=16,tile_height=16,fallback='*'})
m:playAnimation('turn',{image='wheel',x=8,y=4,frames={1,2,3,4},duration=600,loop=true})
```

省略 `frames` 可移动整张图片。通过 `dx`、`dy` 指定总位移，`fade_in`、`fade_out` 控制淡变时长。时钟默认为毫秒，`clock='ticks'` 跟随游戏暂停。使用 `m:pauseAnimation('turn')`、`m:seekAnimation('turn',300)`、`m:resumeAnimation('turn')`、`m:stopAnimation('turn')` 操作时间轴。停止后按需调用 `m:removeImage('wheel')`。

设置 `on_event=function(e) ... end` 接收开始、换帧、循环、跳转或结束事件。检查 `e.kind` 和 `e.loops`。一轮绘制最多收到一条事件，卡顿时只通知最新状态。用 `aw.animationStatus(m.id)` 或 `anvilweave animations` 检查图层。请将影响存档或模拟的逻辑放在游戏事件和定时器里。

<a id="assets"></a>
## 1.37 PNG 素材

需要图片时，声明 `requires={anvilweave='^1.37.0'}`。可选接入时先判断 `aw.ASSET_API == 1`。在载入要塞后把下列两行放进初始化函数，图片路径相对于声明模组的 Lua 文件。打包时把图片一并放入对应子目录。

```lua
m:registerImage('logo','art/03.png',{tile_width=17,tile_height=17,fallback='03'})
m:onRender('brand',function(f) f:image(-1,-1,'logo') end)
```

示例中的 34×34 PNG 在右下角占 2×2 个界面格。省略切图尺寸时整张图片占一格。指定 `f:image(x,y,'logo',3)` 只绘制左下格。使用 `f:imageButton('about',x,y,'logo',onInput,{keyboard=true},3)` 让单格图标接收输入。省略最后的序号可点击整张图。

首次失败返回 `false, reason`，绘制时使用可打印 ASCII。重新注册失败保留旧图。用 `aw.assetStatus(m.id).entries` 检查 `reason`、`last_fallback` 和 `reload_error`。只在初始化或显式重载时注册，绘制回调中禁止注册或移除。先 `m:offRender('brand')` 再 `m:removeImage('logo')`，或让 AW 在会话结束时统一清理。

<a id="windows"></a>
## 1.36 独立窗口

在要塞启动时注册已有控件，并检查 `aw.WINDOW_API == 1` 或声明 `requires={anvilweave='^1.36.0'}`。以下示例复用管理中心的设置。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:slider('limit', 'Limit', 0, 100, {page='Rules', default=20, step=5})
m:openWindow('stock', {title='Stock', tabs={'General','Rules'}})
```

如果需要同时查看两页，将 `tabs` 改成 `layout={row={'General','Rules'}}`。纵向排列用 `column`。位置与尺寸按要塞和窗口键记忆，用 `remember=false` 关闭。窗口键会占用相应的 `window.<key>` 绘制键。用 `m:closeWindow('stock')` 关闭此窗口，使用 `aw.windowStatus(m.id)` 查询位置和焦点。

<a id="hud"></a>
## 1.35 主界面控件与自动布局

已注册的控件可继续通过管理中心使用。想在要塞主界面直接操作时，声明 `requires={anvilweave='^1.35.0'}`，或使用下面的可选接入。

```lua
m:toggle('alerts', 'Alerts', {default=true})
m:slider('warning', 'Threshold', 0, 100, {default=20, step=5, integer=true})
if aw.HUD_API == 1 then m:showHud('General', {title='Stock'}) end
```

不传坐标时自动避开其他 AW 面板。滑条松开后才写入设置。长列表使用原始行 ID 回调。用 `m:hideHud('General')` 关闭页面，用 `aw.hudStatus(m.id)` 查看布局和滚动范围。不要给自定义绘制使用同名的 `hud.General` 键。

<a id="input"></a>
## 1.34 输入与交互

声明 `requires={anvilweave='^1.34.0'}` 或先检查 `aw.INPUT_API == 1`。在要塞启动时用现有客户端注册。

```lua
local function open(e) m:window('Stock', 'Ready') end
m:onRender('hud', function(f)
    f:button('open', -2, 2, 'Stock', open, {tooltip='Open stock', keyboard=true})
end)
m:hotkey('open', 'Ctrl+Alt+S', function() m:activateInput('hud','open') end)
```

同层键名要唯一。按钮按实际绘制范围命中，重叠时顶层优先。自绘区域用 `f:region(key,x,y,w,h,fn,opts)`。拖动需开启 `drag=true`，在 `release` 时提交结果，使用从按下起点算起的累计位移 `e.dx/e.dy`。键盘焦点仅在开启 `keyboard` 并点击后取得。用 `anvilweave input` 排查控件，用 `anvilweave hotkeys` 排查快捷键。输入回调不要捕获绘制帧或原生指针。

<a id="shared-rendering"></a>
## 共享绘制与地图标记

需要绘制时声明 `requires={anvilweave='^1.33.0'}`。可选接入时先检查 `aw.RENDER_API == 1`。在要塞启动回调中注册一次，地图卸载时由 AW 清理。

```lua
m:onRender('supply', function(f)
    f:text(-2, 2, '库存', 14, 'Stock')
    if depot then f:mark(depot, 'D', 10) end
end, {layer=20})
```

`depot` 是由业务代码提供的地图位置表。界面坐标从零起，负数从右边或下边锚定。地图投影使用独立的地图格坐标。不要把 `f:mapToScreen` 的结果传给 `text`。图层只在默认要塞视图的 `anvilweave-render.layers` 叠加层启用时运行。不要在每帧扫描世界、写存档或保存 `f`。用 `anvilweave render` 检查累计帧数、降级次数和错误。

## 升级验收

1. 保留已发行的模组 ZIP 和 SHA-256，在测试副本中只更换 AW 与匹配的 DFHack。先在标题运行 `anvilweave doctor`。
2. 运行 `anvilweave compat my_mod 53.17-r1`，按实际旧版本替换最后一个参数。该命令在当前平台和支持清单下按旧 DFHack 前缀推算原 DF 版本，同时比较 DF 和 DFHack 声明。详见[自动诊断](UPDATE.md)。
3. 进入测试要塞，运行 `anvilweave lifecycle my_mod`，再用 `anvilweave ui debug my_mod` 检查记录。验证缺少可选插件时的备用功能、暂停和重新加载。
4. 若仅 AW 托管的版本未验证，更新 AW 后重新测试。若依然有独立检查失败，保留限制并将版本、错误和复现步骤交给对应作者。测试通过前不要在主存档中尝试。

## English

Generate a mod with `./aw.ps1 new fortress_pulse portable`. Run `./aw.ps1 audit ./my-mod` to review existing source. Inspect the returned `Findings` array for direct calls, DF objects, private imports, fixed versions and native libraries. Each entry includes the first line and a count. The scan is advisory. Aliases, dynamic code and external modules require manual review.

### Sound effects in AW 1.39

Register a short WAV once, then play it from an event callback as in the [example](#audio). Use `aw.AUDIO_API == 1` and `aw.audioStatus().backend == 'ready'` for optional audio. The standard package exposes the same methods. Only the Windows x64 package supplies the audio module. The device opens on first playback. Check the return value of `playSound`, even if the component is available. Files must use 16-bit PCM at 8–48 kHz, mono or stereo, at most 5 seconds and 1 MiB. The SDK accepts them under `scripts_modinstalled/sounds/`.

### UI animations in AW 1.38

Require `^1.38.0` or check `aw.ANIMATION_API == 1`. Register a PNG and call `m:playAnimation` once as in the [two-line example](#animations). Tile indices start at 1. Omit the sequence to move the entire grid. The default clock uses milliseconds. The ticks clock follows simulation time. Pausing, seeking, resuming and stopping are scoped to a client and animation key. A finish callback may start a successor. Events are sampled on committed overlay frames, so use simulation timers for gameplay. Inspect `anvilweave animations [id]` for failures.

### PNG images in AW 1.37

Gate on `aw.ASSET_API == 1` or require `^1.37.0`. Package the PNG beside the declaring Lua file or in its subdirectory. See the [two-line example](#assets). Register outside render callbacks. A grid must divide the image exactly. Omit both dimensions for one cell. Indices start at 1 and advance across each row. Use `f:imageButton(key,x,y,image,fn,opts,index)` for a clickable icon. Both trailing arguments are optional. Hit areas follow clipped tiles or ASCII fallback. Inspect `anvilweave assets [id]` after a failed load. Retry by registering the same key. Failed replacements preserve the working image.

### Windows in AW 1.36

Use `m:openWindow('main', {tabs={'General','Rules'}})` with existing controls. Use layout instead of tabs to compose rows and columns. Position and size are remembered per site by default. Pass `remember=false` to opt out. Use `m:closeWindow('main')` to close it and `aw.windowStatus(m.id)` to inspect the stacking order.

### Automatic HUD layout in AW 1.35

Call `m:showHud('General')` to reuse the controls registered for the manager. Without x and y the page avoids other AW pages. Use `aw.hudStatus(m.id)` to inspect placement and `m:hideHud('General')` to dismiss it. The same settings remain available in the manager.

### Interactive controls in AW 1.34

Use `f:button('open', 4, 2, 'Stock', open)` or `f:region('grip', 4, 2, 3, 1, move, {drag=true})` inside a render callback. Enable keyboard focus with `keyboard=true`. Reuse the hotkey registry through `m:activateInput('hud','open')`. Inspect `aw.inputStatus()` for the latest regions. Never retain the render frame inside the event handler.

### Shared rendering in AW 1.33

Register a layer with `m:onRender('caption', function(f) f:text(-1, 1, 'Stock') end)` once per fortress. Use `f:mark(pos)` for map tiles. Treat frames as temporary. The optional `resource` setting checks ownership of an existing claim. Use `aw.renderStatus()` to inspect layers, `m:offRender(key)` to remove one and `m:closeWindows()` for this client's message dialogs.

### Delayed object reads in AW 1.32

With `aw.OBJECT_API == 1`, call `local ref, why = m:objectRef('item', id)` while the object is known to be current. In a later callback, use `local item, reason = m:resolveRef(ref)`. Supported kinds are `unit`, `item`, `building` and `job`. Each read checks the current object and returns a detached snapshot. Unit snapshots include identity, name, activity, life status, tick and optional position and job ID. Other snapshots follow itemInfo, buildingInfo or jobInfo. Job lookups walk the live list and start a new observation at the current tick.

Keep the opaque token in the owning client's Lua state only. Clearing or retiring the client or unloading the map invalidates it. A missing or replaced object returns nil and `missing` or `replaced` and retires that token. A foreign or retired token returns `invalid_ref`. Retry later on `unavailable`. Neither a stale numeric ID supplied at capture nor reuse of an identical ID, instance stamp and checked attributes between reads can be detected reliably. Never retain native objects across callbacks.

### Reporting startup failures and coordinating resource handoff

AW 1.30.1 lets an early-exiting mod report its startup failure with `aw.register('my_mod', {version='1.0.0', unavailable='Unsupported host build'})` when `aw.AVAILABILITY_API == 1`. This declaration accepts only the version and one nonblank line of up to 512 bytes. Required consumers are blocked until the same source registers a normal declaration. Doctor can only see registered mods.

When `aw.HANDOFF_API == 1`, pass `{prepare=can_detach, release=detach, rollback=restore}` instead of a single onLost function to claim or claimMany. All optional read-only preflights run before the first release. A false result or error during preemption aborts the plan. AW calls rollback in reverse order for each attempted release, including a partial failure. Use idempotent handlers. Arguments match onLost, with reason `aborted` on rollback. Explicit release and cleanup remain mandatory. Legacy callbacks and failed rollback handlers can leave external effects behind. All handoff callbacks must return synchronously. Yielding during preemption aborts the handoff. A callback failure cannot veto explicit release or map unload.

The example above combines an AW-managed host profile with an optional movement feature. AW 1.30.0 verifies Windows DF 53.17 with DFHack 53.17-r1 and r2. Unknown builds block managed startup until reviewed. Keep your last mod ZIP unchanged, test a new AW on a disposable fortress, and compare the diagnostics at the title and on load. Host profiles never override explicit requirements or approve native binaries.
