# 给同一个模组添加短命令

[English](#english) · [SDK 首页](README.md) · [原包联测](CLIENT-TEST.md) · [更新诊断](UPDATE.md)

SDK 0.6.25 支持为一个主命令声明多个别名。玩家可以输入 `rc status` 或 `cellar-quick status`，两者都调用 `river-cellar` 的命令函数。AW 只使用 `river_cellar` 这一个 ID。模组版本、依赖、设置与持久数据继续由主模块管理。玩家无需安装 SDK。

## 新项目

在解压的 SDK 目录打开 PowerShell。

```powershell
./aw.ps1 new river_cellar stock -Aliases rc,cellar-quick
./aw.ps1 check river_cellar
./aw.ps1 pack river_cellar
```

启动独立测试要塞后，先在 DFHack 用 `anvilweave discover` 核对三个入口的来源，再分别运行 `river-cellar status`、`rc status` 和 `cellar-quick status`。三个读数应一致。若有其他包提供同名入口，请换一个有辨识度的短命令。更新既有发布物时要同步增加版本与数字构建号。

## 已有项目

如果项目已经导出 `function command(...)` 且通过单入口检查，可以直接运行以下命令。这里以另一个已有模组为例。

```powershell
./aw.ps1 alias town_roster -Aliases town-list
./aw.ps1 check town_roster
./aw.ps1 pack town_roster
```

工具只创建声明和转发脚本。已有声明、目标文件已存在或主模块没有命令函数时会停止。原有自写别名须先在开发副本中移出，核对行为后再使用生成的入口。如需改名，先备份开发副本，将旧清单和它列出的转发脚本一并移出项目，再使用完整的新名单生成。保留原 ID 和主脚本名。

旧模板在模块扫描时提前返回。迁移时保留原有的 AW 加载和 `aw.register(ID, ...)`，把每次执行的部分移入函数，将模块扫描的返回放到函数定义之后。以下片段放在登记语句后。

```lua
function command(...)
    local ready, why = aw.check(ID)
    if not ready then qerror(tostring(why)) end
    local m, err = aw.tryMod(ID, 1)
    if not m then qerror(err or 'Load a fortress first.') end
    local action = ...
    if action and action ~= 'status' then qerror('Expected status') end
    m:log(tostring(m:get('total', 0)))
end
if dfhack_flags.module then return end
return command(...)
```

参数原样传入。转发脚本会将 `nil, 'code', 'message'` 转成 DFHack 报错，主命令如采用该返回约定也应自行显示错误。每次执行都重新取得当前要塞客户端，避免缓存上个存档的句柄。别名只提供玩家命令。其他代码需要模块接口时仍用主入口。

## 检查与诊断

- 根目录 `aw-aliases.txt` 采用无 BOM 的 ASCII，每行一个别名，可用 LF 或 CRLF。每包 1 至 16 个，每个最多 64 个字符，小写英文字母开头，可含数字和单个连字符。禁止主命令重名、重复项、AW 保留名、设备名、路径和扩展名。
- `check` 和 `pack` 核对清单与每个 `scripts_modinstalled/<别名>.lua`，只接受 SDK 固定转发内容。主入口仍按原规则核对 ID、版本与依赖，并检查一条直接登记声明和一个导出的命令函数。静态检查无法证明任意 Lua 的运行行为。额外的未声明入口仍被拒绝。
- `PackageReview.ps1` 对本地目录做只读检查。`test-clients.ps1` 解包检查后，在启动 Lua 前拒绝同批包的别名与主命令、别名与别名重名。正反序联测会检查主模块是否实际导出命令函数，只在模块模式扫描别名，业务行为需另做探针或实机观察。只对已审查、可信的包使用 `-Trusted`。
- `diagnose-update.ps1` 的 `dependency / command_collision` 表示同批 ZIP 有明确重名。查看 `diagnosis.collision.command` 和 `packages`。`unverified / alias_resolution` 表示离线无法确定目标安装的脚本搜索顺序。查看 `diagnosis.mods[].aliases`，在游戏中核对来源。存在其他直接宿主访问时仍需检查 `host_access` 等原因。
- 玩家调用时，别名先用 `dfhack.findScript` 检查主入口与转发脚本是否在同一目录。无法确认时拒绝转发。若别名本身被遮挡，DFHack 可能先选中别的脚本，AW 的转发逻辑不会运行。此机制不接管其他包，也无法保证检查后文件未发生变更。

## English

Use `./aw.ps1 new river_cellar stock -Aliases rc,cellar-quick` for a new project. Existing single-entry projects can use `./aw.ps1 alias town_roster -Aliases town-list` after exporting `function command(...)` from the main script. Keep registration and all site data under the original ID. Acquire a fresh client in the command function.

Use `check` and `pack` as usual. The ASCII `aw-aliases.txt` file lists one lowercase command per line. Keep all generated forwarders unchanged. They return immediately during module scans and check the resolved main script directory before calling the main module. A nil result followed by a string error code raises a command error.

`command_collision` identifies two packages with the same command. `alias_resolution` calls for an in-game check with `anvilweave discover`. Check which package owns each command before invoking it. A different script that shadows the alias can run first. Review all inputs before running trusted client tests.
