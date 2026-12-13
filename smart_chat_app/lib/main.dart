// File này là điểm bắt đầu của toàn bộ ứng dụng Flutter.
// Cấu hình Theme, Routes và bộ điều phối màn hình cuộc gọi đến / kết thúc cuộc gọi toàn cục.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'services/call_service.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'screens/home_screen.dart';
import 'screens/incoming_call_screen.dart';
import 'screens/call_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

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

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final CallService _callService = CallService();

  @override
  void initState() {
    super.initState();
    _setupGlobalCallHandlers();
  }

  void _setupGlobalCallHandlers() {
    // Mở màn hình cuộc gọi đến dù người dùng đang ở Home, Chat hay Nhắc việc
    _callService.onShowIncomingCall = () {
      navigatorKey.currentState?.pushNamed('/incoming_call');
    };

    // Tự đóng màn hình gọi khi đối phương từ chối / hủy / không bắt máy / mất mạng
    _callService.onCloseCallUi = (String? reason) {
      navigatorKey.currentState?.popUntil((route) {
        final name = route.settings.name;
        return name != '/incoming_call' && name != '/call';
      });

      if (reason != null && reason.isNotEmpty) {
        scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
        scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(reason),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'Smart Chat AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0A7CFF)),
        useMaterial3: true,
      ),
      initialRoute: '/login',
      routes: {
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/home': (context) => const HomeScreen(),
        '/incoming_call': (context) => const IncomingCallScreen(),
        '/call': (context) => const CallScreen(),
      },
    );
  }
}