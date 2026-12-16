# AnvilWeave 1.31.0 宿主适配与验收

本地候选版 9047 保留 API 1、现有存档键和已验证的宿主清单。SDK 0.4.10、插件工具 0.3.0、Worldgen 0.1.1 三份 ZIP 与上一轮完全相同。模组作者继续通过 `reqscript('anvilweave')` 调用公开接口，无需引入内部模块。

## 改动范围

| 内部模块 | 负责的接口 | 1.30.1 模块外命中 | 1.31.0 模块外命中 |
| --- | --- | ---: | ---: |
| [hosts.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/hosts.lua) | 居民与单位查询、地图、天气、版本、插件清单与状态 | 60 | 0 |
| [host-time.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-time.lua) | 游戏刻、日历、毫秒时钟、计时器创建与取消 | 80 | 0 |
| [host-site.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-site.lua) | 站点身份和加载状态、记录读写与删除 | 22 | 0 |
| [host-events.lua](mod/anvilweave/scripts_modinstalled/internal/anvilweave/host-events.lua) | 地图与暂停状态、Eventful 原生监听 | 15 | 0 |

[源码检查](tools/test-host-boundary.ps1)已接入测试与基础构建。表中数据来自两个标准包内的 Lua 文件，统计每组指定模式在其负责模块之外的文本命中，忽略整行注释。文件可能同时属于多组。此检查不识别所有别名或动态调用。RAW、单位内部结构、物品、建筑、任务、GUI 和渲染仍有直接宿主依赖。

```powershell
./tools/test-host-boundary.ps1
./tools/test-host-boundary.ps1 -ReportOnly
./tools/test-host-boundary.ps1 -Scripts ./previous/anvilweave/scripts_modinstalled -ReportOnly
```

### 运行行为

- 计时器在执行或取消前先失效。宿主重用编号、重复投递或取消报错时，旧回调不会再次执行。重复任务无法再次调度时会清理键并记录失败。通过 `m:cancel` 仍可在回调中取消自身。
- 同一个原生来源由多个监听者共用。解除监听只处理 AW 注册的回调。反应产物监听需要两个钩子，第二个安装失败时会撤销第一个。
- 无版本声明的普通记录与版本化记录一样，在读出时隔离表对象。只有调用 `m:set` 才会保存对读出值的修改。原有损坏记录保护和迁移检查继续生效。
- 插件清单的读取与业务判定分离。适配层负责识别宿主返回值，依赖诊断仍由 AW 处理。没有自动安装或启动新插件。

## 验收结果

测试使用 Windows x64、DF 53.17 的两个独立便携副本，分别加载同一份 143 人的测试要塞。两边均使用先前冻结的 [fortress-pulse 客户端](tests/fixtures/fortress-pulse-1.30.0.lua)。标题、载入、采样和暂停阶段均检查其运行状态。测试后核对客户端散列并恢复隔离副本原配置。

| 结果 | DFHack 53.17-r1 | DFHack 53.17-r2 |
| --- | ---: | ---: |
| AW 包 | 标准包 | Windows 组件包 |
| Lua 离线测试 | 53 / 53 | 53 / 53 |
| SDK 项目 | 11 / 11 | 11 / 11 |
| 持续运行游戏刻 | 12,000 | 12,000 |
| 健康检查 / 行为采样 | 20 / 4,000 | 20 / 4,000 |
| 行为事件 | 89,749 | 92,340 |
| AW 记录的回调次数 | 118,190 | 120,788 |
| AW 回调错误 | 0 | 0 |
| 6 类原生来源注册与清理 | 通过 | 通过 |

实机同时使用 Actions 0.8.1 和 Walking 0.2.14。r1 使用工坊 DwarfTalk，r2 使用本地兼容预览。工坊 DwarfTalk 仍会在 r2 注册前退出。本轮没有更改或发布其他模组，也没有对新宿主版本放行。

- [替代宿主测试](tests/host-adapters.lua)保留原业务代码和旧客户端，替换内部适配器并拒绝对所测原生入口的直接访问，覆盖载入、暂停、切档、共享事件、插件状态、存储和计时器。它只模拟部分交互，尚未实现脱离 DFHack 的要塞运行时。
- [故障注入](tests/host-handles.lua)覆盖编号复用、旧回调、取消异常、原生挂接失败和反应预钩子回退。[公开调用测试](tests/offline.lua)覆盖重复计时器再次调度时抛错或返回空值。
- [要塞适配测试](tests/fortress-adapters.lua)在每份暂停的专用 QA 存档上以 `test-copy start` 启动，继续游戏 15 刻自动暂停，再以 `test-copy check` 检查。验证居民、地图、站点、嵌套记录、计时器替换与取消，并对单位死亡、建筑变更、物品创建、任务完成、反应产物和任务创建分别登记两个监听者。此项核对挂接和清理，未强制触发全部六种游戏事件。
- [持续联测](tests/fortress-soak.lua)后继续执行属性恢复、资源交接、插件中心、审计、需求、性格、关系、空间和技能对照。每份副本核对 19 项属性、143 名居民及 10,153 对居民的空间关系。
- [构建回归](tools/test-candidate.ps1)重新生成并核对 7 个 ZIP 和两份校验清单，检查同版本冲突、标准包与组件包双向覆盖、标记缺失、组件缺失及损坏。构建步骤见[平台说明](PLATFORM.md#从源码构建)。

## 后续验证

DFHack 下一次更新时，先在未放行的宿主上确认受限模组按预期停止，再按受影响的适配模块逐项调整。保持客户端 ZIP 不变，重复标题、读档、切档、停用与恢复检查，记录哪些能力仍需模组作者更新。后续宜优先处理物品、建筑和任务查询，继续将直接访问原生对象的范围缩小。
