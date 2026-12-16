Count pauses automatically each time a fortress loads.

Open `anvilweave ui debug @@ID@@` to see this session's count. `@@COMMAND@@ status` prints the running state. Try `anvilweave lifecycle @@ID@@ stop` or `anvilweave lifecycle @@ID@@ restart`. A new start resets the counter. The example opts into two retries. Only enable automatic recovery when starting again is safe.

读档后自动统计暂停次数。用 `anvilweave ui debug @@ID@@` 查看本次计数，`@@COMMAND@@ status` 查看运行状态。用 `anvilweave lifecycle @@ID@@ stop` 停止，`anvilweave lifecycle @@ID@@ restart` 重新启动。每次启动重新计数。示例允许自动重试两次。只有能安全重复启动时才启用恢复。
