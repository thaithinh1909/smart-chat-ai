// File này định nghĩa toàn bộ đường dẫn REST API cho nhóm chức năng AI (/api/ai/*).
// Mọi route trong file này đều bắt buộc phải đi qua verifyToken (JWT hợp lệ).

const express = require('express');
const router = express.Router();
const verifyToken = require('../middlewares/authMiddleware');
const {
    checkAiHealth,
    getAvailableModels,
    getSmartReplies,
    markConversationRead,
    summarizeConversation,
    translateMessage,
    getOrCreateBotConversation,
    chatWithSmartBot,
    extractTasks,
    createTasks,
    getUserTasks,
    toggleTaskCompleted,
    deleteTask
} = require('../controllers/aiController');

// Chặn toàn bộ request không có JWT hợp lệ
// Nếu xóa dòng này: Bất kỳ ai không đăng nhập cũng có thể gọi API tốn quota Gemini của bạn
router.use(verifyToken);

// GET /api/ai/health -> Kiểm tra kết nối Gemini API
router.get('/health', checkAiHealth);

// GET /api/ai/models -> Xem danh sách model hỗ trợ generateContent cho API key hiện tại
router.get('/models', getAvailableModels);

// POST /api/ai/smart-replies -> Tính năng 1: Gợi ý 3 câu trả lời nhanh
router.post('/smart-replies', getSmartReplies);

// POST /api/ai/mark-read -> Tính năng 2: Lưu mốc tin nhắn cuối cùng user đã xem
router.post('/mark-read', markConversationRead);

// POST /api/ai/summarize -> Tính năng 2: Tóm tắt cuộc trò chuyện / "Bỏ lỡ gì" (có cache)
router.post('/summarize', summarizeConversation);

// POST /api/ai/translate -> Tính năng 3: Dịch tin nhắn (có cache theo message_id + target_lang)
router.post('/translate', translateMessage);

// POST /api/ai/bot/conversation -> Tính năng 4: Lấy hoặc tạo phòng chat riêng với Smart Bot
router.post('/bot/conversation', getOrCreateBotConversation);

// POST /api/ai/bot/chat -> Tính năng 4: Gửi tin nhắn tới Smart Bot (nhớ 15 tin + realtime Socket.IO)
router.post('/bot/chat', chatWithSmartBot);

// --- TÍNH NĂNG 5: TRÍCH XUẤT VIỆC CẦN LÀM / LỊCH HẸN & QUẢN LÝ NHẮC VIỆC ---
// POST /api/ai/extract-tasks -> AI đọc 1 tin nhắn hoặc đoạn hội thoại, trả về JSON việc cần làm (chưa lưu)
router.post('/extract-tasks', extractTasks);

// POST /api/ai/tasks -> Lưu nhắc việc vào bảng user_tasks sau khi người dùng xác nhận
router.post('/tasks', createTasks);

// GET /api/ai/tasks -> Lấy danh sách nhắc việc của người đang đăng nhập
router.get('/tasks', getUserTasks);

// PUT /api/ai/tasks/:taskId/toggle -> Đánh dấu hoàn thành / chưa hoàn thành
router.put('/tasks/:taskId/toggle', toggleTaskCompleted);

// DELETE /api/ai/tasks/:taskId -> Xóa nhắc việc
router.delete('/tasks/:taskId', deleteTask);

module.exports = router;