// File này quản lý trạng thái đăng nhập và lưu thông tin người dùng hiện tại vào máy.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  
  bool _isLoading = false;
  String? _token;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null;

  // Hàm xử lý khi người dùng bấm Login
  Future<String?> login(String email, String password) async {
    _isLoading = true;
    notifyListeners(); // Báo UI hiện vòng xoay loading

    final result = await _authService.login(email, password);

    _isLoading = false;

    if (result['success'] == true) {
      // 1. Lấy token và thông tin user từ dữ liệu Backend trả về
      _token = result['data']['token'];
      final userData = result['data']['user'];
      
      // 2. Lưu token và user_id vào bộ nhớ máy điện thoại
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('jwt_token', _token!);
      await prefs.setInt('user_id', userData['id']); // Lưu ID của chính mình để phân biệt tin nhắn
      await prefs.setString('username', userData['username']);
      
      notifyListeners(); // Báo UI giấu loading
      return null; // Không có lỗi
    } else {
      notifyListeners(); // Giấu loading
      return result['message']; // Trả về thông báo lỗi
    }
  }
}