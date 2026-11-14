// File này gọi các API liên quan đến User: Danh sách, Tìm kiếm và Hồ sơ cá nhân.

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';

class UserService {
  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');
    if (token == null) {
      throw Exception('Không tìm thấy Token, vui lòng đăng nhập lại!');
    }
    return token;
  }

  // [Phần A] Lấy tất cả người dùng
  Future<List<User>> getAllUsers() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/users');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((dynamic item) => User.fromJson(item)).toList();
    } else {
      throw Exception('Lỗi tải danh sách người dùng (${response.statusCode})');
    }
  }

  // [Phần B] Tìm kiếm người dùng theo từ khóa
  Future<List<User>> searchUsers(String keyword) async {
    final token = await _getToken();
    final encodedKeyword = Uri.encodeQueryComponent(keyword);
    final url = Uri.parse('${AppConfig.baseUrl}/users/search?keyword=$encodedKeyword');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      List<dynamic> body = jsonDecode(response.body);
      return body.map((dynamic item) => User.fromJson(item)).toList();
    } else {
      throw Exception('Lỗi tìm kiếm người dùng (${response.statusCode})');
    }
  }

  // [Phần C] Lấy thông tin cá nhân của chính mình
  Future<User> getMyProfile() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/users/profile');

    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return User.fromJson(data);
    } else {
      throw Exception('Không thể tải thông tin cá nhân (${response.statusCode})');
    }
  }
}