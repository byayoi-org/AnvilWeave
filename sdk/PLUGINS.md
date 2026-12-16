# AnvilWeave 原生扩展管理中心 · Windows x64

安装 AW 的 Lua 核心库就能使用游戏内查看器。只有需要另装原生插件的玩家才需要这个独立工具。工具不包含 DLL。

## 先检查，再安装

1. 在 DFHack 控制台运行 `anvilweave ui plugins`。前面列出有问题的插件，随后是已声明的插件及 DFHack 发现的其他插件。按 Ctrl-F 搜索插件名或模组 ID，Ctrl-R 刷新。`anvilweave ui plugins my_mod` 可按登记 ID 筛选，仍会列出共用同一插件的其他模组。Ctrl-G 返回全部。`disabled` 表示开关关闭，`loaded` 表示已经加载。
2. 运行 `anvilweave plugins`，记下实际的 DFHack 版本和 Hack path。也可用 `lua print(dfhack.getDFHackVersion(), dfhack.getHackPath())`。关闭游戏。若几个模组要求不同的 DFHack 版本，先找相互兼容的发布版本。
3. 从可信的 AW 发布页获取管理工具，从可信的插件作者发布页获取原生 ZIP。只解压管理工具。打开解压目录中的 PowerShell。保留脚本和同目录的辅助文件。仅查看本地 ZIP 可运行下列命令。

```powershell
./AnvilPlugins.ps1 ./my_plugin.zip
```

4. 用实际路径、版本和发布页给出的 ZIP SHA-256 替换下面的值。第一个调用只预览。第二个调用会在 `READY` 时请求确认。未提供发布页哈希时可以省略 `Sha256` 字段，工具会提示尚未比对外部哈希。清单里的 DLL 哈希只能核对包内一致性，无法证明作者身份。

```powershell
$options = @{
    Package = 'D:/Downloads/my_plugin.zip'
    HackPath = 'D:/Games/DFHack/hack'
    DFHackVersion = '53.17-r1'
    Sha256 = 'REPLACE_WITH_THE_64_HEX_DIGITS_FROM_THE_RELEASE_PAGE'
}
./AnvilPlugins.ps1 @options
./AnvilPlugins.ps1 @options -Install
```

5. 确认来源、版本、哈希及目标位置，只有信任该插件时才输入插件名，区分大小写。直接回车取消。工具只复制一个 DLL，不启动游戏、不执行 ZIP 内文件、不自动加载或启用插件。原生代码会在 DFHack 加载时以玩家权限运行。
6. 重启后执行 `anvilweave plugin my_plugin` 和 `anvilweave audit my_mod`。DFHack 会检查实际插件名称、版本与 ABI。若失败，检查 DFHack 日志和作者提供的额外运行库要求。卸载时关闭游戏，核实来源后只移走自己安装的文件。

| 状态 | 含义 |
| --- | --- |
| `INSPECTED` | 已检查 ZIP，缺少目标路径或运行版本，未完成安装预检 |
| `READY` | 所填宿主版本与清单匹配，目标空闲，尚未安装 |
| `INCOMPATIBLE` | 所填 DFHack 版本与作者声明不同 |
| `PRESENT` | 已有同名且哈希相同的文件，无需重复安装 |
| `CONFLICT` | 已有同名但内容不同的文件。工具保留原件，不推测新旧 |
| `CANCELLED` | 玩家未输入准确的插件名，未写入 |
| `INSTALLED` | 已复制文件，仍需重启并检查加载结果 |

预检只接受 SDK 0.2 或 0.3 生成的标准 schema 1 三文件 ZIP，DLL 最大 128 MiB。请保留压缩包内部结构及原始清单。检查包括 ZIP 结构、文件名、平台、DLL 哈希、PE 文件头和六个 DFHack 导出名。目标目录必须已有 `dfhack.dll` 和 `plugins/`。宿主版本来自玩家填入的控制台输出，插件版本来自作者清单。额外运行库、实际 ABI 和运行效果需要在游戏中核对。若文件已存在，升级应按作者说明单独处理。工具不会替换现有 DLL。

## English

Run `anvilweave ui plugins` to inspect the full DFHack inventory or append a mod ID to see shared requirements. Run `anvilweave plugins` for the current DFHack version and hack directory. Close the game. Download the utility and plugin from trusted sources. Extract only the utility. Run the PowerShell examples above with your own paths and the ZIP hash from the publisher. The supplied DFHack version is compared to the author's manifest. The tool cannot establish trust, verify the actual ABI or resolve additional libraries.

Preview is the default. Only `-Install` with a `READY` result can prompt for installation. Check the destination, version and hashes. Press Enter to cancel or type the exact trusted plugin name to write one new file. Existing DLLs are never overwritten, including different versions. Native code runs with your privileges when loaded. Restart and check `anvilweave plugin my_plugin` or `plug my_plugin`. For removal close the game and remove only your own verified copy.

[月之神社同人社区](https://byayoi.org/) · [AnvilWeave](https://github.com/byayoi-org/AnvilWeave)
