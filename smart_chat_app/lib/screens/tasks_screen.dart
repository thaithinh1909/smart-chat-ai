// File này là màn hình "Nhắc việc" hiển thị các việc cần làm / lịch hẹn đã lưu trong MySQL (bảng user_tasks).
// Dữ liệu đi: TasksScreen -> AiService (GET / PUT / DELETE /api/ai/tasks) -> MySQL user_tasks -> cập nhật giao diện.
// Nếu xóa file này: Nút mở "Nhắc việc" trên HomeScreen sẽ báo lỗi không tìm thấy TasksScreen.

import 'package:flutter/material.dart';
import '../models/task_model.dart';
import '../services/ai_service.dart';
import '../utils/constants.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final AiService _aiService = AiService();

  List<TaskModel> _tasks = [];
  bool _isLoading = true;
  String? _errorMessage;

  // Bộ lọc hiển thị: 'all' (Tất cả), 'pending' (Chưa xong), 'completed' (Đã xong)
  String _selectedFilter = 'all';

  // Lưu ID các task đang gửi yêu cầu cập nhật/xóa để chống bấm đúp liên tiếp
  final Set<int> _busyTaskIds = {};

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  // ==========================================
  // [Phần A] Tải danh sách nhắc việc từ MySQL
  // ==========================================
  Future<void> _loadTasks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetchedTasks = await _aiService.getUserTasks();
      if (!mounted) return;
      setState(() {
        _tasks = fetchedTasks;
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
  // [Phần B] Đánh dấu hoàn thành / chưa hoàn thành
  // ==========================================
  Future<void> _handleToggleTask(TaskModel task) async {
    if (_busyTaskIds.contains(task.id)) return;

    setState(() {
      _busyTaskIds.add(task.id);
    });

    try {
      final updatedTask = await _aiService.toggleTaskCompleted(task.id);
      if (!mounted) return;

      setState(() {
        final idx = _tasks.indexWhere((t) => t.id == task.id);
        if (idx != -1) {
          _tasks[idx] = updatedTask;
        }
        // Sắp xếp lại: việc chưa xong lên đầu, việc đã xong xuống dưới
        _tasks.sort((a, b) {
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          return b.id.compareTo(a.id);
        });
        _busyTaskIds.remove(task.id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTaskIds.remove(task.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  // ==========================================
  // [Phần C] Xác nhận và Xóa nhắc việc
  // ==========================================
  void _confirmDeleteTask(TaskModel task) {
    if (_busyTaskIds.contains(task.id)) return;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Xóa nhắc việc'),
          content: Text('Bạn có chắc chắn muốn xóa "${task.title}" không?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _handleDeleteTask(task);
              },
              child: const Text('Xóa', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleDeleteTask(TaskModel task) async {
    setState(() {
      _busyTaskIds.add(task.id);
    });

    try {
      await _aiService.deleteTask(task.id);
      if (!mounted) return;
      setState(() {
        _tasks.removeWhere((item) => item.id == task.id);
        _busyTaskIds.remove(task.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã xóa nhắc việc!'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyTaskIds.remove(task.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  // Lọc danh sách hiển thị theo nút ChoiceChip đang chọn
  List<TaskModel> get _filteredTasks {
    if (_selectedFilter == 'pending') {
      return _tasks.where((t) => !t.isCompleted).toList();
    }
    if (_selectedFilter == 'completed') {
      return _tasks.where((t) => t.isCompleted).toList();
    }
    return _tasks;
  }

  String _formatDate(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$day/$month/${dt.year} $hour:$minute';
  }

  // ==========================================
  // [Phần D] Giao diện chính của màn hình Nhắc việc
  // ==========================================
  @override
  Widget build(BuildContext context) {
    final int pendingCount = _tasks.where((t) => !t.isCompleted).length;
    final int completedCount = _tasks.where((t) => t.isCompleted).length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Nhắc việc', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textMain,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại danh sách',
            onPressed: _isLoading ? null : _loadTasks,
          ),
        ],
      ),
      body: Column(
        children: [
          // Thanh thống kê nhanh & Bộ lọc trạng thái
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Đang chờ: $pendingCount  •  Hoàn thành: $completedCount',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('Tất cả (${_tasks.length})'),
                      selected: _selectedFilter == 'all',
                      selectedColor: AppColors.primary.withOpacity(0.16),
                      onSelected: (_) => setState(() => _selectedFilter = 'all'),
                    ),
                    ChoiceChip(
                      label: Text('Chưa xong ($pendingCount)'),
                      selected: _selectedFilter == 'pending',
                      selectedColor: Colors.orange.withOpacity(0.18),
                      onSelected: (_) => setState(() => _selectedFilter = 'pending'),
                    ),
                    ChoiceChip(
                      label: Text('Đã xong ($completedCount)'),
                      selected: _selectedFilter == 'completed',
                      selectedColor: Colors.green.withOpacity(0.18),
                      onSelected: (_) => setState(() => _selectedFilter = 'completed'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 44, color: Colors.orange),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadTasks,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final displayTasks = _filteredTasks;

    if (displayTasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.event_available_rounded,
                size: 56,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 12),
              Text(
                _tasks.isEmpty
                    ? 'Chưa có nhắc việc nào.\nHãy mở phòng chat và dùng AI trích xuất việc cần làm từ tin nhắn nhé!'
                    : 'Không có nhắc việc nào ở mục lọc này.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadTasks,
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: displayTasks.length,
        itemBuilder: (context, index) {
          final task = displayTasks[index];
          final bool isBusy = _busyTaskIds.contains(task.id);

          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 0.6,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: task.isCompleted
                    ? Colors.green.withOpacity(0.25)
                    : const Color(0xFFE5E7EB),
              ),
            ),
            color: task.isCompleted ? const Color(0xFFF8FAFC) : Colors.white,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ô tick đánh dấu hoàn thành / chưa xong
                  Checkbox(
                    value: task.isCompleted,
                    activeColor: Colors.green,
                    onChanged: isBusy ? null : (_) => _handleToggleTask(task),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: task.isCompleted
                                  ? AppColors.textSecondary
                                  : AppColors.textMain,
                              decoration: task.isCompleted
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                          if (task.dueTimeText != null) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.deepPurple.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 14,
                                    color: Colors.deepPurple,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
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
                            ),
                          ],
                          if (task.note != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              task.note!,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            'Lưu lúc: ${_formatDate(task.createdAt)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Nút xóa nhắc việc
                  IconButton(
                    icon: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline, color: Colors.redAccent),
                    tooltip: 'Xóa nhắc việc',
                    onPressed: isBusy ? null : () => _confirmDeleteTask(task),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}