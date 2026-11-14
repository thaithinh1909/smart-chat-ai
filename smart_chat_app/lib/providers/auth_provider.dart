// File này quản lý trạng thái Đăng nhập và Đăng ký của ứng dụng.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';

class AuthProvider with ChangeNotifier {
  final AuthService _authService = AuthService();
  
  bool _isLoading = false;
  String? _token;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _token != null;

  // Hàm xử lý Đăng nhập
  Future<String?> login(String email, String password) async {
    _isLoading = true;
    notifyListeners();

    final result = await _authService.login(email, password);

    _isLoading = false;

    if (result['success'] == true) {
      _token = result['data']['token'];
      final userData = result['data']['user'];
      
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('jwt_token', _token!);
      await prefs.setInt('user_id', userData['id']);
      await prefs.setString('username', userData['username']);
      
      notifyListeners();
      return null;
    } else {
      notifyListeners();
      return result['message'];
    }
  }

  // Hàm xử lý Đăng ký tài khoản mới
  Future<String?> register(String username, String email, String password) async {
    _isLoading = true;
    notifyListeners();

    final result = await _authService.register(username, email, password);

    _isLoading = false;
    notifyListeners();

    if (result['success'] == true) {
      return null; // Thành công (không có lỗi)
    } else {
      return result['message']; // Trả về thông báo lỗi
    }
  }
}