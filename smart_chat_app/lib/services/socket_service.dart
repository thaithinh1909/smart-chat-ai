// File này quản lý kết nối Socket.IO: danh sách Online, Thông báo, Tin nhắn Realtime,
// sự kiện Xóa tin nhắn, Smart Bot đang gõ (bot_typing) và WebRTC Call Signaling.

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

  int? get currentUserId => _currentUserId;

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

  // ==========================================
  // [MỚI] WebRTC Call Signaling (Gọi thoại & Video 1-1)
  // ==========================================

  void emitCallUser({
    required int callerId,
    required String callerName,
    required int calleeId,
    int? conversationId,
    String callType = 'audio',
  }) {
    _socket?.emit('call_user', {
      'callerId': callerId,
      'callerName': callerName,
      'calleeId': calleeId,
      'conversationId': conversationId,
      'callType': callType,
    });
  }

  void emitAcceptCall({required String callId, required int calleeId}) {
    _socket?.emit('accept_call', {
      'callId': callId,
      'calleeId': calleeId,
    });
  }

  void emitRejectCall({required String callId, required int calleeId, String? reason}) {
    _socket?.emit('reject_call', {
      'callId': callId,
      'calleeId': calleeId,
      if (reason != null) 'reason': reason,
    });
  }

  void emitCancelCall({required String callId, required int callerId, String? reason}) {
    _socket?.emit('cancel_call', {
      'callId': callId,
      'callerId': callerId,
      if (reason != null) 'reason': reason,
    });
  }

  void emitEndCall({required String callId, required int userId, String? reason}) {
    _socket?.emit('end_call', {
      'callId': callId,
      'userId': userId,
      if (reason != null) 'reason': reason,
    });
  }

  void emitWebRtcOffer({
    required String callId,
    required int fromUserId,
    required int targetUserId,
    required Map<String, dynamic> sdp,
  }) {
    _socket?.emit('webrtc_offer', {
      'callId': callId,
      'fromUserId': fromUserId,
      'targetUserId': targetUserId,
      'sdp': sdp,
    });
  }

  void emitWebRtcAnswer({
    required String callId,
    required int fromUserId,
    required int targetUserId,
    required Map<String, dynamic> sdp,
  }) {
    _socket?.emit('webrtc_answer', {
      'callId': callId,
      'fromUserId': fromUserId,
      'targetUserId': targetUserId,
      'sdp': sdp,
    });
  }

  void emitWebRtcIceCandidate({
    required String callId,
    required int fromUserId,
    required int targetUserId,
    required Map<String, dynamic> candidate,
  }) {
    _socket?.emit('webrtc_ice_candidate', {
      'callId': callId,
      'fromUserId': fromUserId,
      'targetUserId': targetUserId,
      'candidate': candidate,
    });
  }

  void onIncomingCall(Function(Map<String, dynamic>) callback) {
    _socket?.off('incoming_call');
    _socket?.on('incoming_call', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallRinging(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_ringing');
    _socket?.on('call_ringing', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallAccepted(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_accepted');
    _socket?.on('call_accepted', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallRejected(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_rejected');
    _socket?.on('call_rejected', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallCancelled(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_cancelled');
    _socket?.on('call_cancelled', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallEnded(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_ended');
    _socket?.on('call_ended', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallBusy(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_busy');
    _socket?.on('call_busy', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallUnavailable(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_unavailable');
    _socket?.on('call_unavailable', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onCallNoAnswer(Function(Map<String, dynamic>) callback) {
    _socket?.off('call_no_answer');
    _socket?.on('call_no_answer', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onWebRtcOffer(Function(Map<String, dynamic>) callback) {
    _socket?.off('webrtc_offer');
    _socket?.on('webrtc_offer', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onWebRtcAnswer(Function(Map<String, dynamic>) callback) {
    _socket?.off('webrtc_answer');
    _socket?.on('webrtc_answer', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
  }

  void onWebRtcIceCandidate(Function(Map<String, dynamic>) callback) {
    _socket?.off('webrtc_ice_candidate');
    _socket?.on('webrtc_ice_candidate', (data) {
      if (data != null) callback(Map<String, dynamic>.from(data));
    });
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