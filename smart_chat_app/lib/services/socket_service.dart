// File này quản lý kết nối Socket.IO: danh sách Online, Thông báo, Tin nhắn Realtime,
// sự kiện Xóa tin nhắn và sự kiện Smart Bot đang gõ (bot_typing).
// Dữ liệu đi: Backend Socket.IO -> SocketService -> các màn hình (HomeScreen, ChatScreen, GroupChatScreen, SmartBotScreen).

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import '../utils/constants.dart';

class ChatNotification {
  final int id;
  final int conversationId;
  final String conversationType;
  final String? groupName;
  final int senderId;
  final String senderName;
  final String content;

  ChatNotification({
    required this.id,
    required this.conversationId,
    required this.conversationType,
    this.groupName,
    required this.senderId,
    required this.senderName,
    required this.content,
  });

  factory ChatNotification.fromJson(dynamic json) {
    return ChatNotification(
      id: int.parse(json['id'].toString()),
      conversationId: int.parse(json['conversation_id'].toString()),
      conversationType: json['conversation_type'] ?? 'private',
      groupName: json['group_name'],
      senderId: int.parse(json['sender_id'].toString()),
      senderName: json['sender_name'] ?? 'Người dùng',
      content: json['content'] ?? '',
    );
  }
}

class SocketService {
  static final SocketService _instance = SocketService._internal();
  factory SocketService() => _instance;
  SocketService._internal();

  IO.Socket? _socket;
  int? _currentUserId;
  int? _currentConversationId;

  final ValueNotifier<List<int>> onlineUsers = ValueNotifier<List<int>>([]);
  final ValueNotifier<List<ChatNotification>> notifications =
      ValueNotifier<List<ChatNotification>>([]);
  final ValueNotifier<ChatNotification?> latestNotification =
      ValueNotifier<ChatNotification?>(null);

  bool isUserOnline(int userId) {
    return onlineUsers.value.contains(userId);
  }

  Future<void> connect() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUserId = prefs.getInt('user_id');

    if (_currentUserId == null) return;

    if (_socket != null && _socket!.connected) {
      _socket!.emit('user_online', _currentUserId);
      return;
    }

    _socket = IO.io(
      AppConfig.socketUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionAttempts(999)
          .setReconnectionDelay(2000)
          .build(),
    );

    _socket!.onConnect((_) {
      debugPrint('⚡ Đã kết nối Socket.IO với Server!');
      if (_currentUserId != null) {
        _socket!.emit('user_online', _currentUserId);
      }
      if (_currentConversationId != null) {
        _socket!.emit('join_conversation', _currentConversationId);
      }
    });

    _socket!.on('online_users', (data) {
      if (data is List) {
        onlineUsers.value = data.map((e) => int.parse(e.toString())).toList();
      }
    });

    _socket!.off('new_notification');
    _socket!.on('new_notification', (data) {
      if (data != null) {
        final notif = ChatNotification.fromJson(data);
        if (_currentConversationId == notif.conversationId) return;

        final updatedList = List<ChatNotification>.from(notifications.value);
        updatedList.insert(0, notif);
        notifications.value = updatedList;

        latestNotification.value = notif;
      }
    });

    _socket!.onDisconnect((_) {
      debugPrint('🔌 Đã ngắt kết nối Socket.IO');
    });
  }

  void joinConversation(int conversationId) {
    _currentConversationId = conversationId;
    removeNotificationsByConversation(conversationId);
    _socket?.emit('join_conversation', conversationId);
  }

  void leaveConversation(int conversationId) {
    if (_currentConversationId == conversationId) {
      _currentConversationId = null;
    }
    _socket?.emit('leave_conversation', conversationId);
  }

  void onReceiveMessage(Function(Map<String, dynamic>) callback) {
    _socket?.off('receive_message');
    _socket?.on('receive_message', (data) {
      if (data != null) {
        callback(Map<String, dynamic>.from(data));
      }
    });
  }

  void offReceiveMessage() {
    _socket?.off('receive_message');
  }

  void onMessageDeleted(Function(int messageId) callback) {
    _socket?.off('message_deleted');
    _socket?.on('message_deleted', (data) {
      if (data != null && data['messageId'] != null) {
        callback(int.parse(data['messageId'].toString()));
      }
    });
  }

  void offMessageDeleted() {
    _socket?.off('message_deleted');
  }

  // ==========================================
  // [TÍNH NĂNG 4] Lắng nghe trạng thái "Smart Bot đang gõ..." qua Socket.IO
  // ==========================================
  // Nếu xóa hàm này: Màn hình SmartBotScreen sẽ không nhận được tín hiệu 'bot_typing' từ Backend
  void onBotTyping(Function(int conversationId, bool isTyping) callback) {
    _socket?.off('bot_typing');
    _socket?.on('bot_typing', (data) {
      if (data != null && data['conversationId'] != null) {
        final convId = int.tryParse(data['conversationId'].toString());
        final isTyping = data['isTyping'] == true;
        if (convId != null) {
          callback(convId, isTyping);
        }
      }
    });
  }

  void offBotTyping() {
    _socket?.off('bot_typing');
  }

  void removeNotificationsByConversation(int conversationId) {
    notifications.value = notifications.value
        .where((n) => n.conversationId != conversationId)
        .toList();
  }

  void clearAllNotifications() {
    notifications.value = [];
  }

  void disconnect() {
    _currentConversationId = null;
    _currentUserId = null;
    onlineUsers.value = [];
    notifications.value = [];
    latestNotification.value = null;
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}