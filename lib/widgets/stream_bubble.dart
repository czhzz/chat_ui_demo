import 'dart:async';

import 'package:flutter/material.dart';

/// 流式消息气泡（AI 打字机效果）
///
/// 与原文差异：
/// 1. 新增 [initialContent]：气泡滚动出屏幕后被重建时，用已累计的内容
///    恢复显示（流只推送新 chunk，不包含历史）。
/// 2. 删除原文中未使用的 ScrollController（列表滚动由 ChatPage 的
///    reverse:true ListView 负责，offset 0 即底部，无需气泡自行滚动）。
class StreamBubble extends StatefulWidget {
  final Stream<String> stream;
  final bool isComplete;
  final String initialContent;
  final VoidCallback? onComplete;

  const StreamBubble({
    super.key,
    required this.stream,
    this.isComplete = false,
    this.initialContent = '',
    this.onComplete,
  });

  @override
  State<StreamBubble> createState() => _StreamBubbleState();
}

class _StreamBubbleState extends State<StreamBubble> {
  late String _displayedContent;
  StreamSubscription<String>? _subscription;

  @override
  void initState() {
    super.initState();
    _displayedContent = widget.initialContent;
    _startListening();
  }

  void _startListening() {
    _subscription = widget.stream.listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          _displayedContent += chunk;
        });
      },
      onDone: () {
        widget.onComplete?.call();
      },
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 60, top: 4, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const CircleAvatar(
              radius: 16,
              backgroundColor: Colors.grey,
              child: Icon(Icons.smart_toy, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const BoxDecoration(
                  color: Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayedContent,
                      style: const TextStyle(fontSize: 15, height: 1.4),
                    ),
                    if (!widget.isComplete)
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
