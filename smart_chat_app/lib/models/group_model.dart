// File này định nghĩa cấu trúc của Nhóm chat (GroupModel) và Số liệu Thống kê (ChatStats).

class GroupModel {
  final int id;
  final String name;
  final int memberCount;
  final bool isFavorite; // Đánh dấu nhóm được yêu thích ⭐

  GroupModel({
    required this.id,
    required this.name,
    required this.memberCount,
    this.isFavorite = false,
  });

  factory GroupModel.fromJson(dynamic json) {
    return GroupModel(
      id: int.parse(json['id'].toString()),
      name: json['name'] ?? 'Nhóm không tên',
      memberCount: json['member_count'] != null
          ? int.parse(json['member_count'].toString())
          : 0,
      isFavorite: json['is_favorite'] == 1 || json['is_favorite'] == true,
    );
  }
}

// Khuôn đúc dữ liệu cho bảng Thống kê (📊 Statistics)
class ChatStats {
  final int mySentMessages;
  final int totalMessages;
  final int privateConversations;
  final int groupConversations;
  final int totalConversations;
  final int sharedImages;
  final int favoriteConversations;

  ChatStats({
    required this.mySentMessages,
    required this.totalMessages,
    required this.privateConversations,
    required this.groupConversations,
    required this.totalConversations,
    required this.sharedImages,
    required this.favoriteConversations,
  });

  factory ChatStats.fromJson(dynamic json) {
    return ChatStats(
      mySentMessages: int.parse((json['my_sent_messages'] ?? 0).toString()),
      totalMessages: int.parse((json['total_messages'] ?? 0).toString()),
      privateConversations: int.parse((json['private_conversations'] ?? 0).toString()),
      groupConversations: int.parse((json['group_conversations'] ?? 0).toString()),
      totalConversations: int.parse((json['total_conversations'] ?? 0).toString()),
      sharedImages: int.parse((json['shared_images'] ?? 0).toString()),
      favoriteConversations: int.parse((json['favorite_conversations'] ?? 0).toString()),
    );
  }
}