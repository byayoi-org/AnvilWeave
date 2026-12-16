# Relay Inbox · 异步消息示例

安装 DFHack、AW 1.45 以上的 1.x 版本和 `relay-inbox`。无需安装 Relay Parcel。两端都用模组 ID `relay_inbox`。脚本默认不监听。它既不解析消息正文，也不操作物品。

1. 在要塞执行 `relay-inbox` 查看通信能力。由玩家按 SDK 的 REMOTE.md 启用可选通信，给两端登记各自的要塞和端点。
2. 在 B 执行 `relay-inbox listen`。在 A 执行 `relay-inbox send B "hello"`，将 B 替换为收件端点名。返回的消息编号独立于物品交付编号。
3. 用 `relay-inbox status MESSAGE_ID` 查询。仅排队阶段可以 `relay-inbox cancel MESSAGE_ID`。传输层确认只表示适配器已接管，不能据此判断对方已读或结算。
4. B 执行 `anvilweave ui debug relay_inbox` 查看发送人、字节数与消息编号。可用 `relay-inbox pump` 主动推进一轮，再用 `relay-inbox stop` 结束订阅。重新切档后需要重新监听。

Use the same mod on both ends. Enable messaging explicitly, listen on the receiving side and send a short message. Only metadata is displayed. Delivery permissions are unnecessary.

由[月之神社同人社区](https://byayoi.org/)开发维护。
