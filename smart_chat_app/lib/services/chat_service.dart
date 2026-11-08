// File này chứa các hàm gọi REST API liên quan đến phòng chat và tin nhắn.

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/message_model.dart';
import '../utils/constants.dart';

class ChatService {
  // Hàm phụ trợ: Lấy Token từ bộ nhớ máy để gắn vào Header
  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');
    if (token == null) {
      throw Exception('Phiên đăng nhập hết hạn, vui lòng đăng nhập lại!');
    }
    return token;
  }

  // ==========================================
  // [Phần A] Lấy hoặc tạo phòng chat 1-1 với người nhận (receiverId)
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
      return data['conversationId']; // Trả về ID của phòng chat
    } else {
      throw Exception('Không thể mở phòng chat (${response.statusCode})');
    }
  }

  // ==========================================
  // [Phần B] Lấy lịch sử tin nhắn của một phòng chat
  // ==========================================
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

  // ==========================================
  // [Phần C] Gửi tin nhắn mới lên Server
  // ==========================================
  Future<Message> sendMessage(int conversationId, String content) async {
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
      }),
    );

    if (response.statusCode == 201) {
      final data = jsonDecode(response.body);
      return Message.fromJson(data); // Trả về tin nhắn vừa lưu thành công
    } else {
      throw Exception('Gửi tin nhắn thất bại (${response.statusCode})');
    }
  }
}