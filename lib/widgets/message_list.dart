import 'package:flutter/material.dart';
import 'package:pull_to_refresh/pull_to_refresh.dart';

import '../models/message.dart';
import 'message_bubble.dart';
import 'stream_bubble.dart';

class MessageList extends StatefulWidget {
  final List<ChatMessage> messages;
  final bool isLoadingHistory;
  final Future<void> Function() onLoadHistory;
  final ScrollController scrollController;

  const MessageList({
    super.key,
    required this.messages,
    required this.isLoadingHistory,
    required this.onLoadHistory,
    required this.scrollController,
  });

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> {
  // 与原文差异：RefreshController 必须在 State 中持有。
  // 原文在 build 中每次新建（new RefreshController()），会不断重置
  // 刷新状态机，导致下拉刷新行为异常。
  final RefreshController _refreshController =
      RefreshController(initialRefresh: false);

  Future<void> _onRefresh() async {
    await widget.onLoadHistory();
    // 原文遗漏了 refreshCompleted()，下拉指示器会一直转圈
    if (mounted) {
      _refreshController.refreshCompleted();
    }
  }

  @override
  void dispose() {
    _refreshController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SmartRefresher(
      controller: _refreshController,
      enablePullDown: true,
      enablePullUp: false,
      onRefresh: _onRefresh,
      child: ListView.builder(
        controller: widget.scrollController,
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        reverse: true, // 最新消息在底部
        // 消息较少时列表不满一屏，加此 physics 才能触发下拉刷新
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: widget.messages.length,
        itemBuilder: (context, index) {
          final message = widget.messages[index];
          // 与原文差异：流式消息用 StreamBubble 渲染（打字机效果 + 气泡局部
          // 重绘，而非整列表重建）。原文定义了 StreamBubble 但主流程从未使用。
          if (message.liveStream != null) {
            return StreamBubble(
              stream: message.liveStream!,
              initialContent: message.content,
              isComplete: false,
            );
          }
          final isFirstInGroup = index == widget.messages.length - 1 ||
              !message.isSameGroup(widget.messages[index + 1]);
          final showTime = index == widget.messages.length - 1 ||
              !message.isCloseTo(widget.messages[index + 1]);

          return MessageBubble(
            message: message,
            showAvatar: isFirstInGroup,
            showTime: showTime,
          );
        },
      ),
    );
  }
}
