// File này là hộp thoại BottomSheet hiển thị tính năng Tóm tắt cuộc trò chuyện / "Bỏ lỡ gì".
// Dùng chung cho cả ChatScreen (1-1) và GroupChatScreen (Nhóm).
// Dữ liệu đi: Người dùng bấm icon Tóm tắt -> mở AiSummarySheet -> gọi AiService.summarizeConversation -> hiển thị kết quả & trạng thái Cache.
// Nếu xóa file này: Cả ChatScreen và GroupChatScreen sẽ báo lỗi thiếu Widget AiSummarySheet.

import 'package:flutter/material.dart';
import '../services/ai_service.dart';
import '../utils/constants.dart';

class AiSummarySheet extends StatefulWidget {
  final int conversationId;
  final String title;

  const AiSummarySheet({
    super.key,
    required this.conversationId,
    required this.title,
  });

  @override
  State<AiSummarySheet> createState() => _AiSummarySheetState();
}

class _AiSummarySheetState extends State<AiSummarySheet> {
  final AiService _aiService = AiService();

  // Mặc định mở tab 'recent' (Tóm tắt gần đây), người dùng bấm 1 chạm để chuyển sang 'missed' (Bỏ lỡ gì)
  String _selectedMode = 'recent';
  bool _isLoading = true;
  bool _isMarkingRead = false;
  String? _errorMessage;
  AiSummaryResult? _result;

  // Biến đếm số thứ tự request để bỏ qua kết quả cũ nếu người dùng bấm chuyển chế độ liên tục
  int _activeRequestId = 0;

  @override
  void initState() {
    super.initState();
    _fetchSummary(_selectedMode);
  }

  // Gọi Backend lấy bản tóm tắt theo mode ('recent' hoặc 'missed')
  Future<void> _fetchSummary(String mode) async {
    final int currentReqId = ++_activeRequestId;

    setState(() {
      _selectedMode = mode;
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final summaryResult = await _aiService.summarizeConversation(
        widget.conversationId,
        mode: mode,
      );

      // Nếu hộp thoại đã đóng hoặc người dùng đã bấm sang chế độ khác -> bỏ qua kết quả cũ này
      if (!mounted || currentReqId != _activeRequestId) return;

      setState(() {
        _result = summaryResult;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || currentReqId != _activeRequestId) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // Đánh dấu đã đọc hết tin nhắn hiện tại để lần sau chỉ tóm tắt tin mới phát sinh thêm
  Future<void> _handleMarkReadNow() async {
    if (_isMarkingRead) return;
    setState(() {
      _isMarkingRead = true;
    });

    await _aiService.markConversationRead(widget.conversationId);

    if (!mounted) return;
    setState(() {
      _isMarkingRead = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã đánh dấu đọc đến tin nhắn mới nhất!'),
        duration: Duration(seconds: 2),
      ),
    );

    // Tải lại chế độ "Bỏ lỡ gì" để thấy ngay trạng thái đã xem hết tin
    if (_selectedMode == 'missed') {
      _fetchSummary('missed');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.62,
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
                  const Icon(Icons.summarize_rounded, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tóm tắt AI — ${widget.title}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Hai nút chọn chế độ: Gần đây vs Bỏ lỡ gì
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.history, size: 16),
                    label: const Text('Gần đây (30 tin)'),
                    selected: _selectedMode == 'recent',
                    selectedColor: AppColors.primary.withOpacity(0.18),
                    onSelected: (_) {
                      if (_selectedMode != 'recent' || _errorMessage != null) {
                        _fetchSummary('recent');
                      }
                    },
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.mark_chat_unread_outlined, size: 16),
                    label: const Text('Bỏ lỡ gì (Chưa đọc)'),
                    selected: _selectedMode == 'missed',
                    selectedColor: Colors.deepPurple.withOpacity(0.16),
                    onSelected: (_) {
                      if (_selectedMode != 'missed' || _errorMessage != null) {
                        _fetchSummary('missed');
                      }
                    },
                  ),
                ],
              ),
              const Divider(height: 20),

              // Khu vực nội dung chính (Loading / Error / Kết quả tóm tắt)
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
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: AppColors.primary),
            const SizedBox(height: 14),
            Text(
              _selectedMode == 'missed'
                  ? 'AI đang kiểm tra các tin nhắn bạn bỏ lỡ...'
                  : 'AI đang đọc và tóm tắt cuộc trò chuyện...',
              style: const TextStyle(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    // 2. Trạng thái Lỗi + Nút Thử lại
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
              onPressed: () => _fetchSummary(_selectedMode),
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    // 3. Trạng thái Thành công
    final summaryData = _result;
    if (summaryData == null) {
      return const Center(child: Text('Không có dữ liệu tóm tắt.'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hàng thông tin phụ: Số tin nhắn + Nhãn Cache hay AI mới tạo
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Phân tích ${summaryData.messageCount} tin nhắn',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
            if (summaryData.messageCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: summaryData.fromCache
                      ? Colors.green.withOpacity(0.12)
                      : Colors.deepPurple.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  summaryData.fromCache
                      ? '⚡ Lấy từ Cache (không gọi lại AI)'
                      : '✨ Vừa tạo bởi AI',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: summaryData.fromCache ? Colors.green.shade700 : Colors.deepPurple,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Khung chứa nội dung bản tóm tắt (cuộn được và cho phép bôi đen copy)
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                summaryData.summary,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  color: AppColors.textMain,
                ),
              ),
            ),
          ),
        ),

        // Nút tiện ích: Đánh dấu đã đọc ngay sau khi xem tóm tắt "Bỏ lỡ gì"
        if (_selectedMode == 'missed' && summaryData.messageCount > 0) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isMarkingRead ? null : _handleMarkReadNow,
              icon: _isMarkingRead
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.done_all_rounded),
              label: const Text('Đánh dấu đã đọc đến hiện tại'),
            ),
          ),
        ],
      ],
    );
  }
}