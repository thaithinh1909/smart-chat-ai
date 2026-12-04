// File này định nghĩa các khuôn dữ liệu (Model) cho Tính năng 5: Trích xuất việc cần làm & Màn hình Nhắc việc.
// Dữ liệu đi: Backend JSON (/api/ai/extract-tasks và /api/ai/tasks) -> fromJson -> AiService -> TasksScreen / AiExtractTasksSheet.
// Nếu xóa file này: AiService và TasksScreen sẽ báo lỗi không tìm thấy kiểu dữ liệu TaskModel và TaskDraft.

// ==========================================
// [Phần A] Việc cần làm nháp do AI vừa trích xuất (chưa lưu vào MySQL)
// ==========================================
class TaskDraft {
  final String title;
  final String? dueTimeText;
  final String? note;

  TaskDraft({
    required this.title,
    this.dueTimeText,
    this.note,
  });

  factory TaskDraft.fromJson(dynamic json) {
    final rawDue = json['due_time_text'];
    final rawNote = json['note'];

    return TaskDraft(
      title: (json['title'] ?? '').toString().trim(),
      dueTimeText: rawDue != null && rawDue.toString().trim().isNotEmpty
          ? rawDue.toString().trim()
          : null,
      note: rawNote != null && rawNote.toString().trim().isNotEmpty
          ? rawNote.toString().trim()
          : null,
    );
  }

  // Chuyển sang JSON để gửi lên POST /api/ai/tasks khi người dùng bấm Xác nhận lưu
  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'due_time_text': dueTimeText,
      'note': note,
    };
  }
}

// ==========================================
// [Phần B] Kết quả trả về từ API POST /api/ai/extract-tasks
// ==========================================
class ExtractTasksResult {
  final String sourceType;
  final int? conversationId;
  final int? messageId;
  final List<TaskDraft> tasks;
  final String message;

  ExtractTasksResult({
    required this.sourceType,
    this.conversationId,
    this.messageId,
    required this.tasks,
    required this.message,
  });

  factory ExtractTasksResult.fromJson(dynamic json) {
    final List<dynamic> rawTasks = json['tasks'] is List ? json['tasks'] : [];
    final parsedTasks = rawTasks
        .map((item) => TaskDraft.fromJson(item))
        .where((task) => task.title.isNotEmpty)
        .toList();

    return ExtractTasksResult(
      sourceType: (json['sourceType'] ?? 'message').toString(),
      conversationId: json['conversationId'] != null
          ? int.tryParse(json['conversationId'].toString())
          : null,
      messageId: json['messageId'] != null
          ? int.tryParse(json['messageId'].toString())
          : null,
      tasks: parsedTasks,
      message: (json['message'] ?? '').toString(),
    );
  }
}

// ==========================================
// [Phần C] Nhắc việc đã lưu bền vững trong bảng user_tasks của MySQL
// ==========================================
class TaskModel {
  final int id;
  final int userId;
  final int? conversationId;
  final int? messageId;
  final String title;
  final String? dueTimeText;
  final String? note;
  final bool isCompleted;
  final DateTime createdAt;

  TaskModel({
    required this.id,
    required this.userId,
    this.conversationId,
    this.messageId,
    required this.title,
    this.dueTimeText,
    this.note,
    required this.isCompleted,
    required this.createdAt,
  });

  factory TaskModel.fromJson(dynamic json) {
    final rawDue = json['due_time_text'];
    final rawNote = json['note'];
    final rawCreatedAt = json['created_at']?.toString();

    return TaskModel(
      id: int.parse(json['id'].toString()),
      userId: int.tryParse((json['user_id'] ?? 0).toString()) ?? 0,
      conversationId: json['conversation_id'] != null
          ? int.tryParse(json['conversation_id'].toString())
          : null,
      messageId: json['message_id'] != null
          ? int.tryParse(json['message_id'].toString())
          : null,
      title: (json['title'] ?? '').toString(),
      dueTimeText: rawDue != null && rawDue.toString().trim().isNotEmpty
          ? rawDue.toString().trim()
          : null,
      note: rawNote != null && rawNote.toString().trim().isNotEmpty
          ? rawNote.toString().trim()
          : null,
      isCompleted: json['is_completed'] == 1 || json['is_completed'] == true,
      createdAt: rawCreatedAt != null
          ? (DateTime.tryParse(rawCreatedAt)?.toLocal() ?? DateTime.now())
          : DateTime.now(),
    );
  }
}