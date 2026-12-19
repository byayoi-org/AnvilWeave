# 用发布 ZIP 做离线接入测试

[命令别名与重名处理](ALIASES.md) · [English](#english) · [SDK 首页](README.md) · [共享接口](COMPATIBILITY.md#interop)

在 SDK 目录打开 PowerShell。准备 Lua 5.3 和已解压的 AW 核心目录，后者应包含 `scripts_modinstalled/anvilweave.lua`。下例使用 SDK 自带的两个示例和 AW 1.42 以上的 1.x 版本。

**先审阅代码再传 `-Trusted`。** 测试会用当前账户的权限执行核心、模组和探针。临时目录只用于分隔测试文件，Lua 代码仍可访问系统资源。只使用可信的运行器和 DLL。

```powershell
./aw.ps1 pack orchard -Root ./examples
./aw.ps1 pack stock_board -Root ./examples
$orchard = './examples/orchard-2.0.0.zip'
$board = './examples/stock-board-1.0.0.zip'
$options = @{CoreDirectory='../anvilweave'; Lua='lua'; Trusted=$true}
./test-clients.ps1 @options -Package $orchard,$board
./test-clients.ps1 @options -Package $board
```

将 `CoreDirectory` 改成自己的路径。单包仅运行 `forward`。第一次测试分别按输入和反向顺序注册，在独立目录和不同 Lua 进程中模拟加载要塞 A、B、再回到 A。每次加载都重复发送一次加载通知并在最后卸载。检查结果应包含 `PASS forward A-B-A` 和 `PASS reverse A-B-A`。第二次只提供看板，确认可选依赖缺失时出现 `stock_board optional orchard: absent`，并且看板仍能启动。

已持有支持 `runner <lua53.dll> <script.lua>` 的运行器时，可用下面的参数替代上面的 `$options`。SDK 不附带运行器或 DLL。`DFHackVersion` 指定模拟宿主报告的版本，默认值为 `53.17-r2`，请按测试目标填写。

```powershell
$options = @{
    CoreDirectory='../anvilweave'
    Runner='./lua-test-runner.exe'
    LuaDll='../DFHack/hack/lua53.dll'
    DFHackVersion='53.17-r2'
    Trusted=$true
}
```

两边各从空数据启动只能验证新装。需要升级验证时，参照[同一 ZIP 跨版本回放](UPGRADE.md)，让旧核心写入数据后再启动新核心。

## 为自己的功能写断言

把下面的代码保存到 ZIP 外的 `probe.lua`，运行 `./test-clients.ps1 @options -Package $orchard,$board -Probe ./probe.lua`。修改要塞 A 的目标，确认 B 保持默认值，回到 A 后仍可读到修改过的值。

```lua
local aw, ctx = ...
if ctx.phase ~= 'loaded' then return end
local orchard = aw.mod('orchard')
assert(orchard:config('target') == (ctx.index == 3 and 31 or 20))
if ctx.index == 1 then orchard:configure{target=31} end
```

| 探针参数 | 含义 |
| --- | --- |
| `aw` | 当前核心的公开 API |
| `ctx.phase` | `registered` 全部注册完成、`loaded` 要塞已加载、`unloaded` 已卸载 |
| `ctx.index` 与 `ctx.site` | 注册时为 0 和 nil，其余依次为 1/A、2/B、3/A |
| `ctx.order` | `forward` 或 `reverse` |
| `ctx.stage` | 常规测试为 `fresh`，升级回放依次为 `baseline` 和 `candidate` |

只通过 `-Probe` 显式加载探针。断言失败、抛出错误或返回 `false, '原因'` 会终止测试。缺少必需依赖、声明版本不匹配、受管服务未按时启动或卸载、残留定时器、`dfhack.printerr` 和运行器提前退出也会使测试失败。看到 `registration/dependency` 时先核对包和核心的版本范围。看到 `retrying` 时检查启动条件，模拟器不会推进时钟。

## 范围和限制

- 每次传入 1 至 24 个由 `aw.ps1 pack` 生成的 ZIP。每包最多 256 个文件，压缩前后各不超过 32 MiB，条目路径最多 200 个字符。拒绝重复包、路径跳转、链接和设备名。运行前对每个包执行 SDK 的 `check`。
- 测试只扫描注册入口和受管生命周期。用真实 AW 核心、模拟的 Windows 宿主、空库存（仅有 FOOD 和 DRINK 两种模拟类型）、空人口和两份内存站点数据。常规测试结束即清空站点。只有显式启用升级回放才将模拟数据交给另一个进程。运行器只记录定时器的注册和取消。
- 更新核心时保留同一份模组 ZIP，替换 `CoreDirectory` 后重跑。涉及 GUI、原生插件、定时任务、真实存盘、崩溃恢复及游戏内命令的功能仍需进游戏验证。

## English

Run the first PowerShell block from the SDK with Lua 5.3 and a trusted AW 1.42+ core in the 1.x series. Point `CoreDirectory` at the directory containing `scripts_modinstalled/anvilweave.lua`. Review all code before using `-Trusted`. Lua runs with your account's permissions. The optional runner must accept a Lua DLL and a script path. `DFHackVersion` controls the simulated host string.

Pass your own ZIPs from `aw.ps1 pack` to `-Package`. The driver checks each archive, then tests registration in both orders in separate processes and clean working directories. Run the consumer alone to check an absent optional provider. Each run loads A, B and A again, repeats each map notification and unloads between sessions. Expect one `PASS` per order. A single package only runs forward. The default runs start empty. For an upgrade, [transfer both simulated sites](UPGRADE.md#english) to another process with the same ZIPs.

Pass `-Probe ./probe.lua` to run the Lua example above with both samples. It receives `aw, ctx` at `registered`, `loaded` and `unloaded`. Check `ctx.order`, `ctx.index` and `ctx.site`. Raise an error or return `false, reason` to fail. Registration errors, unmet requirements, managed clients failing to start or stop, leaked timers, printed errors and premature exits also fail.

Limits per run are 1–24 archives, 256 files per archive, 32 MiB per archive before and after expansion and 200 characters per entry path. The mock recognizes FOOD and DRINK only. It uses empty inventories, no citizens and in-memory site data. It never ticks timers. Verify real saves, recovery, commands, GUI and native code in game.
