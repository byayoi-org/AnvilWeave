# 给已有 Mod 选用 AnvilWeave

将 [adapter.lua](adapter.lua) 复制到自己 Mod 的 `scripts_modinstalled/internal/my_cellar/adapter.lua`，把下文的 `my_cellar` 换成唯一 ID。复用文件时请保留署名及 [CC BY-NC-SA 4.0 许可](../../LICENSE)，标明修改，并遵守非商业性使用与相同方式共享条款。这个示例随源码提供，玩家不用额外安装适配器。

## 两行接入

把下面的代码放在 Mod 读入要塞后的初始化函数中。原有逻辑继续运行，安装了兼容版本的玩家会多一个库存按钮。

```lua
local m, reason = reqscript('internal/my_cellar/adapter').connect('my_cellar')
if m then m:button('stock', 'Drinks', function(c) c:log(c:countItems{type='DRINK'}) end) end
```

连接失败会返回 `nil, reason`，包括缺少前置库、版本不兼容、尚未加载要塞、登记被阻止和库加载错误。适配器只处理连接，不会自动登记 Mod，也不执行回调。出现依赖问题时可查看 `anvilweave doctor`。如果代码依赖一次操作的成功结果，可用 `pcall` 单独保护该操作。

| 调用 | 使用情形 |
| --- | --- |
| `connect(id)` | 默认要求 AnvilWeave 1.x 的 API 1 和 COOP_API 1，可使用 1.1 新增的协作接口。 |
| `connect(id, 'base')` | 只用旧接口时也接受 1.0.x。上面的库存按钮适用这种模式。 |

适配器不缓存连接失败的结果，也不保存客户端。每次读档时重新调用，依赖恢复后也能重试。避免逐帧查找脚本。旧逻辑与新逻辑如果能执行同一个动作，应只选择一个执行路径，避免重复计数。

## 首次导入旧配置

已有 Mod 自行读取旧配置，明确选择需要保留的字段。只在导入需要时，通过同一个固定入口文件声明配置。可以在脚本顶层执行这段代码。

```lua
--@ module=true
local id = 'my_cellar'
local adapter = reqscript('internal/my_cellar/adapter')
local ok, aw = pcall(reqscript, 'anvilweave')
if ok and aw and aw.COOP_API == 1 then
    local declared, err = pcall(aw.register, id, {
        version='1.2.0',
        config={sound={default=true}, interval={default=30, integer=true, min=1, max=600}},
    })
    if not declared then dfhack.printerr(tostring(err)) end
end

-- 进入要塞、读完旧配置后调用。返回给旧逻辑的选项保留原来的键名。
function resolve_options(legacy)
    local m, why = adapter.connect(id)
    if not m then return legacy, why end
    local success, imported, values = pcall(m.importConfig, m, {
        sound=legacy.play_sound,
        interval=legacy.frames,
    })
    if not success then return legacy, imported end
    return {play_sound=values.sound, frames=values.interval}
end
```

`m:importConfig(values)` 只处理已声明的配置。旧文件继续由原 Mod 管理。适配器和库都不会改名、移动或重写它。请等旧配置成功读取后再调用。第一次传入空表也会把默认值写入该要塞。

| 状态 | 行为 |
| --- | --- |
| 该要塞没有此 Mod 的配置记录 | 按当前配置结构校验，保留 `false` 与 `0`，补齐缺省项，写入一次，返回 `true, values`。 |
| 此前已保存设置，或玩家已重置为默认值 | 忽略传来的旧选项，返回 `false, current`。若原记录需要版本迁移，先在内存里计算当前值，常规 `m:config()` 访问时再提交迁移。 |
| 配置验证失败、迁移失败或存档记录损坏 | 抛出错误。上例由 `pcall` 接住，继续使用原选项并返回原因。修复后可重试。 |

导入只影响当前要塞，正常保存游戏后才会落盘。后续设置修改可用 `m:configure` 或管理中心的 Settings 页。若要沿用旧 Mod 的开关与持久化方式，可用 `m:feature` 对接原有读写函数，无需再导入同一开关。
