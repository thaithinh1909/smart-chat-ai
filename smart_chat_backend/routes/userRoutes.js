// File định nghĩa các đường dẫn API liên quan đến User

const express = require('express');
const router = express.Router();
const { getAllUsers, searchUsers, getMyProfile } = require('../controllers/userController');
const verifyToken = require('../middlewares/authMiddleware');

// GET /api/users -> Lấy tất cả người dùng khác
router.get('/', verifyToken, getAllUsers);

// GET /api/users/search?keyword=... -> Tìm kiếm người dùng
router.get('/search', verifyToken, searchUsers);

// GET /api/users/profile -> Xem hồ sơ cá nhân của chính mình
router.get('/profile', verifyToken, getMyProfile);

module.exports = router;