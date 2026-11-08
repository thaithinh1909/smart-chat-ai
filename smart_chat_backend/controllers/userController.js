// File này xử lý các logic liên quan đến thông tin người dùng (không chứa Auth)

const db = require('../config/db');

// Lấy danh sách tất cả người dùng (để hiển thị ở trang Home)
const getAllUsers = async (req, res) => {
    try {
        // Lấy ID của chính mình (đã được Middleware giải mã từ Token)
        const currentUserId = req.user.userId;

        // Truy vấn CSDL: Lấy tất cả user TRỪ bản thân mình ra 
        // (Vì mình không cần tự nhắn tin cho chính mình ở trang Home)
        // Không lấy cột password_hash để bảo mật!
        const [users] = await db.query(
            'SELECT id, username, email, avatar_url FROM users WHERE id != ?', 
            [currentUserId]
        );

        // Trả danh sách về cho Flutter
        res.status(200).json(users);
    } catch (error) {
        console.error('Lỗi getAllUsers:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

module.exports = { getAllUsers };