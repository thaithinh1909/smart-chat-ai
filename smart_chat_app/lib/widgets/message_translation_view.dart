// File này cung cấp 2 thành phần tái sử dụng cho Tính năng 3 (Dịch tin nhắn):
// 1. Hàm showTranslateLanguagePicker: Mở hộp thoại chọn ngôn ngữ đích (Việt, Anh, Nhật, Hàn).
// 2. Widget MessageTranslationBox: Hiển thị trạng thái Đang dịch / Lỗi + Thử lại / Bản dịch ngay dưới tin nhắn gốc.
// Nếu xóa file này: Cả ChatScreen và GroupChatScreen sẽ báo lỗi thiếu hộp thoại chọn ngôn ngữ và khung hiển thị bản dịch.

import 'package:flutter/material.dart';
import '../services/ai_service.dart';
import '../utils/constants.dart';

// Danh sách các ngôn ngữ đích hỗ trợ khớp 100% với SUPPORTED_TRANSLATE_LANGS ở Backend
class TranslateLanguageOption {
  final String code;
  final String label;
  final String badge;

  const TranslateLanguageOption({
    required this.code,
    required this.label,
    required this.badge,
  });
}

const List<TranslateLanguageOption> kTranslateLanguages = [
  TranslateLanguageOption(code: 'vi', label: 'Tiếng Việt', badge: 'VI'),
  TranslateLanguageOption(code: 'en', label: 'Tiếng Anh', badge: 'EN'),
  TranslateLanguageOption(code: 'ja', label: 'Tiếng Nhật', badge: 'JA'),
  TranslateLanguageOption(code: 'ko', label: 'Tiếng Hàn', badge: 'KO'),
];

// Hàm phụ trợ: Mở BottomSheet để người dùng chọn ngôn ngữ muốn dịch sang
void showTranslateLanguagePicker(
  BuildContext context, {
  required ValueChanged<TranslateLanguageOption> onSelect,
}) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.translate_rounded, color: AppColors.primary),
                  SizedBox(width: 8),
                  Text(
                    'Chọn ngôn ngữ muốn dịch sang',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const Divider(height: 20),
              ...kTranslateLanguages.map((lang) {
                return ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: AppColors.primary.withOpacity(0.12),
                    child: Text(
                      lang.badge,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  title: Text(
                    lang.label,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onSelect(lang);
                  },
                );
              }),
            ],
          ),
        ),
      );
    },
  );
}

// Widget hiển thị khung bản dịch nằm ngay bên dưới nội dung tin nhắn gốc trong bong bóng chat
class MessageTranslationBox extends StatelessWidget {
  final bool isMe;
  final bool isLoading;
  final String? errorMessage;
  final AiTranslationResult? translation;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  const MessageTranslationBox({
    super.key,
    required this.isMe,
    required this.isLoading,
    required this.errorMessage,
    required this.translation,
    required this.onRetry,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    // Nếu tin nhắn này chưa được yêu cầu dịch -> không vẽ gì cả
    if (!isLoading && errorMessage == null && translation == null) {
      return const SizedBox.shrink();
    }

    // Tự điều chỉnh màu chữ & nền khung dịch cho hài hòa với bong bóng xanh (của mình) và bong bóng trắng (người khác)
    final Color boxColor = isMe
        ? Colors.white.withOpacity(0.16)
        : const Color(0xFFF1F5F9);
    final Color primaryTextColor = isMe ? Colors.white : AppColors.textMain;
    final Color secondaryTextColor = isMe ? Colors.white70 : AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: boxColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isMe ? Colors.white24 : const Color(0xFFE2E8F0),
        ),
      ),
      child: _buildInnerContent(primaryTextColor, secondaryTextColor),
    );
  }

  Widget _buildInnerContent(Color primaryTextColor, Color secondaryTextColor) {
    // Trạng thái 1: Đang gọi Backend dịch tin nhắn
    if (isLoading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: primaryTextColor,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'AI đang dịch tin nhắn...',
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: secondaryTextColor,
            ),
          ),
        ],
      );
    }

    // Trạng thái 2: Dịch bị lỗi -> Hiện thông báo thân thiện + nút Thử lại + nút Đóng
    if (errorMessage != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            errorMessage!,
            style: TextStyle(
              fontSize: 12,
              color: isMe ? Colors.amberAccent : Colors.redAccent,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onRetry,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Text(
                    'Thử lại',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                      color: isMe ? Colors.white : AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              InkWell(
                onTap: onDismiss,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Text(
                    'Ẩn',
                    style: TextStyle(
                      fontSize: 12,
                      color: secondaryTextColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Trạng thái 3: Dịch thành công -> Hiện nhãn ngôn ngữ (+ trạng thái Cache) và văn bản đã dịch
    final item = translation!;
    final String headerText = item.fromCache
        ? 'Dịch (${item.targetLangName}) • Cache'
        : 'Dịch (${item.targetLangName})';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.translate_rounded, size: 13, color: secondaryTextColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                headerText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: secondaryTextColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onDismiss,
              child: Icon(Icons.close, size: 14, color: secondaryTextColor),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          item.translatedText,
          style: TextStyle(
            fontSize: 14,
            color: primaryTextColor,
          ),
        ),
      ],
    );
  }
}