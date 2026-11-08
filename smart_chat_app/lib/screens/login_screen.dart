// File này dùng để hiển thị giao diện Đăng nhập.
// Hiện tại chỉ là UI tĩnh, chưa gọi API kiểm tra mật khẩu.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../utils/constants.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // --- CÁC BIẾN QUAN TRỌNG ---
  // TextEditingController dùng để lấy dữ liệu (chữ) mà người dùng gõ vào ô text
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  // --- HÀM XỬ LÝ ---
  void _handleLogin() async {
  String email = _emailController.text.trim();
  String password = _passwordController.text.trim();

  if (email.isEmpty || password.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Vui lòng nhập đầy đủ thông tin!')),
    );
    return;
  }

  final error = await context.read<AuthProvider>().login(email, password);

  if (!mounted) return;

  if (error == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đăng nhập thành công!')),
    );
    Navigator.pushReplacementNamed(context, '/home');
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(error), backgroundColor: Colors.red),
    );
  }
}

  // --- GIAO DIỆN (UI) ---
  @override
  Widget build(BuildContext context) {
    // Scaffold là khung sườn cơ bản của một màn hình Material Design
    return Scaffold(
      backgroundColor: AppColors.background, // Dùng màu đã định nghĩa
      
      // SafeArea giúp UI không bị đè vào tai thỏ (notch) hoặc thanh trạng thái
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0), // Cách đều các viền 24 pixel
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center, // Canh giữa theo chiều dọc
            crossAxisAlignment: CrossAxisAlignment.stretch, // Kéo dãn các widget con hết chiều ngang
            children: [
              // Tiêu đề App
              const Text(
                'SMART CHAT AI',
                textAlign: TextAlign.center, // Canh trái
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 40), // Khoảng trống
              
              // Ô nhập Email
              TextField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined),
                  border: OutlineInputBorder(), // Viền bao quanh ô nhập
                ),
              ),
              const SizedBox(height: 16),
              
              // Ô nhập Password
              TextField(
                controller: _passwordController,
                obscureText: true, // Che mật khẩu thành dấu sao ***
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu',
                  prefixIcon: Icon(Icons.lock_outline),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              
              // Nút Đăng nhập
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: context.watch<AuthProvider>().isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                  child: context.watch<AuthProvider>().isLoading
                      ? const CircularProgressIndicator(color: Colors.white) // Hiện xoay xoay khi đang load
                      : const Text(
                          'Đăng nhập',
                          style: TextStyle(fontSize: 16, color: Colors.white),
                        ),
                ),
              ),
              
              // Nút chuyển sang màn hình Đăng ký (Tạm thời chỉ in ra)
              TextButton(
                onPressed: () {
                  print("Chuyển sang trang Đăng ký");
                },
                child: const Text('Chưa có tài khoản? Đăng ký ngay'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}