# chat_ui_demo

掘金文章《[Flutter 聊天界面开发实战：从气泡到流式消息](https://juejin.cn/)》的配套示例项目。

一个完整的 Flutter 聊天界面 demo：消息气泡、流式打字机效果、下拉加载历史、WebSocket 集成、键盘适配与安全区域。附带零依赖的 mock WebSocket 服务器，启动即可完整体验。

## 特性

- 消息气泡组件化（text / image / voice / system / typing 五种类型）
- 流式消息：`StreamBubble` 打字机效果，气泡局部重绘（不重建整个列表）
- 消息分组：连续同一人消息合并头像，5 分钟内不重复显示时间
- 发送状态：sending / sent / delivered / read / failed 五种状态图标
- 下拉加载历史（`pull_to_refresh`，消息较少时也可下拉）
- 键盘适配：`resizeToAvoidBottomInset` + 安全区域 padding
- 图片消息使用 `cached_network_image` 自动缓存
- 断线自动重连、消息去重、typing 指示器自动清理

## 目录结构

```
chat_ui_demo/
├── lib/
│   ├── main.dart                  # 入口：Provider + MaterialApp（文章 8.1）
│   ├── models/
│   │   ├── message.dart           # 消息模型 ChatMessage / MessageType / MessageStatus（文章 2.1）
│   │   └── stream_message.dart    # 流式消息模型 StreamMessage（文章 2.2）
│   ├── widgets/
│   │   ├── message_bubble.dart    # 消息气泡（文章 3.1）
│   │   ├── stream_bubble.dart     # 流式气泡 / 打字机效果（文章 3.2）
│   │   ├── message_list.dart      # 消息列表 + 下拉刷新（文章 4.1）
│   │   └── chat_input.dart        # 输入工具栏（文章 4.2）
│   ├── providers/
│   │   └── chat_provider.dart     # 状态管理 + WebSocket 集成（文章 5.1）
│   └── pages/
│       └── chat_page.dart         # 聊天页面（文章 4.3 / 6 / 8.2）
├── server/
│   └── mock_server.dart           # 零依赖 mock WebSocket 服务器（新增）
└── tool/
    └── smoke_client.dart          # 协议冒烟测试客户端（新增，dart 运行）
```

## 快速开始

前置：Flutter 3.10+（推荐 3.16+）、Dart 3.0+。本仓库只包含 Dart 源码，首次运行需先生成平台目录：

```bash
# 1. 生成平台目录（android / ios / windows / ...），已有文件不会被覆盖
flutter create .

# 2. 安装依赖
flutter pub get

# 3. 启动 mock 服务器（另开一个终端）
dart run server/mock_server.dart

# 4. 运行 App
flutter run
```

> Android 模拟器访问宿主机请把 `lib/pages/chat_page.dart` 中的
> `ws://localhost:8000` 改为 `ws://10.0.2.2:8000`（模拟器网络映射）。

## Mock 服务器协议

| 方向 | 类型 | 说明 |
| --- | --- | --- |
| 收到 | `user_message` | 用户发送文本 |
| 收到 | `load_history` | 下拉加载更早历史 |
| 发送 | `history` | 历史消息列表（连接后自动推送一份，覆盖四种气泡类型） |
| 发送 | `typing` | 对方正在输入 |
| 发送 | `ai_stream_chunk` | 流式内容增量（3 字符 / 40ms） |
| 发送 | `ai_stream_end` | 流式回复结束 |
| 发送 | `error` | 错误提示 |

## 与原文代码的差异（修复点）

demo 在保留文章结构与代码风格的前提下，修复了以下会影响运行/体验的问题：

1. **`MessageList`**：`RefreshController` 提升到 State 持有（原文在 build 中每次新建，刷新状态机会被重置）；补上 `refreshCompleted()`（原文遗漏，下拉指示器会一直转圈）；加 `AlwaysScrollableScrollPhysics`（消息不满一屏时无法下拉）。
2. **`ChatProvider` 流式消息**：原文定义了 `StreamBubble` 但主流程从未使用，且 `_updateLastMessage` 在列表中没有 AI 消息时会静默丢弃 chunk。现改为收到首个 chunk 时惰性创建占位消息（携带 `liveStream`），chunk 经流推给 `StreamBubble` 局部重绘，结束后替换为普通消息。生产环境可按文章 FAQ 加 50ms 节流。
3. **`StreamBubble`**：新增 `initialContent`（气泡滚动出屏幕重建后恢复已累计内容）；删除未使用的 `ScrollController`。
4. **`ChatInput`**：监听输入变化刷新发送按钮颜色（原文按钮颜色永不更新）。
5. **`ChatProvider` 通用**：`_addMessage` 采用文章 7.4 去重版本（同 id 不重复、新消息到达移除 typing 指示器）；`loadHistory` 返回 Future 并带 5 秒兜底；`_handleHistory` 支持 image/voice/system 等完整字段；重连加 `_disposed` 守卫；消息解析失败不崩溃。
6. **`MessageBubble`**：typing 圆点改为真正的波浪动画（原文 `AnimatedOpacity` opacity 固定为 1.0，是静态的）；图片改用 `cached_network_image`（文章 7.3 推荐）。
7. **新增 `server/mock_server.dart`**：零依赖（仅 `dart:io`），实现上述协议。

## 常见问题

- **消息列表在键盘弹出时不能自动滚动到底部？** `resizeToAvoidBottomInset` 默认即为 true；列表 `reverse: true` 时 offset 0 即底部，新消息天然钉在底部。
- **图片显示不出来？** mock 历史消息里的图片来自 picsum.photos，需要网络；离线时显示 `broken_image` 占位（`errorBuilder`）。
- **Android 模拟器连不上服务器？** 改用 `10.0.2.2`（见上文）。
- **大量消息时列表卡顿？** 文章 FAQ 提供了三招：限制消息条数（MAX_MESSAGES）、`RepaintBoundary` 隔离重绘、流式 50ms 节流。本 demo 已通过流驱动局部重绘缓解第二点。

## 测试

```bash
flutter test
```

覆盖：消息分组判断、未连接时发送标记失败、气泡渲染冒烟测试。

另附协议冒烟测试（需先启动 mock 服务器）：

```bash
dart run server/mock_server.dart   # 终端 1
dart tool/smoke_client.dart        # 终端 2：校验 history/typing/chunk/end 全流程
```
