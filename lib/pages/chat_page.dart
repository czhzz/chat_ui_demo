import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';
import '../widgets/chat_input.dart';
import '../widgets/message_list.dart';

class ChatPage extends StatefulWidget {
  final String conversationId;

  const ChatPage({super.key, required this.conversationId});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    // 页面打开后连接后端并滚动到底部
    // （文章 8.2；demo 使用自带 mock 服务器，见 server/mock_server.dart）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatProvider>().connect(
            widget.conversationId,
            'ws://localhost:8765/ai-chat/${widget.conversationId}',
          );
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0, // reverse: true 时 offset 0 即底部
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _handleSend(String text) {
    final provider = context.read<ChatProvider>();
    provider.sendMessage(widget.conversationId, text);

    // 发送后延迟滚动到底部
    Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 外语伴聊'),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          // 消息列表
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, provider, child) {
                final messages = provider.getMessages(widget.conversationId);
                return MessageList(
                  messages: messages,
                  isLoadingHistory: provider.isLoadingHistory,
                  onLoadHistory: () =>
                      provider.loadHistory(widget.conversationId),
                  scrollController: _scrollController,
                );
              },
            ),
          ),
          // 输入工具栏
          Consumer<ChatProvider>(
            builder: (context, provider, child) {
              return ChatInput(
                onSend: _handleSend,
                isSending: provider.isSending,
              );
            },
          ),
        ],
      ),
    );
  }
}
