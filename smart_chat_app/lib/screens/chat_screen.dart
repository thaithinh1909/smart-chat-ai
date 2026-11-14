// File này hiển thị giao diện Nhắn tin 1-1 tích hợp:
// Realtime Socket.IO, Gửi Hình ảnh, Tìm kiếm tin nhắn, Xóa tin nhắn và Yêu thích.

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/message_model.dart';
import '../services/chat_service.dart';
import '../services/socket_service.dart';
import '../utils/constants.dart';

class ChatScreen extends StatefulWidget {
  final User receiverUser;

  const ChatScreen({super.key, required this.receiverUser});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ChatService _chatService = ChatService();
  final SocketService _socketService = SocketService();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchMsgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Message> _messages = [];
  int? _conversationId;
  int? _currentUserId;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isFavorite = false; // Trạng thái Yêu thích của cuộc trò chuyện
  bool _isSearching = false; // Bật/tắt thanh tìm kiếm tin nhắn
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializeChat();
  }

  @override
  void dispose() {
    if (_conversationId != null) {
      _socketService.leaveConversation(_conversationId!);
    }
    _socketService.offReceiveMessage();
    _socketService.offMessageDeleted();
    _messageController.dispose();
    _searchMsgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================
  // [Phần A] Khởi tạo phòng chat + Lắng nghe Socket.IO
  // ==========================================
  Future<void> _initializeChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getInt('user_id');

      // 1. Lấy hoặc tạo conversationId
      final convId = await _chatService.getOrCreateConversation(widget.receiverUser.id);

      // 2. Lấy lịch sử tin nhắn và danh sách Yêu thích
      final messages = await _chatService.getMessages(convId);
      final favoriteIds = await _chatService.getFavorites();

      if (!mounted) return;
      setState(() {
        _conversationId = convId;
        _messages = messages;
        _isFavorite = favoriteIds.contains(convId);
        _isLoading = false;
      });

      _scrollToBottom();

      // 3. Vào phòng Socket.IO
      _socketService.joinConversation(convId);

      // 4. Lắng nghe tin nhắn mới
      _socketService.onReceiveMessage((data) {
        final incomingMessage = Message.fromJson(data);
        if (incomingMessage.conversationId == _conversationId) {
          _addMessageSafely(incomingMessage);
        }
      });

      // 5. Lắng nghe sự kiện khi có tin nhắn bị xóa Realtime
      _socketService.onMessageDeleted((deletedMsgId) {
        if (!mounted) return;
        setState(() {
          _messages.removeWhere((msg) => msg.id == deletedMsgId);
        });
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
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
  // [Phần B] Tìm kiếm tin nhắn, Xóa tin nhắn & Yêu thích
  // ==========================================

  // 1. Bật/Tắt đánh dấu Yêu thích ⭐
  Future<void> _handleToggleFavorite() async {
    if (_conversationId == null) return;
    try {
      final newFavStatus = await _chatService.toggleFavorite(_conversationId!);
      if (!mounted) return;
      setState(() {
        _isFavorite = newFavStatus;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newFavStatus
                ? 'Đã đánh dấu cuộc trò chuyện Yêu thích ⭐'
                : 'Đã bỏ đánh dấu Yêu thích',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // 2. Tìm kiếm tin nhắn trong cuộc trò chuyện
  Future<void> _handleSearchMessages(String keyword) async {
    if (_conversationId == null) return;
    try {
      final trimmed = keyword.trim();
      List<Message> results;
      if (trimmed.isEmpty) {
        results = await _chatService.getMessages(_conversationId!);
      } else {
        results = await _chatService.searchMessages(_conversationId!, trimmed);
      }
      if (!mounted) return;
      setState(() {
        _messages = results;
      });
    } catch (e) {
      debugPrint('Lỗi tìm kiếm tin nhắn: $e');
    }
  }

  // 3. Xác nhận và Xóa tin nhắn của chính mình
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

  // ==========================================
  // [Phần C] Gửi tin nhắn chữ & Gửi hình ảnh
  // ==========================================
  Future<void> _handleSendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _conversationId == null || _isSending) return;

    setState(() {
      _isSending = true;
    });

    try {
      _messageController.clear();
      final savedMessage = await _chatService.sendMessage(_conversationId!, text);
      _addMessageSafely(savedMessage);

      if (!mounted) return;
      setState(() {
        _isSending = false;
      });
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

  Future<void> _handlePickAndSendImage() async {
    if (_conversationId == null || _isSending) return;

    try {
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (pickedFile == null) return;

      setState(() {
        _isSending = true;
      });

      final fileBytes = await pickedFile.readAsBytes();
      final imageUrl = await _chatService.uploadImage(fileBytes, pickedFile.name);

      final savedMessage = await _chatService.sendMessage(
        _conversationId!,
        imageUrl,
        type: 'image',
      );

      _addMessageSafely(savedMessage);

      if (!mounted) return;
      setState(() {
        _isSending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi gửi ảnh: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showFullImageDialog(String fullImageUrl) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Stack(
            alignment: Alignment.topRight,
            children: [
              InteractiveViewer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(fullImageUrl, fit: BoxFit.contain),
                ),
              ),
              IconButton(
                icon: const CircleAvatar(
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close, color: Colors.white),
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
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
  // [Phần D] Giao diện màn hình Chat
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
        title: ValueListenableBuilder<List<int>>(
          valueListenable: _socketService.onlineUsers,
          builder: (context, onlineUserIds, _) {
            final bool isOnline = onlineUserIds.contains(widget.receiverUser.id);
            return Row(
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.receiverUser.username,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: isOnline ? AppColors.onlineGreen : Colors.grey,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isOnline ? 'Đang hoạt động' : 'Ngoại tuyến',
                            style: TextStyle(
                              fontSize: 12,
                              color: isOnline ? AppColors.onlineGreen : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          // 1. Nút bật/tắt Tìm kiếm tin nhắn 🔎
          IconButton(
            icon: Icon(
              _isSearching ? Icons.search_off : Icons.search,
              color: _isSearching ? AppColors.primary : AppColors.textMain,
            ),
            tooltip: 'Tìm kiếm tin nhắn',
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchMsgController.clear();
                  _handleSearchMessages('');
                }
              });
            },
          ),
          // 2. Nút đánh dấu Yêu thích ⭐
          IconButton(
            icon: Icon(
              _isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: _isFavorite ? Colors.amber : AppColors.textMain,
              size: 26,
            ),
            tooltip: 'Đánh dấu Yêu thích',
            onPressed: _handleToggleFavorite,
          ),
        ],
      ),
      body: Column(
        children: [
          // Thanh nhập từ khóa tìm kiếm tin nhắn (Chỉ hiện khi bấm icon kính lúp)
          if (_isSearching)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchMsgController,
                autofocus: true,
                onChanged: _handleSearchMessages,
                decoration: InputDecoration(
                  hintText: 'Nhập nội dung tin nhắn cần tìm...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _searchMsgController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchMsgController.clear();
                            _handleSearchMessages('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          Expanded(
            child: _buildMessageList(),
          ),
          _buildMessageInput(),
        ],
      ),
    );
  }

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
      return Center(
        child: Text(
          _isSearching
              ? 'Không tìm thấy tin nhắn nào khớp từ khóa.'
              : 'Chưa có tin nhắn nào.\nHãy gửi lời chào hoặc hình ảnh đầu tiên!',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        final bool isMe = (msg.senderId == _currentUserId);
        final bool isImage = (msg.type == 'image');
        final String fullImageUrl = '${AppConfig.socketUrl}${msg.content}';

        return Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            // Nhấn giữ vào tin nhắn của chính mình để xóa
            onLongPress: isMe ? () => _confirmDeleteMessage(msg) : null,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: EdgeInsets.symmetric(
                horizontal: isImage ? 6 : 14,
                vertical: isImage ? 6 : 10,
              ),
              constraints: BoxConstraints(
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
                  if (isImage)
                    GestureDetector(
                      onTap: () => _showFullImageDialog(fullImageUrl),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          fullImageUrl,
                          width: 220,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Padding(
                              padding: EdgeInsets.all(12.0),
                              child: Icon(Icons.broken_image, color: Colors.grey, size: 40),
                            );
                          },
                        ),
                      ),
                    )
                  else
                    Text(
                      msg.content,
                      style: TextStyle(
                        color: isMe ? Colors.white : AppColors.textMain,
                        fontSize: 15,
                      ),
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
                      // Nút thùng rác nhỏ giúp xóa nhanh trên trình duyệt Chrome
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
            IconButton(
              icon: const Icon(Icons.image_outlined, color: AppColors.primary, size: 26),
              tooltip: 'Gửi hình ảnh',
              onPressed: _isSending ? null : _handlePickAndSendImage,
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _handleSendMessage(),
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
            CircleAvatar(
              backgroundColor: AppColors.primary,
              radius: 22,
              child: _isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : IconButton(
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