// File này định nghĩa cấu trúc của một Tin nhắn (Message) trong ứng dụng.

class Message {
  final int id;
  final int? conversationId; // Có thể null khi gọi API lấy danh sách theo phòng
  final int senderId;
  final String content;
  final String type;
  final DateTime createdAt;

  Message({
    required this.id,
    this.conversationId,
    required this.senderId,
    required this.content,
    required this.type,
    required this.createdAt,
  });

  // Chuyển đổi dữ liệu JSON từ Backend (snake_case) sang Object của Dart (camelCase)
  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'],
      conversationId: json['conversation_id'],
      senderId: json['sender_id'],
      content: json['content'] ?? '',
      type: json['type'] ?? 'text',
      // Chuyển chuỗi thời gian từ MySQL sang giờ địa phương (Việt Nam)
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString()).toLocal()
          : DateTime.now(),
    );
  }
}