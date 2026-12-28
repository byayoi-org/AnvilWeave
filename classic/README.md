# AnvilWeave Classic ASCII 地图绘制 0.53.0

由[月之神社同人社区](https://byayoi.org/)开发维护 · [AW 主工程](https://github.com/byayoi-org/AnvilWeave) · [下载美术工具包](https://github.com/byayoi-org/AnvilWeave/releases/download/v1.54.22/AW-Classic-ASCII-0.53.0-artist-kit.zip)

Classic ASCII 为《矮人要塞》的字符地图叠加 PNG 图块。图包能跟随地图移动、楼层变化与可见状态更新。玩家按要塞选择图包，美术作者可以用 PNG 和配置完成作品，Lua 模组可以通过地图 API 提交自己的图层。

AW 1.54.22（9119）工坊版和 Windows x64 组件版提供这项可选功能，默认关闭。纯 Lua 标准包不含原生地图组件。适配 DF 53.18、DFHack 53.18-r1、Windows x64。0.53 的实机覆盖以 D3D11 和默认 ASCII 字体为主。保持 Classic ASCII 与 `anvilweave-render.layers` 开启。只在默认要塞地图绘制，菜单和遮挡区域优先显示原界面。核心与地图接口均为 API 1，图包格式支持 1～10。

| 用途 | 从这里开始 |
|---|---|
| 安装或管理图包 | 在默认要塞地图运行 `aw-art`，选择图包后按回车。需要检查多个包的冲突时用 `aw-art check` 检查配置，用 `map.conflicts()` 查看合成冲突 |
| 画第一块地砖 | [入门步骤](START.md)。解压工具包，双击 `开始制作.html`，拖入同目录的 `aw-fort.json` |
| 给当前要塞装修 | `aw-art edit zh` 打开画室。`aw-art paint zh` 在地图上画。`aw-art region zh` 浏览或恢复分区 |
| 制作独立图包 | [美术作者指南](ARTIST.md)介绍图集、规则、分层工程、导出和工坊分发 |
| 编写 Lua 模组 | [地图 API](#lua-图包作者接入) · [分帧扫描和可见信息](#分帧扫描和可见信息) · [限制与回退](#限制与回退) |

## 美术作者与玩家

打开同目录的 `artist-tool.html`，选择 PNG、填写单格尺寸，选绘制对象再点选图块，导出 ZIP。安装时解压至测试副本 `mods`，每个图包只需一个文件夹，内含 `tiles.png` 和 `aw-ascii.txt`。例如一张 16×16 图片和一行 `floor = 0` 即可替换已揭示地面。目录名可用 `my_floor`。完整规则、预留字段、冲突顺序和排错步骤见 [美术作者指南](ARTIST.md)。

从「试用示例 · 暮河野鸭与关键帧」开始。打开「动作时间轴」，选一层，拖动部位，再逐帧预览。可以保留一张图让身体上下起伏，也可以画不同的翅膀图，按每帧的时长播放。详见 [关键帧与身体挂点](ARTIST.md#关键帧与身体挂点)。

也可以把马、骡子和骑手分层画在一起。打开本地 `artist-tool.html`，选择「试用示例 · 月夜驿骑与多格坐骑」，勾选「显示定位格」，切换同伴或隐藏鞍具检查各层位置。展开「镜像、补帧与素材复用」可用同一套图制作另一方向或另一种动物。详见 [多格生物与组合动作](ARTIST.md#多格生物与组合动作)。

点击「试用示例 · 八向游侠、发须与左右手」，在试衣间切换方向与伤势，展开「换色与批量预览」即可比较动作、不同配色和收藏搭配。单个 HTML 包含所有功能，离线运行，无需安装工具或加载外部资源。

第一次画角色，点击「试用示例 · 铁盔矮人的七组动作与八层装备」。在「角色试衣间」切换行为、逐帧检查手持物对齐。要开始自己的图包，展开「人物模板与自动绑定」，选择单层角色或八层纸娃娃。只画一张图也能使用。试衣间使用模拟条件，不读游戏进程或存档。

同一制作器保留水轮木工坊和地形示例。模拟地图可以分别切换生产工单、施工和动力，再观察动画及回退。格式 6 新增机械动力、种族、职业、行为、装备和人物分层，格式 7 在此基础上增加人物条件与左右手独立绘制，格式 8 增加多格生物与组合条件。格式 9 新增姿态、身体部位、阶段和关键帧。格式 10 支持旋转、缩放、战斗特效、天气、水体和植被、地面物品与建筑陈设。普通本地图包只需 PNG 和配置。

## 在独立便携副本试用

1. 关闭副本，确认 `prefs/portable.txt` 存在，保持 `[USE_CLASSIC_ASCII:YES]`。使用可丢弃的世界副本。
2. 将 `anvilweave-1.54.22-windows-x64.zip` 解压至副本的 `mods`。其中已含完整标准核心。请只保留一份 AW，避免和工坊同 ID 副本并装。保持 `anvilweave-render.layers` 启用。不要覆盖正式目录。
3. 选择一个图包 ZIP 解压至同一 `mods`。例如 `aw_riverwing.zip` 提供野鸭多层动作，需在能看到 BIRD_DUCK 的地图位置观察。带工坊元数据的 `aw_riverwing-workshop.zip` 可用 `aw-art workshop aw_riverwing` 本地检查。两者选一个。启动游戏，载入要塞，执行 `aw-art` 或 `anvilweave ui packs`。在资源包页用回车启停、Ctrl-H 调整优先级，用 `ASCII packs` 行重新加载。回到默认要塞地图观察。`aw-art check` 可报告配置错误，原生完整解码发生在启用时。
4. 图包默认关闭。偏好跟随要塞，正常保存游戏才会写入存档。普通模组不需要联网或图包。删除测试组件前退出整个测试进程，再恢复原标准包。DLL 只保存在独立组件目录。
5. 如需验证 Lua 接入，从仓库的 classic/example 复制 aw_ascii_demo 整个目录到 mods，重启后执行 aw-ascii-demo、aw-ascii-demo swap 和 aw-ascii-demo stop。

## 自动化与图包管理

```lua
local art = reqscript('anvilweave-ascii').packs()
local rows, warning, revision = art.list()
-- 仅在玩家明确选择后执行
local ok, code, detail = art.change('enable', 'my_floor', nil, revision)
```

- `list()` 返回副本列表、偏好警告和操作版本号。清单读取失败时列表为空值，第二项为错误码。每行含 `id,dir,name,version,rules,priority,pinned,enabled,active,visible,suppressed,pending,updates,error,detail,render_error` 等。读取配置时只校验 PNG 头、尺寸和格号。`active` 表示有存活通道，`enabled` 表示当前要塞的启用意愿。错误替换时可能仍在显示旧图。
- 行中还包括 `source,format,animations,variants,conditions,joins,corners,planes,repeats,buildings,building_conditions,rectangle_animations,actor_rules,actions,outfits,power_rules,appearances,finishes,hands,combat,footprints,parts,roles,coats,smooth,turn,poses,phases,bones,joints,timelines,keyframes,seasons,directions,season,season_changes,frame_changes,region_loads`。`source` 为 `mods`、`installed` 或 `workshop`。`art.list('my_floor')` 只对指定 ID 附加 `row.workshop` 分发检查结果，`art.list(true)` 检查全部。仍返回整份列表。显式检查会读取工坊元数据与封面，避免每帧调用。
- `change(op,id,n,revision)` 支持 `enable`、`disable`、`priority` 和 `reload`。优先级为 0～999，传 nil 清除手动设置。省略 ID 的 `reload` 逐个处理已启用包。版本号可选，用于拒绝过时的 UI 操作，不是磁盘内容哈希。启停与重新加载会重读目标文件，禁用时即使文件缺失也可操作。
- 失败返回 `nil,code,detail`。典型错误包括 `duplicate_id`、`invalid_index`、`unknown_rule`、`decode`、`save_failed`、`preferences_unavailable`、`stale_selection`、`reload_incomplete`。全量重载失败时第三项列出未能替换的包。请勿从渲染回调调用写入操作。
- 地形通道使用 16×16 分区、每帧最多 4 次加载、最多保留 128 个分区、900 微秒目标和地形轮询。实体通道使用相同视口独立增量投影。建筑整图按视口内已揭示的占地格查询原生建筑，逐格核实归属，按规则读取阶段、子类型、作业与材质，只保留标量用于下一帧差分。建筑组和实体组分别为 `buildings.` 和 `actors.` 加地形组名，过长时后缀换为摘要。每个非空通道占一个图集槽，替换期间还需要临时槽和像素预算。全局上限为 64 个槽。
- 高级 Lua 模组仍能直接使用地图绘制 API 1，按下节实现自己的投影与刷新逻辑。

### 分帧扫描和可见信息

下例按帧读取一份相对布局。适合在用户打开自定义编辑器时启动。需要保留布局时，读取返回的普通 Lua 表。等用户选择导出后再写文件。

```lua
if not dfhack.findScript('anvilweave-ascii') then return end
local map = reqscript('anvilweave-ascii')
if map.API ~= 1 or not map.scanFortJob then return end
local job, why = map.scanFortJob{blocks_per_step=32}
if not job then return nil, why end

local function step()
    local fort, err, progress = job:step()
    if err == 'pending' then
        dfhack.timeout(1, 'frames', step)
    elseif fort then
        print(#fort.buildings, progress.steps)
    else
        print(err)
    end
end
step()
```

- `blocks_per_step` 为 1～512，默认 32，按 16×16 地图块的等价工作量计费。`progress.phase` 表示阶段，`progress.steps` 为步数。未完成时没有可用的局部布局。
- 关闭自己的界面时取消后续调度并调用 `job:cancel()`。切档或场景发生变化时检查 `cancelled`、`stale_scan`、`not_classic`。建造条目数量没变时，原位修改可能无法识别。需要一致快照时先暂停。
- `map.scanFort()` 同步返回 `aw-fort-1` 布局。`buildings` 包括房间、层轮廓和可选的 `group`、`uses`、`pins`。分组来自围合结构及门的连接，缺少可靠用途时保留 `Unknown`。`map.projectionStatus()` 查询最近的实时投影进度。
- `map.survey(x,y,z,width,height,levels)` 读取局部建筑。起点为底层左上角，宽高各 3～32，层数 1～4。不传坐标时优先使用有效光标，再用当前视野中心。命令 `aw-art survey`、`aw-art scan` 会写出文件，相应 Lua 查询只返回数据。
- `map.roomValue(zone_id)` 查询活动区对应的原版地点结算总值。神殿、公会厅可返回 `location_id`、`value` 和 `tier` 等字段。同一地点的多个区不能重复累加。读数可能滞后，未知时保留 `nil` 和原因。
- `map.treeProfile(x,y,z)` 按需读取已揭示且归属明确的树干或枝叶。`species` 是树种，`levels` 按根层向上排列。`observed_height` 是已确认的高度下限，只有能核实整株时才使用 `height`。

### 风向与视觉信号

`map.observedWind()` 读站点风向。传入 `x,y,z` 可优先读已揭示格所属区域，缺少可靠读数时返回 `nil, 'unavailable'`。区域气团的水平分量用于表现朝向，不能据此推算局部实时风速。`map.visualWind()` 可读取当前图包使用的方向及来源。

已登记的模组可用 `map.setWindProvider(client, callback)` 临时提供风向。无参数回调返回 −1 到 1 的有限数，负向西，正向东，零表示水平方向静止。保持回调只读且快速。冲突返回 `provider_busy`。原提供者传 `nil` 可释放提供权。

若已启用的图包声明了特效代号，已注册模组可在当前视野内发出一次视觉请求。下例与[格式十示例](ARTIST.md#格式十的动作和环境)配套。

```lua
if map.emitEffect then
    local id, why = map.emitEffect(client, 'JADE_SPARK', x, y, z)
    if not id then return nil, why end
end
```

请求 ID 只代表已进入本地显示队列。相同客户、同刻、同格、同代号的请求合并。没有对应图包时返回 `no_effect`，目标不可见时返回 `not_visible`。界面避让、优先级和预算都可能使特效不显示。玩法模组应自行决定行动及结算。

### 格式 10 与画室能力

查询 `map.capability()` 时先检查返回值，按需检测具体字段。`pack_format=10` 表示可以解析这代格式。不同组件版本支持的选择器和扩展能力可能不同。

| 能力字段 | 用途 |
|---|---|
| `studio_capacity`、`studio_project_bytes` | 当前允许 4,096 个手绘或蒙版位置、33,554,432 字节的分层工程。旧版本缺少位置字段时按 512 保守处理 |
| `studio_partitions`、`studio_regions`、`studio_seamless_edits` | 8×8 分区、局部恢复和跨区连续笔触 |
| `studio_prefetch`、`studio_streaming`、`studio_lazy_layers` | 预读工程，渐进预览，按需建立图层索引 |
| `studio_visible_priority`、`studio_adaptive_budget`、`studio_canvas_jobs` | 优先合成当前视野，按帧分摊填充和预览。单次文件操作或合并可能超过预算 |
| `studio_write_behind`、`studio_recovery`、`studio_revision_diff` | 停笔后增量保存本机恢复稿，核对恢复来源，对比历史画稿 |
| `studio_delta`、`studio_rollback` | 导出本机版本增量，或以新版本号恢复旧内容 |
| `joint_rotation`、`joint_scale`、`action_blending`、`weapon_trails`、`foot_contact` | 旋转和缩放、动作混合、武器轨迹、贴地动画 |
| `combat_pairs`、`impact_cues`、`projectile_animation`、`spell_effects` | 协调动作、受击与飞行物体表现，以及模组触发的可选特效 |
| `fort_scan`、`scan_jobs`、`room_purposes`、`observed_wind` | 要塞布局、分帧任务、房间用途与区域风向 |

画室主工程保留分层信息。浏览分区时可借相邻八块的一格边缘参与合成，首次索引或正式编辑仍要核验主工程。避免依赖本机分区页的文件名和内部格式。不同模组交换外观请使用独立图包，跨要塞复用请使用装修模板。`art.roofs()` 查询屋顶模式，玩家明确选择后可调用 `art.roofs('hide')` 或 `art.roofs('auto')`。

### 格式 9 与运行时能力

- `map.capability()` 中 `pack_format` 至少为 9 时可用。`body_plan`、`pose_conditions`、`attack_phases`、`corpse_layers`、`keyframe_tracks`、`joint_offsets` 表示支持原生挂点条件、姿态、攻击视觉阶段、完整遗体、关键帧及父子位移。可用性随宿主字段与实际可见样本而变。未取得事实时，相应条件不匹配。
- `art.list()` 和资源包详情增加 `poses`、`phases`、`bones`、`joints`、`timelines`、`keyframes`，依次统计姿态、攻击阶段、挂点检查、跟随关系、时间轴条数和关键帧总数。命令行中用 `links` 表示跟随关系、`keys` 表示关键帧。`updates` 记录增量变化，`frame_changes` 只跟踪旧式全局图集时钟。两种动画可以混用。
- `anatomy.lua` 内部使用当帧的种族与亚种身体连接缓存。按需检查身体、移动与攻击。每个单位最多检查 1024 个部位，每条连接链最多向上 64 级，动作列表最多 128 条。仅查询可见、未笼禁的活体。遗体走可见区域的地面物品索引，不跟踪历史死亡位置。`rig.lua` 计算每层当前格号和相对位移，活动单位分开计时，暂停不会额外推进。
- 支持身体连接检查和二维部件平移。原生部位代码与画师的图层名各自独立。贴图不参与碰撞、动作调度或伤害判断。未知飞行、部位或昏迷状态可留普通图兜底。已有 Lua API 1 客户端不需要更改数据包或渲染命令。

### 格式 8 与运行时能力

- `map.capability()` 的 `pack_format` 至少为 8 时可用。可分别检测 `actor_spans`、`body_parts`、`animal_patterns`、`paired_roles`、`walk_interpolation`、`turn_blending`。这些能力描述图包解析与绘制能力，具体世界可能缺少某种原生样本。旧包保留原来规则和层号。
- `art.list()` 的 `footprints`、`parts`、`roles`、`coats` 分别统计带尺寸的规则、新增身体部位规则、组合角色规则、毛色或花纹规则。`smooth`、`turn` 为图包中的过渡刻数。`aw-art status` 和资源包详情可查询。`rectangle_animations` 同时包含建筑与角色整图动画。
- 开启 `smooth` 或带关键帧的数据包实体通道使用可分割的投影路径。一个源格最多分为四片，分片以目标格为单位参与鼠标、面板、同组优先级和原生裁剪。仅移动块重新检查目标能见度，地形与传统包仍可用原生批投影。12 字节内部命令保留目的格坐标与格号，裁剪标记使用内部尺寸字段保留区。不要混装旧 DLL 或在客户端拼装私有命令。
- `visible` 含部件、成对角色、转身混合和跨格分片。32768 条绘制预算按实际命令计。尽量缩小透明部件占地，先在单位密集区核对性能。超限会停止该批绘制。单格显示宽或高达到 1024 像素时降级为整格。位置只影响贴图，不改变寻路、占地或任何游戏数据。
- 离线回归新增 `tests/actors8.lua`、`tests/fauna.lua`、`tests/editor8.cjs`，并扩展了增量、原生裁剪与图集保护测试。格式 9 的动作、姿态与时间轴回归见 `tests/actors9.lua`、`tests/anatomy.lua`、`tests/rig.lua` 和 `tests/editor9.cjs`。

### 格式 7 与运行时能力

```lua
local map = reqscript('anvilweave-ascii')
local c = map.capability()
if (c.pack_format or 1) >= 7 and c.hand_layers and c.movement8 then
    local packs, why = map.packs().list()
end
```

- `actor_appearance`、`animal_growth`、`equipment_finish`、`hand_layers`、`combat_conditions`、`movement8` 分别表示支持外观、年龄与体型、染色与磨损、左右手、伤势与战斗、八方向移动选择。图包语法参见 [美术作者指南](ARTIST.md#八向角色与自动换色)。
- `art.list()` 新增的 `appearances`、`finishes`、`hands`、`combat` 对应 `aw-art status` 下的 `appearance`、`finish`、`hand`、`combat`，分别统计外观及成长、染色或磨损、左右手、伤势或战斗的规则数。同一规则可同时计入多项。`outfits` 只统计实际装备部位。
- 单次观察只读所需字段，不保留游戏对象。单人上限为 128 个动作、128 处伤口、512 条创伤分层、64 组组织样式、128 个颜色修饰，每件物品最多查询 64 处改良。无可靠证据时不满足对应条件，其他条件和通用图仍可生效。失去某一字段的支持不影响旧格式图包。
- 格式 7 和 8 各有独立角色图层顺序。新的人物条件键最长 256 字节。每包 64 KiB、单行 512 字节、1024 条规则的限制仍有效。不同格式或不同图包要跨组叠加时请复核图层编号。
- `studio.js` 是换色面板源文件，已经内联至 `artist-tool.html`。编辑后用 `python tools/embed-studio.py` 同步。美术作者只需 HTML。源码中的浏览器回归还包括 `node tests/editor7.cjs` 与 `node tests/studio.cjs`。

### 格式 6 与独立图包

```lua
local map = reqscript('anvilweave-ascii')
local c = map.capability()
if (c.pack_format or 1) >= 6 and c.equipment_layers then
    -- 打开图包时读一次。缺少动力支持时仍可使用普通人物图包。
    local rows, why = map.packs().list()
end
```

- `actor_conditions`、`equipment_layers`、`machine_power` 为独立能力标志。图包仍是纯数据。作者无需调用 Lua。规则与模板见 [人物与机械](ARTIST.md#人物与机械)。
- `art.list()` 的 `actor_rules` 统计居民与生物规则，`actions` 统计限定动作的规则，`outfits` 统计非身体部位，`power_rules` 统计设置动力条件的建筑。各项可重叠。`aw-art status 图包ID` 中对应 `actors`、`actions`、`equipment`、`power`。活动图包配置损坏时，通过原来源和目录保留错误及行号，旧通道继续绘制。
- 格式 6 的人物包先从可见单位中确定同格归属，再选各层。每次观察最多检查 32,768 个单位及 65,536 个库存条目。单人超过 256 个条目或剩余预算不足时跳过该人装备。只在需要时查询装备及材料，单次观察内共享子类型和材质结果。超过 128 个原生动作时放弃该人的行为判断。方向依据连续游戏刻内的实际位置，渲染帧率不会加快动作。
- 动力按原生建筑与网络双向归属判断。单次建筑扫描最多核验 32,768 个网络成员，重复引用复用核验结果。缺失字段、无网络、节点表不完整或超出预算时跳过动力条件。人物和机械不写入单位、装备、工单或传动网络，也不提供自动派工。

### 格式 5 与第三方接入

- 制作器将动画保存为按行编号的各帧左上角。每通道上限为 65,536 个逻辑格，按动画占地与不重复的静态格计数。矩形动画另限 1,048,576 个帧格，按各矩形的宽 × 高 × 帧数累加。越界时返回 `rectangle_bounds`，超过相应预算时返回 `palette_capacity` 或 `animation_capacity`。替换失败保留旧包。
- `building_conditions` 和 `rectangle_animations` 在 `list()` 行中为匹配条件的建筑规则数和多格动画规则数。通过 `map.capability()` 检查同名布尔字段。`aw-art status 图包ID` 中对应 `building_conditions` 和 `animated_rectangles`。
- 整图只读已揭示的实际占地。按需查询原生子类型、原料和工单。加载时检查枚举，变更时只提交与上一帧不同的格子。施工标记通过现有宿主适配器复核，仍在暂停施工的格子受保护。无法确定状态时保留界面遮挡。图包不生成建造或生产订单。
- 动画用当前游戏刻和每帧时长计算相位，同一图案的不同位置共用时钟。开工后接入正在播放的相位，不保证从第 0 帧开始。不读取存档的浏览器模拟器使用单独的演示时钟。可直接试用 [建筑动画与模拟地图](ARTIST.md)。

### 运行时与兼容性

`map.capability()` 的 `pack_format` 表示最高可读格式。`building_conditions` 和 `rectangle_animations` 分别表示支持建筑条件与多格动画。`native_remap` 标出原生索引替换是否可用，缺少快速路径时可用 Lua 处理。动画通道在投影后按游戏刻换图集索引，复用相同投影和纹理。`h:status().frame_changes` 包含初次建立索引表的次数。相同静态画面可直接复用。纯变体通道在加载分区或处理标记时稳定选格。地形快照包括室外标志，条件按地块事实缓存，状态变动由现有增量轮询处理。普通 API 1 的格号始终表示物理图集位置。

## Lua 图包作者接入


在图包自己的 `scripts_modinstalled` 中注册 AW 模组。下例把 16×16 图块的 PNG 放在注册脚本旁边。已有模组沿用自己的声明，示例中的坐标替换为本模组确认可见的目标。完整、可运行的版本见 `example/aw_ascii_demo`。

```lua
local aw = reqscript('anvilweave')
aw.register('my_pack', {version='1.0.0', requires={anvilweave='^1.54.22'}})

-- 从已载入要塞的启动入口执行。缺少组件时保持 ASCII。
if not dfhack.findScript('anvilweave-ascii') then return end
local map = reqscript('anvilweave-ascii')
if map.API ~= 1 or not map.capability() then return end
local h, why = map.open(aw.mod('my_pack', 1))
if not h then return nil, why end
local count, err = h:atlas('floor', 'floor.png', 16, 16)
if not count then h:stop(); return nil, err end

local tiles = {{x=83, y=65, z=67, atlas='floor', index=0, layer=0, opacity=255}}
h:onFrame(function(view)
    return view.z == 67 and tiles or {}
end)
-- 停止时调用 h:stop()。清理 AW 客户端也会释放图集。
```

### 调用约定

| 调用 | 结果与用途 |
|---|---|
| `map.API`、`map.VERSION` | 接口代数与组件版本。探测模块存在后再读取。 |
| `map.capability()` | 首次在受支持要塞中调用时核对 DLL 的 SHA-256 并初始化渲染通道。返回 `{api,version,backend,limit,incremental,texture_cache,regions,region_size,native_projection,terrain_watch,deltas,composition,adaptive,shared_budget_us}`，失败返回 `nil,reason`。这不代表图块已显示。 |
| `map.viewport()` | 返回避让基础边栏后的候选矩形 `x1,y1,x2,y2`，世界坐标含两端，`z` 为当前层。`map_w,map_h,depth` 是地图的宽、高和层数。`cell_w,cell_h` 为实际格宽高，`width,height` 为窗口输出像素。`nil,reason` 表示暂时不可画。 |
| `map.open(client)` | 仅接受当前要塞已登记、依赖可用的 AW 客户端。每个客户端一个句柄，重复打开返回相同句柄。 |
| `h:atlas(key,path,tw,th)` | 注册或原子替换本模组图集。路径相对 AW 登记脚本，必须为相对 PNG 路径。成功返回图块数。相同内容可复用，失败保留旧图集。 |
| `h:onFrame(fn)` | 绑定一个渲染回调。参数为视区副本。每次返回一个连续数组，空数组表示本帧不画。只在视区有效时调度，重复绑定替换原回调。 |
| `h:status()` | `error` 是本句柄最近检查原因，`visible` 是最近通过候选筛选的命令数，`occluded` 是候选命令中因动态界面被排除的命令数（不计基础留边、鼠标或原生裁剪），`closed` 表示句柄失效。菜单暂停回调时使用全局统计判断实际提交。 |
| `h:remove(key)`、`h:stop()` | 释放指定图集或整个句柄。旧句柄失效，重新开启需再次注册图集。离开地图、调用 `client:clear()` 时清理。 |
| `map.stats()` | `drawn` 为最近呈现帧成功绘制数，`state` 为底层结果，`last_batch` 为最近 Lua 批次结果。`frames,submitted,active,draws` 分别累计呈现帧、提交批次、绘制帧、绘制条数。`us,mean_us,peak_us` 是原生合成微秒数。`cached_pixels` 为 CPU 图集总像素。`driver,driver_flags,window_id,generation,window_flags` 描述最近呈现的后端和窗口绑定，`clipped` 是原生裁剪排除的条数，`guard` 表示查询当下的暂停原因。 |

每条命令包含整数世界坐标 `x,y,z`、所属图集键 `atlas` 和从零开始、先行后列展开的 `index`。`layer` 范围为 −32768 到 32767，默认 0，小值先画。相同图层按 AW 回调顺序和原数组顺序处理。`opacity` 范围为 0 到 255，默认 255，0 跳过。使用直通 RGBA PNG、最近邻缩放。图集宽高必须整除对应图块尺寸。

保留回调键 `anvilweave.ascii.v1`。不要在绘制回调中注册图集、启动或停止句柄。不要把摄像机坐标预先减掉。AW 统一投影、裁剪、排序，每帧一次批量传入原生后端。不要在回调中遍历整个世界。图包只生成可见且允许玩家看到的内容。隐藏区域过滤、地形识别、建筑与单位选择、冲突美术规则由图包负责，AW 不读取隐藏内容来帮图包做判断。

### 大地图和单格更新

自 0.3.0 起提供保留模式。图包把当前有权显示的世界坐标一次交给 AW，此后仅在状态变化时提交变化项。每个句柄只有一种供图方式，`setTiles` 与 `onFrame` 后注册的接管本句柄。使用 `map.capability().incremental` 前先确认能力查询成功。旧图包可原样继续用 `onFrame`，AW 不会假设回调返回的表内容恒定。

```lua
-- h 已注册 floor 图集。两个位置都由图包确认可见。
if h.setTiles then
    assert(h:setTiles{
        {id='west', atlas='floor', index=0, x=83, y=65, z=67},
        {id='east', atlas='floor', index=0, x=88, y=65, z=67},
    })
    -- 在后续事件回调中移动 west 并移除 east。
    assert(h:patchTiles({
        {id='west', atlas='floor', index=0, x=84, y=65, z=67},
    }, {'east'}))
end
```

| 调用 | 约定 |
|---|---|
| `h:setTiles(rows)` | 原子替换本句柄的整张表。成功后复制必要字段，调用方可以复用原数组。每行沿用原绘制格式并提供稳定的 id |
| `h:patchTiles(upserts, removals)` | 两个参数均为稠密数组，空数组写成 `{}`。前者给完整行，已有 id 整行替换，新 id 依次追加。后者仅给 id，删除不存在的 id 也成功 |
| `h:clearTiles()` | 清空全部保留行，注册的回调和图集仍可使用，后续可继续 patch |
| `h:status()` | `mode` 为 retained、regions 或 callback，尚未绑定时为空。`retained` 为保留行数，含离屏行。`rebuilt_blocks` 和 `reused_frames` 分别为累计重建分块数与整批复用帧数 |

- id 为 0 至 2147483647 的整数，或 1 至 64 个 ASCII 字母、数字、下划线、点、连字符。数字 7 与字符串 "7" 不同。相同图层内更新保留位置，删除后重新加入排到末尾。
- 成功返回 true。错误返回 nil 和原因，原表不变。无效 id 返回 `id`，单次请求内重复 id 或同时更新和删除同一 id 返回 `duplicate_id`，未进入保留模式返回 `not_retained`。无效行、稀疏数组、无效图集或超限时整次拒绝。任何增删改都应在绘制回调之外进行。
- 单句柄保留上限为 32,768 行，跨图包每帧可见指令的总限额仍为 32,768。大图包可用 `setTiles({})` 初始化，按区域分次 patch，移除远离当前视野的行。AW 不会把保留表写入存档。图包必须在隐藏状态改变时移除不再允许玩家看到的格子。
- 图集删除、替换或重新装入会使相关句柄的投影失效。若仍有行引用缺失图集或越界索引，该句柄整批停画，修正行或补回图集即可恢复。其他图包的相同 id 不受影响。

### 按世界分区供图

0.4.0 可让 AW 只向图包请求当前层的可见分区和少量周边分区。先检查 `cap.regions`，旧版可继续用 `onFrame` 或 `setTiles`。每个句柄只保留最后一次成功绑定的供图方式。独立示例命令为 `aw-ascii-demo regions`，`aw-ascii-demo refresh` 让所有分区重新加载，`aw-ascii-demo stop` 释放图集。

```lua
-- h 已注册 floor。这里用一个与地形无关的固定网格标记演示分区。
local cap = map.capability()
if cap and cap.regions then
    assert(h:onRegion(function(r)
        local x, y = r.x1 + 8, r.y1 + 8
        if x > r.x2 or y > r.y2 then return {} end
        return {{atlas='floor', index=0, x=x, y=y, z=r.z}}
    end, {prefetch=1, loads_per_frame=4, max_regions=128}))
end
-- 在地形或可见性变化的事件中，按世界格失效，勿在供图回调内操作。
-- h:invalidateRegion(x, y, z)
-- h:invalidateRegions()
```

| 调用或参数 | 约定 |
|---|---|
| `h:onRegion(fn,opts)` | `fn(r)` 同步返回稠密数组，单区最多 1,024 行，可返回空表。每行沿用 `onFrame` 格式，忽略 id。`r` 是一次性参数，含 `x1,y1,x2,y2,z,size`。坐标含两端，原点按 16 格对齐，边缘按世界实际大小裁剪。 |
| `prefetch` | 0 至 2 圈，默认 1。先请求当前层可见区，再按圈由内向外预取。预取可能读取视口外数据，图包仍须遵守已揭示范围。 |
| `loads_per_frame` | 每句柄每个可绘制帧最多回调 1 至 64 次，默认 4。缓存命中不消耗次数。回调次数不限制耗时，避免在回调中做文件读取、全图扫描或等待。 |
| `max_regions` | 每句柄缓存 1 至 256 区，默认 128。可见区优先，剩余空间用于预取。新视角取代旧队列。需腾空间时淘汰当前计划外最近最少使用的区。容量不足以覆盖可见区时该句柄暂停并报告 `region_capacity`。 |
| `h:invalidateRegion(x,y,z)` | 传入一个非负整数世界格坐标，丢弃包含它的分区。尚未缓存也可调用。下次需要时重取，局部刷新不会重载整个图包。 |
| `h:invalidateRegions()` | 清空本句柄分区和待处理队列，保留配置与提供者。地图尺寸或图集变化也会清理缓存。切档后须重新注册并绑定。 |

- 世界分区是数据缓存。等待加载时保留原 ASCII，不会沿用旧坐标画面。图包必须在地形、可见性或允许显示的内容改变时主动失效。大量改变用整批失效。只在帧间修改，绘制时写入返回 `drawing`，模式不符返回 `not_regions`。
- 同一 layer 内按分区行、列及区内数组顺序绘制。单区越界或跨 Z 返回 `region_bounds`，超出分区行数返回 `region_limit`，异常回调返回 `callback_failed`。错误区在可见时报告，整区留空，其他正常区继续绘制。错误和空区同样缓存，修复后主动失效即可重试。超出整帧绘制上限仍按原有 `capacity` 处理。
- `h:status()` 的 `regions` 在分区模式下含预取、空区与失败区，`retained` 为缓存行数，`pending` 是当前计划尚未调用的分区数，包括预取。`region_loads` 统计请求尝试，`region_evictions` 只统计容量淘汰。`entered/exited` 为可见分区累计进出数，`candidates` 为当前可见分区内待精裁的非透明行数，`projections` 为重新生成投影的次数。上述场景计数在重新绑定时重置。
- `setTiles` 继续按原数组顺序每 128 条一页。空间索引用 Z 层和 16×16 世界分区定位页内数据。平移时只更新进入、离开或被修改的页选择，重用重叠区已编码的世界坐标。静止且遮挡、鼠标与投影信息相同可复用输出。移动后仍需对候选命令进行本帧原生投影和精确裁剪。相同图层保持原有顺序。保留模式的 `regions` 统计非空索引分区。
- `map.capability().native_projection` 表示投影助手可用。单句柄超过 64 个不同可见候选图层时使用 Lua 精裁。缺少助手时，分区模式使用 Lua 投影，保留模式沿用早期路径。上述限制不改变核心 API 1。

### 0.5.0 动态地图

先取得 `local cap=map.capability()` 并检查返回值。老图包的 `onFrame`、`setTiles` 与原有分区配置可继续使用。下面的示例沿用已注册图集的句柄 h。独立示例 `aw-ascii-demo live` 每区最多显示一个已揭示的中心标记，干燥和有液体的格用不同图案。`refresh` 与 `stop` 仍有效。

**八邻与多格图。** `map.capability().terrain8` 为真时，可用 `watch='terrain8'`。该选项在四邻范围上增加四个角格，完整快照最多 1298 字节。区域手动失效也会纳入受影响的对角区域。格式 4～10 的数据包根据规则自动选择普通、四邻或八邻观察。每分区仍限 1024 条，恰好覆盖 16×16 格各四层。全局容量按命令数计算，透明叠层也占用预算。世界坐标平铺按图集实际列数取图，动画通道先映射到逻辑格，再复用现有动画与缓存。图包层高依次为地形底层、可选叠加层、建筑整图、居民与物品。每个非空通道会单独占用纹理和槽位。

**四邻与换季。** Lua 提供者可按需启用 `watch='terrain4'` 和 `seasonal=true`。先检查 `map.capability().terrain4` 和 `.seasonal`。例如给已有分区函数绑定四邻快照与换季刷新。

```lua
local cap = map.capability()
if cap.terrain4 and cap.seasonal then
    assert(h:onRegion(provide_region, {
        watch='terrain4', seasonal=true, checks_per_frame=1,
        loads_per_frame=4, budget_us=900, prefetch=0,
    }))
end
```

`terrain4` 额外轮询同层四条相邻边的单格宽地形，完整分区最多 1282 字节。对角格不参与。`invalidateArea` 在触及边界时连同相应邻区失效，`invalidateRegion` 按整区处理。变动检测受加载和轮询预算限制，变化可能经过数帧才显示。普通 `terrain` 保持原范围。提供者自身负责根据已揭示地形选图。

`seasonal=true` 使用宿主 `cur_season`，检测到变化时清空该通道的旧分区并依限额渐进重建。旧季节图会先撤下，重建期间显示基础 ASCII。`h:status().season` 是 `spring/summer/autumn/winter` 或 nil，`season_changes` 是自绑定后切换次数，包含进入和离开未知状态。未启用的通道不访问季节。使用格式 3 的数据图包按规则自动启用相应选项。

**地图和建筑。** 需要自动追踪地形时给 `onRegion` 传入 `watch='terrain'`。AW 对当前层的可见分区轮询，每次比较完整的分区快照。快照包含已揭示格的地形类型、液体深度、液体种类、室外标志和建筑占用。隐藏格只记录隐藏状态。建筑的材料、单位、物品与自定义逻辑不在该快照内。

```lua
if cap and cap.terrain_watch and cap.adaptive then
    assert(h:onRegion(draw_region, {
        watch='terrain', checks_per_frame=1, budget_us=900,
        loads_per_frame=4, max_regions=128, prefetch=0,
    }))
end
```

- `draw_region(r)` 由图包提供，返回上述分区格式。轮询只负责通知变化。图包仍须检查最新可见性，不能依赖缓存来推断隐藏内容。世界变化与重新检查之间有延迟。要求当帧撤下的内容应使用主动失效或逐帧回调。
- `checks_per_frame` 为每帧常规轮询上限，1 至 64，默认 1。冷启动、缓存再次进入视野时另行验证。检查失败的分区留空并报告 `terrain_unavailable`。恢复后重新供图。可用 `watch=function(r) return my_revision(r) end` 提供自定义版本号。必须稳定返回 Lua 整数或最多 256 字节的字符串，异常或非法值报告 `watch_failed`。同一帧可能读取两次版本号，回调应只读且开销小。
- `h:invalidateArea(x1,y1,x2,y2,z)` 以同层两个世界格为含端点的矩形，返回实际失效的缓存分区数，未命中返回 0。坐标非负、左右和上下不可倒置。该操作按缓存规模遍历，可用于建筑拆除、地形改造或其他事件。普通单格继续用 `invalidateRegion`。
- `h:status()` 新增 `checks` 版本读取次数，`updates` 已检测的分区版本变化数，`watch_errors` 读取失败次数。读失败同样纳入版本变化。错误分区不会遮住正常图包。

**移动对象。** `cap.deltas` 可用时，`h:onDelta(fn)` 为保留表绑定动态回调。已有 `setTiles` 内容保留，其他模式先建立空表。每个有效地图帧传入视口副本。每次只交付变化，使用稳定 id，移动同一 id 即撤掉旧位置。

```lua
-- visible_changes 是图包自己的变化来源，须过滤不可显示的单位。
assert(h:onDelta(function(view)
    local changed, removed = visible_changes(view)
    if not changed and not removed then return end
    return changed or {}, removed or {}
end))
```

返回值为两个数组，规则与 `patchTiles` 相同。无变化直接返回。抛错或非法增量时拒绝整次变更，该图包本帧留空，下一帧可重试。`h:onDelta(nil)` 保留现有表并停止自动更新。重新 `setTiles`、`clearTiles` 或改换供图方式会解除绑定。`status().dynamic` 表示已绑定，保留模式的 `updates` 统计成功提交的增量批次。AW 不会自动扫描全世界的单位或物品。

### 多图包协作

默认沿用原来的叠画。本功能需 `cap.composition`。两个图包约定相同的组名后即可在同一世界格互斥。单位标记和地面纹理若需要同时显示，应分属不同组。

```lua
assert(h:composition{group='terrain.surface',priority=20})
-- 查看本次合成发生的互斥，不会改动其他模组。
local report = map.conflicts()
-- 取消本句柄的互斥约定时调用 h:composition{}
```

- 组名区分大小写，使用 1 至 64 个 ASCII 字母、数字、下划线、点或连字符。优先级是 −32768 至 32767 的整数，默认 0。高者胜，相同优先级取模组 id 按字节升序在前者。只比较避让界面和鼠标后的可见命令。胜者保留该格全部图层，透明度为零不占格。半透明的胜者也会排除同组其他图包，想混色时使用普通叠画。
- 两个不同组、未分组图包及胜者保留的命令仍遵循原图层顺序。判断容量时仅在同组原有的位置内按优先级排列。超出余量时整包拒绝并撤销该包占格，允许后续图包填补。停用、移动或供图失败后下一帧重新决定归属。
- `map.conflicts()` 返回最近一次合成的冲突副本，最多 64 条。字段为 `group,winner,loser,count`。`count` 与 `h:status().suppressed` 均按被排除的命令条数计数。`visible` 只计通过仲裁的命令。接口只负责图包本帧的画面，无法接管未使用本组件的外部绘制。

### 自适应加载预算

`cap.adaptive` 可用时为 `onRegion` 加 `budget_us`，取 50 至 20,000 的整数微秒。不传即保持原有固定次数策略。自适应图包共享每帧最多 2,000 微秒的目标，单包实际分配受该池与其他图包约束。每帧轮换谁先处理，用已完成的分区耗时平滑估算下一次成本，优先供给可见缺区，预算耗尽时推迟剩余工作。`loads_per_frame` 继续作为硬次数上限。

时间目标只用于分区准备，不能抢占一个正在运行的回调。整帧渲染、合成、原有非自适应图包、`onDelta` 与其他游戏逻辑都可能额外耗时。`h:status()` 中 `budget_us,granted_us,spent_us` 分别为请求值、最近分配值、最近准备耗时，`load_us` 是估计单区成本，`quota` 为估算的次数上限，`deferred` 与 `overruns` 累计记录时间预算推迟和超时的帧数。时钟不可用时返回 `unsupported_clock`，图包可去掉预算选项重新绑定。

### 性能和缓存边界

AW 按插入顺序每 128 行分块。单格变化只重新编码涉及的分块。删除积累过多时会按原顺序压实。摄像机、格距、Z 层、界面保留区或图集切换后会重新投影。鼠标位置变化时重新避让鼠标格。多图层与多个所有者按原规则合并。旧图层和保留图层可以同时使用。

每帧仍会验证界面、提交当前可见批次，并在本帧游戏画面上重新合成。复用的是绘制指令与图集。不会复制上一帧的屏幕像素。首次建表、全局重排和全图平移仍有成本。若物品、单位等每帧大幅改变，可把它们放在单独的动态回调图包中。

`map.stats().cache` 为统计副本。各项数值按本次进程累计或当前占用报告。

| 字段 | 含义 |
|---|---|
| textures / pixels / budget | 当前常驻 SDL 纹理数、常驻像素和常驻预算。预算为 8,388,608 像素，按 RGBA8 约 32 MiB，未包含驱动开销 |
| uploads / hits | 累计上传、跨帧复用次数，同帧同图集最多各计一次 |
| evictions / invalidations | 累计移出常驻纹理数、整个后端缓存失效次数 |
| alpha_changes / idle_limit | 实际设置透明度的累计次数、允许闲置的呈现帧数，默认 180 |

### 给自绘界面留出空间

普通 AW 文字、按钮、输入区、地图标记、图像回退、提示和有边界的 HUD 或窗口会自动参与这一帧的界面避让。由其他方式绘制的控件可以在同一帧的 AW 回调内主动声明区域。此操作只影响 Classic PNG 合成。它不绘制界面，不注册输入，也不占用下一帧。

```lua
local client = aw.mod('my_pack', 1)
client:onRender('corner_panel', function(frame)
    if panel_is_open and map.reserve then
        local ok, why = map.reserve(frame, 12, 9, 24, 5)
        -- 返回失败时，保留原有界面和按键逻辑。
    end
end)
```

- `map.reserve(frame,x,y,w,h)` 使用 AW 界面左上角为零点的格坐标，随居中布局自动偏移。起点必须位于当前界面内，宽高为 1 至 65535 的整数，末端可裁剪。每层每帧最多 128 个声明，重叠格只扣一次。成功返回 true，失败返回 nil 和 `inactive_frame`、`argument` 或 `capacity`。没有活跃的 Classic 渲染通道时可以忽略 `inactive_frame`。
- `map.coverage()` 返回最近合成阶段保留的矩形副本和批次状态。矩形包含 `x,y,w,h,source`，以物理屏幕左上角为零点，单位为格。只列出与候选区相交的部分。来源为 `aw` 或 DFHack 控件名。当前处于菜单时返回空表和暂停原因。该快照用于诊断，下一帧的布局可能不同。
- `viewport()` 同时给出屏幕格数 `cols,rows`、居中的界面矩形 `ui_x,ui_y,ui_w,ui_h`。世界坐标减去 `left,top` 得到屏幕格，地图标记无需加界面偏移。绘制仍提交世界坐标。Lua 计数与实际绘制可能差异很大，请优先查看 `stats().drawn` 和 `state`。

### 限制与回退

- 在屏幕与居中界面的交集内，左、上、右、下至少保留 8、7、30、9 格，并跳过鼠标格。只有默认要塞视图允许合成。选项、其他焦点、悬浮说明、警报、顶层 UI、布局未同步或无法读取控件边界时暂停。SDL 裁剪只放行完整格，非全幅视口、非 1∶1 缩放、非窗口目标、隐藏或最小化窗口不提交旧帧。
- 自动避让读取已启用且匹配焦点的 DFHack 控件矩形。第三方可见性函数不重复调用，可能多留空白。暂停时额外读取地图笔记、施工暂停两个控件已缓存的屏幕坐标。这些缓存可能延迟更新。未声明的越界自绘和合成之后才发生的布局变化无法预判。自绘模组请使用 `reserve`。
- 64 个图集槽，全局最多 16,777,216 个 CPU 图集像素。单 PNG 最多 8 MiB，单边不超过 2048，单图集最多 65,536 格。每帧最多 32,768 条命令。单个模组的批次越界时丢弃该批次，其他已通过的批次仍可绘制。
- 常见回退原因包括 `unsupported_host`、`graphics_mode`、`no_fortress`、`overlay_disabled`、`not_installed`、`invalid_component`、`load_failed`、`unsupported_abi`。帧状态可能为 `ui`、`ui_layer`、`hover`、`aw_ui`、`overlay_layout`、`transition`、`window`、`rebind`、`reset`、`renderer_closed`、`target`、`resize`、`viewport` 或 `idle`。出现错误时保留原版 ASCII，勿尝试开启图形模式绕过。
- `not_registered`、`stale_session`、`closed` 需要核对本次要塞客户端。`invalid_path`、`missing`、`invalid_png`、`dimensions`、`decode` 和 `capacity` 表示素材或预算问题。`unknown_atlas`、`sparse`、`tile` 表示整个作者批次无效。回调抛错沿用 AW 单图层故障隔离。
- SDL 纹理仅在游戏窗口的呈现线程创建和回收。先淘汰本帧不用且最久未用的图集。同帧所有图集都需要时，超出常驻预算的部分使用临时纹理，峰值可高于常驻预算。连续闲置超过 180 个呈现帧会回收。删除或更换图集后在下一次有效呈现时回收，释放句柄时 CPU 图集立即释放。渲染器销毁或设备重置会使原绑定失效。彻底卸载组件需退出测试进程。
- 更换游戏版本、字体或渲染后端后，请先在独立副本核对地图对齐、菜单避让和图包切换。宿主不匹配时保留原字符显示。

## 构建和复验

以下命令使用 GitHub 源码树。美术工具包可直接离线使用，不需要安装构建工具。

在仓库根目录准备 PowerShell 7.3+ 和 Zig 0.13.0。`AW_ZIG` 指向 Zig 可执行文件。设置 `$mods` 为已审核的 Dwarf Actions 与 Dwarf Walking 原组件输入目录（目录结构和校验见 `tools/build-components.ps1`）。构建脚本先解压标准包，额外编译 ASCII 和音频，保持纯 Lua 包独立。可选的 Windows 构建命令如下。

```powershell
./tools/build.ps1
./tools/build-components.ps1 -Mods $mods
Set-Location classic
lua ./tests/corners.lua
lua ./tests/buildings.lua
lua ./tests/looks.lua
lua ./tests/actors.lua
lua ./tests/actors9.lua
lua ./tests/pack53.lua
lua ./tests/cross53.lua
lua ./tests/sector53.lua
lua ./tests/region-recovery53.lua
lua ./tests/actors10.lua
lua ./tests/anatomy.lua
lua ./tests/rig.lua
lua ./tests/actors8.lua
lua ./tests/fauna.lua
lua ./tests/power.lua
lua ./tests/building-state.lua
lua ./tests/rectangles.lua
lua ./tests/neighbors.lua
lua ./tests/seasonal.lua
lua ./tests/direction.lua
lua ./tests/patterns.lua
lua ./tests/distribution.lua
lua ./tests/workshop.lua
lua ./tests/manifest.lua
lua ./tests/mapping.lua
lua ./tests/markers.lua
lua ./tests/art.lua
lua ./tests/fallback.lua
lua ./tests/coverage.lua
lua ./tests/incremental.lua
lua ./tests/regions.lua
lua ./tests/spatial.lua
lua ./tests/endurance.lua
lua ./tests/terrain.lua
lua ./tests/composition.lua
lua ./tests/demo.lua
```

画室网页回归需要 Node.js、Playwright、pngjs 和已安装的 Edge。运行 `node tests/editor52.cjs` 验证 2,048 格旧工程，再用 `node tests/editor53.cjs` 覆盖 4,096 格、跨房间拖动、超限回退和撤销重做。两组测试均在浏览器离线环境执行。

角色和基础图集另执行 `node tests/actor-tool.cjs`、`node tests/artist-tool.cjs`、`node tests/preview-test.cjs`、`node tests/editor7.cjs`、`node tests/studio.cjs` 、`node tests/editor8.cjs` 和 `node tests/editor9.cjs`。

`build.ps1 -Probe` 仅供隔离验收。普通组件不含帧读回、窗口调整和单帧裁剪测试入口。发布构建固定校验 DLL 的 SHA-256。

AW 原创部分使用 CC BY-NC-SA 4.0。MinHook 按其自带许可分发。未引入 dwarf-render-core 的闭源角色渲染代码。
