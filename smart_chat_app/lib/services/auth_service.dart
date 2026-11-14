// File này gọi các API Xác thực: Đăng nhập (login) và Đăng ký (register).

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';

class AuthService {
  // ==========================================
  // [Phần A] Gọi API Đăng nhập (Đã sửa dòng 9)
  // ==========================================
  Future<dynamic> login(String email, String password) async {
    final url = Uri.parse('${AppConfig.baseUrl}/auth/login');

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      );

      final responseData = jsonDecode(response.body);

      if (response.statusCode == 200) {
        return {'success': true, 'data': responseData};
      } else {
        return {'success': false, 'message': responseData['message']};
      }
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối đến máy chủ: $e'};
    }
  }

  // ==========================================
  // [Phần B] Gọi API Đăng ký tài khoản mới (Đã sửa dòng 35)
  // ==========================================
  Future<dynamic> register(
    String username,
    String email,
    String password,
  ) async {
    final url = Uri.parse('${AppConfig.baseUrl}/auth/register');

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'email': email,
          'password': password,
        }),
      );

      final responseData = jsonDecode(response.body);

      if (response.statusCode == 201) {
        return {'success': true, 'message': responseData['message']};
      } else {
        return {
          'success': false,
          'message': responseData['message'] ?? 'Đăng ký thất bại',
        };
      }
    } catch (e) {
      return {'success': false, 'message': 'Không thể kết nối đến máy chủ: $e'};
    }
  }
}