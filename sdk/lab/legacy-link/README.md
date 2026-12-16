# Legacy Link

这是独立适配器样例。将本包与 AW 1.48.x、同一实验目录的 Legacy Lamp 和 Legacy Bell 安装到测试副本。仅在 Windows DF 53.17 与 DFHack 53.17-r1、r2 上开放控制。不会代替目标模组注册。

- `legacy-link lamp inspect` 只查脚本。进入要塞后用 `legacy-link lamp status` 读取目标公开状态。
- `legacy-link lamp enable confirm` 开启暂停计数。`legacy-link lamp disable confirm` 关闭。再次执行相同操作不会重复切换。
- `legacy-link lamp restore confirm` 在同一要塞会话恢复本次接手前的开关。仅状态仍与最后一次写入一致时可恢复。暂停次数不会回滚。退出要塞后由 Lamp 自行清理，记录不跨档。
- `legacy-link bell status` 只显示诊断，Bell 不被执行。

切换失败后先查看原脚本的状态，禁止盲重试。此处 confirm 表示调用者已明确决定执行。其他 Lua 代码同样可以传入此参数。只运行你信任的脚本。详见 SDK 的 SCRIPT-INFO.md。
