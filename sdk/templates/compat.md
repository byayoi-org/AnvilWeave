Check a DFHack version range and an optional Lua API before reading the map size.

Run `@@COMMAND@@ status` and `anvilweave compat @@ID@@`. Set the example range to the releases you support. If a check fails, only the fallback runs. Failures inside the selected callback still propagate.

运行 `@@COMMAND@@ status` 读取地图尺寸，用 `anvilweave compat @@ID@@` 查看每项条件。请按实际支持的版本修改示例范围。条件不满足时只执行备用路径，已选回调内部的异常仍会抛出。
