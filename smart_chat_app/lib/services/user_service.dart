// File này làm nhiệm vụ gọi các API liên quan đến User

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';

class UserService {
  // Hàm lấy danh sách người dùng
  Future<List<User>> getAllUsers() async {
    // 1. Mở ngăn kéo lấy Token
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    if (token == null) {
      throw Exception('Không tìm thấy Token, vui lòng đăng nhập lại!');
    }

    // 2. Gắn Token vào Header và gọi API
    final url = Uri.parse('${AppConfig.baseUrl}/users');
    final response = await http.get(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token', // Bắt buộc phải có khoảng trắng sau chữ Bearer
      },
    );

    // 3. Xử lý kết quả trả về
    if (response.statusCode == 200) {
      // Decode chuỗi JSON thành một List (Mảng)
      List<dynamic> body = jsonDecode(response.body);
      
      // Biến mảng JSON thành mảng các Object User
      List<User> users = body.map((dynamic item) => User.fromJson(item)).toList();
      return users;
    } else {
      throw Exception('Lỗi tải danh sách người dùng: ${response.statusCode}');
    }
  }
}