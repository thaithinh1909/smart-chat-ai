const express = require('express');
const router = express.Router();
const verifyToken = require('../middlewares/authMiddleware');
const { 
    getOrCreateConversation, 
    sendMessage, 
    getMessages 
} = require('../controllers/chatController');

// Tất cả các route chat đều phải có Token bảo vệ
router.use(verifyToken);

// POST /api/chat/conversation -> Trả về ID phòng chat
router.post('/conversation', getOrCreateConversation);

// POST /api/chat/messages -> Gửi tin nhắn mới
router.post('/messages', sendMessage);

// GET /api/chat/:conversationId/messages -> Lấy lịch sử chat
router.get('/:conversationId/messages', getMessages);

module.exports = router;