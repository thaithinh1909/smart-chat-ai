// File này là Widget thanh gợi ý câu trả lời nhanh nằm ngay phía trên ô nhập tin nhắn.
// Dùng chung cho cả ChatScreen (1-1) và GroupChatScreen (Nhóm) để tránh viết lặp code.
// Nếu xóa file này: Cả ChatScreen và GroupChatScreen sẽ báo lỗi thiếu Widget SmartReplyBar.

import 'package:flutter/material.dart';
import '../utils/constants.dart';

class SmartReplyBar extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final List<String> suggestions;
  final VoidCallback onRetry;            // Gọi lại AI khi người dùng bấm "Thử lại"
  final VoidCallback onClose;            // Ẩn thanh gợi ý khi bấm nút X
  final ValueChanged<String> onSelect;   // Điền câu gợi ý được chọn vào ô nhập chat

  const SmartReplyBar({
    super.key,
    required this.isLoading,
    required this.errorMessage,
    required this.suggestions,
    required this.onRetry,
    required this.onClose,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    // Nếu không đang tải, không có lỗi và chưa có gợi ý -> ẩn hoàn toàn, không chiếm diện tích màn hình
    if (!isLoading && errorMessage == null && suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(
          top: BorderSide(color: Color(0xFFE5E7EB)),
        ),
      ),
      child: _buildContent(),
    );
  }

  Widget _buildContent() {
    // Trạng thái 1: Đang chờ AI trả lời
    if (isLoading) {
      return const Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.primary,
            ),
          ),
          SizedBox(width: 10),
          Text(
            'AI đang gợi ý câu trả lời...',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      );
    }

    // Trạng thái 2: Có lỗi -> Hiện thông báo thân thiện + nút "Thử lại" + nút đóng
    if (errorMessage != null) {
      return Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.orange, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              errorMessage!,
              style: const TextStyle(fontSize: 13, color: Colors.redAccent),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: const Text('Thử lại'),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: AppColors.textSecondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Đóng',
            onPressed: onClose,
          ),
        ],
      );
    }

    // Trạng thái 3: Hiển thị 3 câu gợi ý để người dùng chạm chọn
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, size: 15, color: AppColors.primary),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Gợi ý AI (chạm để điền vào ô nhập):',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
            InkWell(
              onTap: onClose,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.close, size: 16, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Wrap tự động xuống dòng gọn gàng trên cả màn hình nhỏ (điện thoại) lẫn màn hình rộng (Chrome)
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: suggestions.map((text) {
            return ActionChip(
              label: Text(
                text,
                style: const TextStyle(fontSize: 13, color: AppColors.textMain),
              ),
              backgroundColor: Colors.white,
              side: BorderSide(color: AppColors.primary.withOpacity(0.35)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onPressed: () => onSelect(text),
            );
          }).toList(),
        ),
      ],
    );
  }
}