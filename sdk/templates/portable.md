## AW-managed Lua compatibility

Run `@@COMMAND@@ status`. On load and pause the mod watches the population using AW's citizen cache. Edit the body of `update` to try a different public API. Run `anvilweave ui debug @@ID@@` for the sample and `anvilweave compat @@ID@@` for the current host decision.

The fortress-lua profile accepts exact Windows builds reviewed by AW. An unknown release blocks startup until AW validates it. Direct DF structures, raw DFHack calls and native plugins need separate checks. Keep the AW 1.x dependency and review any extra host dependencies before distributing.

## 由 AW 管理版本兼容性

加载要塞或暂停时，示例通过 AW 的公民缓存记录人口。修改 `update` 里的调用即可使用其他公开接口。运行 `@@COMMAND@@ status` 查看人数，运行 `anvilweave ui debug @@ID@@` 查看记录。可用 `anvilweave compat @@ID@@` 检查启动条件。

本示例只在 AW 已验证的 Windows 版本组合上启动。若 DFHack 更新后尚未通过验证，先检查 AW 是否有更新。自己添加的底层结构访问、DFHack 调用和原生插件仍需单独验证。
