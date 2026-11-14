// File này hiển thị Phòng Chat Nhóm tích hợp:
// Realtime Socket.IO, Quản lý thành viên, Gửi Hình ảnh, Tìm kiếm tin nhắn, Xóa tin nhắn và Yêu thích.

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/group_model.dart';
import '../models/message_model.dart';
import '../models/user_model.dart';
import '../services/chat_service.dart';
import '../services/user_service.dart';
import '../services/socket_service.dart';
import '../utils/constants.dart';

class GroupChatScreen extends StatefulWidget {
  final GroupModel group;

  const GroupChatScreen({super.key, required this.group});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final ChatService _chatService = ChatService();
  final UserService _userService = UserService();
  final SocketService _socketService = SocketService();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchMsgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Message> _messages = [];
  late String _groupName;
  late bool _isFavorite;
  int? _currentUserId;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isSearching = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _groupName = widget.group.name;
    _isFavorite = widget.group.isFavorite;
    _initializeGroupChat();
  }

  @override
  void dispose() {
    _socketService.leaveConversation(widget.group.id);
    _socketService.offReceiveMessage();
    _socketService.offMessageDeleted();
    _messageController.dispose();
    _searchMsgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================
  // [Phần A] Khởi tạo phòng chat nhóm & Lắng nghe Socket.IO
  // ==========================================
  Future<void> _initializeGroupChat() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getInt('user_id');

      final messages = await _chatService.getMessages(widget.group.id);
      final favoriteIds = await _chatService.getFavorites();

      if (!mounted) return;
      setState(() {
        _messages = messages;
        _isFavorite = favoriteIds.contains(widget.group.id);
        _isLoading = false;
      });

      _scrollToBottom();

      _socketService.joinConversation(widget.group.id);

      _socketService.onReceiveMessage((data) {
        final incomingMessage = Message.fromJson(data);
        if (incomingMessage.conversationId == widget.group.id) {
          _addMessageSafely(incomingMessage);
        }
      });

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
  // [Phần B] Tìm kiếm tin nhắn, Xóa tin nhắn & Yêu thích trong Nhóm
  // ==========================================
  Future<void> _handleToggleFavorite() async {
    try {
      final newFavStatus = await _chatService.toggleFavorite(widget.group.id);
      if (!mounted) return;
      setState(() {
        _isFavorite = newFavStatus;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newFavStatus
                ? 'Đã đánh dấu nhóm Yêu thích ⭐'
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

  Future<void> _handleSearchMessages(String keyword) async {
    try {
      final trimmed = keyword.trim();
      List<Message> results;
      if (trimmed.isEmpty) {
        results = await _chatService.getMessages(widget.group.id);
      } else {
        results = await _chatService.searchMessages(widget.group.id, trimmed);
      }
      if (!mounted) return;
      setState(() {
        _messages = results;
      });
    } catch (e) {
      debugPrint('Lỗi tìm kiếm tin nhắn nhóm: $e');
    }
  }

  void _confirmDeleteMessage(Message msg) {
    if (msg.senderId != _currentUserId) return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xóa tin nhắn'),
          content: const Text('Bạn có chắc chắn muốn xóa tin nhắn này khỏi nhóm không?'),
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
    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
    });

    try {
      _messageController.clear();
      final savedMessage = await _chatService.sendMessage(widget.group.id, text);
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
    if (_isSending) return;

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
        widget.group.id,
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

  // ==========================================
  // [Phần D] Hộp thoại Quản lý Nhóm
  // ==========================================
  Future<void> _openGroupManagementSheet() async {
    try {
      final members = await _chatService.getGroupMembers(widget.group.id);
      final allUsers = await _userService.getAllUsers();

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (sheetContext) {
          List<User> currentMembers = List.from(members);

          return StatefulBuilder(
            builder: (context, setModalState) {
              final memberIds = currentMembers.map((m) => m.id).toSet();
              final availableUsersToAdd = allUsers
                  .where((u) => !memberIds.contains(u.id))
                  .toList();

              return Padding(
                padding: const EdgeInsets.all(16.0),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.65,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Quản lý: $_groupName',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.edit, size: 18),
                            label: const Text('Đổi tên'),
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              _showRenameDialog();
                            },
                          ),
                        ],
                      ),
                      const Divider(),
                      Text(
                        'Thành viên trong nhóm (${currentMembers.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.builder(
                          itemCount: currentMembers.length,
                          itemBuilder: (context, index) {
                            final member = currentMembers[index];
                            final bool isMe = (member.id == _currentUserId);
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: AppColors.primary.withOpacity(0.2),
                                child: Text(member.username[0].toUpperCase()),
                              ),
                              title: Text(isMe ? '${member.username} (Bạn)' : member.username),
                              subtitle: Text(member.email, style: const TextStyle(fontSize: 12)),
                              trailing: isMe
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.person_remove, color: Colors.red),
                                      tooltip: 'Xóa khỏi nhóm',
                                      onPressed: () async {
                                        await _chatService.removeGroupMember(
                                          widget.group.id,
                                          member.id,
                                        );
                                        setModalState(() {
                                          currentMembers.removeAt(index);
                                        });
                                      },
                                    ),
                            );
                          },
                        ),
                      ),
                      if (availableUsersToAdd.isNotEmpty) ...[
                        const Divider(),
                        const Text(
                          'Thêm thành viên mới:',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 110,
                          child: ListView.builder(
                            itemCount: availableUsersToAdd.length,
                            itemBuilder: (context, index) {
                              final userToAdd = availableUsersToAdd[index];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.person_add_alt_1, color: AppColors.primary),
                                title: Text(userToAdd.username),
                                subtitle: Text(userToAdd.email),
                                trailing: ElevatedButton(
                                  onPressed: () async {
                                    await _chatService.addGroupMember(
                                      widget.group.id,
                                      userToAdd.id,
                                    );
                                    setModalState(() {
                                      currentMembers.add(userToAdd);
                                    });
                                  },
                                  child: const Text('Thêm'),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải thông tin nhóm: $e'), backgroundColor: Colors.red),
      );
    }
  }

  void _showRenameDialog() {
    final TextEditingController renameController = TextEditingController(text: _groupName);

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Đổi tên nhóm'),
          content: TextField(
            controller: renameController,
            decoration: const InputDecoration(
              labelText: 'Tên nhóm mới',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = renameController.text.trim();
                if (newName.isEmpty) return;
                try {
                  final updatedName = await _chatService.renameGroup(widget.group.id, newName);
                  if (!mounted) return;
                  setState(() {
                    _groupName = updatedName;
                  });
                  Navigator.pop(dialogContext);
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Lưu'),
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
  // [Phần E] Giao diện chính của GroupChatScreen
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
              backgroundColor: AppColors.primary.withOpacity(0.15),
              child: const Icon(Icons.groups, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _groupName,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          // 1. Nút Tìm kiếm tin nhắn trong nhóm 🔎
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
          // 2. Nút đánh dấu nhóm Yêu thích ⭐
          IconButton(
            icon: Icon(
              _isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: _isFavorite ? Colors.amber : AppColors.textMain,
              size: 26,
            ),
            tooltip: 'Đánh dấu Yêu thích',
            onPressed: _handleToggleFavorite,
          ),
          // 3. Nút Quản lý thành viên & Đổi tên nhóm
          IconButton(
            icon: const Icon(Icons.manage_accounts, color: AppColors.primary),
            tooltip: 'Quản lý thành viên & Đổi tên nhóm',
            onPressed: _openGroupManagementSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isSearching)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchMsgController,
                autofocus: true,
                onChanged: _handleSearchMessages,
                decoration: InputDecoration(
                  hintText: 'Tìm tin nhắn trong nhóm...',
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
          Expanded(child: _buildMessageList()),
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
        child: Text('Lỗi: $_errorMessage', style: const TextStyle(color: Colors.red)),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Text(
          _isSearching
              ? 'Không tìm thấy tin nhắn nào khớp từ khóa.'
              : 'Nhóm chưa có tin nhắn nào.\nHãy gửi tin nhắn hoặc hình ảnh đầu tiên!',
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
                  if (!isMe && msg.senderName != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 3),
                      child: Text(
                        msg.senderName!,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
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
              tooltip: 'Gửi hình ảnh vào nhóm',
              onPressed: _isSending ? null : _handlePickAndSendImage,
            ),
            Expanded(
              child: TextField(
                controller: _messageController,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _handleSendMessage(),
                decoration: InputDecoration(
                  hintText: 'Nhập tin nhắn vào nhóm...',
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