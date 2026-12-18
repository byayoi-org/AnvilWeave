# AnvilWeave 的社区平台方向

## 建议

优先把跨模组协作和长期兼容做成公共服务。作者能否不读 AW 源码就独立接入，玩家能否看懂冲突原因，维护者能否在新环境里复用旧模组包，是检验这项工作的三个标准。

[Fabric 的加载器文档](https://docs.fabricmc.net/develop/loader/)区分加载、依赖和面向具体游戏的接口。[Forge 的事件机制](https://docs.minecraftforge.net/en/latest/concepts/events/)让多个作者围绕同一事件接入。AW 可以借鉴这种分工。DF 的[原版模组声明](https://dwarffortresswiki.org/index.php/Mod_info_token)已能表达部分加载顺序，[DFHack](https://docs.dfhack.org/en/stable/docs/guides/modding-guide.html)能发现脚本、提供要塞事件和持久化。继续利用这些能力可以省去维护另一套启动程序的成本。

| 作者需求 | 接入方式 | 当前边界 |
| --- | --- | --- |
| 生成程序化对象时避免覆盖其他作者 | [Worldgen 实验](experimental/worldgen/README.md) | DF 53.17 实测，当前处理语言定义，仅用于新世界生成。 |
| 暂停事件、库存查询、居民状态和 UI | [AW SDK](sdk/COMPATIBILITY.md) 和 DFHack | 面向已验证的运行环境，仍需 DFHack。 |
| 多模组同时申请渲染、输入等资源 | AW 的 `claimMany` 和 `releaseMany` | 必须约定资源名和交接方式。未接入的模组可以绕开协调。 |
| 原生渲染组件随 AW 更新 | AW 的 Windows x64 可选包 | 第一份接口只验证了两个现有渲染器。没有开放任意 DLL 加载。 |
| 安装 DFHack 原生插件 | [原生插件工具](sdk/NATIVE.md) | `.plug.dll` 仍由 DFHack 管理。组件包不改写插件目录。 |

### 1.46 先观察未登记的模组

[模组发现](sdk/DISCOVERY.md)将 DF 包、当前世界清单、脚本搜索路径和 AW 声明分开对照。它能解释同名脚本被遮蔽以及同名包无法满足依赖的情况。扫描结果不会提供权限。没有声明的旧客户端仍能继续持有已申请的资源。对于有公开启停接口的旧模组，可由独立兼容模组按玩家选择协作。详细讨论和测试数据见[范围与验证](DISCOVERY-1.46.0.md)。

### 如何与未登记的模组协作

1.48 新增 [只读入口核对与独立适配器实验](sdk/SCRIPT-INFO.md)。主包只返回当前选中的入口元数据与原始文件摘要。适配器负责审核目标实现、核对宿主与版本、获取玩家确认、协调管理权并复查效果。缺少公开状态或恢复能力的命令保持只读。实验用的两个旧包均由项目自建。独立社区原包和外部作者的可用性反馈应另行统计。

### 如何决定何时自研加载器

先收集第三方作者无法通过原版接口或 DFHack 实现的具体场景。若多个独立项目确有共同缺口，再按平台和版本测量适配成本、发布时延、崩溃恢复以及回退路径。自行承接启动、内存布局、事件源和渲染后，这些成本会转移给 AW 维护者。现阶段没有验证整套替换的收益。

### 下一轮应验证的事

1. 让一位独立作者用公开 SDK 登记依赖和可选能力，记录必须直接调用 DFHack 的位置。保留接入完成的 ZIP 与校验值。
2. 只改 AW 的适配层和清单。用同一份 ZIP 检查标题界面、载入要塞、卸载、切档、故障隔离和未知主机降级。记录任何仍必须重发的模组。
3. 从多个项目的共同需求中选择下一项公开接口。为其写明版本、资源所有者、错误行为与弃用策略，并把现有调用者加入回归测试。现阶段不强制无关模组安装渲染组件。

## 1.30 开发版验证记录

- DF 53.17、Windows x64、SDL 2D，DFHack 53.17-r1 与 r2 的两份独立游戏副本均能从 AW 加载两份渲染器，完成绘制权交接。在两个版本上均运行了 51 组离线测试和 SDK 测试。实测不保证未来二进制兼容性。
- 独立 DF 53.17 副本没有 DFHack 或 dfhooks。先用原版生成对照世界，再通过 [命令行世界生成](https://www.dwarffortresswiki.org/index.php/Command_line) 运行两个测试世界。保留默认的原版模组，依次加入实验库和三个测试客户端。第二次颠倒客户端顺序。
- 客户端 A 以优先级 5 同时申请 AW_LUNA 和 AW_RUNE，B 以 10 申请 AW_LUNA，C 以 0 申请 AW_RUNE。两次均由 B 和 C 各生成 2,196 个词条，A 没有占住 AW_RUNE。日志中回退词条为 0。独立 Lua 测试还覆盖了全部六种注册顺序、同优先级裁决、外部定义保护与错误回退。
- 世界生成使用[原版 Lua 的程序化对象接口](https://www.dwarffortresswiki.org/index.php/Lua)，与 AW 的要塞脚本处于不同的执行环境。两者在构建时复用同一份版本比较和多资源分配代码。它们没有跨进程共享实时对象或状态。

## 1.31 宿主适配

1.31.0 把居民、地图、计时、事件、站点存储和插件状态的常用入口集中到内部模块。详细范围、源码检查和实机对照见[宿主适配验证记录](HOST-ADAPTERS-1.31.0.md)。

## 1.32 游戏对象访问

1.32.0 继续集中物品、建筑、任务及单位内部数据的常用访问入口。新增会话内对象引用，便于模组作者在延迟任务中重新校验对象。详细限制与实机结果见[对象访问验证记录](OBJECTS-1.32.0.md)。

## 1.33 界面与地图绘制

DFHack 的窗口、纹理、界面网格和地图视口入口集中到 `host-ui.lua`。AW 统一提交主动注册的图层，在绘制前复查资源归属，回调失效后清除暂存命令。详见[共享绘制验证记录](RENDER-1.33.0.md)。

## 1.34 输入与焦点

共享绘制层在成功提交后发布按钮和自定义交互区域。输入分发遵循绘制顺序与资源归属，按需接收键盘焦点并跟踪拖动。原生快捷键入口和界面输入状态由 `host-ui.lua` 统一读取。详见[输入验证记录](INPUT-1.34.0.md)。

## 1.35 主界面控件与自动布局

主界面和管理中心读取同一份控件声明和设置。面板复用 AW 绘制与输入层，按窗口空间安排位置，滚动列表只绘制可见行。通过 `m:showHud(page)` 打开，用 `aw.hudStatus()` 查看布局状态。详见[主界面控件验证记录](HUD-1.35.0.md)。

## 1.36 独立窗口

窗口复用现有绘制、交互和控件模块，支持多模组间的窗口层级、标签和嵌套分区。移动或缩放结束后可以记住当前要塞内的窗口位置。自定义消息框和管理中心仍沿用原接口。详见[窗口验证记录](WINDOWS-1.36.0.md)。

## 1.37 PNG 素材

图片按客户端和素材键登记。相同文件内容与切图尺寸共享一份动态纹理，绘制时解析当前纹理位置。缺图时可继续使用文字按钮。详见[素材验证记录](ASSETS-1.37.0.md)。

## 1.38 界面动画与时间轴

序列帧、位置与透明度在现有 AW 界面图层上按时钟采样。回调在本轮绘制提交后分发，晚到的帧合并循环通知。DFHack 53.17-r1 和未验证版本使用有上限的进程缓存，53.17-r2 使用动态纹理延迟释放。详见[动画验证记录](ANIMATION-1.38.0.md)。

## 1.39 自定义短音效

标准包和 Windows x64 包都提供 `AUDIO_API=1`。只想增加提示音的模组可以检查 `aw.audioStatus().backend` 或处理 `playSound` 的失败原因。如果核心玩法必须有声音，请在依赖声明中指定 `audio-v1`。该配置检查版本和文件，音频设备在首次实际播放时才打开。详见[音频用法](mod/anvilweave/README.md#139-自定义短音效)和[验证记录](AUDIO-1.39.0.md)。

## 1.40 统一资源包

资源声明、独立替换和跨模组复用共用现有的版本依赖图，使用 `RESOURCE_API=1`。声明阶段无需读取文件或创建客户端。运行时按键校验资源，绑定到使用者，独立回收引用。冲突和替换失败会显示在依赖诊断中。参见[使用指南](mod/anvilweave/README.md#140-统一资源包)和[验证记录](PACKS-1.40.0.md)。

[月铃](examples/luna-chimes/README.md)是独立示例，不随默认候选包安装。可从仓库根目录运行 `./sdk/aw.ps1 pack luna_chimes -Root ./examples` 单独打包。提示音使用 `python tools/generate-chime.py --luna` 重建。

## 1.41 玩家资源包管理中心

`PACK_MANAGER_API=1` 在 1.40 资源清单上增加要塞级偏好。管理页与控制台共用一套选择规则。写入成功后，只更新受影响的现有绑定。预览使用独立的临时资源，保持模组原有的播放状态。作者无需额外编写选择界面。参见[玩家操作](mod/anvilweave/README.md#141-玩家资源包管理中心)和[验证记录](PACK-MANAGER-1.41.0.md)。

## 从源码构建

普通 Lua 模组作者只需标准包和 SDK。使用 PowerShell 7.3 或更高版本及 Lua 5.3，在 AW 源码根目录运行以下命令。每次构建使用新的输出目录。

```powershell
./tools/test-ci.ps1 -Lua lua -OutputDirectory ./dist/local-check
./tools/build-sdk.ps1 -OutputDirectory ./dist/local-sdk
```

若要测试从已发布版本升级，请使用比基线更新的源码。将该版的全部 10 个发布文件放在同一目录，再运行以下命令。脚本会对照[仓库中记录的摘要](tests/fixtures/releases)验证下载文件，拒绝被替换的包和清单，在临时目录解压并对比 API、示例模组、模拟存档与回滚行为。原始下载目录保持只读。

```powershell
./tools/test-ci.ps1 -Lua lua -OutputDirectory ./dist/check-upgrade -BaselineDirectory ./inputs/aw-1.54.3
```

同一目录有多份已记录的基线时，应加上 `-BaselineVersion 1.54.3` 指定其中一份。维护新基线时，将核验过的发布记录加入 `tests/fixtures/releases`，并在 [API 升级测试](tests/upgrade/api.lua) 中独立记录旧版函数和常量数。真实存档的加载和退出仍需在隔离环境单独验证。

### 可选的 Windows 组件

完整候选包会从 [C 源码](native/audio/aw-audio.c) 构建 Windows 音频组件。请将 Zig 0.13.0 加入 PATH，或把环境变量 `AW_ZIG` 设为该版本的可执行文件路径。只编译该组件可以运行 `./tools/build-audio.ps1 -OutputDirectory ./dist/audio-build`。脚本将新生成文件的 COFF 时间戳归零。构建和加载组件时会分别核对 SHA-256。玩家无需安装 Zig。

`-Mods` 需要包含渲染器和许可文件的构建输入。Actions 0.8.3 与 Walking 0.2.16 的玩家包只含 Lua 客户端，旧版 0.8.1 和 0.2.14 的 DLL 也不匹配。请按[渲染组件构建说明](https://github.com/byayoi-org/dwarf-fortress-animation-mods/blob/991bbef1df30b443015c5a2615d6fa00f1fb623e/RENDERERS.md#build-renderer-candidates)生成 `components/`，将其中的 `dwarf-actions` 和 `dwarf-walking` 两个目录放到 `./inputs/mods/`。也可以把下面的 `-Mods` 路径直接指向生成的 `components/`。构建器按固定路径和 SHA-256 校验组件与许可文件。校验失败时请核对输入版本与工具链，保留原有校验。

完整候选包使用专用目录。第一条命令将 7 个 ZIP 和两份校验清单放进新目录。第二条命令从源码独立重建，再逐文件对照已有目录。第三条命令还会在临时目录模拟双向覆盖、标记丢失、组件缺失、内容损坏和同版本不同内容的构建冲突。测试需要 Lua 5.3，或指定 `-Runner` 和 `-LuaDll`。

```powershell
./tools/build-candidate.ps1 -Mods ./inputs/mods -OutputDirectory ./dist/candidate
./tools/build-candidate.ps1 -Mods ./inputs/mods -OutputDirectory ./dist/candidate -VerifyOnly
./tools/test-candidate.ps1 -Mods ./inputs/mods -OutputDirectory ./dist/candidate -Lua lua
```

在上面的完整测试命令中加上 `-BaselineDirectory ./dist/inputs/aw-1.29.0`，可以同时检查旧模组和存档升级。只需标准包时可使用 `-UpgradeOnly`，无需编译原生组件。旧包来源、命令和验证范围见[升级记录](UPGRADE-1.41.0.md)。

`SHA256SUMS.txt` 列出全部 7 个 ZIP。`SHA256SUMS-<版本>.txt` 兼容基础构建，只列标准包和两份示例。保留历史产物，遇到内容不同的同名文件请检查版本或改用新的测试目录。在相同 PowerShell 与 .NET 环境复现散列。

也可以单独构建所需的包。

```powershell
./tools/build.ps1
./tools/build-components.ps1 -Mods ./inputs/mods -OutputDirectory ./dist/windows
./tools/build-components.ps1 -Mods ./inputs/mods -OutputDirectory ./dist/windows -VerifyOnly
./tools/build-worldgen.ps1
```

升级组件时先在独立环境验证，再更新清单和回归测试。游戏中只安装一个 AW 主包。Worldgen 实验包有单独的 ID，不需要 AW 主包。
