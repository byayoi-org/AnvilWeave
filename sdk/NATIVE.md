# 原生 DFHack 插件 · Windows x64

本指南适用于已经为 DFHack 编译好 C++ 插件的作者。一般的 AW 模组只需 Lua。SDK 不包含任何 DLL。工坊版 Lua 可以提供基础功能和安装指引，把原生组件作为单独的下载放在自己的版本发布页。

## 打包

使用你有权分发的单个插件。在 SDK 目录中运行下列命令，替换路径和两个版本号。

```powershell
./Pack-AnvilPlugin.ps1 -Plugin ./my_plugin.plug.dll -DFHackVersion 53.17-r1 -Version 1.0.0
```

- `-Version` 是作者发布的插件版本。`-DFHackVersion` 是编译所针对的完整 DFHack 版本。两个值均由作者填写。默认在当前目录输出，也可加 `-Root` 指定已有目录。同名 ZIP 内容不同时会停止。
- `my_plugin-1.0.0-dfhack-53.17-r1-win-x64.zip` 含原文件、`manifest.json` 和英文 `INSTALL.txt`。请在可信发布页同时公布工具打印的 ZIP SHA-256，说明来源、许可、目标游戏版本、是否需要启用以及额外运行库。清单内记录 DLL 的 SHA-256。哈希用于核对内容，无法证明来源可信。
- 工具离线读取 [PE 文件头和导出表](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format)，检查 x64 DLL 标志和 [DFHack 53.17-r1 要求的六个导出名](https://github.com/DFHack/dfhack/blob/53.17-r1/library/PluginManager.cpp#L262-L303)。它不执行 DLL，也不验证导出值、ABI、签名、依赖库或运行效果。请用同版本隔离环境做实测。依赖额外 DLL 的插件需另行提供相应说明。
- 请勿把原生文件混入 `aw.ps1 pack` 的 Lua 项目。单靠 [DFHack Mod 脚本发现机制](https://docs.dfhack.org/en/stable/docs/guides/modding-guide.html) 无法完成原生插件安装。具体文件能否通过工坊传输与能否加载是两件事，本工具不依赖工坊传输 DLL。

## 安装与定位

SDK 0.3 增加了[玩家预检与确认安装工具](PLUGINS.md)，可单独分发，支持 0.2 和 0.3 的标准原生 ZIP。游戏内运行 `anvilweave ui plugins` 查看共用者及版本要求。需要手动安装时也可按以下步骤操作。

1. 原生代码以玩家进程权限运行。仅使用可信来源，在安装前核对下载页哈希、版本和作者说明。在 DFHack 控制台运行 `lua print(dfhack.getDFHackVersion(), dfhack.getHackPath())`，记下实际版本和目录。Steam 的 DFHack 可有独立目录。
2. 关闭游戏，解压到临时目录，将可信的 `my_plugin.plug.dll` 复制到刚才输出的目录下的 `plugins/`。已经有同名文件时先查来源，避免覆盖其他模组或 DFHack 自带的组件。
3. 重启后用 [`plug my_plugin`](https://docs.dfhack.org/en/stable/docs/tools/plug.html) 检查状态。DFHack [启动扫描及按名加载](https://github.com/DFHack/dfhack/blob/53.17-r1/library/PluginManager.cpp#L850-L940) 都使用插件目录。已放好但未加载的插件可按作者说明用 [`load my_plugin`](https://docs.dfhack.org/en/stable/docs/tools/load.html)。仅当插件支持且需要时再用 `enable my_plugin`。若失败，先检查 DFHack 日志里的名称、ABI、版本或依赖库问题。卸载时关闭游戏，仅移走自己添加的那份文件。
4. 安装 AW 1.13+ 后也可运行 `anvilweave plugin my_plugin 53.17-r1`。`loaded` 且 `disabled` 表示已加载但开关关闭，`n/a` 表示无开关或状态不可用。`unknown` 需要人工检查。AW 的版本比较针对运行中的 DFHack，无法读取已安装插件的发行版本。

## Lua 接入

```lua
local aw = reqscript('anvilweave')
aw.register('my_workshop', {
    version='1.0.0', requires={anvilweave='^1.13.0'},
    plugin_checks={my_plugin={dfhack='53.17-r1', optional=true}},
})
```

`anvilweave audit my_workshop` 会检查插件。`optional=true` 会把问题降为警告。只有明确需要开关打开时才加 `enabled=true`。这些声明只用于审计，`aw.check` 和运行时不会自动阻止访问。使用插件前请自行判断并在不可用时停用相关功能。

```lua
local p = aw.pluginStatus('my_plugin', '53.17-r1')
if not p.ok then return end
```

若功能需要启用状态，另检查 `p.enabled == true`。兼容旧 AW 的可选集成应先检查 `aw.PLUGIN_API == 1`，旧版注册表不认识 `plugin_checks`，请按版本添加字段。游戏内 AW 不下载、复制、加载或启用 DLL。

## English

The optional [player utility](PLUGINS.md#english) reads native ZIPs produced by SDK 0.2 and 0.3. Run `anvilweave ui plugins` in AW 1.14 to compare the declared DFHack builds of mods sharing the same plugin.

Run the PowerShell example with your own Windows x64 DFHack plugin and exact target build. Publish the separate ZIP and its printed SHA-256 on a trusted release page with license and prerequisites. Only the DLL, its manifest and manual instructions are bundled. The packer checks the PE format and six named exports without executing the file. DFHack checks the actual name, ABI and version when loading. Test against the matching build before publishing.

Use `lua print(dfhack.getDFHackVersion(), dfhack.getHackPath())` to locate the correct installation. Follow `INSTALL.txt` for trusted files only. Workshop mod discovery does not install plugins into DFHack. Run `plug my_plugin` or `anvilweave plugin my_plugin 53.17-r1`. AW 1.13 checks the host version and live state. Registration checks are audit-only. Guard each optional feature with `p.ok` and, when necessary, `p.enabled == true`. AW never installs or loads native code.
