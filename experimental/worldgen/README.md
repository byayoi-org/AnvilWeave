# AnvilWeave Worldgen 0.1.2

由[月之神社同人社区](https://byayoi.org/)开发维护的原版世界生成实验。独立于 DFHack 和 AnvilWeave 要塞运行库。仅供新建测试世界使用。

把整个 anvilweave-worldgen 目录放到 mods。在新世界模组列表里保留 Vanilla Procedural Objects，启用本库并排在调用者前面。仅安装本库不会生成额外语言。请保留本库和调用模组，避免在已有世界中途替换。

调用者在自己的 `info.txt` 中添加 `[REQUIRES_ID_BEFORE_ME:anvilweave_worldgen]`，然后在 `scripts/init.lua` 中登记语言。下面的示例以英文词条的标识生成译名，只用于演示接口。

```lua
anvilweave_worldgen.languages('moon_demo', {AW_MOON=function(token) return 'lu'..token:lower():gsub('[^a-z]','') end})
```

同一作者模组一次登记一组语言。回调收到词条标识和序号，应返回 1 到 64 个小写英文字母。出错或返回无效数据时该词使用 `ava`，生成日志会记录数量。请保持确定性，不改变全局随机数状态。

第三个可选参数形如 `{priority=10,requires='^0.1.0'}`，版本范围指本实验库。返回 true 表示已登记。优先级默认为 0，数值越大越优先，同分按模组 ID 排序。进入生成阶段后统一分配，同组语言必须全部可用，未获准的模组不会占用其中任何一项。已有的外部定义优先。库只能协调使用本接口的模组，无法阻止后续脚本直接覆盖同名定义。

本实验没有要塞实时事件、存档写入接口、图形界面或动画功能。
