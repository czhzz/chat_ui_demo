import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/message.dart';
import '../models/stream_message.dart';

/// 一条进行中的流式回复：内容缓冲（文章 2.2 的 StreamMessage）+ 推送给气泡的流
class _StreamState {
  _StreamState(this.message) : controller = StreamController<String>();

  final StreamMessage message;
  final StreamController<String> controller;

  Stream<String> get stream => controller.stream;
}

class ChatProvider extends ChangeNotifier {
  final Map<String, List<ChatMessage>> _conversations = {};
  final Map<String, WebSocketChannel> _channels = {};

  /// 进行中的 AI 流式回复（key: conversationId）
  final Map<String, _StreamState> _streams = {};

  /// 下拉加载历史的完成信号（用于结束 SmartRefresher 的刷新态）
  final Map<String, Completer<void>> _historyCompleters = {};

  bool _isSending = false;
  bool _isLoadingHistory = false;
  bool _disposed = false;

  bool get isSending => _isSending;
  bool get isLoadingHistory => _isLoadingHistory;

  List<ChatMessage> getMessages(String conversationId) {
    return _conversations[conversationId] ?? [];
  }

  /// 连接 WebSocket
  void connect(String conversationId, String wsUrl) {
    if (_disposed || _channels.containsKey(conversationId)) return;

    try {
      final channel = WebSocketChannel.connect(Uri.parse(wsUrl));
      _channels[conversationId] = channel;

      // 监听消息
      channel.stream.listen(
        (data) {
          // 与原文差异：原文直接 jsonDecode 并传给类型化方法，
          // 非 JSON/非 Map 消息会导致监听回调抛异常（无法被 onError 捕获）。
          try {
            final json = jsonDecode(data as String) as Map<String, dynamic>;
            _handleIncomingMessage(conversationId, json);
          } catch (e) {
            debugPrint('消息解析失败: $e');
          }
        },
        onError: (error) {
          debugPrint('WebSocket 错误: $error');
          _handleReconnect(conversationId, wsUrl);
        },
        onDone: () {
          debugPrint('WebSocket 连接关闭');
          _handleReconnect(conversationId, wsUrl);
        },
      );
    } catch (e) {
      debugPrint('WebSocket 连接失败: $e');
    }
  }

  /// 处理收到的消息
  void _handleIncomingMessage(String conversationId, Map<String, dynamic> json) {
    final type = json['type'] as String?;

    switch (type) {
      case 'ai_stream_chunk':
        _handleStreamChunk(conversationId, json['content'] as String? ?? '');
        break;
      case 'ai_stream_end':
        _handleStreamEnd(conversationId);
        break;
      case 'typing':
        _handleTyping(conversationId);
        break;
      case 'history':
        _handleHistory(conversationId, json['messages'] as List? ?? []);
        break;
      case 'error':
        _handleError(conversationId, json['content'] as String? ?? '未知错误');
        break;
      default:
        _addMessage(conversationId, ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          content: json['content'] as String? ?? '',
          type: MessageType.text,
          isMe: false,
          timestamp: DateTime.now(),
        ));
    }
  }

  /// 流式 chunk 处理
  ///
  /// 与原文差异（核心修复）：原文用 _updateLastMessage + notifyListeners
  /// 每次 chunk 重建整个列表，且定义了 StreamBubble 却从未使用。
  /// 这里改为惰性创建流式占位消息，chunk 通过 liveStream 推给 StreamBubble，
  /// 由气泡局部 setState 重绘（打字机效果 + 避免整列表重建）。
  void _handleStreamChunk(String conversationId, String chunk) {
    if (chunk.isEmpty) return;

    final state = _streams[conversationId] ?? _startStream(conversationId);
    state.message.appendChunk(chunk);
    if (!state.controller.isClosed) {
      state.controller.add(chunk);
    }

    // 原位更新消息 content 快照（不 notifyListeners）：
    // StreamBubble 由流驱动重绘；列表项滚动重建时会重新读取
    // messages[index]，拿到最新快照，气泡重建后能恢复完整内容。
    final messages = _conversations[conversationId];
    if (messages != null && messages.isNotEmpty) {
      final last = messages.first;
      if (!last.isMe && last.type == MessageType.text && last.liveStream != null) {
        messages[0] = ChatMessage(
          id: last.id,
          content: state.message.content,
          type: MessageType.text,
          isMe: false,
          timestamp: last.timestamp,
          liveStream: last.liveStream,
        );
      }
    }
  }

  /// 收到第一个 chunk 时创建流式占位消息（原文章的 _updateLastMessage
  /// 在列表里没有任何 AI 消息时静默丢弃 chunk，这里补上了起始环节）
  _StreamState _startStream(String conversationId) {
    _streams[conversationId]?.controller.close();
    final state = _StreamState(StreamMessage(conversationId: conversationId));
    _streams[conversationId] = state;

    _addMessage(conversationId, ChatMessage(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      content: '',
      type: MessageType.text,
      isMe: false,
      timestamp: DateTime.now(),
      liveStream: state.stream,
    ));
    return state;
  }

  /// 流式结束：用最终内容替换占位消息，切换回普通气泡
  void _handleStreamEnd(String conversationId) {
    final state = _streams.remove(conversationId);
    if (state != null) {
      state.message.markComplete();
      state.controller.close();

      final messages = _conversations[conversationId];
      if (messages != null && messages.isNotEmpty) {
        final last = messages.first;
        if (!last.isMe &&
            last.type == MessageType.text &&
            last.liveStream != null) {
          messages[0] = ChatMessage(
            id: last.id,
            content: state.message.content,
            type: MessageType.text,
            isMe: false,
            timestamp: last.timestamp,
          );
        }
      }
    }
    _isSending = false;
    notifyListeners();
  }

  void _handleTyping(String conversationId) {
    _addMessage(conversationId, ChatMessage(
      id: 'typing_${DateTime.now().millisecondsSinceEpoch}',
      content: '',
      type: MessageType.typing,
      isMe: false,
      timestamp: DateTime.now(),
    ));
  }

  void _handleHistory(String conversationId, List messages) {
    // 与原文差异：原文只支持纯文本历史（type 硬编码 text），
    // 这里按服务器字段解析完整类型，使 history 可以包含
    // text / image / voice / system 等示例消息。
    final historyMessages = messages.map((m) {
      final map = (m as Map).cast<String, dynamic>();
      final type =
          MessageType.values.asNameMap()[map['type']] ?? MessageType.text;
      return ChatMessage(
        id: map['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
        content: map['content'] as String? ?? '',
        type: type,
        isMe: map['role'] == 'user',
        timestamp: _parseTime(map['timestamp'], DateTime.now()),
        imageUrl: map['imageUrl'] as String?,
        voiceUrl: map['voiceUrl'] as String?,
        voiceDuration: (map['voiceDuration'] as num?)?.toInt(),
      );
    }).toList();

    _conversations[conversationId] = [
      ...historyMessages,
      ...(_conversations[conversationId] ?? []),
    ];
    // 与原文差异：加载完成后必须结束下拉刷新状态（原文无此逻辑，
    // 且 MessageList 从未调用 refreshCompleted，指示器会一直转圈）
    _completeHistoryLoad(conversationId);
  }

  void _handleError(String conversationId, String error) {
    // 流式进行中出错：直接把占位气泡替换为错误提示
    final state = _streams.remove(conversationId);
    if (state != null) {
      state.controller.close();
      final messages = _conversations[conversationId];
      if (messages != null && messages.isNotEmpty && messages.first.liveStream != null) {
        messages[0] = ChatMessage(
          id: messages.first.id,
          content: '发送失败: $error',
          type: MessageType.system,
          isMe: false,
          timestamp: DateTime.now(),
        );
        _isSending = false;
        notifyListeners();
        return;
      }
    }

    _isSending = false;
    _addMessage(conversationId, ChatMessage(
      id: 'error_${DateTime.now().millisecondsSinceEpoch}',
      content: '发送失败: $error',
      type: MessageType.system,
      isMe: false,
      timestamp: DateTime.now(),
    ));
  }

  /// 发送消息
  void sendMessage(String conversationId, String content) {
    if (content.trim().isEmpty) return;

    _isSending = true;

    // 添加用户消息
    _addMessage(conversationId, ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: content,
      type: MessageType.text,
      isMe: true,
      timestamp: DateTime.now(),
      status: MessageStatus.sending,
    ));

    // 通过 WebSocket 发送
    final channel = _channels[conversationId];
    if (channel != null) {
      channel.sink.add(jsonEncode({
        'type': 'user_message',
        'content': content,
      }));

      // 更新消息状态为已发送
      _updateLastSentStatus(conversationId, MessageStatus.sent);
    } else {
      _updateLastSentStatus(conversationId, MessageStatus.failed);
      _isSending = false;
      notifyListeners();
    }
  }

  /// 加载历史消息（下拉刷新）
  ///
  /// 与原文差异：返回 Future 并在历史到达（或 5 秒兜底超时）时完成，
  /// 供 MessageList 调用 refreshCompleted() 结束下拉刷新态。
  Future<void> loadHistory(String conversationId) {
    _isLoadingHistory = true;
    notifyListeners();

    final completer = Completer<void>();
    _historyCompleters[conversationId] = completer;

    final channel = _channels[conversationId];
    if (channel == null) {
      // 未连接：直接结束（首次启动下拉没有历史属正常情况）
      _completeHistoryLoad(conversationId);
      return completer.future;
    }

    channel.sink.add(jsonEncode({
      'type': 'load_history',
      'conversation_id': conversationId,
    }));

    // 兜底：服务器 5 秒内未返回历史则结束加载态，避免下拉刷新卡死
    Future.delayed(const Duration(seconds: 5), () {
      if (!completer.isCompleted) {
        _completeHistoryLoad(conversationId);
      }
    });
    return completer.future;
  }

  /// 断线重连
  void _handleReconnect(String conversationId, String wsUrl) {
    Future.delayed(const Duration(seconds: 3), () {
      // 与原文差异：增加 _disposed 守卫，避免 dispose 后重连
      if (_disposed) return;
      if (_channels.containsKey(conversationId)) {
        _channels.remove(conversationId);
        connect(conversationId, wsUrl);
      }
    });
  }

  /// 辅助方法

  /// 添加消息（与原文差异：采用文章 7.4 的去重版本——相同 id 不重复添加，
  /// 新消息到达时移除 typing 指示器，避免其无限堆积）
  void _addMessage(String conversationId, ChatMessage message) {
    final messages = _conversations.putIfAbsent(conversationId, () => []);
    if (messages.any((m) => m.id == message.id)) return;
    messages.removeWhere((m) => m.type == MessageType.typing);
    messages.insert(0, message);
    notifyListeners();
  }

  void _completeHistoryLoad(String conversationId) {
    _isLoadingHistory = false;
    _historyCompleters.remove(conversationId)?.complete();
    notifyListeners();
  }

  void _updateLastSentStatus(String conversationId, MessageStatus status) {
    final messages = _conversations[conversationId];
    if (messages != null && messages.isNotEmpty) {
      final lastMsg = messages.first;
      if (lastMsg.isMe) {
        messages[0] = ChatMessage(
          id: lastMsg.id,
          content: lastMsg.content,
          type: lastMsg.type,
          isMe: true,
          timestamp: lastMsg.timestamp,
          status: status,
        );
        notifyListeners();
      }
    }
  }

  DateTime _parseTime(Object? raw, DateTime fallback) {
    if (raw is String) {
      return DateTime.tryParse(raw) ?? fallback;
    }
    return fallback;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final state in _streams.values) {
      state.controller.close();
    }
    _streams.clear();
    for (final channel in _channels.values) {
      channel.sink.close();
    }
    super.dispose();
  }
}
