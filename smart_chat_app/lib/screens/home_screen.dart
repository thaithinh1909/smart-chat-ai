// File này hiển thị Trang chủ gồm: Tìm kiếm người dùng, Thẻ mở Smart Bot AI,
// Danh sách Chat 1-1 & Nhóm, Nút mở màn hình Nhắc việc, Bảng Thống kê, Hồ sơ cá nhân,
// Chuông Thông báo và tự động lắng nghe cuộc gọi đến qua CallService.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';
import '../services/user_service.dart';
import '../services/chat_service.dart';
import '../services/socket_service.dart';
import '../services/call_service.dart';
import '../models/user_model.dart';
import '../models/group_model.dart';
import 'chat_screen.dart';
import 'group_chat_screen.dart';
import 'smart_bot_screen.dart';
import 'tasks_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final UserService _userService = UserService();
  final ChatService _chatService = ChatService();
  final SocketService _socketService = SocketService();
  final CallService _callService = CallService();
  final TextEditingController _searchUserController = TextEditingController();

  late Future<List<User>> _usersFuture;
  late Future<List<GroupModel>> _groupsFuture;

  @override
  void initState() {
    super.initState();
    _loadData();
    _initRealtime();
    _socketService.latestNotification.addListener(_handleIncomingNotificationBanner);
  }

  Future<void> _initRealtime() async {
    await _socketService.connect();
    _callService.bindSocketListeners();
  }

  @override
  void dispose() {
    _socketService.latestNotification.removeListener(_handleIncomingNotificationBanner);
    _searchUserController.dispose();
    super.dispose();
  }

  void _loadData() {
    setState(() {
      final keyword = _searchUserController.text.trim();
      if (keyword.isEmpty) {
        _usersFuture = _userService.getAllUsers();
      } else {
        _usersFuture = _userService.searchUsers(keyword);
      }
      _groupsFuture = _chatService.getUserGroups();
    });
  }

  void _onSearchUserChanged(String value) {
    setState(() {
      final keyword = value.trim();
      if (keyword.isEmpty) {
        _usersFuture = _userService.getAllUsers();
      } else {
        _usersFuture = _userService.searchUsers(keyword);
      }
    });
  }

  // Mở màn hình trò chuyện riêng với Smart Bot AI (Tính năng 4)
  Future<void> _openSmartBotChat() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SmartBotScreen()),
    );
    _loadData();
  }

  // Mở màn hình "Nhắc việc" (Tính năng 5)
  void _openTasksScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const TasksScreen()),
    );
  }

  // ==========================================
  // [Phần A] Hộp thoại Thống kê hoạt động (Statistics)
  // ==========================================
  Future<void> _showStatisticsDialog() async {
    try {
      final stats = await _chatService.getStatistics();
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.bar_chart, color: AppColors.primary),
                SizedBox(width: 8),
                Text('Thống kê hoạt động'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildStatRow(Icons.send, 'Tin nhắn bạn đã gửi:', '${stats.mySentMessages}'),
                _buildStatRow(Icons.forum, 'Tổng tin nhắn các phòng:', '${stats.totalMessages}'),
                _buildStatRow(Icons.person, 'Cuộc trò chuyện 1-1:', '${stats.privateConversations}'),
                _buildStatRow(Icons.groups, 'Nhóm đang tham gia:', '${stats.groupConversations}'),
                _buildStatRow(Icons.image, 'Hình ảnh đã chia sẻ:', '${stats.sharedImages}'),
                _buildStatRow(Icons.star, 'Đánh dấu Yêu thích ⭐:', '${stats.favoriteConversations}'),
              ],
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đóng'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải thống kê: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Widget _buildStatRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // [Phần B] Hộp thoại Thông tin cá nhân (Profile)
  // ==========================================
  Future<void> _showProfileDialog() async {
    try {
      final profile = await _userService.getMyProfile();
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (context) {
          return AlertDialog(
            title: const Text('Thông tin cá nhân'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.primary.withOpacity(0.2),
                  child: Text(
                    profile.username[0].toUpperCase(),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  profile.username,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  profile.email,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.onlineGreen.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'User ID: #${profile.id} • Đang trực tuyến',
                    style: const TextStyle(color: AppColors.onlineGreen, fontSize: 12),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đóng'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải hồ sơ: $e'), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================
  // [Phần C] Thông báo nổi & Trung tâm thông báo
  // ==========================================
  void _handleIncomingNotificationBanner() {
    final notif = _socketService.latestNotification.value;
    if (notif == null || !mounted) return;

    final bool isGroup = notif.conversationType == 'group';
    final String title = isGroup
        ? 'Nhóm ${notif.groupName ?? ''}: ${notif.senderName}'
        : 'Tin nhắn mới từ ${notif.senderName}';

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1F2937),
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            const Icon(Icons.notifications_active, color: Colors.amber),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  Text(
                    notif.content,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'XEM',
          textColor: Colors.amber,
          onPressed: () {
            _openConversationFromNotification(notif);
          },
        ),
      ),
    );
  }

  void _openConversationFromNotification(ChatNotification notif) {
    final bool isGroup = notif.conversationType == 'group';

    if (isGroup) {
      final group = GroupModel(
        id: notif.conversationId,
        name: notif.groupName ?? 'Nhóm chat',
        memberCount: 0,
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => GroupChatScreen(group: group)),
      ).then((_) => _loadData());
    } else {
      final senderUser = User(
        id: notif.senderId,
        username: notif.senderName,
        email: '',
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => ChatScreen(receiverUser: senderUser)),
      ).then((_) => _loadData());
    }
  }

  void _showNotificationCenter() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return ValueListenableBuilder<List<ChatNotification>>(
          valueListenable: _socketService.notifications,
          builder: (context, notifList, _) {
            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.55,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Thông báo tin nhắn mới (${notifList.length})',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        if (notifList.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              _socketService.clearAllNotifications();
                            },
                            child: const Text('Đánh dấu đã đọc hết'),
                          ),
                      ],
                    ),
                    const Divider(),
                    Expanded(
                      child: notifList.isEmpty
                          ? const Center(
                              child: Text(
                                'Không có thông báo mới nào.',
                                style: TextStyle(color: AppColors.textSecondary),
                              ),
                            )
                          : ListView.builder(
                              itemCount: notifList.length,
                              itemBuilder: (context, index) {
                                final item = notifList[index];
                                final bool isGroup = item.conversationType == 'group';
                                final String title = isGroup
                                    ? '[Nhóm ${item.groupName}] ${item.senderName}'
                                    : item.senderName;

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: AppColors.primary.withOpacity(0.15),
                                    child: Icon(
                                      isGroup ? Icons.groups : Icons.chat_bubble,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  title: Text(
                                    title,
                                    style: const TextStyle(fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text(
                                    item.content,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    _openConversationFromNotification(item);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _logout() async {
    if (_callService.status != CallStatus.idle) {
      await _callService.hangUp();
    }
    _socketService.disconnect();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('user_id');
    await prefs.remove('username');
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  Future<void> _showCreateGroupDialog() async {
    try {
      final users = await _userService.getAllUsers();
      if (!mounted) return;

      final TextEditingController groupNameController = TextEditingController();
      final Set<int> selectedUserIds = {};

      showDialog(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: const Text('Tạo nhóm chat mới'),
                content: SizedBox(
                  width: double.maxFinite,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: groupNameController,
                        decoration: const InputDecoration(
                          labelText: 'Tên nhóm',
                          hintText: 'VD: Nhóm Đồ Án 4',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Chọn thành viên:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 220,
                        child: users.isEmpty
                            ? const Center(child: Text('Chưa có người dùng khác'))
                            : ListView.builder(
                                itemCount: users.length,
                                itemBuilder: (context, index) {
                                  final user = users[index];
                                  final isSelected = selectedUserIds.contains(user.id);
                                  return CheckboxListTile(
                                    value: isSelected,
                                    title: Text(user.username),
                                    subtitle: Text(
                                      user.email,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onChanged: (bool? checked) {
                                      setDialogState(() {
                                        if (checked == true) {
                                          selectedUserIds.add(user.id);
                                        } else {
                                          selectedUserIds.remove(user.id);
                                        }
                                      });
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Hủy'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      final name = groupNameController.text.trim();
                      if (name.isEmpty || selectedUserIds.isEmpty) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text('Vui lòng nhập tên nhóm và chọn ít nhất 1 thành viên!'),
                          ),
                        );
                        return;
                      }

                      try {
                        await _chatService.createGroup(name, selectedUserIds.toList());
                        if (!mounted) return;
                        Navigator.pop(dialogContext);
                        _loadData();
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(content: Text('Tạo nhóm thành công!')),
                        );
                      } catch (e) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
                        );
                      }
                    },
                    child: const Text('Tạo nhóm'),
                  ),
                ],
              );
            },
          );
        },
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể tải danh sách người dùng: $e')),
      );
    }
  }

  // ==========================================
  // [Phần D] Giao diện chính của HomeScreen
  // ==========================================
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Smart Chat AI', style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textMain,
          elevation: 1,
          actions: [
            // Nút mở màn hình "Nhắc việc" (Tính năng 5)
            IconButton(
              icon: const Icon(Icons.checklist_rounded, color: Colors.deepPurple),
              tooltip: 'Nhắc việc của tôi',
              onPressed: _openTasksScreen,
            ),
            IconButton(
              icon: const Icon(Icons.bar_chart_rounded, color: AppColors.primary),
              tooltip: 'Thống kê hoạt động',
              onPressed: _showStatisticsDialog,
            ),
            IconButton(
              icon: const Icon(Icons.account_circle_outlined),
              tooltip: 'Thông tin cá nhân',
              onPressed: _showProfileDialog,
            ),
            ValueListenableBuilder<List<ChatNotification>>(
              valueListenable: _socketService.notifications,
              builder: (context, notifList, _) {
                return IconButton(
                  tooltip: 'Thông báo tin nhắn mới',
                  onPressed: _showNotificationCenter,
                  icon: Badge(
                    isLabelVisible: notifList.isNotEmpty,
                    label: Text('${notifList.length}'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.logout, color: Colors.red),
              tooltip: 'Đăng xuất',
              onPressed: _logout,
            ),
          ],
          bottom: const TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(icon: Icon(Icons.person), text: 'Cá nhân (1-1)'),
              Tab(icon: Icon(Icons.groups), text: 'Nhóm (Group)'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildDirectUsersTab(),
            _buildGroupsTab(),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.group_add),
          label: const Text('Tạo nhóm'),
          onPressed: _showCreateGroupDialog,
        ),
      ),
    );
  }

  Widget _buildSmartBotBannerCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Material(
        color: Colors.deepPurple.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _openSmartBotChat,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.deepPurple.withOpacity(0.25)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.deepPurple,
                  child: const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Smart Bot AI',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Colors.deepPurple,
                            ),
                          ),
                          SizedBox(width: 6),
                          Icon(Icons.auto_awesome, size: 15, color: Colors.deepPurple),
                        ],
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Trợ lý AI riêng của bạn • Nhớ ngữ cảnh • Trả lời tức thì',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.deepPurple),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectUsersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchUserController,
            onChanged: _onSearchUserChanged,
            decoration: InputDecoration(
              hintText: 'Tìm kiếm người dùng theo tên hoặc email...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchUserController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchUserController.clear();
                        _onSearchUserChanged('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        _buildSmartBotBannerCard(),
        Expanded(
          child: FutureBuilder<List<User>>(
            future: _usersFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: AppColors.primary));
              } else if (snapshot.hasError) {
                return Center(
                  child: Text('Lỗi: ${snapshot.error}', style: const TextStyle(color: Colors.red)),
                );
              } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return const Center(child: Text('Không tìm thấy người dùng nào.'));
              }

              List<User> users = snapshot.data!;

              return ValueListenableBuilder<List<int>>(
                valueListenable: _socketService.onlineUsers,
                builder: (context, onlineUserIds, _) {
                  return ListView.builder(
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      final bool isOnline = onlineUserIds.contains(user.id);

                      return ListTile(
                        leading: Stack(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: AppColors.primary.withOpacity(0.2),
                              child: Text(
                                user.username[0].toUpperCase(),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 13,
                                height: 13,
                                decoration: BoxDecoration(
                                  color: isOnline ? AppColors.onlineGreen : Colors.grey,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        title: Text(
                          user.username,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          isOnline ? 'Đang hoạt động' : user.email,
                          style: TextStyle(
                            fontSize: 13,
                            color: isOnline ? AppColors.onlineGreen : AppColors.textSecondary,
                          ),
                        ),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatScreen(receiverUser: user),
                            ),
                          );
                          _loadData();
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildGroupsTab() {
    return FutureBuilder<List<GroupModel>>(
      future: _groupsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppColors.primary));
        } else if (snapshot.hasError) {
          return Center(
            child: Text('Lỗi: ${snapshot.error}', style: const TextStyle(color: Colors.red)),
          );
        } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(
            child: Text(
              'Bạn chưa tham gia nhóm nào.\nHãy bấm nút "Tạo nhóm" ở góc dưới để bắt đầu!',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        final groups = snapshot.data!;

        return ListView.builder(
          itemCount: groups.length,
          itemBuilder: (context, index) {
            final group = groups[index];
            return ListTile(
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primary.withOpacity(0.15),
                child: const Icon(Icons.groups, color: AppColors.primary),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      group.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (group.isFavorite)
                    const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                ],
              ),
              subtitle: Text('${group.memberCount} thành viên'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => GroupChatScreen(group: group),
                  ),
                );
                _loadData();
              },
            );
          },
        );
      },
    );
  }
}