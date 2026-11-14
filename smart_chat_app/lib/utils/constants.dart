import 'package:flutter/material.dart';

class AppColors {
  static const Color primary = Color(0xFF0A7CFF); 
  static const Color background = Color(0xFFF3F4F6);
  static const Color textMain = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color onlineGreen = Color(0xFF10B981); // Màu chấm xanh khi Online
}

class AppConfig {
  // ⚠️ QUAN TRỌNG VỀ ĐỊA CHỈ IP:
  // Nếu bạn chạy máy ảo Android (Emulator): Dùng 'http://10.0.2.2:5000/api'
  // Nếu bạn chạy trên trình duyệt Web hoặc Windows Desktop: Dùng 'http://localhost:5000/api'
  // Nếu cắm cáp điện thoại thật: Phải dùng IP mạng LAN của máy tính (vd: 'http://192.168.1.x:5000/api')
  
  static const String baseUrl = 'http://127.0.0.1:5000/api'; // Tạm để localhost, bạn chỉnh lại theo máy bạn nhé!
  // Địa chỉ dành cho kết nối Socket.IO (không có đuôi /api)
  static const String socketUrl = 'http://127.0.0.1:5000';
}