# relay-cargo

将本目录放到测试副本 mods 下。需要 AW 1.47.0 及以上 1.x 版。载入要塞后运行 relay-cargo。命令只规划 3 铁 2 铜并显示摘要与缺额。模块函数由测试 UI 分阶段调用。按 SDK CARGO.md 顺序使用 plan、preflight、reserve、send_confirmed、evidence_after_reload、import、approve_confirmed、receive、evidence_after_reload、import。两次 evidence_after_reload 分别在发货和收货存盘重载后调用。只在玩家确认后调用带 confirmed 的函数。许可到达后立即使用原句柄，禁止自动重试实物动作。两端使用 relay_cargo=delivery 授权。
