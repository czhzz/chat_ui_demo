import 'package:chat_ui_demo/models/message.dart';
import 'package:chat_ui_demo/providers/chat_provider.dart';
import 'package:chat_ui_demo/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatMessage', () {
    test('isSameGroup / isCloseTo 分组判断', () {
      final base = ChatMessage(
        id: '1',
        content: 'a',
        type: MessageType.text,
        isMe: true,
        timestamp: DateTime(2026, 8, 31, 10, 0),
      );
      final sameGroup = ChatMessage(
        id: '2',
        content: 'b',
        type: MessageType.text,
        isMe: true,
        timestamp: DateTime(2026, 8, 31, 10, 1),
      );
      final otherSide = ChatMessage(
        id: '3',
        content: 'c',
        type: MessageType.text,
        isMe: false,
        timestamp: DateTime(2026, 8, 31, 10, 2),
      );
      final tooFar = ChatMessage(
        id: '4',
        content: 'd',
        type: MessageType.text,
        isMe: true,
        timestamp: DateTime(2026, 8, 31, 10, 30),
      );

      expect(base.isSameGroup(sameGroup), isTrue);
      expect(base.isSameGroup(otherSide), isFalse);
      expect(base.isCloseTo(sameGroup), isTrue);
      expect(base.isCloseTo(tooFar), isFalse);
    });
  });

  group('ChatProvider', () {
    test('未连接时发送消息标记为失败', () {
      final provider = ChatProvider();
      provider.sendMessage('c1', 'hello');

      expect(provider.isSending, isFalse);
      final messages = provider.getMessages('c1');
      expect(messages, hasLength(1));
      expect(messages.first.isMe, isTrue);
      expect(messages.first.status, MessageStatus.failed);

      provider.dispose();
    });
  });

  group('MessageBubble', () {
    testWidgets('渲染文本气泡与已发送状态图标', (tester) async {
      final message = ChatMessage(
        id: '1',
        content: '你好',
        type: MessageType.text,
        isMe: true,
        timestamp: DateTime.now(),
        status: MessageStatus.sent,
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: MessageBubble(message: message)),
      ));

      expect(find.text('你好'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('渲染系统消息', (tester) async {
      final message = ChatMessage(
        id: '2',
        content: '系统提示',
        type: MessageType.system,
        isMe: false,
        timestamp: DateTime.now(),
      );

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: MessageBubble(message: message)),
      ));

      expect(find.text('系统提示'), findsOneWidget);
    });
  });
}
