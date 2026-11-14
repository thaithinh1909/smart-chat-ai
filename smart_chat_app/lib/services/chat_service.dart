// File này chứa các hàm gọi REST API cho Chat 1-1, Group Chat, Upload Ảnh,
// Tìm kiếm tin nhắn, Xóa tin nhắn, Yêu thích và Thống kê.

import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/message_model.dart';
import '../models/group_model.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';

class ChatService {
  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');
    if (token == null) {
      throw Exception('Phiên đăng nhập hết hạn, vui lòng đăng nhập lại!');
    }
    return token;
  }

  // ==========================================
  // [Phần A] CÁC HÀM CHAT 1-1 & TIN NHẮN CHUNG
  // ==========================================
  Future<int> getOrCreateConversation(int receiverId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/conversation');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'receiverId': receiverId}),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return data['conversationId'];
    } else {
      throw Exception('Không thể mở phòng chat (${response.statusCode})');
    }
  }

  Future<List<Message>> getMessages(int conversationId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/$conversationId/messages');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((item) => Message.fromJson(item)).toList();
    } else {
      throw Exception('Không thể tải lịch sử tin nhắn (${response.statusCode})');
    }
  }

  Future<Message> sendMessage(
    int conversationId,
    String content, {
    String type = 'text',
  }) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/messages');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'conversationId': conversationId,
        'content': content,
        'type': type,
      }),
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return Message.fromJson(data);
    } else {
      throw Exception('Gửi tin nhắn thất bại (${response.statusCode})');
    }
  }

  // ==========================================
  // [Phần B] TÌM KIẾM TIN NHẮN, XÓA TIN NHẮN, YÊU THÍCH & THỐNG KÊ (PHASE 12)
  // ==========================================

  // 1. Tìm kiếm tin nhắn trong 1 phòng chat
  Future<List<Message>> searchMessages(int conversationId, String keyword) async {
    final token = await _getToken();
    final encodedKeyword = Uri.encodeQueryComponent(keyword);
    final url = Uri.parse(
      '${AppConfig.baseUrl}/chat/$conversationId/messages/search?keyword=$encodedKeyword',
    );

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((item) => Message.fromJson(item)).toList();
    } else {
      throw Exception('Lỗi tìm kiếm tin nhắn (${response.statusCode})');
    }
  }

  // 2. Xóa 1 tin nhắn của chính mình
  Future<void> deleteMessage(int messageId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/messages/$messageId');

    final response = await http.delete(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode != 200) {
      final data = jsonDecode(response.body);
      throw Exception(data['message'] ?? 'Không thể xóa tin nhắn');
    }
  }

  // 3. Bật / Tắt đánh dấu Yêu thích ⭐ cho một cuộc trò chuyện
  Future<bool> toggleFavorite(int conversationId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/favorites/toggle');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'conversationId': conversationId}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['isFavorite'] == true;
    } else {
      throw Exception('Không thể cập nhật trạng thái Yêu thích');
    }
  }

  // 4. Lấy danh sách ID các phòng chat được đánh dấu Yêu thích
  Future<List<int>> getFavorites() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/favorites');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((e) => int.parse(e.toString())).toList();
    } else {
      return [];
    }
  }

  // 5. Lấy số liệu Thống kê 📊
  Future<ChatStats> getStatistics() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/statistics');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return ChatStats.fromJson(data);
    } else {
      throw Exception('Không thể tải dữ liệu thống kê');
    }
  }

  // ==========================================
  // [Phần C] HÀM UPLOAD HÌNH ẢNH LÊN SERVER
  // ==========================================
  Future<String> uploadImage(Uint8List fileBytes, String fileName) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/upload');

    final request = http.MultipartRequest('POST', url);
    request.headers['Authorization'] = 'Bearer $token';

    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        fileBytes,
        filename: fileName,
      ),
    );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return data['imageUrl'];
    } else {
      throw Exception('Tải ảnh lên thất bại (${response.statusCode})');
    }
  }

  // ==========================================
  // [Phần D] CÁC HÀM QUẢN LÝ NHÓM (GROUP CHAT)
  // ==========================================
  Future<List<GroupModel>> getUserGroups() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((item) => GroupModel.fromJson(item)).toList();
    } else {
      throw Exception('Không thể tải danh sách nhóm (${response.statusCode})');
    }
  }

  Future<GroupModel> createGroup(String name, List<int> memberIds) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({
        'name': name,
        'memberIds': memberIds,
      }),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 201) {
      return GroupModel.fromJson(data['group']);
    } else {
      throw Exception(data['message'] ?? 'Không thể tạo nhóm');
    }
  }

  Future<String> renameGroup(int conversationId, String newName) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups/$conversationId/name');

    final response = await http.put(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'name': newName}),
    );

    final data = jsonDecode(response.body);
    if (response.statusCode == 200) {
      return data['name'];
    } else {
      throw Exception(data['message'] ?? 'Đổi tên nhóm thất bại');
    }
  }

  Future<List<User>> getGroupMembers(int conversationId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups/$conversationId/members');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((item) => User.fromJson(item)).toList();
    } else {
      throw Exception('Không thể tải thành viên nhóm');
    }
  }

  Future<void> addGroupMember(int conversationId, int userId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups/$conversationId/members');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'userId': userId}),
    );

    if (response.statusCode != 200) {
      final data = jsonDecode(response.body);
      throw Exception(data['message'] ?? 'Không thể thêm thành viên');
    }
  }

  Future<void> removeGroupMember(int conversationId, int userId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/chat/groups/$conversationId/members/$userId');

    final response = await http.delete(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode != 200) {
      final data = jsonDecode(response.body);
      throw Exception(data['message'] ?? 'Không thể xóa thành viên');
    }
  }
}