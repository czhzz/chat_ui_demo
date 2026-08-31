// 冒烟测试客户端：验证 mock 服务器完整协议
//
// 使用：先启动服务器（dart run server/mock_server.dart），再运行本脚本
//   dart tool/smoke_client.dart
//
// 校验：连接推送 history → 发送 user_message → 收到 typing → 收到
// ai_stream_chunk（>5 个）→ 收到 ai_stream_end
import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  const url = 'ws://localhost:8765/ai-chat/smoke-test';
  late WebSocket ws;

  // 重试连接，等待服务器就绪
  var connected = false;
  for (var i = 0; i < 20 && !connected; i++) {
    try {
      ws = await WebSocket.connect(url);
      connected = true;
    } catch (_) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }
  if (!connected) {
    stderr.writeln('FAIL: 无法连接 $url（服务器启动了吗？）');
    exitCode = 1;
    return;
  }

  final saw = <String, int>{};
  var sawHistory = false;
  var sawTyping = false;
  var chunkCount = 0;
  var sawEnd = false;
  var historyTypes = <String>[];
  var reply = '';

  final done = Completer<void>();
  ws.listen(
    (raw) {
      final json = jsonDecode(raw as String) as Map<String, dynamic>;
      final type = json['type'] as String? ?? '';
      saw[type] = (saw[type] ?? 0) + 1;

      switch (type) {
        case 'history':
          sawHistory = true;
          historyTypes = (json['messages'] as List)
              .map((m) => (m as Map)['type'] as String? ?? 'text')
              .toList();
        case 'typing':
          sawTyping = true;
        case 'ai_stream_chunk':
          chunkCount++;
          reply += json['content'] as String? ?? '';
        case 'ai_stream_end':
          sawEnd = true;
          if (!done.isCompleted) done.complete();
        case 'error':
          stderr.writeln('SERVER ERROR: ${json['content']}');
          exitCode = 1;
      }
    },
    onDone: () {
      if (!done.isCompleted) done.complete();
    },
  );

  ws.add(jsonEncode({'type': 'user_message', 'content': 'hello teacher'}));

  await done.future.timeout(const Duration(seconds: 20), onTimeout: () {
    stderr.writeln('FAIL: 等待 ai_stream_end 超时');
    exitCode = 1;
  });
  await ws.close();

  final ok = sawHistory &&
      sawTyping &&
      chunkCount > 5 &&
      sawEnd &&
      reply.isNotEmpty &&
      historyTypes.toSet().containsAll({'text', 'image', 'voice', 'system'});

  stdout.writeln('history=$sawHistory typing=$sawTyping chunks=$chunkCount end=$sawEnd');
  stdout.writeln('history 消息类型: $historyTypes');
  stdout.writeln('AI 回复前 60 字: ${reply.substring(0, reply.length < 60 ? reply.length : 60)}');

  if (!ok) {
    stderr.writeln('FAIL: 协议不完整（事件统计: $saw）');
    exitCode = 1;
    return;
  }
  stdout.writeln('SMOKE TEST PASSED');
}
