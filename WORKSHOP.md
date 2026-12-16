# AnvilWeave · 砧织 1.49.0

[Steam 创意工坊 · 3855339161](https://steamcommunity.com/sharedfiles/filedetails/?id=3855339161) · [GitHub 发布页](https://github.com/byayoi-org/AnvilWeave/releases/latest)

核心库已发布，工坊页面提供简体中文、繁体中文和英文介绍。示例 Mod 在 GitHub 独立分发。

![AnvilWeave 创意工坊封面](assets/workshop-cover.png)

封面左下角使用月之神社同人社区的像素 Logo（简称 **03**），原图见 [assets/logo.png](assets/logo.png)。

## 中文介绍

本模组由月之神社同人社区开发维护。 [社团官网](https://byayoi.org/) · [GitHub 源码](https://github.com/byayoi-org/AnvilWeave)

**AnvilWeave 是给《矮人要塞》Mod 使用的 DFHack 前置库。** 安装后可在游戏里查看哪些 Mod 缺少依赖、哪些设置对当前要塞生效，以及单位属性加成来自哪个 Mod。

1.49.0 将 AWX2 目录扩展至 30 种材料，修复了旧凭据误冻结问题。已冻结的交付不会自动解冻。请先备份双方存档与账本，使用新材料后不要降级。API 1 保持兼容，联网默认关闭。原创代码和文档采用 [CC BY-NC-SA 4.0](LICENSE)。

工坊提供标准版。需要短音效或共享原生渲染器时，在 GitHub 选用 Windows x64 组件版，只保留一份核心库。作者可下载 SDK 0.6.3 与独立接入试用包。通信联调包只供隔离测试。

在 DFHack 启动器输入 `gui/anvilweave`。Mods 页列出已登记的模块及依赖问题。加载要塞后，Settings 页可以修改配置，Buffs 页可以查看效果和剩余时间。其他 Mod 还可以在这里增加自己的页面。界面采用英文 DFHack 控件。

**安装与更新**

- 需要与游戏版本匹配的 DFHack。已在 Windows 的 DF 53.17、DFHack 53.17-r1 和 53.17-r2 上测试。
- 安装核心库并重启游戏。可用于已有要塞，无需新建世界或调整 RAW 加载顺序。示例包按需安装。
- 在标题界面和加载要塞后各运行一次 `anvilweave doctor`，检查已登记的依赖。升级示例时请同时更新其法语包。要求 0.x 的第三方 Mod 需要作者确认兼容性并更新版本范围。

**给 Mod 作者**

使用同一个客户端查询库存和工坊、监听生产、设置定时任务、保存要塞数据或添加界面。不同 Mod ID 下的同名监听可以同时运行。以下两行能在已加载的要塞中取得饮品份数和堆数。

```lua
local m = reqscript('anvilweave').mod('my_cellar', 1)
local servings, stacks = m:countItems{type='DRINK'}
```

在 Features 页管理已接入模组的开关。Runtime 页可查看协作资源和回调耗时。消息和服务需要 1.1.0，带同步释放回调的绘制权交接需要 1.1.1。基本功能登记依赖时使用 `requires={anvilweave='^1.0.0'}`。完整 API 和示例在核心库 README.md 中。依赖检查限于已经接入的 Mod，无法自动合并 RAW 或阻止第三方直接改写游戏数据。

**卸载前请先备份。** 属性效果会写入存档。停止施加效果的 Mod，在每个受影响的要塞运行 `anvilweave purge --all`，再用 `anvilweave buffs` 确认没有记录后保存退出。如果仍有待恢复记录，请保留前置库。

## English description

Developed and maintained by [月之神社同人社区](https://byayoi.org/). [Source code on GitHub](https://github.com/byayoi-org/AnvilWeave)

**AnvilWeave is a shared DFHack library for Dwarf Fortress mods.** Open `gui/anvilweave` to check registered dependencies, change settings for your fortress and see which mods have applied attribute bonuses. Mods can add their own tabs and actions.

Version 1.49.0 expands the AWX2 catalog to 30 materials and fixes false freezes for older receipts. Existing freezes require review. Back up both saves and ledgers. Avoid downgrading after using new materials. API 1 is retained and networking is off by default. Original code and documentation are licensed under [CC BY-NC-SA 4.0](LICENSE).

The Workshop provides the standard edition. For short sounds and shared native renderers, choose the Windows x64 edition on GitHub. Keep one core installed. Mod authors can download SDK 0.6.3 and the independent trial kit. The relay test kit is for isolated development only.

Install a matching DFHack build and restart the game after installing the library. Existing fortresses work. No RAW changes or new world are required. The demo is optional. Tested on Windows with DF 53.17 and DFHack 53.17-r1 and 53.17-r2.

Run `anvilweave doctor` at the title screen and again in a fortress. Upgrade the library and optional demo together. Mods that explicitly require a 0.x release need a compatible update from their authors.

The Features page controls participating mods. Messages and services require 1.1.0. Use 1.1.1 for synchronous renderer handoff. Authors can use API 1 for events, timers, site data, attribute effects, settings, UI, stock queries and production notifications. Declare `requires={anvilweave='^1.0.0'}`. The included README.md contains examples. AnvilWeave checks registered declarations and cannot merge conflicting RAW files or control external writes.

**Before uninstalling**, back up saves and stop the mods that apply attribute effects. In each affected fortress, run `anvilweave purge --all` and check `anvilweave buffs`. Save and exit once no effects remain. Keep the library installed while restorations are pending.
