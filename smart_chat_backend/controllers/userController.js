// File này xử lý các logic liên quan đến Người dùng: Danh sách, Tìm kiếm và Hồ sơ cá nhân

const db = require('../config/db');

// ==========================================
// [A] LẤY DANH SÁCH TẤT CẢ NGƯỜI DÙNG
// ==========================================
const getAllUsers = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        const [users] = await db.query(
            'SELECT id, username, email, avatar_url, created_at FROM users WHERE id != ?', 
            [currentUserId]
        );

        res.status(200).json(users);
    } catch (error) {
        console.error('Lỗi getAllUsers:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [B] TÌM KIẾM NGƯỜI DÙNG THEO TỪ KHÓA (USERNAME HOẶC EMAIL)
// ==========================================
const searchUsers = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        // Lấy từ khóa từ URL query: /api/users/search?keyword=thinh
        const keyword = req.query.keyword ? req.query.keyword.trim() : '';

        const searchPattern = `%${keyword}%`;

        const [users] = await db.query(
            `SELECT id, username, email, avatar_url 
             FROM users 
             WHERE id != ? AND (username LIKE ? OR email LIKE ?)
             ORDER BY username ASC`,
            [currentUserId, searchPattern, searchPattern]
        );

        res.status(200).json(users);
    } catch (error) {
        console.error('Lỗi searchUsers:', error);
        res.status(500).json({ message: 'Lỗi Server khi tìm kiếm người dùng' });
    }
};

// ==========================================
// [C] LẤY THÔNG TIN CÁ NHÂN CỦA TÀI KHOẢN ĐANG ĐĂNG NHẬP
// ==========================================
const getMyProfile = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        const [users] = await db.query(
            'SELECT id, username, email, avatar_url, created_at FROM users WHERE id = ?',
            [currentUserId]
        );

        if (users.length === 0) {
            return res.status(404).json({ message: 'Không tìm thấy người dùng!' });
        }

        res.status(200).json(users[0]);
    } catch (error) {
        console.error('Lỗi getMyProfile:', error);
        res.status(500).json({ message: 'Lỗi Server khi lấy thông tin cá nhân' });
    }
};

module.exports = { getAllUsers, searchUsers, getMyProfile };