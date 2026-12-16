# Relay Parcel · 跨安装交付示例

在两个隔离测试环境安装 DFHack、AW 1.45 以上的 1.x 版本和本包。两端都用 `relay_parcel`。脚本不自动启用通信，不响应网络消息执行物品操作。只在备份的测试要塞上操作，发货确认会扣除一块真实的存档铁锭。

1. 未启用联网也能执行 `relay-parcel` 查看能力，或在受支持的宿主上执行 `relay-parcel stock` 查询可出口铁锭。演练交付前，按 SDK 的 REMOTE.md 启用隔离测试适配器。由模拟签发方给当前会话签发订单。ID 是单向交付编号，ORDER、WIRE 和 PERMIT 是完整的 AWX1 消息。
2. A 执行 `relay-parcel bind ORDER ITEM`，核对后执行 `relay-parcel dispatch ID confirm`。只允许在扣货前用 `relay-parcel cancel ID` 取消。
3. A 保存并重新加载，执行 `relay-parcel verify ID`、`relay-parcel request ID debit`。将后一条输出经已验证的发送端通道交给签发方。
4. B 对服务返回的 grant 先执行 `relay-parcel check WIRE`，再执行 `relay-parcel import WIRE`。玩家选好落点后运行 `relay-parcel approve ID X Y Z confirm`。把返回的 claim 交给签发方，拿到最新许可后立刻执行 `relay-parcel receive PERMIT confirm`。许可仅在原会话内有效，最长 15 秒。实际开发应在玩家确认后异步申请许可，不要让玩家手动复制限时凭证。
5. B 保存重载，执行 `relay-parcel verify ID` 和 `relay-parcel request ID receipt`。服务核实后将 confirmed 交 A 使用 `relay-parcel import WIRE`。
6. 需要核对时用 `relay-parcel status ID` 和 `relay-parcel request ID query`。发生异常时停止操作。需冻结时先 `relay-parcel freeze ID confirm`，后 `relay-parcel request ID freeze`，经本端通道上报并保留日志。丢失答复时先查询，不退款或换号重试。

Use the same mod on both ends. Keep test and production trust separate. Only the explicit dispatch and receive commands can change items. Never copy the witness log or share private keys. See REMOTE.md in the SDK.

由[月之神社同人社区](https://byayoi.org/)开发维护。
