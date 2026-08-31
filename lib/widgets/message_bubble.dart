import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/message.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool showAvatar;
  final bool showTime;

  const MessageBubble({
    super.key,
    required this.message,
    this.showAvatar = true,
    this.showTime = true,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: message.isMe ? 60 : 12,
        right: message.isMe ? 12 : 60,
        top: 4,
        bottom: 4,
      ),
      child: Column(
        crossAxisAlignment:
            message.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (showTime) _buildTimeLabel(),
          Row(
            mainAxisAlignment:
                message.isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!message.isMe && showAvatar) _buildAvatar(),
              const SizedBox(width: 8),
              Flexible(child: _buildBubble(context)),
              const SizedBox(width: 8),
              if (message.isMe) _buildStatusIcon(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeLabel() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: Text(
          _formatTime(message.timestamp),
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[400],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    return CircleAvatar(
      radius: 16,
      backgroundColor: message.isMe ? Colors.blue[100] : Colors.grey[200],
      child: Icon(
        message.isMe ? Icons.person : Icons.smart_toy,
        size: 18,
        color: message.isMe ? Colors.blue : Colors.grey[600],
      ),
    );
  }

  Widget _buildBubble(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: message.isMe
            ? Theme.of(context).colorScheme.primary
            : Colors.grey[100],
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(message.isMe ? 16 : 4),
          bottomRight: Radius.circular(message.isMe ? 4 : 16),
        ),
      ),
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    switch (message.type) {
      case MessageType.text:
        return Text(
          message.content,
          style: TextStyle(
            fontSize: 15,
            color: message.isMe ? Colors.white : Colors.black87,
            height: 1.4,
          ),
        );
      case MessageType.image:
        return _buildImageContent();
      case MessageType.voice:
        return _buildVoiceContent();
      case MessageType.system:
        return _buildSystemContent();
      case MessageType.typing:
        return _buildTypingIndicator();
    }
  }

  Widget _buildImageContent() {
    // 与原文差异：原文用 Image.network，这里改用 cached_network_image
    // （文章 7.3 推荐），自动缓存 + 限制内存缓存大小
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CachedNetworkImage(
        imageUrl: message.imageUrl!,
        width: 200,
        height: 200,
        fit: BoxFit.cover,
        memCacheWidth: 400, // 限制内存缓存大小
        memCacheHeight: 400,
        placeholder: (context, url) => Container(
          width: 200,
          height: 200,
          color: Colors.grey[200],
          child: const Center(child: CircularProgressIndicator()),
        ),
        errorWidget: (context, url, error) => Container(
          width: 200,
          height: 200,
          color: Colors.grey[200],
          child: const Icon(Icons.broken_image, color: Colors.grey),
        ),
      ),
    );
  }

  Widget _buildVoiceContent() {
    return SizedBox(
      width: 120,
      height: 36,
      child: Row(
        children: [
          Icon(
            Icons.mic,
            size: 18,
            color: message.isMe ? Colors.white : Colors.black87,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LinearProgressIndicator(
              value: 0.5,
              backgroundColor: message.isMe
                  // 原文用 withOpacity（新版 Flutter 已弃用）
                  ? Colors.white.withValues(alpha: 0.3)
                  : Colors.grey[300],
              color: message.isMe ? Colors.white : Colors.blue,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            "${message.voiceDuration ?? 0}s",
            style: TextStyle(
              fontSize: 12,
              color: message.isMe ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSystemContent() {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          message.content,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(16),
      ),
      child: const _TypingDots(),
    );
  }

  Widget _buildStatusIcon() {
    switch (message.status) {
      case MessageStatus.sending:
        return const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case MessageStatus.sent:
        return Icon(Icons.check, size: 16, color: Colors.grey[400]);
      case MessageStatus.delivered:
        return Icon(Icons.done_all, size: 16, color: Colors.grey[400]);
      case MessageStatus.read:
        return Icon(Icons.done_all, size: 16, color: Colors.blue[400]);
      case MessageStatus.failed:
        return Icon(Icons.error, size: 16, color: Colors.red[400]);
    }
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    }
    return '${time.month}/${time.day} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

/// 打字机圆点动画（与原文差异：原文 AnimatedOpacity 的 opacity 固定为 1.0，
/// 三个圆点是静态的；这里用 AnimationController 让圆点依次起伏）
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildDot(0),
        const SizedBox(width: 4),
        _buildDot(1),
        const SizedBox(width: 4),
        _buildDot(2),
      ],
    );
  }

  Widget _buildDot(int index) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // 三个圆点依次起伏，形成"正在输入"的波浪效果
        final phase = _controller.value * 2 * math.pi - index * 2.094; // 2π/3
        final opacity = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(phase));
        return Opacity(
          opacity: opacity.clamp(0.3, 1.0).toDouble(),
          child: child,
        );
      },
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: Colors.grey[400],
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
