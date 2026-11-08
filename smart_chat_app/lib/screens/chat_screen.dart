// File này hiển thị giao diện Nhắn tin 1-1: Danh sách bong bóng chat và ô nhập tin nhắn.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/message_model.dart';
import '../services/chat_service.dart';
import '../utils/constants.dart';

class ChatScreen extends StatefulWidget {
  // Người mà chúng ta đang nhắn tin cùng (được truyền từ HomeScreen sang)
  final User receiverUser;

  const ChatScreen({super.key, required this.receiverUser});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatService _chatService = ChatService();
  final TextEditingController _messageController = TextEditingController();
  // ScrollController dùng để tự động cuộn xuống tin nhắn dưới cùng
  final ScrollController _scrollController = ScrollController();

  List<Message> _messages = [];
  int? _conversationId;
  int? _currentUserId;
  bool _isLoading = true;
  bool _isSending = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // Khởi tạo phòng chat và tải lịch sử tin nhắn ngay khi mở màn hình
    _initializeChat();
  }

  // Giải phóng bộ nhớ khi thoát màn hình
  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================
  // [Phần A] Khởi tạo dữ liệu phòng chat
  // ==========================================
  Future<void> _initializeChat() async {
    try {
      // 1. Lấy ID của bản thân từ bộ nhớ máy
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getInt('user_id');

      // 2. Gọi API lấy hoặc tạo phòng chat với receiverUser
      final convId = await _chatService.getOrCreateConversation(widget.receiverUser.id);

      // 3. Gọi API lấy lịch sử tin nhắn của phòng chat đó
      final messages = await _chatService.getMessages(convId);

      if (!mounted) return;
      setState(() {
        _conversationId = convId;
        _messages = messages;
        _isLoading = false;
      });

      // Cuộn xuống tin nhắn mới nhất ở dưới cùng
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // ==========================================
  // [Phần B] Xử lý gửi tin nhắn mới
  // ==========================================
  Future<void> _handleSendMessage() async {
    final text = _messageController.text.trim();
    // Nếu ô chữ rỗng, hoặc chưa có phòng chat, hoặc đang gửi thì không làm gì cả
    if (text.isEmpty || _conversationId == null || _isSending) return;

    setState(() {
      _isSending = true;
    });

    try {
      // Xóa chữ trong ô nhập ngay cho mượt
      _messageController.clear();

      // Gọi API lưu tin nhắn vào MySQL
      final newMessage = await _chatService.sendMessage(_conversationId!, text);

      if (!mounted) return;
      setState(() {
        // Thêm tin nhắn vừa gửi vào danh sách hiện tại trên màn hình
        _messages.add(newMessage);
        _isSending = false;
      });

      // Cuộn xuống dưới cùng để thấy tin nhắn mới
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi gửi tin nhắn: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // Hàm cuộn danh sách xuống đáy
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

  // Hàm định dạng giờ:phút (Ví dụ: 09:05, 14:30)
  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  // ==========================================
  // [Phần C] Giao diện màn hình Chat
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
              radius: 18,
              backgroundColor: AppColors.primary.withOpacity(0.2),
              child: Text(
                widget.receiverUser.username[0].toUpperCase(),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              widget.receiverUser.username,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          // Nút tải lại tin nhắn thủ công (Dùng tạm trước khi có Socket.IO ở Phase 8)
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại tin nhắn',
            onPressed: _initializeChat,
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Khu vực hiển thị danh sách tin nhắn (Chiếm phần lớn màn hình)
          Expanded(
            child: _buildMessageList(),
          ),
          // 2. Khu vực thanh nhập tin nhắn ở dưới đáy
          _buildMessageInput(),
        ],
      ),
    );
  }

  // Widget danh sách tin nhắn
  Widget _buildMessageList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_errorMessage != null) {
      return Center(
        child: Text(
          'Lỗi: $_errorMessage',
          style: const TextStyle(color: Colors.red),
          textAlign: TextAlign.center,
        ),
      );
    }

    if (_messages.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có tin nhắn nào.\nHãy gửi lời chào đầu tiên!',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        // Kiểm tra xem tin nhắn này có phải do chính mình gửi không
        final bool isMe = (msg.senderId == _currentUserId);

        return Align(
          // Nếu là mình -> căn phải, nếu là người khác -> căn trái
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            constraints: BoxConstraints(
              // Giới hạn độ rộng bong bóng chat tối đa 75% màn hình để nhìn đẹp hơn
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            decoration: BoxDecoration(
              color: isMe ? AppColors.primary : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(4),
                bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
              ),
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
                // Nội dung tin nhắn
                Text(
                  msg.content,
                  style: TextStyle(
                    color: isMe ? Colors.white : AppColors.textMain,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                // Thời gian gửi tin nhắn
                Text(
                  _formatTime(msg.createdAt),
                  style: TextStyle(
                    color: isMe ? Colors.white70 : AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Widget ô nhập chữ và nút gửi ở dưới cùng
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
            // Ô nhập tin nhắn (Expanded để chiếm hết chiều ngang còn trống)
            Expanded(
              child: TextField(
                controller: _messageController,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _handleSendMessage(), // Bấm Enter trên bàn phím cũng gửi
                decoration: InputDecoration(
                  hintText: 'Nhập tin nhắn...',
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
            // Nút bấm Gửi
            CircleAvatar(
              backgroundColor: AppColors.primary,
              radius: 22,
              child: IconButton(
                icon: const Icon(Icons.send, color: Colors.white, size: 20),
                onPressed: _handleSendMessage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}