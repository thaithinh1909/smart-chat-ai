// File này là SERVICE DÙNG CHUNG trên Flutter để gọi toàn bộ REST API AI của Backend (/api/ai/*).
// Dữ liệu đi: Các màn hình Chat / SmartBotScreen / TasksScreen -> AiService (kèm JWT Token) -> Backend Express -> MySQL / Gemini -> trả về Flutter.
// Nếu xóa file này: Giao diện Flutter sẽ không thể gọi được bất kỳ tính năng AI nào.

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/message_model.dart';
import '../models/task_model.dart';
import '../utils/constants.dart';

// Lớp lỗi riêng giúp hiển thị thông báo tiếng Việt gọn gàng trên giao diện
class AiException implements Exception {
  final String message;
  // Khi chat với Smart Bot: nếu tin nhắn user đã lưu MySQL nhưng Gemini gặp lỗi, giữ lại userMessage để hiện lên UI
  final Message? savedUserMessage;

  AiException(this.message, {this.savedUserMessage});

  @override
  String toString() => message;
}

// Khuôn đúc dữ liệu cho kết quả Tóm tắt cuộc trò chuyện (Tính năng 2)
class AiSummaryResult {
  final String mode;
  final bool fromCache;
  final int messageCount;
  final int lastReadMessageId;
  final String summary;

  AiSummaryResult({
    required this.mode,
    required this.fromCache,
    required this.messageCount,
    required this.lastReadMessageId,
    required this.summary,
  });

  factory AiSummaryResult.fromJson(dynamic json) {
    return AiSummaryResult(
      mode: (json['mode'] ?? 'recent').toString(),
      fromCache: json['fromCache'] == true,
      messageCount: int.tryParse((json['messageCount'] ?? 0).toString()) ?? 0,
      lastReadMessageId: int.tryParse((json['lastReadMessageId'] ?? 0).toString()) ?? 0,
      summary: (json['summary'] ?? '').toString(),
    );
  }
}

// Khuôn đúc dữ liệu cho kết quả Dịch tin nhắn (Tính năng 3)
class AiTranslationResult {
  final int messageId;
  final String targetLang;
  final String targetLangName;
  final bool fromCache;
  final String translatedText;

  AiTranslationResult({
    required this.messageId,
    required this.targetLang,
    required this.targetLangName,
    required this.fromCache,
    required this.translatedText,
  });

  factory AiTranslationResult.fromJson(dynamic json) {
    return AiTranslationResult(
      messageId: int.tryParse((json['messageId'] ?? 0).toString()) ?? 0,
      targetLang: (json['targetLang'] ?? '').toString(),
      targetLangName: (json['targetLangName'] ?? '').toString(),
      fromCache: json['fromCache'] == true,
      translatedText: (json['translatedText'] ?? '').toString(),
    );
  }
}

// Khuôn đúc dữ liệu khi mở/tạo phòng chat riêng với Smart Bot (Tính năng 4A)
class SmartBotConversationResult {
  final int conversationId;
  final bool isFavorite;
  final int botUserId;
  final String botUsername;

  SmartBotConversationResult({
    required this.conversationId,
    required this.isFavorite,
    required this.botUserId,
    required this.botUsername,
  });

  factory SmartBotConversationResult.fromJson(dynamic json) {
    final botUser = json['botUser'] is Map ? json['botUser'] : {};
    return SmartBotConversationResult(
      conversationId: int.parse(json['conversationId'].toString()),
      isFavorite: json['isFavorite'] == true,
      botUserId: int.tryParse((botUser['id'] ?? 0).toString()) ?? 0,
      botUsername: (botUser['username'] ?? 'Smart Bot AI').toString(),
    );
  }
}

// Khuôn đúc dữ liệu trả về sau mỗi lượt chat với Smart Bot (Tính năng 4B)
class SmartBotChatResult {
  final Message userMessage;
  final Message botMessage;

  SmartBotChatResult({
    required this.userMessage,
    required this.botMessage,
  });

  factory SmartBotChatResult.fromJson(dynamic json) {
    return SmartBotChatResult(
      userMessage: Message.fromJson(json['userMessage']),
      botMessage: Message.fromJson(json['botMessage']),
    );
  }
}

class AiService {
  // Timeout cho các API AI thông thường (22 giây)
  static const Duration _requestTimeout = Duration(seconds: 22);
  // Timeout cho Smart Bot dài hơn một chút (35 giây) để phòng trường hợp chuyển model dự phòng
  static const Duration _botChatTimeout = Duration(seconds: 35);

  Future<String> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      throw AiException('Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại!');
    }
    return token;
  }

  // ==========================================
  // [TÍNH NĂNG 1] Gọi POST /api/ai/smart-replies lấy 3 câu gợi ý trả lời nhanh
  // ==========================================
  Future<List<String>> getSmartReplies(int conversationId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/smart-replies');

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'conversationId': conversationId,
            }),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('AI đang bận, vui lòng thử lại sau.');
      }

      if (response.statusCode == 200 && data is Map && data['suggestions'] is List) {
        final List<dynamic> rawList = data['suggestions'];
        final suggestions = rawList
            .map((item) => item.toString().trim())
            .where((text) => text.isNotEmpty)
            .toList();

        if (suggestions.isEmpty) {
          throw AiException('AI chưa tạo được gợi ý phù hợp, vui lòng thử lại.');
        }

        return suggestions;
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'AI đang bận, vui lòng thử lại sau.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối tới AI quá chậm, vui lòng thử lại sau.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng và thử lại.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 2A] Gọi POST /api/ai/summarize để tóm tắt gần đây hoặc "Bỏ lỡ gì"
  // ==========================================
  Future<AiSummaryResult> summarizeConversation(
    int conversationId, {
    String mode = 'recent',
  }) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/summarize');

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'conversationId': conversationId,
              'mode': mode,
            }),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('AI đang bận, vui lòng thử lại sau.');
      }

      if (response.statusCode == 200 && data is Map && data['success'] == true) {
        return AiSummaryResult.fromJson(data);
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'AI đang bận, vui lòng thử lại sau.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối tới AI quá chậm, vui lòng thử lại sau.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng và thử lại.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 2B] Gọi POST /api/ai/mark-read lưu mốc tin nhắn cuối cùng đã xem
  // ==========================================
  Future<void> markConversationRead(int conversationId, {int? lastMessageId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token');
      if (token == null || token.isEmpty) return;

      final url = Uri.parse('${AppConfig.baseUrl}/ai/mark-read');
      final bodyData = <String, dynamic>{'conversationId': conversationId};
      if (lastMessageId != null) {
        bodyData['lastMessageId'] = lastMessageId;
      }

      await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(bodyData),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Không làm crash app nếu rớt mạng đúng lúc người dùng thoát màn hình chat
    }
  }

  // ==========================================
  // [TÍNH NĂNG 3] Gọi POST /api/ai/translate dịch 1 tin nhắn sang ngôn ngữ đích
  // ==========================================
  Future<AiTranslationResult> translateMessage(
    int messageId,
    String targetLang,
  ) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/translate');

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'messageId': messageId,
              'targetLang': targetLang,
            }),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('AI đang bận, vui lòng thử lại sau.');
      }

      if (response.statusCode == 200 && data is Map && data['success'] == true) {
        return AiTranslationResult.fromJson(data);
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'AI đang bận, vui lòng thử lại sau.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối tới AI quá chậm, vui lòng thử lại sau.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng và thử lại.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 4A] Gọi POST /api/ai/bot/conversation để mở phòng chat riêng với Smart Bot
  // ==========================================
  Future<SmartBotConversationResult> getOrCreateBotConversation() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/bot/conversation');

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({}),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Không thể mở phòng chat Smart Bot, vui lòng thử lại.');
      }

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          data is Map &&
          data['success'] == true) {
        return SmartBotConversationResult.fromJson(data);
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'Không thể mở phòng chat Smart Bot.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối máy chủ quá chậm, vui lòng thử lại.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 4B] Gọi POST /api/ai/bot/chat gửi tin nhắn tới Smart Bot
  // ==========================================
  Future<SmartBotChatResult> sendMessageToSmartBot(
    int conversationId,
    String content,
  ) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/bot/chat');

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'conversationId': conversationId,
              'content': content,
            }),
          )
          .timeout(_botChatTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Smart Bot đang bận, vui lòng thử lại sau.');
      }

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          data is Map &&
          data['success'] == true) {
        return SmartBotChatResult.fromJson(data);
      }

      Message? savedUserMsg;
      if (data is Map && data['userMessage'] != null) {
        try {
          savedUserMsg = Message.fromJson(data['userMessage']);
        } catch (_) {}
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(
        serverMessage ?? 'Smart Bot đang bận, vui lòng thử lại sau.',
        savedUserMessage: savedUserMsg,
      );
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Smart Bot phản hồi quá chậm, vui lòng thử lại sau.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng và thử lại.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 5A] Gọi POST /api/ai/extract-tasks trích xuất việc cần làm / lịch hẹn từ tin nhắn hoặc hội thoại
  // ==========================================
  Future<ExtractTasksResult> extractTasks({
    int? conversationId,
    int? messageId,
  }) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/extract-tasks');

    final bodyData = <String, dynamic>{};
    if (messageId != null) {
      bodyData['messageId'] = messageId;
    } else if (conversationId != null) {
      bodyData['conversationId'] = conversationId;
    }

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(bodyData),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('AI đang bận, vui lòng thử lại sau.');
      }

      if (response.statusCode == 200 && data is Map && data['success'] == true) {
        return ExtractTasksResult.fromJson(data);
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'AI đang bận, vui lòng thử lại sau.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối tới AI quá chậm, vui lòng thử lại sau.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ AI, vui lòng kiểm tra mạng và thử lại.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 5B] Gọi POST /api/ai/tasks lưu danh sách việc cần làm sau khi người dùng xác nhận
  // ==========================================
  Future<List<TaskModel>> createTasks(
    List<TaskDraft> tasks, {
    int? conversationId,
    int? messageId,
  }) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/tasks');

    final bodyData = <String, dynamic>{
      'tasks': tasks.map((item) => item.toJson()).toList(),
    };
    if (conversationId != null) {
      bodyData['conversationId'] = conversationId;
    }
    if (messageId != null) {
      bodyData['messageId'] = messageId;
    }

    try {
      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(bodyData),
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Không thể lưu nhắc việc, vui lòng thử lại.');
      }

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          data is Map &&
          data['success'] == true &&
          data['tasks'] is List) {
        final List<dynamic> rawList = data['tasks'];
        return rawList.map((item) => TaskModel.fromJson(item)).toList();
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'Không thể lưu nhắc việc, vui lòng thử lại.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối máy chủ quá chậm, vui lòng thử lại.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ, vui lòng kiểm tra mạng.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 5C] Gọi GET /api/ai/tasks lấy danh sách nhắc việc của chính user
  // ==========================================
  Future<List<TaskModel>> getUserTasks() async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/tasks');

    try {
      final response = await http
          .get(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Không thể tải danh sách nhắc việc.');
      }

      if (response.statusCode == 200 && data is Map && data['tasks'] is List) {
        final List<dynamic> rawList = data['tasks'];
        return rawList.map((item) => TaskModel.fromJson(item)).toList();
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'Không thể tải danh sách nhắc việc.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối máy chủ quá chậm, vui lòng thử lại.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ, vui lòng kiểm tra mạng.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 5D] Gọi PUT /api/ai/tasks/:taskId/toggle đánh dấu hoàn thành / chưa xong
  // ==========================================
  Future<TaskModel> toggleTaskCompleted(int taskId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/tasks/$taskId/toggle');

    try {
      final response = await http
          .put(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Không thể cập nhật trạng thái nhắc việc.');
      }

      if (response.statusCode == 200 && data is Map && data['task'] != null) {
        return TaskModel.fromJson(data['task']);
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'Không thể cập nhật trạng thái nhắc việc.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối máy chủ quá chậm, vui lòng thử lại.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ, vui lòng kiểm tra mạng.');
    }
  }

  // ==========================================
  // [TÍNH NĂNG 5E] Gọi DELETE /api/ai/tasks/:taskId xóa 1 nhắc việc
  // ==========================================
  Future<void> deleteTask(int taskId) async {
    final token = await _getToken();
    final url = Uri.parse('${AppConfig.baseUrl}/ai/tasks/$taskId');

    try {
      final response = await http
          .delete(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(_requestTimeout);

      dynamic data;
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        throw AiException('Không thể xóa nhắc việc.');
      }

      if (response.statusCode == 200 && data is Map && data['success'] == true) {
        return;
      }

      final serverMessage =
          (data is Map && data['message'] != null) ? data['message'].toString() : null;
      throw AiException(serverMessage ?? 'Không thể xóa nhắc việc.');
    } on AiException {
      rethrow;
    } on TimeoutException {
      throw AiException('Kết nối máy chủ quá chậm, vui lòng thử lại.');
    } catch (_) {
      throw AiException('Không thể kết nối máy chủ, vui lòng kiểm tra mạng.');
    }
  }
}