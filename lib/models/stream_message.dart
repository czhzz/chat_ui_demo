/// 流式消息模型（AI 回复专用）
///
/// 与原文一致。在 ChatProvider 中作为进行中流式回复的内容缓冲，
/// 配合 ChatMessage.liveStream 驱动 StreamBubble 打字机效果。
class StreamMessage {
  final String conversationId;
  String content;
  bool isComplete;
  final DateTime createdAt;

  StreamMessage({
    required this.conversationId,
    this.content = '',
    this.isComplete = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  void appendChunk(String chunk) {
    content += chunk;
  }

  void markComplete() {
    isComplete = true;
  }
}
