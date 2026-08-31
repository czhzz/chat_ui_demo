// 零依赖 mock WebSocket 服务器：模拟「AI 外语伴聊」后端
//
// 独立脚本，print 即其日志输出
// ignore_for_file: avoid_print
//
// 运行：dart run server/mock_server.dart
//
// 协议（与 ChatProvider 对应）：
//   收到：{"type":"user_message","content":"..."}
//         {"type":"load_history","conversation_id":"..."}
//   发送：{"type":"history","messages":[{id,role,content,type,timestamp,...}]}
//         {"type":"typing"}
//         {"type":"ai_stream_chunk","content":"..."}
//         {"type":"ai_stream_end"}
//         {"type":"error","content":"..."}
import 'dart:async';
import 'dart:convert';
import 'dart:io';

const int _port = 8765;

/// AI 回复池（外语伴聊场景：中文引导 + 双语示例）
const List<String> _replies = [
  'Good question! 这是一个很好的问题。\n"practice" 和 "exercise" 的区别：'
      'practice 强调反复练习提升技能，exercise 更侧重训练、锻炼。'
      '比如：I practice English every day. / I do morning exercise.',
  'Sure! "How are you" 的标准回答除了 "I\'m fine"，还可以说：\n'
      '- I\'m doing well, thanks!\n'
      '- Pretty good, how about you?\n'
      '- Not bad!\n'
      '注意口语中很少用 "I\'m fine, thank you, and you?"（太正式啦）。',
  'Of course! "take" 的常见搭配：\n'
      'take a break / take care / take part in / take off\n'
      '例句：Let\'s take a break for 5 minutes. 你写一句试试？我可以帮你批改。',
  'Great job! 你刚才的句子基本正确，只有一处小问题：\n'
      '"go to school" 不需要加 the（固定搭配），所以应该说 '
      '"I go to school by bus." 而不是 "I go to the school by bus." 继续加油！',
];

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
  print('✅ Mock AI 聊天服务器已启动: ws://localhost:$_port/ai-chat/{conversationId}');
  print('   按 Ctrl+C 退出');

  await for (final HttpRequest req in server) {
    if (WebSocketTransformer.isUpgradeRequest(req)) {
      final conversationId = req.uri.pathSegments.length >= 2
          ? req.uri.pathSegments.last
          : 'demo-conversation';
      final ws = await WebSocketTransformer.upgrade(req);
      unawaited(_handleClient(ws, conversationId));
    } else {
      req.response
        ..statusCode = HttpStatus.badRequest
        ..write('Expected WebSocket upgrade. Path: /ai-chat/{conversationId}')
        ..close();
    }
  }
}

Future<void> _handleClient(WebSocket ws, String conversationId) async {
  print('🟢 客户端已连接: $conversationId');

  // 连接后推送一份示例历史消息（覆盖 text / image / voice / system 四种气泡）
  _send(ws, {
    'type': 'history',
    'messages': _buildHistory(conversationId),
  });

  await for (final raw in ws) {
    Map<String, dynamic> json;
    try {
      json = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      _send(ws, {'type': 'error', 'content': '无法解析的消息格式'});
      continue;
    }

    switch (json['type']) {
      case 'user_message':
        print('📩 收到用户消息: $conversationId: ${json['content']}');
        await _handleUserMessage(ws, json['content'] as String? ?? '');
      case 'load_history':
        // 返回更早的历史（时间戳偏移 30 分钟，模拟加载更久之前的消息）
        _send(ws, {
          'type': 'history',
          'messages': _buildHistory(conversationId, minutesAgo: 30),
        });
      default:
        _send(ws, {
          'type': 'error',
          'content': '未知消息类型: ${json['type']}',
        });
    }
  }

  print('🔴 客户端已断开: $conversationId');
}

/// 处理用户消息：typing 提示 → 逐 chunk 流式回复 → 结束
Future<void> _handleUserMessage(WebSocket ws, String content) async {
  // 1. 对方正在输入
  _send(ws, {'type': 'typing'});
  await Future.delayed(const Duration(milliseconds: 600));

  // 2. 按消息内容选一条回复，逐 3 字符 chunk 推送（模拟打字机效果）。
  //    注意：协议约定 chunk 是增量（客户端累加），不要发累计内容。
  final reply = _replies[(content.hashCode & 0x7fffffff) % _replies.length];
  for (var i = 0; i < reply.length; i += 3) {
    final end = (i + 3 > reply.length) ? reply.length : i + 3;
    _send(ws, {'type': 'ai_stream_chunk', 'content': reply.substring(i, end)});
    await Future.delayed(const Duration(milliseconds: 40));
  }

  // 3. 结束
  _send(ws, {'type': 'ai_stream_end'});
}

/// 构造示例历史消息（text / image / voice / system 各类型展示）
List<Map<String, dynamic>> _buildHistory(String conversationId,
    {int minutesAgo = 0}) {
  final now = DateTime.now().subtract(Duration(minutes: minutesAgo));
  String ts(int minutes) =>
      now.subtract(Duration(minutes: minutes)).toIso8601String();
  final idPrefix = 'h$minutesAgo';

  return [
    {
      'id': '$idPrefix-1',
      'role': 'user',
      'content': '老师，请问 "take" 和 "bring" 有什么区别？',
      'timestamp': ts(8),
    },
    {
      'id': '$idPrefix-2',
      'role': 'assistant',
      'content': '好问题！take 是"带走"（远离说话人），bring 是"带来"（靠近说话人）。'
          '比如：Take this book to school. / Bring your homework tomorrow.',
      'timestamp': ts(7),
    },
    {
      'id': '$idPrefix-3',
      'role': 'user',
      'content': '',
      'type': 'image',
      'imageUrl': 'https://picsum.photos/seed/chat_demo/400/400',
      'timestamp': ts(5),
    },
    {
      'id': '$idPrefix-4',
      'role': 'assistant',
      'content': '',
      'type': 'voice',
      'voiceUrl': 'https://example.com/voice/1.m4a',
      'voiceDuration': 12,
      'timestamp': ts(4),
    },
    {
      'id': '$idPrefix-5',
      'role': 'system',
      'content': '下拉列表可以加载更早的消息',
      'type': 'system',
      'timestamp': ts(1),
    },
  ];
}

void _send(WebSocket ws, Map<String, dynamic> json) {
  try {
    ws.add(jsonEncode(json));
  } catch (e) {
    // 客户端已断开等场景，忽略即可
    print('发送失败（客户端可能已断开）: $e');
  }
}
