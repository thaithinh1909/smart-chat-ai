// File này định nghĩa các đường dẫn REST API cho Chat 1-1, Group Chat, Media và Tính năng phụ

const express = require('express');
const router = express.Router();
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const verifyToken = require('../middlewares/authMiddleware');
const { 
    getOrCreateConversation, 
    sendMessage, 
    uploadImage,
    getMessages,
    searchMessages,
    deleteMessage,
    toggleFavorite,
    getFavorites,
    getStatistics,
    createGroup,
    getUserGroups,
    renameGroup,
    getGroupMembers,
    addGroupMember,
    removeGroupMember
} = require('../controllers/chatController');

const uploadDir = path.join(__dirname, '../uploads');
if (!fs.existsSync(uploadDir)) {
    fs.mkdirSync(uploadDir, { recursive: true });
}

const storage = multer.diskStorage({
    destination: (req, file, cb) => {
        cb(null, uploadDir);
    },
    filename: (req, file, cb) => {
        const ext = path.extname(file.originalname) || '.jpg';
        const uniqueName = `${Date.now()}-${Math.round(Math.random() * 1000)}${ext}`;
        cb(null, uniqueName);
    }
});

const upload = multer({ storage: storage });

router.use(verifyToken);

// --- ROUTE UPLOAD HÌNH ẢNH ---
router.post('/upload', upload.single('image'), uploadImage);

// --- CÁC ROUTE THỐNG KÊ & YÊU THÍCH (PHASE 12) ---
// GET /api/chat/statistics -> Lấy thống kê
router.get('/statistics', getStatistics);

// GET /api/chat/favorites -> Lấy danh sách ID phòng chat yêu thích
router.get('/favorites', getFavorites);

// POST /api/chat/favorites/toggle -> Bật/tắt đánh dấu yêu thích
router.post('/favorites/toggle', toggleFavorite);

// --- CÁC ROUTE CHAT 1-1, TÌM KIẾM & XÓA TIN NHẮN ---
router.post('/conversation', getOrCreateConversation);
router.post('/messages', sendMessage);
router.delete('/messages/:messageId', deleteMessage);
router.get('/:conversationId/messages/search', searchMessages);
router.get('/:conversationId/messages', getMessages);

// --- CÁC ROUTE GROUP CHAT (NHÓM) ---
router.post('/groups', createGroup);
router.get('/groups', getUserGroups);
router.put('/groups/:conversationId/name', renameGroup);
router.get('/groups/:conversationId/members', getGroupMembers);
router.post('/groups/:conversationId/members', addGroupMember);
router.delete('/groups/:conversationId/members/:userId', removeGroupMember);

module.exports = router;