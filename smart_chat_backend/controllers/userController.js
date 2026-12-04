// File này xử lý các logic liên quan đến Người dùng: Danh sách, Tìm kiếm và Hồ sơ cá nhân.
// Dữ liệu đi: userRoutes -> verifyToken -> userController -> MySQL (bảng users) -> trả JSON về Flutter.

const db = require('../config/db');

// Email định danh của tài khoản hệ thống Smart Bot AI (ẩn khỏi danh sách người dùng thường)
const SMART_BOT_EMAIL = 'smartbot@ai.system';

// ==========================================
// [A] LẤY DANH SÁCH TẤT CẢ NGƯỜI DÙNG (TRỪ BẢN THÂN VÀ SMART BOT)
// ==========================================
const getAllUsers = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        // Nếu xóa điều kiện email != ? -> Smart Bot sẽ xuất hiện lẫn vào danh sách bạn bè và tạo nhóm
        const [users] = await db.query(
            'SELECT id, username, email, avatar_url, created_at FROM users WHERE id != ? AND email != ?',
            [currentUserId, SMART_BOT_EMAIL]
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
        const keyword = req.query.keyword ? req.query.keyword.trim() : '';

        const searchPattern = `%${keyword}%`;

        const [users] = await db.query(
            `SELECT id, username, email, avatar_url 
             FROM users 
             WHERE id != ? AND email != ? AND (username LIKE ? OR email LIKE ?)
             ORDER BY username ASC`,
            [currentUserId, SMART_BOT_EMAIL, searchPattern, searchPattern]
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