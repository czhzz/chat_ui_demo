import 'dart:async';

/// 消息类型
enum MessageType {
  text,
  image,
  voice,
  system,
  typing, // 对方正在输入
}

/// 消息状态
enum MessageStatus {
  sending, // 发送中
  sent, // 已发送
  delivered, // 已送达
  read, // 已读
  failed, // 发送失败
}

class ChatMessage {
  final String id;
  final String content;
  final MessageType type;
  final bool isMe; // true: 我发送的, false: 对方发送的
  final DateTime timestamp;
  final MessageStatus status;
  final String? imageUrl;
  final String? voiceUrl;
  final int? voiceDuration; // 语音时长（秒）
  final List<ChatMessage>? replies; // 引用的消息

  /// 流式消息专用：AI 回复进行中时，气泡订阅此流实时追加内容。
  /// 仅流式占位消息非空，流结束后由 ChatProvider 替换为普通消息。
  /// （与原文的差异：文章定义了 StreamBubble 但主流程从未使用，
  ///   这里通过该字段把 StreamBubble 接入流式主流程）
  final Stream<String>? liveStream;

  const ChatMessage({
    required this.id,
    required this.content,
    required this.type,
    required this.isMe,
    required this.timestamp,
    this.status = MessageStatus.sent,
    this.imageUrl,
    this.voiceUrl,
    this.voiceDuration,
    this.replies,
    this.liveStream,
  });

  /// 判断两条消息是否属于同一组（同一个人连续发送）
  bool isSameGroup(ChatMessage other) {
    return isMe == other.isMe && type == other.type;
  }

  /// 判断两条消息的时间是否接近（5分钟内算一组）
  bool isCloseTo(ChatMessage other) {
    return timestamp.difference(other.timestamp).inMinutes.abs() < 5;
  }
}
