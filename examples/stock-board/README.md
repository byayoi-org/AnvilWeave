# Stock Board · 库存看板

展示如何兼容旧核心与未安装的可选依赖。看板独立统计游戏饮品，安装果园后还会显示示例苹果和采收目标。

1. 安装 DFHack 和 AnvilWeave 1.30.0 以上的 1.x 版本。解压后应有 `mods/stock-board/info.txt`。重启并执行 `anvilweave doctor`，登记 ID 为 `stock_board`。
2. 进入要塞执行 `stock-board` 查询饮品。使用 AW 1.42 以上的 1.x 版本且安装 Orchard 2.x 时，额外读取两个 1.x 共享接口。
3. 在两包齐全时输入 `orchard target 30`，运行 `anvilweave ui debug stock_board`。可查看 `target` 和 `updates`，后者统计本次客户端启动以来的首次状态和后续回调。重复设置相同的目标不会增加计数。
4. 输入 `anvilweave lifecycle orchard stop` 后看板移除目标，饮品查询仍可用。输入 `anvilweave lifecycle orchard restart` 后目标恢复。完整切档或重启看板会重新计数。

Install DFHack, AW 1.30 or later in 1.x and the `stock-board` folder in `mods`. Restart and run `stock-board` inside a fortress. Orchard 2.x integration uses AW 1.42 or later in 1.x. Removing Orchard leaves the drinks report available.

由[月之神社同人社区](https://byayoi.org/)开发维护。
