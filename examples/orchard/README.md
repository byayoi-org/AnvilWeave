# Orchard · 果园

展示怎样向其他模组公开单个配置项和一份库存副本。示例中的 12 个苹果是演示数据，游戏库存保持原样。单独安装即可运行。

1. 安装 DFHack 和 AnvilWeave 1.42.0 以上的 1.x 版本。解压后应有 `mods/orchard/info.txt`。完整重启，运行 `anvilweave doctor` 确认登记成功。
2. 载入要塞，运行 `orchard` 查看当前目标。首次默认为 20。输入 `orchard target 30` 或在 AW 的设置中调整目标，允许 0 到 1000000 的整数。
3. 可选安装 Stock Board 1.x。执行 `stock-board` 查看苹果样本和目标，或运行 `anvilweave ui debug stock_board` 检查订阅。目标随游戏保存，读档时重新公开。

模组 ID 为 `orchard`，版本 2.0.0。公开的 `target` 与 `stock` 两个接口各自使用版本 1.0.0。为自己的模组复用代码时，请同步更改 ID、目录、脚本名和使用者依赖声明。

Install DFHack, AW 1.42 or later in 1.x, and the `orchard` folder in `mods`. Restart, load a fortress and run `orchard target 30`. Stock Board is optional. The sample does not create items.

由[月之神社同人社区](https://byayoi.org/)开发维护。
