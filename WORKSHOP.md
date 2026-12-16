# AnvilWeave · 砧织

[Steam 创意工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3855339161) · [GitHub 发布页](https://github.com/byayoi-org/AnvilWeave/releases/latest)

![AnvilWeave 创意工坊封面](assets/workshop-cover.png)

## 简体中文

**AnvilWeave（砧织，简称 AW）是《矮人要塞》的 DFHack 模组前置库。** 它把多个模组的依赖检查、设置和运行状态集中到同一个游戏内窗口，也为模组作者提供一套共用的开发工具。

### 玩家可以用它做什么？

- **排查模组为何没有启动。** 查看已接入模组缺少哪些前置、版本是否匹配，以及同名脚本实际来自哪个模组包。
- **按要塞管理设置。** 在同一个窗口调整各个模组提供的功能开关和选项。不同要塞可以使用不同配置。
- **查清属性变化的来源。** 查看哪些模组给矮人施加了属性效果、改变了多少，以及效果还能持续多久。
- **了解模组怎样协作。** 查看共享资源由谁占用、哪些模组正在等待，以及回调耗时。

### 给模组作者

想在库存不足时提醒玩家，或在工坊完成生产后更新面板？AW 可以监听库存、生产和矮人的工作、进食、睡眠等行为。你可以直接使用计时器、要塞存档、通知、快捷键和界面控件，也可以让多个模组共享数据、协调资源使用。

### 安装与使用

安装与游戏版本匹配的 DFHack，订阅本模组，下载完成后重启游戏。已有要塞可以直接使用，无需新建世界。手动安装过 AW 的玩家请只保留一份核心库。

在 DFHack 启动器输入 **gui/anvilweave** 打开管理中心，输入 **anvilweave doctor** 检查依赖。界面使用英文。AW 可离线使用，具体玩法由接入它的模组提供。

由月之神社同人社区开发维护。[社团官网](https://byayoi.org/) · [源码、开发文档与示例](https://github.com/byayoi-org/AnvilWeave) · [安装与卸载指南](https://github.com/byayoi-org/AnvilWeave/blob/main/mod/anvilweave/README.md)

## 繁體中文

**AnvilWeave（砧織，簡稱 AW）是《矮人要塞》的 DFHack 模組前置庫。** 它把多個模組的相依性檢查、設定和執行狀態集中到同一個遊戲內視窗，也為模組作者提供一套共用的開發工具。

### 玩家可以用它做什麼？

- **找出模組無法啟動的原因。** 查看已接入的模組缺少哪些前置、版本是否相容，以及同名指令碼實際來自哪個模組包。
- **為每座要塞管理設定。** 在同一個視窗調整各模組提供的功能開關和選項。不同要塞可以使用不同設定。
- **查明屬性變化的來源。** 查看哪些模組對矮人施加了屬性效果、改變了多少，以及效果還能持續多久。
- **瞭解模組如何協作。** 查看共用資源由誰占用、哪些模組正在等候，以及回呼函式的執行時間。

### 給模組作者

想在庫存不足時提醒玩家，或在工坊完成生產後更新面板？AW 可以監聽庫存、生產和矮人的工作、進食、睡眠等行為。你可以直接使用計時器、要塞存檔、通知、快速鍵和介面元件，也可以讓多個模組共用資料、協調資源使用。

### 安裝與使用

安裝與遊戲版本相符的 DFHack，訂閱本模組，下載完成後重新啟動遊戲。現有要塞可以直接使用，無須建立新世界。手動安裝過 AW 的玩家請只保留一份核心庫。

在 DFHack 啟動器輸入 **gui/anvilweave** 開啟管理中心，輸入 **anvilweave doctor** 檢查相依性。介面使用英文。AW 可離線使用，具體玩法由接入它的模組提供。

由月之神社同人社區開發維護。[社團官網](https://byayoi.org/) · [原始碼、開發文件與範例](https://github.com/byayoi-org/AnvilWeave) · [安裝與移除指南](https://github.com/byayoi-org/AnvilWeave/blob/main/mod/anvilweave/README.md)

## English

**AnvilWeave (AW) is a shared DFHack library for Dwarf Fortress mods.** It brings dependency checks, settings and diagnostics together in one in-game window and gives mod authors a common set of tools.

### What can I do with it?

- **Find out why a mod did not start.** Check for missing dependencies and version mismatches, or see which package DFHack selected when scripts share a name.
- **Customize each fortress.** Adjust the options and feature switches offered by participating mods. Each fortress keeps its own settings.
- **Trace changes to a dwarf’s attributes.** See which mod applied an effect, how much it changes an attribute and how long it will last.
- **See how mods interact.** Check which mod holds a shared resource, who is waiting for it and how long callbacks take.

### For mod authors

Want to warn players when supplies run low or update a panel when a workshop finishes a job? AW lets you subscribe to stock changes, production events and activities such as working, eating and sleeping. Use shared tools for timers, fortress data, notifications, hotkeys and UI controls. Mods can also share data and coordinate access to resources.

### Getting started

Install a matching version of DFHack, subscribe to AnvilWeave and restart the game once the download finishes. Existing fortresses work. If you previously installed AW by hand, keep just one copy of the library.

Enter **gui/anvilweave** in the DFHack launcher to open the manager. Run **anvilweave doctor** to check dependencies. AW works offline. The mods that use it provide the gameplay features.

Developed and maintained by 月之神社同人社区. [Community website](https://byayoi.org/) · [Source, documentation and examples](https://github.com/byayoi-org/AnvilWeave) · [Installation and removal guide](https://github.com/byayoi-org/AnvilWeave/blob/main/mod/anvilweave/README.md)
