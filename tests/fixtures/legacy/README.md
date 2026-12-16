# 两个独立 DFHack 测试包

分别把 `legacy-lamp`、`legacy-bell` 文件夹放进隔离副本的 `mods`。两个包均为 1.0.0（1000），可单独安装，均不依赖 AW，不读写存档。

- `legacy_lamp` 默认关闭。在测试要塞运行 `enable legacy-lamp`，恢复游戏再暂停，执行 `legacy-lamp status` 查看暂停次数。执行 `disable legacy-lamp` 清零并移除监听。卸载地图或世界也会清零并释放管理标记。
- `legacy-lamp external` 模拟其他工具持有，保持原开关状态并拒绝新的启停请求。`legacy-lamp release` 释放标记。切档后不会自动恢复。
- `legacy_bell` 仅在运行 `legacy-bell` 时打印一行。没有模块或启停接口，适配器应只展示清单信息，不加载或运行其入口。

在玩家主动选择 Lamp、核对包版本和入口后，调用 `reqscript('legacy-lamp')`。返回模块提供 `isEnabled()`、`getManager()` 和 `getPauseCount()`。管理标记为空时返回 nil，模拟持有时返回 `fixture_tool`。玩家确认后可用 `dfhack.enable_script('legacy-lamp', true)` 或传 false 停用。请求后重新读取 `isEnabled()` 核实结果。
