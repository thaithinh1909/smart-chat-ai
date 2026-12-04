// File này tập trung toàn bộ câu lệnh hướng dẫn (Prompt) gửi cho Gemini AI.
// Dữ liệu đi: aiController truyền dữ liệu từ MySQL vào đây -> nhận lại chuỗi prompt hoàn chỉnh -> gửi cho aiService.
// Nếu xóa file này: Các tính năng AI sẽ không có câu lệnh hướng dẫn để gửi cho Gemini.

// ==========================================
// [STEP 1] Prompt kiểm tra kết nối API
// ==========================================
const buildHealthCheckPrompt = () => {
    return 'Hãy trả lời đúng một câu ngắn bằng tiếng Việt: "Xin chào, Smart Chat AI đã sẵn sàng hoạt động!"';
};

// ==========================================
// [TÍNH NĂNG 1] Prompt gợi ý 3 câu trả lời nhanh dựa trên tối đa 10 tin nhắn gần nhất
// ==========================================
const buildSmartRepliesPrompt = (currentUserName, messages) => {
    const conversationText = messages
        .map((msg) => {
            const speaker = msg.isCurrentUser
                ? `${msg.sender_name} (Tôi)`
                : msg.sender_name;
            const content =
                msg.type === 'image' ? '[Đã gửi một hình ảnh]' : msg.content;
            return `${speaker}: ${content}`;
        })
        .join('\n');

    return `Bạn là trợ lý gợi ý trả lời tin nhắn trong ứng dụng chat.
Người dùng hiện tại là "${currentUserName}" (được đánh dấu là "(Tôi)" trong đoạn hội thoại).

Dưới đây là các tin nhắn gần nhất của cuộc trò chuyện (từ cũ đến mới):
"""
${conversationText}
"""

Nhiệm vụ:
Hãy đề xuất ĐÚNG 3 câu trả lời nhanh, tự nhiên, lịch sự và phù hợp ngữ cảnh để "${currentUserName}" có thể bấm chọn trả lời tiếp ngay bây giờ.

Yêu cầu bắt buộc:
1. Dùng cùng ngôn ngữ với cuộc trò chuyện (mặc định là tiếng Việt).
2. Mỗi câu gợi ý thật ngắn gọn (khoảng 3 đến 12 từ), giống cách nhắn tin đời thường.
3. 3 gợi ý nên đa dạng sắc thái (ví dụ: đồng ý/tích cực, hỏi thêm thông tin, hoặc hẹn/từ chối khéo tùy ngữ cảnh).
4. CHỈ trả về JSON hợp lệ theo đúng cấu trúc sau, không giải thích thêm:
{
  "suggestions": [
    "gợi ý 1",
    "gợi ý 2",
    "gợi ý 3"
  ]
}`;
};

// ==========================================
// [TÍNH NĂNG 2] Prompt tóm tắt cuộc trò chuyện / "Bỏ lỡ gì"
// ==========================================
const buildSummaryPrompt = ({ conversationLabel, mode, messages }) => {
    const conversationText = messages
        .map((msg) => {
            const content =
                msg.type === 'image' ? '[Đã gửi một hình ảnh]' : msg.content;
            return `${msg.sender_name}: ${content}`;
        })
        .join('\n');

    const modeDescription =
        mode === 'missed'
            ? 'các tin nhắn người dùng vừa BỎ LỠ kể từ lần xem trước'
            : 'các tin nhắn gần đây trong cuộc trò chuyện';

    return `Bạn là trợ lý tóm tắt hội thoại trong ứng dụng Smart Chat AI.
Bối cảnh: ${conversationLabel}.
Nhiệm vụ: Hãy tóm tắt ngắn gọn, rõ ràng ${modeDescription} dựa trên đoạn hội thoại sau (từ cũ đến mới):

"""
${conversationText}
"""

Yêu cầu bắt buộc:
1. Trả lời hoàn toàn bằng tiếng Việt tự nhiên, dễ đọc.
2. Trình bày ngắn gọn theo các ý chính bằng gạch đầu dòng ("- "), tối đa 4-5 ý.
3. Nêu rõ (nếu có trong hội thoại): chủ đề chính đang bàn, quyết định đã chốt, thời gian/địa điểm hẹn hoặc việc cần làm.
4. Tuyệt đối KHÔNG bịa thêm thông tin không có trong đoạn chat. Nếu hội thoại chỉ là vài câu chào hỏi ngắn thì tóm tắt thật gọn trong 1-2 dòng.`;
};

// ==========================================
// [TÍNH NĂNG 3] Prompt dịch tin nhắn sang ngôn ngữ đích
// ==========================================
const buildTranslatePrompt = ({ content, targetLangName }) => {
    return `Bạn là công cụ dịch tin nhắn chat chính xác và tự nhiên.
Hãy dịch tin nhắn dưới đây sang ${targetLangName}:

"""
${content}
"""

Yêu cầu bắt buộc:
1. Dịch sát nghĩa, giữ nguyên sắc thái trò chuyện và các biểu tượng cảm xúc (emoji) nếu có.
2. Nếu tin nhắn gốc đã đúng là ${targetLangName}, hãy giữ nguyên nội dung gốc (chỉ chuẩn hóa nhẹ nếu cần).
3. CHỈ trả về duy nhất nội dung đã dịch, KHÔNG thêm lời mở đầu, KHÔNG thêm dấu ngoặc kép bao quanh và KHÔNG giải thích gì thêm.`;
};

// ==========================================
// [TÍNH NĂNG 4] Vai trò nền (System Instruction) cho Chatbot AI "Smart Bot"
// ==========================================
const buildSmartBotSystemInstruction = (userName) => {
    return `Bạn là Smart Bot, trợ lý AI thân thiện và thông minh tích hợp trong ứng dụng nhắn tin SMART CHAT AI.
Bạn đang trò chuyện riêng 1-1 với người dùng tên là "${userName}".

Nguyên tắc trả lời:
1. Luôn trả lời bằng tiếng Việt tự nhiên, gần gũi, lịch sự (trừ khi người dùng yêu cầu nói ngôn ngữ khác).
2. Trả lời ngắn gọn, súc tích, dễ đọc trên khung chat điện thoại; dùng gạch đầu dòng nếu liệt kê nhiều ý.
3. Ghi nhớ và bám sát ngữ cảnh các tin nhắn trước đó trong cuộc trò chuyện.
4. Nếu câu hỏi chưa rõ hoặc bạn không chắc chắn thông tin, hãy nói thật và hỏi lại ngắn gọn, không bịa đặt.`;
};

// ==========================================
// [TÍNH NĂNG 5] Prompt trích xuất việc cần làm / lịch hẹn thành JSON có cấu trúc
// ==========================================
// Tham số:
// - currentDateTimeText: Ngày giờ hiện tại tại Việt Nam (giúp AI đổi "mai 9h" thành ngày cụ thể)
// - sourceText: Nội dung 1 tin nhắn hoặc đoạn hội thoại nhiều tin nhắn
const buildExtractTasksPrompt = ({ currentDateTimeText, sourceText }) => {
    // Nếu xóa định dạng JSON mẫu bên dưới -> AI có thể tự đặt tên trường khác khiến Backend kiểm tra thất bại
    return `Bạn là trợ lý trích xuất công việc cần làm (to-do) và lịch hẹn từ tin nhắn chat.
Thời điểm hiện tại (giờ Việt Nam): ${currentDateTimeText}.

Dưới đây là nội dung tin nhắn / đoạn hội thoại cần phân tích:
"""
${sourceText}
"""

Nhiệm vụ:
Hãy tìm TẤT CẢ các việc cần làm, hạn chót (deadline), hoặc lịch hẹn/cuộc họp có nhắc tới trong nội dung trên.

Yêu cầu bắt buộc:
1. Chỉ trích xuất thông tin có thật trong tin nhắn, KHÔNG tự bịa thêm việc không có.
2. Nếu không có việc cần làm hay lịch hẹn nào (ví dụ chỉ chào hỏi bình thường), trả về mảng rỗng "tasks": [].
3. Mỗi phần tử trong mảng "tasks" phải có đúng 3 trường:
   - "title": chuỗi ngắn gọn mô tả việc cần làm / lịch hẹn (ví dụ: "Họp nhóm đồ án", "Nộp báo cáo chương 3").
   - "due_time_text": chuỗi mô tả thời gian dễ đọc bằng tiếng Việt (ví dụ: "09:00 ngày 24/11/2026 (Ngày mai)"), nếu không nhắc thời gian thì để null.
   - "note": ghi chú thêm nếu có (địa điểm, người tham gia, yêu cầu chi tiết), nếu không có thì để null.
4. CHỈ trả về JSON hợp lệ đúng theo cấu trúc sau, không giải thích gì thêm:
{
  "tasks": [
    {
      "title": "Họp nhóm",
      "due_time_text": "09:00 ngày mai",
      "note": "Chuẩn bị slide demo"
    }
  ]
}`;
};

module.exports = {
    buildHealthCheckPrompt,
    buildSmartRepliesPrompt,
    buildSummaryPrompt,
    buildTranslatePrompt,
    buildSmartBotSystemInstruction,
    buildExtractTasksPrompt
};