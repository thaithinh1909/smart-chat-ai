// File này định nghĩa cấu trúc của một Tin nhắn (Message) dùng cho cả Chat 1-1 và Group Chat.

class Message {
  final int id;
  final int? conversationId;
  final int senderId;
  final String? senderName; // Tên người gửi (Dùng để hiển thị trong Group Chat)
  final String content;
  final String type;
  final DateTime createdAt;

  Message({
    required this.id,
    this.conversationId,
    required this.senderId,
    this.senderName,
    required this.content,
    required this.type,
    required this.createdAt,
  });

  // Chuyển đổi dữ liệu JSON từ Backend sang Object của Dart
  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'],
      conversationId: json['conversation_id'],
      senderId: json['sender_id'],
      senderName: json['sender_name'], // Lấy tên người gửi từ Backend
      content: json['content'] ?? '',
      type: json['type'] ?? 'text',
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString()).toLocal()
          : DateTime.now(),
    );
  }
}