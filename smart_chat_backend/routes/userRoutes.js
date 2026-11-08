// File định nghĩa các đường dẫn liên quan đến User

const express = require('express');
const router = express.Router();
const { getAllUsers } = require('../controllers/userController');
const verifyToken = require('../middlewares/authMiddleware');

// GET /api/users
// Luồng đi: Request -> verifyToken (kiểm tra) -> nếu OK -> getAllUsers (trả data)
router.get('/', verifyToken, getAllUsers);

module.exports = router;