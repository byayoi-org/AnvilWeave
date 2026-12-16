# AnvilWeave 1.39.0 自定义短音效验证记录

本地候选版 9055，SDK 0.4.18。沿用 API 1，新增 `AUDIO_API = 1`。本模组由[月之神社同人社区](https://byayoi.org/)开发维护。

## 给模组作者

将[示例提示音](examples/anvilweave-demo/scripts_modinstalled/sounds/chime.wav)放在入口脚本旁的 `sounds` 目录。在要塞启动回调中，已有客户端 `m` 可用两行代码给暂停事件添加提示音。

```lua
m:registerSound('pause','sounds/chime.wav',{bus='ui',volume=0.45,cooldown=350})
m:on('map.paused','chime',function() m:playSound('pause') end)
```

[作者指南](mod/anvilweave/README.md#139-自定义短音效)包含路径、音量、返回值与额度说明。[示例模组](examples/anvilweave-demo/README.md)支持 `anvilweave-demo sound` 试听、`anvilweave-demo sound pause` 开启暂停提示、`anvilweave-demo sound off` 关闭。使用 `anvilweave audio [id]` 查看播放状态和失败原因。

- 标准包能校验及注册 WAV。缺少组件时，播放返回 `false, 'absent'`。可选提示音可直接跳过该次请求。玩法依赖音频时可声明 `audio-v1`。该检查无法预知设备是否可用或玩家是否静音。
- 播放目前限 Windows x64、DF 53.17、DFHack 53.17-r1 或 r2、Windows x64 组件版和系统 XAudio2 2.9。只提供最多 5 秒的 16 位 PCM WAV，单声道或双声道，8 至 48 kHz，文件最大 1 MiB。未实现背景音乐、流式解码或空间定位。
- 游戏静音或有效音量为零时不启动播放。主音量和要塞的 UI 或音效音量与模组、注册、本次播放的音量相乘。播放中共用一个每三界面帧触发的检查，空闲时没有音频轮询。
- 按采样率、声道数和 PCM 字节共享样本，Lua 样本缓存为 8 MiB。模组最多注册 32 个，全局 256 个。单键、单模组、全局同时播放上限分别为 1、3、8。每秒单模组和全局分别最多启动 6 和 16 次。达到上限时只拒绝本次请求。替换失败时旧样本和正在播放的通道保留。

## 组件与资源生命周期

[音频适配层](mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-audio.lua)隔离 DF 设置读取和原生调用。[组件清单](mod/anvilweave/scripts_modinstalled/internal/anvilweave/components.lua)将音频与渲染分组校验，旧渲染标记不能启用音频。首次使用时再次检查固定文件的 SHA-256。模组无法通过音频接口指定 DLL，也无需在 DFHack 插件目录安装文件。

[Windows 播放器](native/audio/aw-audio.c)将每个正在播放的通道所需 PCM 复制到原生内存。该临时副本单独占用内存，不计入 Lua 样本缓存。停止时先调用 [DestroyVoice](https://learn.microsoft.com/en-us/windows/win32/api/xaudio2/nf-xaudio2-ixaudio2voice-destroyvoice)，等引擎读完数据再释放。首次有效播放打开设备，最后一个音效移除或卸载存档时关闭。首次打开可能造成短暂停顿，后续播放复用设备。组件更新需要重启游戏。

## 实机结果

两个独立的便携游戏副本使用同一份 143 名公民的 QA 要塞。分别用标准版与 Windows 组件版从标题界面进入存档。组件版与 Actions 0.8.1、Walking 0.2.14 及 DwarfTalk 0.79.0-alpha.1 同时运行。r1 使用已发布的 DwarfTalk，r2 使用同版本号的本地 AW 适配预览。两者均加载了未经修改的旧版 Fortress Pulse 测试模组。

| Windows 组件版 | DFHack 53.17-r1 | DFHack 53.17-r2 |
|---|---:|---:|
| 游戏刻 | 12,000 | 12,000 |
| 定时播放 / 暂停触发 | 20 / 1 | 20 / 1 |
| 共享样本数 / PCM 字节 | 1 / 22,050 | 1 / 22,050 |
| 行为采样 | 4,000 | 4,000 |
| 事件 | 94,384 | 91,721 |
| 回调 / 错误 | 170,420 / 0 | 168,323 / 0 |
| 动画循环 / 通知 | 25 / 101 | 25 / 101 |
| 清理后声音通道 / 绑定 / 缓存字节 | 0 / 0 / 0 | 0 / 0 / 0 |

[要塞音频测试](tests/fortress-audio.lua)在标准版验证组件缺失，在组件版验证游戏静音。两种情况都没有加载音频 DLL。随后仅在隔离测试中用固定增益和全零 PCM 驱动真实 XAudio2，验证两路并发、独立音量、停止其中一路、冷却、失败替换、队列播完、事件触发及清理。两个副本全程保留原来的静音设置。未评估实际听感、输出延迟、运行中切换音频设备或其他系统。

同轮回归覆盖窗口、HUD、输入、素材、动画、渲染、对象引用、资源交接、存储和六类 Eventful 事件。长测完成后单独注入回调故障，验证隔离、交接与恢复。媒体清理后两边活动纹理均为零，r1 按[纹理策略](ANIMATION-1.38.0.md)保留 33 个空闲图块，r2 上传及交还各 68 批。两份测试副本均已恢复到原有 AW 1.29.0 和原配置信息。

## 离线测试与构建

- 两个 DFHack Lua 运行库各通过 62 组离线测试。[音频专项](tests/audio.lua)包括损坏的 RIFF、异常 PCM、满额替换、毫秒计数回绕、定时器及设备故障、回调隔离、卸载和清理。
- [原生测试](tests/packages/audio.lua)只在独立的 DFHack Lua 5.3 测试进程中运行。将 `AW_TEST_AUDIO_DLL` 指向已核对摘要的本地构建，验证 8 路静音播放、无效参数、立体声、关闭、垃圾回收和重开。这项测试需要可用音频设备。
- SDK 校验及原样打包 WAV，11 个项目全部通过。声明覆盖 53 个核心函数和 224 个客户端方法，LuaLS 补全通过。另对 1.12.0、1.20.0 至 1.38.0 和 1.30.1 共 21 个旧版核心检查兼容项目与预期的依赖拦截。
- [生成脚本](tools/generate-chime.py)可逐字节重建示例的 500 毫秒双音提示。该文件使用 22,050 Hz 单声道 PCM，实测峰值为 9,895。已校验示例压缩包内的音频与源码一致。
- 按[源码构建说明](PLATFORM.md#从源码构建)编译。两次独立构建的 DLL 与 Windows 包内文件的 SHA-256 均为 `690baf3a7992d0987671944adb860c0b78c8bdc923f8595f4cc86319fbbefc0c`。全新安装、双向覆盖、旧标记及组件缺失、损坏测试通过。7 个 ZIP 和两份清单独立重建后逐字节一致。
