// File này là màn hình trò chuyện riêng 1-1 với Chatbot AI "Smart Bot",
// tích hợp đầy đủ: Realtime Socket.IO, hiệu ứng "đang gõ...", Tóm tắt AI, Dịch tin nhắn
// và Trích xuất việc cần làm / Lịch hẹn (Tính năng 5).

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/message_model.dart';
import '../services/ai_service.dart';
import '../services/chat_service.dart';
import '../services/socket_service.dart';
import '../widgets/ai_summary_sheet.dart';
import '../widgets/message_translation_view.dart';
import '../widgets/ai_extract_tasks_sheet.dart';
import '../utils/constants.dart';

class SmartBotScreen extends StatefulWidget {
  const SmartBotScreen({super.key});

  @override
  State<SmartBotScreen> createState() => _SmartBotScreenState();
}

class _SmartBotScreenState extends State<SmartBotScreen> {
  final AiService _aiService = AiService();
  final ChatService _chatService = ChatService();
  final SocketService _socketService = SocketService();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Message> _messages = [];
  int? _conversationId;
  int? _currentUserId;
  String _botName = 'Smart Bot AI';

  bool _isLoading = true;
  bool _isSending = false;
  bool _isBotTyping = false;
  String? _initErrorMessage;
  String? _sendErrorMessage;
  String? _lastFailedPrompt;

  // --- Trạng thái Dịch tin nhắn trong phòng Smart Bot ---
  final Map<int, AiTranslationResult> _translations = {};
  final Set<int> _translatingMessageIds = {};
  final Map<int, String> _translationErrors = {};
  final Map<int, String> _lastTranslateLang = {};

  @override
  void initState() {
    super.initState();
    _initializeBotChat();
  }

  @override
  void dispose() {
    if (_conversationId != null) {
      _aiService.markConversationRead(_conversationId!);
      _socketService.leaveConversation(_conversationId!);
    }
    _socketService.offReceiveMessage();
    _socketService.offBotTyping();
    _socketService.offMessageDeleted();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================
  // [Phần A] Khởi tạo phòng chat riêng với Smart Bot + Lắng nghe Socket.IO
  // ==========================================
  Future<void> _initializeBotChat() async {
    setState(() {
      _isLoading = true;
      _initErrorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getInt('user_id');

      await _socketService.connect();

      final botConv = await _aiService.getOrCreateBotConversation();
      final messages = await _chatService.getMessages(botConv.conversationId);

      if (!mounted) return;
      setState(() {
        _conversationId = botConv.conversationId;
        _botName = botConv.botUsername;
        _messages = messages;
        _isLoading = false;
      });

      _scrollToBottom();

      _socketService.joinConversation(botConv.conversationId);

      _socketService.onReceiveMessage((data) {
        final incomingMessage = Message.fromJson(data);
        if (incomingMessage.conversationId == _conversationId) {
          _addMessageSafely(incomingMessage);
        }
      });

      _socketService.onBotTyping((convId, isTyping) {
        if (!mounted || convId != _conversationId) return;
        setState(() {
          _isBotTyping = isTyping;
        });
        if (isTyping) {
          _scrollToBottom();
        }
      });

      _socketService.onMessageDeleted((deletedMsgId) {
        if (!mounted) return;
        setState(() {
          _messages.removeWhere((msg) => msg.id == deletedMsgId);
          _clearTranslationState(deletedMsgId);
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initErrorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  void _addMessageSafely(Message newMessage) {
    if (!mounted) return;
    final bool alreadyExists = _messages.any((msg) => msg.id == newMessage.id);
    if (!alreadyExists) {
      setState(() {
        _messages.add(newMessage);
      });
      _scrollToBottom();
    }
  }

  // ==========================================
  // [Phần B] Gửi tin nhắn tới Smart Bot (Hỗ trợ thử lại khi AI lỗi)
  // ==========================================
  Future<void> _handleSendMessage({String? retryText}) async {
    final text = (retryText ?? _messageController.text).trim();
    if (text.isEmpty || _conversationId == null || _isSending) return;

    if (retryText == null) {
      _messageController.clear();
    }

    setState(() {
      _isSending = true;
      _isBotTyping = true;
      _sendErrorMessage = null;
      _lastFailedPrompt = null;
    });
    _scrollToBottom();

    try {
      final result = await _aiService.sendMessageToSmartBot(_conversationId!, text);

      _addMessageSafely(result.userMessage);
      _addMessageSafely(result.botMessage);

      if (!mounted) return;
      setState(() {
        _isSending = false;
        _isBotTyping = false;
      });
    } on AiException catch (e) {
      if (e.savedUserMessage != null) {
        _addMessageSafely(e.savedUserMessage!);
      }
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _isBotTyping = false;
        _sendErrorMessage = e.message;
        _lastFailedPrompt = text;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _isBotTyping = false;
        _sendErrorMessage = 'Smart Bot đang bận, vui lòng thử lại sau.';
        _lastFailedPrompt = text;
      });
    }
  }

  // ==========================================
  // [Phần C] Tóm tắt AI, Trích xuất việc cần làm, Dịch & Xóa tin nhắn
  // ==========================================
  void _openSummarySheet() {
    if (_conversationId == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AiSummarySheet(
        conversationId: _conversationId!,
        title: _botName,
      ),
    );
  }

  void _openExtractTasksFromConversation() {
    if (_conversationId == null) return;
    openExtractTasksSheet(
      context,
      conversationId: _conversationId!,
      title: _botName,
    );
  }

  void _showMessageActions(Message msg, bool isMe) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.translate_rounded, color: AppColors.primary),
                  title: const Text('Dịch tin nhắn'),
                  subtitle: const Text('Dịch sang Tiếng Việt, Anh, Nhật, Hàn'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _openTranslatePickerForMessage(msg);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.event_note_rounded, color: Colors.deepPurple),
                  title: const Text('Trích xuất việc cần làm / Lịch hẹn'),
                  subtitle: const Text('AI tách công việc & thời gian từ tin nhắn này'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    openExtractTasksSheet(
                      context,
                      conversationId: _conversationId,
                      messageId: msg.id,
                      title: _botName,
                    );
                  },
                ),
                if (isMe)
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: const Text('Xóa tin nhắn', style: TextStyle(color: Colors.red)),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _confirmDeleteMessage(msg);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openTranslatePickerForMessage(Message msg) {
    showTranslateLanguagePicker(
      context,
      onSelect: (langOption) {
        _handleTranslateMessage(msg.id, langOption.code);
      },
    );
  }

  Future<void> _handleTranslateMessage(int messageId, String targetLang) async {
    if (_translatingMessageIds.contains(messageId)) return;

    setState(() {
      _translatingMessageIds.add(messageId);
      _translationErrors.remove(messageId);
      _lastTranslateLang[messageId] = targetLang;
    });

    try {
      final result = await _aiService.translateMessage(messageId, targetLang);
      if (!mounted) return;
      setState(() {
        _translations[messageId] = result;
        _translatingMessageIds.remove(messageId);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _translationErrors[messageId] = e.toString();
        _translatingMessageIds.remove(messageId);
      });
    }
  }

  void _clearTranslationState(int messageId) {
    _translations.remove(messageId);
    _translatingMessageIds.remove(messageId);
    _translationErrors.remove(messageId);
    _lastTranslateLang.remove(messageId);
  }

  void _confirmDeleteMessage(Message msg) {
    if (msg.senderId != _currentUserId) return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xóa tin nhắn'),
          content: const Text('Bạn có chắc chắn muốn xóa tin nhắn này không?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(dialogContext);
                try {
                  await _chatService.deleteMessage(msg.id);
                  if (!mounted) return;
                  setState(() {
                    _messages.removeWhere((item) => item.id == msg.id);
                    _clearTranslationState(msg.id);
                  });
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi xóa tin nhắn: $e'), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Xóa', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  // ==========================================
  // [Phần D] Giao diện chính của SmartBotScreen
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textMain,
        elevation: 1,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: Colors.deepPurple.withOpacity(0.14),
              child: const Icon(Icons.smart_toy_rounded, color: Colors.deepPurple, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _botName,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.deepPurple,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'AI',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _isBotTyping
                        ? 'Đang suy nghĩ và gõ câu trả lời...'
                        : 'Trợ lý AI • Nhớ ngữ cảnh 15 tin gần nhất',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isBotTyping ? Colors.deepPurple : AppColors.onlineGreen,
                      fontStyle: _isBotTyping ? FontStyle.italic : FontStyle.normal,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.event_note_outlined, color: Colors.deepPurple),
            tooltip: 'Trích xuất việc cần làm / lịch hẹn',
            onPressed: _conversationId == null ? null : _openExtractTasksFromConversation,
          ),
          IconButton(
            icon: const Icon(Icons.summarize_outlined, color: Colors.deepPurple),
            tooltip: 'Tóm tắt cuộc trò chuyện với Bot',
            onPressed: _conversationId == null ? null : _openSummarySheet,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody()),
          if (_sendErrorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: Colors.orange.withOpacity(0.12),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _sendErrorMessage!,
                      style: const TextStyle(fontSize: 13, color: Colors.redAccent),
                    ),
                  ),
                  if (_lastFailedPrompt != null)
                    TextButton(
                      onPressed: () => _handleSendMessage(retryText: _lastFailedPrompt),
                      child: const Text('Thử lại'),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      setState(() {
                        _sendErrorMessage = null;
                        _lastFailedPrompt = null;
                      });
                    },
                  ),
                ],
              ),
            ),
          _buildMessageInput(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.deepPurple),
            SizedBox(height: 12),
            Text(
              'Đang kết nối với Smart Bot AI...',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (_initErrorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 46, color: Colors.orange),
              const SizedBox(height: 12),
              Text(
                _initErrorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _initializeBotChat,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final int itemCount = _messages.length + (_isBotTyping ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        if (_isBotTyping && index == _messages.length) {
          return _buildBotTypingBubble();
        }

        final msg = _messages[index];
        final bool isMe = (msg.senderId == _currentUserId);
        final bool isBotMsg = !isMe || msg.type == 'ai';

        return Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onLongPress: () => _showMessageActions(msg, isMe),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.78,
              ),
              decoration: BoxDecoration(
                color: isMe ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(4),
                  bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
                ),
                border: isBotMsg
                    ? Border.all(color: Colors.deepPurple.withOpacity(0.18))
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (isBotMsg) ...[
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.smart_toy_rounded, size: 14, color: Colors.deepPurple),
                        SizedBox(width: 4),
                        Text(
                          'Smart Bot AI',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.deepPurple,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                  SelectableText(
                    msg.content,
                    style: TextStyle(
                      color: isMe ? Colors.white : AppColors.textMain,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  MessageTranslationBox(
                    isMe: isMe,
                    isLoading: _translatingMessageIds.contains(msg.id),
                    errorMessage: _translationErrors[msg.id],
                    translation: _translations[msg.id],
                    onRetry: () {
                      final lang = _lastTranslateLang[msg.id] ?? 'vi';
                      _handleTranslateMessage(msg.id, lang);
                    },
                    onDismiss: () {
                      setState(() {
                        _clearTranslationState(msg.id);
                      });
                    },
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatTime(msg.createdAt),
                        style: TextStyle(
                          color: isMe ? Colors.white70 : AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _openTranslatePickerForMessage(msg),
                        child: Icon(
                          Icons.translate_rounded,
                          size: 14,
                          color: isMe ? Colors.white70 : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => openExtractTasksSheet(
                          context,
                          conversationId: _conversationId,
                          messageId: msg.id,
                          title: _botName,
                        ),
                        child: Icon(
                          Icons.event_note_outlined,
                          size: 14,
                          color: isMe ? Colors.white70 : AppColors.textSecondary,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _confirmDeleteMessage(msg),
                          child: const Icon(
                            Icons.delete_outline,
                            size: 14,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBotTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.deepPurple.withOpacity(0.08),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(color: Colors.deepPurple.withOpacity(0.2)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.deepPurple,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'Smart Bot đang gõ...',
              style: TextStyle(
                fontSize: 13,
                color: Colors.deepPurple,
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                enabled: !_isLoading && _conversationId != null,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _handleSendMessage(),
                decoration: InputDecoration(
                  hintText: 'Hỏi Smart Bot AI bất cứ điều gì...',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: _isSending ? Colors.grey : Colors.deepPurple,
              radius: 22,
              child: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : IconButton(
                      icon: const Icon(Icons.send, color: Colors.white, size: 20),
                      onPressed: (_conversationId == null || _isSending)
                          ? null
                          : () => _handleSendMessage(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}