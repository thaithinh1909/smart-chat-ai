// File này là hộp thoại BottomSheet cho Tính năng 5: AI trích xuất việc cần làm / lịch hẹn.
// Dùng chung cho cả ChatScreen (1-1), GroupChatScreen (Nhóm) và SmartBotScreen.
// Dữ liệu đi: Mở sheet -> AiService.extractTasks (lấy JSON nháp) -> Người dùng chọn/sửa & bấm Xác nhận -> AiService.createTasks (lưu MySQL user_tasks) -> Hiện thông báo + nút XEM sang TasksScreen.
// Nếu xóa file này: Cả 3 màn hình chat sẽ báo lỗi thiếu hàm openExtractTasksSheet.

import 'package:flutter/material.dart';
import '../models/task_model.dart';
import '../services/ai_service.dart';
import '../screens/tasks_screen.dart';
import '../utils/constants.dart';

// Hàm tiện ích dùng chung: Mở hộp thoại trích xuất và tự hiển thị SnackBar dẫn sang màn hình "Nhắc việc" sau khi lưu
Future<void> openExtractTasksSheet(
  BuildContext context, {
  int? conversationId,
  int? messageId,
  required String title,
}) async {
  final int? savedCount = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => AiExtractTasksSheet(
      conversationId: conversationId,
      messageId: messageId,
      title: title,
    ),
  );

  // Kiểm tra context.mounted để tránh lỗi nếu màn hình cha đã bị đóng trong lúc chờ
  if (savedCount != null && savedCount > 0 && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã lưu $savedCount nhắc việc vào danh sách!'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'XEM',
          textColor: Colors.white,
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TasksScreen()),
            );
          },
        ),
      ),
    );
  }
}

class AiExtractTasksSheet extends StatefulWidget {
  final int? conversationId;
  final int? messageId;
  final String title;

  const AiExtractTasksSheet({
    super.key,
    this.conversationId,
    this.messageId,
    required this.title,
  });

  @override
  State<AiExtractTasksSheet> createState() => _AiExtractTasksSheetState();
}

class _AiExtractTasksSheetState extends State<AiExtractTasksSheet> {
  final AiService _aiService = AiService();

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  String? _saveErrorMessage;

  // Danh sách bản nháp AI trích xuất được + tập hợp các chỉ số (index) được người dùng tick chọn lưu
  List<TaskDraft> _draftTasks = [];
  final Set<int> _selectedIndices = {};
  int? _resolvedConversationId;
  int? _resolvedMessageId;
  String _infoMessage = '';

  @override
  void initState() {
    super.initState();
    _extractTasks();
  }

  // ==========================================
  // [Phần A] Gọi Backend trích xuất JSON việc cần làm (CHƯA lưu vào MySQL)
  // ==========================================
  Future<void> _extractTasks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _saveErrorMessage = null;
      _draftTasks = [];
      _selectedIndices.clear();
    });

    try {
      final result = await _aiService.extractTasks(
        conversationId: widget.conversationId,
        messageId: widget.messageId,
      );

      if (!mounted) return;
      setState(() {
        _draftTasks = List<TaskDraft>.from(result.tasks);
        _resolvedConversationId = result.conversationId ?? widget.conversationId;
        _resolvedMessageId = result.messageId ?? widget.messageId;
        _infoMessage = result.message;

        // Mặc định tick chọn toàn bộ việc cần làm AI vừa tách ra
        for (int i = 0; i < _draftTasks.length; i++) {
          _selectedIndices.add(i);
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // ==========================================
  // [Phần B] Cho phép người dùng chỉnh sửa nhanh tiêu đề / thời gian / ghi chú trước khi lưu
  // ==========================================
  Future<void> _editDraftTask(int index) async {
    final current = _draftTasks[index];
    final titleController = TextEditingController(text: current.title);
    final dueController = TextEditingController(text: current.dueTimeText ?? '');
    final noteController = TextEditingController(text: current.note ?? '');

    final TaskDraft? updated = await showDialog<TaskDraft>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Chỉnh sửa trước khi lưu'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    labelText: 'Tiêu đề việc cần làm *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dueController,
                  decoration: const InputDecoration(
                    labelText: 'Thời gian / Lịch hẹn',
                    hintText: 'VD: 09:00 ngày mai',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú thêm',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                final newTitle = titleController.text.trim();
                if (newTitle.isEmpty) return;
                final newDue = dueController.text.trim();
                final newNote = noteController.text.trim();

                Navigator.pop(
                  dialogContext,
                  TaskDraft(
                    title: newTitle,
                    dueTimeText: newDue.isEmpty ? null : newDue,
                    note: newNote.isEmpty ? null : newNote,
                  ),
                );
              },
              child: const Text('Cập nhật'),
            ),
          ],
        );
      },
    );

    titleController.dispose();
    dueController.dispose();
    noteController.dispose();

    if (updated != null && mounted) {
      setState(() {
        _draftTasks[index] = updated;
        _selectedIndices.add(index);
      });
    }
  }

  // ==========================================
  // [Phần C] Xác nhận lưu các mục đã chọn vào bảng user_tasks của MySQL
  // ==========================================
  Future<void> _handleConfirmSave() async {
    if (_isSaving || _selectedIndices.isEmpty) return;

    final List<TaskDraft> tasksToSave = [];
    for (int i = 0; i < _draftTasks.length; i++) {
      if (_selectedIndices.contains(i)) {
        tasksToSave.add(_draftTasks[i]);
      }
    }

    if (tasksToSave.isEmpty) return;

    setState(() {
      _isSaving = true;
      _saveErrorMessage = null;
    });

    try {
      final savedTasks = await _aiService.createTasks(
        tasksToSave,
        conversationId: _resolvedConversationId,
        messageId: _resolvedMessageId,
      );

      if (!mounted) return;
      // Đóng hộp thoại và trả về số lượng nhắc việc vừa lưu thành công
      Navigator.pop(context, savedTasks.length);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveErrorMessage = e.toString();
      });
    }
  }

  // ==========================================
  // [Phần D] Giao diện hộp thoại
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final bool isSingleMessage = widget.messageId != null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Thanh kéo nhỏ phía trên BottomSheet
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Tiêu đề hộp thoại
              Row(
                children: [
                  const Icon(Icons.event_note_rounded, color: Colors.deepPurple),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trích xuất việc cần làm / Lịch hẹn',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain,
                          ),
                        ),
                        Text(
                          isSingleMessage
                              ? 'Nguồn: Tin nhắn đã chọn'
                              : 'Nguồn: 15 tin gần nhất — ${widget.title}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Đóng',
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(height: 18),

              // Khu vực nội dung chính (Loading / Error / Trống / Danh sách xem trước)
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    // 1. Trạng thái Loading
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.deepPurple),
            SizedBox(height: 14),
            Text(
              'AI đang đọc tin nhắn để tìm việc cần làm và lịch hẹn...',
              style: TextStyle(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // 2. Trạng thái Lỗi + nút Thử lại
    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 42, color: Colors.orange),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 14),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _extractTasks,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    // 3. Không phát hiện việc cần làm / lịch hẹn nào
    if (_draftTasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.event_busy_rounded, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                _infoMessage.isNotEmpty
                    ? _infoMessage
                    : 'Không phát hiện việc cần làm hoặc lịch hẹn nào.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đóng'),
              ),
            ],
          ),
        ),
      );
    }

    // 4. Hiển thị danh sách việc cần làm nháp để người dùng kiểm tra, sửa & xác nhận lưu
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Phát hiện ${_draftTasks.length} mục. Chọn mục bạn muốn lưu vào "Nhắc việc":',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.deepPurple,
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.builder(
            itemCount: _draftTasks.length,
            itemBuilder: (context, index) {
              final task = _draftTasks[index];
              final bool isSelected = _selectedIndices.contains(index);

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                elevation: 0.5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isSelected
                        ? Colors.deepPurple.withOpacity(0.45)
                        : const Color(0xFFE5E7EB),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: isSelected,
                        activeColor: Colors.deepPurple,
                        onChanged: _isSaving
                            ? null
                            : (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selectedIndices.add(index);
                                  } else {
                                    _selectedIndices.remove(index);
                                  }
                                });
                              },
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.title,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMain,
                                ),
                              ),
                              if (task.dueTimeText != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 14,
                                      color: Colors.deepPurple,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        task.dueTimeText!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.deepPurple,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (task.note != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  task.note!,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 19, color: AppColors.primary),
                        tooltip: 'Chỉnh sửa trước khi lưu',
                        onPressed: _isSaving ? null : () => _editDraftTask(index),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Thông báo lỗi nếu quá trình lưu vào MySQL thất bại
        if (_saveErrorMessage != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _saveErrorMessage!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
            ),
          ),
        ],

        // Nút xác nhận lưu các mục đã tick chọn vào MySQL
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed:
                (_isSaving || _selectedIndices.isEmpty) ? null : _handleConfirmSave,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _isSaving
                  ? 'Đang lưu vào Nhắc việc...'
                  : 'Xác nhận lưu (${_selectedIndices.length} mục)',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}