# 快照共享、过期与增量恢复

适用于 AW 1.54.24 的 API 1 客户端。基础选项和列名见 [模拟数据总览](SIMULATION.md)。

## 共享同一份读取结果

相同地图、分组、范围和筛选条件允许多个模组复用修订。每个客户端分别记录自己的默认 budget 和 max_age。某个客户端放弃自己的修订不会阻止其他已申请者继续读取。相同客户端重复请求相同修订时，显式查询以它最近一次申请的设置为准。异步任务按各自开始时的设置继续。指定 refresh=true 可以独立重读。

例如两个模组在同一刻读取居民。第一个允许的最长年龄为 0 刻，第二个为 4 刻。若共同窗口在该刻读完，下一刻第一个客户端会得到 stale=true，第二个仍可接受该修订。包含 time 的窗口还会在复用前重查暂停状态。同一刻内暂停或恢复后仍可用旧修订计算差异。

### 生命周期

- 手动读取使用 createSnapshot、continueSnapshot 和 snapshotPage。调用 cancelSnapshot 会放弃本客户端的该修订，包括依赖它的异步读取。被其他客户端保留的修订在本客户端重新获取时，失效的旧任务不会接管它。
- 只停止某个待处理的 scanSnapshot 时使用 cancelTask。任务键遵循 AW 调度器的命名格式，以字母、数字或下划线开头，后续允许点与连字符，最多 64 字符。相同任务键表示替换。取消一条任务不会清除同修订的其他任务或显式读取。任务完成时收到最终状态，失败时回调收到 nil 与错误码。主动取消不调用完成回调。
- 自定义任务和 scanSnapshot 共用客户端的调度器键。不同功能请分配不同键。订阅、地图观察、历史和原版消息各有自己的键空间。

## 读取质量

| 字段 | 决策 |
| --- | --- |
| done | 此窗口已结束，仍需检查完整度 |
| complete | 当前契约是否满足。未知数量、状态不确定、截断或读取失败会影响它 |
| consistent | 分页过程中是否未发现集合漂移、丢行或截断。它不能证明每个字段都确定 |
| stale | 取数超出允许年龄或有过期来源。组级 stale 仅标记来源本身的过期，例如路径连通区等待重算 |
| age_ticks | 从窗口起点到读取状态之间经过的游戏刻数。历史行记录采集结束时的年龄 |

只保留汇总的库存窗口仍会累计已读数量、未知和隐藏记录。读取完毕且 consistent=true 时也可能 complete=false。遇到 summary_changed，请用新 revision 读取 snapshotStatus，再查看 sections.inventory.summary。没有物品行属于此模式的预期行为。

## 订阅如何处理空轮次

subscribeChanges 会略过没有变化且质量信号不变的轮次。下次有变化时，previous 沿用上一次回调收到的 cursor。应用变化前核对本地游标。from_tick 采用上次交付窗口的起点。两次采样之间可能仍有短暂事件，需保留 may_have_missed。处理例子如下。

```lua
local cursor
local ok, err = m:subscribeChanges('stock', {
    inventory=true, summary_only=true, interval=300, budget=24, max_age=200,
}, function(batch)
    local refresh = batch.baseline or batch.resync or batch.previous ~= cursor
    local status = batch.cursor and m:snapshotStatus(batch.cursor)
    if not status or not status.sections.inventory.consistent then
        cursor = nil
        return
    end
    if refresh then
        -- 此处清空上层对旧版本的局部修改。
    end
    local counts = status.sections.inventory.summary
    if counts then print(counts.available, counts.unknown, status.stale) end
    cursor = batch.cursor
end)
-- 关闭视图时调用 m:unsubscribeChanges('stock')
```

手动 getChanges 返回 done=false 时，下次继续提交原游标。收到 resync、变更量溢出或游标错位时丢弃尚未应用的差异。若有完整的新基线，重新分页读取它。若修订已失效，请重新取快照。订阅丢失内部游标时先报告 resync_required，下轮自动建立基线。调用方无需在回调内循环重试。切换存档后重新获取客户端和订阅。

## 观察开销

scanMetrics().by_section.inventory.histogram_ms 返回固定的六个计数。各项分别对应不超过 1 毫秒、1 至 2、2 至 4、4 至 8、8 至 16 和超过 16 毫秒。中间区间包含右端。六项合计为该组 calls。对一次操作前后分别取值再相减，可得到该时间段的分布。其他模组同时扫描时也会计入。计时采用 os.clock，不包含等待下一帧时间，计时分辨率受运行环境影响。
