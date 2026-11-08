// File này dùng để xử lý logic Đăng ký và Đăng nhập

const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const db = require('../config/db'); // Import kết nối MySQL

// ==========================================
// [A] HÀM ĐĂNG KÝ TÀI KHOẢN
// ==========================================
const register = async (req, res) => {
    try {
        // Lấy dữ liệu người dùng gửi lên từ body (JSON)
        const { username, email, password } = req.body;

        // 1. Kiểm tra xem email này đã có ai dùng chưa?
        // Dấu ? là cách để chống SQL Injection (bảo mật)
        const [existingUsers] = await db.query('SELECT * FROM users WHERE email = ?', [email]);
        if (existingUsers.length > 0) {
            return res.status(400).json({ message: 'Email này đã được sử dụng!' });
        }

        // 2. Mã hóa mật khẩu (Hash)
        const salt = await bcrypt.genSalt(10); // Tạo muối (độ phức tạp 10)
        const hashedPassword = await bcrypt.hash(password, salt); // Băm mật khẩu cùng muối

        // 3. Lưu user mới vào Database
        await db.query(
            'INSERT INTO users (username, email, password_hash) VALUES (?, ?, ?)',
            [username, email, hashedPassword]
        );

        res.status(201).json({ message: 'Đăng ký tài khoản thành công!' });

    } catch (error) {
        console.error('Lỗi Register:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [B] HÀM ĐĂNG NHẬP
// ==========================================
const login = async (req, res) => {
    try {
        const { email, password } = req.body;

        // 1. Tìm user trong Database qua email
        const [users] = await db.query('SELECT * FROM users WHERE email = ?', [email]);
        
        // Nếu không tìm thấy (mảng rỗng)
        if (users.length === 0) {
            return res.status(401).json({ message: 'Email không tồn tại!' });
        }

        const user = users[0]; // Lấy user đầu tiên tìm được

        // 2. So sánh mật khẩu gõ vào với mật khẩu đã băm trong DB
        const isMatch = await bcrypt.compare(password, user.password_hash);
        if (!isMatch) {
            return res.status(401).json({ message: 'Mật khẩu không đúng!' });
        }

        // 3. Tạo thẻ JWT (Chỉ chứa ID của user, không chứa mật khẩu)
        const token = jwt.sign(
            { userId: user.id }, 
            process.env.JWT_SECRET, 
            { expiresIn: '7d' } // Thẻ có hạn trong 7 ngày
        );

        // 4. Trả về thông tin cho Frontend
        res.status(200).json({
            message: 'Đăng nhập thành công!',
            token: token,
            user: {
                id: user.id,
                username: user.username,
                email: user.email,
                avatar: user.avatar_url
            }
        });

    } catch (error) {
        console.error('Lỗi Login:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// Xuất 2 hàm này ra để dùng ở file Routes
module.exports = { register, login };