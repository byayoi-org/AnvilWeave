# AW Quest · 任务交付

按本要塞当前的检查结果推荐一件候选物品。需要 DFHack 与 AnvilWeave 1.43.0 或更高的 1.x 版本。将 `aw-quest` 文件夹复制到 `mods/`，完全重启后运行 `anvilweave doctor`。可单独安装。

1. 在接收方的隔离测试要塞运行 `aw-quest identity`，记下目标 ID。
2. 在来源要塞运行 `aw-quest stock`，选取一块合规的普通铁锭。用 `aw-quest inspect 123` 复查，请把 123 换成本地物品编号。
3. 用 `aw-quest reserve sample1 123 TARGET` 预留，将 TARGET 替换成目标 ID。用 `aw-quest status sample1` 查结果。
4. 测试完执行 `aw-quest cancel sample1` 释放未提交的预留。下一轮请使用新操作号。

预留会记录持久状态，仅参与 AW 协作的模组受其约束，原生任务仍可能搬走或消耗物品。示例不会自动扣货或入库。重复同一操作时保持接收方和物品不变。若提示回滚或待核对，先停止操作。

Developed and maintained by [月之神社同人社区](https://byayoi.org/). Run `aw-quest stock` to inspect candidates. This example only reserves and releases items using the public AW API.
