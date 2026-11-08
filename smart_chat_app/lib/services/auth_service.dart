// File này CHỈ làm nhiệm vụ "nói chuyện" với Backend qua mạng internet.
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';

class AuthService {
  // Hàm gọi API Login
  Future<Map<String, dynamic>> login(String email, String password) async {
    // Tạo đường dẫn API hoàn chỉnh
    final url = Uri.parse('${AppConfig.baseUrl}/auth/login');

    try {
      // Gửi yêu cầu POST lên server
      // await: Đợi server trả lời xong mới chạy tiếp code bên dưới
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'}, // Báo cho server biết mình gửi file JSON
        body: jsonEncode({ // Đóng gói data thành JSON
          'email': email,
          'password': password,
        }),
      );

      // Giải mã JSON trả về từ server thành Map (từ điển) của Dart
      final responseData = jsonDecode(response.body);

      // response.statusCode == 200 nghĩa là thành công
      if (response.statusCode == 200) {
        return {'success': true, 'data': responseData};
      } else {
        // Trả về câu thông báo lỗi từ server (ví dụ: "Sai mật khẩu")
        return {'success': false, 'message': responseData['message']};
      }
    } catch (e) {
      // Bắt lỗi mất mạng, server sập...
      return {'success': false, 'message': 'Không thể kết nối đến máy chủ: $e'};
    }
  }
}