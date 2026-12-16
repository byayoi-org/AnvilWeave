# Luna Chimes · 月铃

这是一个可选的独立资源包示例，由[月之神社同人社区](https://byayoi.org/)开发维护。安装 AW 1.40.0 和配套 Demo 后，将本目录放入 mods 并重启游戏。执行 `anvilweave-demo pack`，03 动画周期会从 2.4 秒变为 3.6 秒，提示音换为低音双铃。实际播放需要开启声音及 AW Windows x64 组件版。执行 `anvilweave packs anvilweave_demo` 检查来源，用 `anvilweave-demo pack off` 清理。

附带一条西班牙语的库存目标译文，其余文字沿用语言回退。卸载时关闭游戏并移走本包即可。音效生成命令为 `python tools/generate-chime.py --luna`，从 AW 仓库根目录运行。开发者在本目录的上一级用 SDK 运行 `./aw.ps1 pack luna_chimes` 可打包本项目。

Install alongside AnvilWeave and Demo 1.40.0. Run `anvilweave-demo pack` for a slower badge, lower two-note chime and a Spanish stock target label. Run `anvilweave-demo pack off` to stop. Playback requires the Windows x64 edition. This add-on registers data only and has no fortress callbacks.
