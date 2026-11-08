// File này định nghĩa các đường dẫn API cho phần Xác thực (Auth)

const express = require('express');
const router = express.Router();
// Import 2 hàm từ controller
const { register, login } = require('../controllers/authController');

// Khi có Request POST gọi tới URL '/register', chạy hàm register
router.post('/register', register);

// Khi có Request POST gọi tới URL '/login', chạy hàm login
router.post('/login', login);

module.exports = router;