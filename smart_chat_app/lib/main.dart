// File này là điểm bắt đầu của toàn bộ ứng dụng Flutter.
// Nó cấu hình Theme (màu sắc tổng thể) và xác định màn hình nào hiện lên đầu tiên.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart'; // Import provider
import 'providers/auth_provider.dart';
import 'screens/login_screen.dart';
// THÊM DÒNG NÀY: Import file home
import 'screens/home_screen.dart';
void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

// StatelessWidget vì cái khung app này không thay đổi trạng thái
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // MaterialApp là widget gốc, cung cấp các tính năng điều hướng và giao diện
    return MaterialApp(
      title: 'Smart Chat AI',
      debugShowCheckedModeBanner: false, // Tắt chữ "DEBUG" màu đỏ ở góc phải màn hình
      
      // Cấu hình theme cơ bản
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0A7CFF)),
        useMaterial3: true,
      ),
      
      // routes: Định nghĩa danh sách các màn hình để chuyển trang (Navigation)
      // Dùng Map { "tên_đường_dẫn": (context) => Màn Hình }
      initialRoute: '/login', // Mở app lên là vào '/login' đầu tiên
      routes: {
        '/login': (context) => const LoginScreen(),
        // Sau này có màn Home, Register sẽ thêm vào đây:
        // '/register': (context) => const RegisterScreen(),
        '/home': (context) => const HomeScreen(),
      },
    );
  }
}